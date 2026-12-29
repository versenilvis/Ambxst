"""Share one event loop and exit when the shell closes its output pipe."""
import json
from pathlib import Path
import sys
import time

from gi.repository import Gio, GLib

import watch_antigravity
import watch_codex
from watch_downloads import Downloads


class Agent:
    def __init__(self, name, parser, root, parts):
        self.name = name
        self.parser = parser
        self.root = root
        self.parts = parts
        self.sessions = None if parser is watch_codex else {}
        self.last = None
        self.expiry = 0
        self.monitors = {}
        self.changed_paths = set()
        self.pending = False
        self.rebuild = True
        self.refresh()

    def directories(self):
        # Watch only the path to each log, never artifact or project trees.
        if not self.root.is_dir():
            yield next(p for p in self.root.parents if p.is_dir())
            return
        paths = [self.root]
        yield self.root
        for part in self.parts:
            paths = [p for parent in paths for p in parent.glob(part) if p.is_dir()]
            yield from paths

    def changed(self, monitor, source, target, event):
        path = Path(source.get_path())
        if self.root not in path.parents and path != self.root and path not in self.root.parents:
            return
        if path.match(str(self.root / self.parser.LOG_PATTERN)) and not target:
            self.changed_paths.add(path)
        elif event in (Gio.FileMonitorEvent.CREATED, Gio.FileMonitorEvent.DELETED,
                     Gio.FileMonitorEvent.RENAMED):
            self.rebuild = True
        else:
            return
        if not self.pending:
            self.pending = True
            GLib.timeout_add(120, self.refresh)

    def refresh(self):
        self.pending = False
        paths = None if self.rebuild else self.changed_paths
        if self.rebuild:
            self.rebuild = False
            directories = set(self.directories())
            for path in self.monitors.keys() - directories:
                self.monitors.pop(path).cancel()
            for path in directories - self.monitors.keys():
                try:
                    monitor = Gio.File.new_for_path(str(path)).monitor_directory(
                        Gio.FileMonitorFlags.NONE, None)
                    monitor.connect("changed", self.changed)
                    self.monitors[path] = monitor
                except GLib.Error:
                    # The periodic resync also covers missing or inaccessible directories.
                    continue
        self.sessions, completed = self.parser.scan(self.sessions, paths)
        self.changed_paths.clear()
        self.publish(completed)
        if self.expiry:
            GLib.source_remove(self.expiry)
            self.expiry = 0
        latest = max((s for s in self.sessions.values() if s.active),
                     key=lambda s: s.changed, default=None)
        if latest and self.last["label"] != self.parser.THINKING:
            remaining = latest.changed + self.parser.HOLD_SECONDS - time.time()
            self.expiry = GLib.timeout_add(max(1, int(remaining * 1000) + 1), self.expire)

    def expire(self):
        self.expiry = 0
        self.publish()

    def publish(self, completed=None):
        status = self.parser.status(self.sessions)
        if status != self.last or completed:
            print(json.dumps(status | dict(agent=self.name, completed=completed)), flush=True)
            self.last = status

    def resync(self):
        self.rebuild = True
        self.refresh()
        return True


if __name__ == "__main__":
    loop = GLib.MainLoop()
    GLib.io_add_watch(sys.stdout.fileno(), GLib.PRIORITY_DEFAULT, GLib.IO_ERR | GLib.IO_HUP,
                      lambda *_: loop.quit())
    agents = [
        Agent("codex", watch_codex, watch_codex.SESSIONS, ("*", "*", "*")),
        Agent("antigravity", watch_antigravity, watch_antigravity.BRAIN,
              ("*", ".system_generated", "logs")),
    ]
    for agent in agents:
        GLib.timeout_add_seconds(30, agent.resync)
    try:
        directory = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD)
        downloads = Downloads(Path(directory) if directory else Path.home() / "Downloads")
    except GLib.Error as error:
        print(f"Downloads unavailable: {error}", file=sys.stderr)
    loop.run()

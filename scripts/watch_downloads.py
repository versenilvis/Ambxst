"""Track browser temporary files and optional Unity launcher progress."""
import json
import os
import time
from pathlib import Path

from gi.repository import Gio, GLib


class Downloads:
    def __init__(self, directory):
        self.active = {}
        data_home = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share")
        self.ardia = data_home / "ardia-gpui/downloads.json"
        self.totals = {}
        self.progress = {}
        self.pending = False
        self.monitor = Gio.File.new_for_path(str(directory)).monitor_directory(
            Gio.FileMonitorFlags.WATCH_MOVES, None)
        self.monitor.connect("changed", self.changed)
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.bus.signal_subscribe(None, "com.canonical.Unity.LauncherEntry", "Update",
                                  None, None, Gio.DBusSignalFlags.NONE, self.updated)

    def updated(self, bus, sender, path, interface, signal, params):
        app, data = params.unpack()
        if not any(name in app.lower() for name in
                   ("ardia", "helium", "chrome", "chromium", "brave", "firefox", "vivaldi", "edge", "opera")):
            return
        if data.get("progress-visible") is False:
            self.progress.pop(sender, None)
        elif "progress" in data:
            self.progress[sender] = max(0, min(1, data["progress"]))
        self.schedule()

    def changed(self, monitor, source, target, event):
        kind = Gio.FileMonitorEvent
        path = Path(source.get_path())
        dest = Path(target.get_path()) if target else None
        suffixes = (".crdownload", ".part")
        if event == kind.RENAMED and path.suffix in suffixes:
            self.schedule()
            self.remove(path)
            if dest.suffix not in suffixes and dest.is_file() and not dest.is_symlink():
                print(json.dumps(dict(name=dest.name, url=dest.as_uri(),
                                      folder=dest.parent.name, size=dest.stat().st_size)), flush=True)
            path = dest
        elif event == kind.RENAMED:
            path = dest
        if path.suffix not in suffixes:
            return
        if event in (kind.DELETED, kind.MOVED_OUT):
            self.remove(path)
        else:
            self.active.setdefault(path, time.time())
        self.schedule()

    def remove(self, path):
        self.active.pop(path, None)
        self.totals.pop(path, None)

    def read_totals(self):
        # Ardia records the final size before its received counter catches up.
        missing = self.active.keys() - self.totals.keys()
        if not missing or not self.ardia.is_file():
            return
        try:
            entries = json.loads(self.ardia.read_bytes())["downloads"]
            for entry in entries:
                path = Path(entry["path"] + ".crdownload")
                if path not in missing or entry["state"] in ("finished", "cancelled"):
                    continue
                if entry["total"] > 0 and abs(entry["startTime"] / 1000 - self.active[path]) < 30:
                    self.totals[path] = entry["total"]
        except (OSError, ValueError, KeyError, TypeError):
            # A concurrent write can leave an incomplete snapshot until the next file event.
            return

    def schedule(self):
        if not self.pending:
            self.pending = True
            GLib.timeout_add(150, self.report)

    def report(self):
        self.pending = False
        size = 0
        for path in list(self.active):
            try:
                size += path.stat().st_size
            except FileNotFoundError:
                self.remove(path)
        if not self.active:
            self.progress.clear()
        self.read_totals()
        if self.active and len(self.totals) == len(self.active):
            progress = min(1, size / sum(self.totals.values()))
        else:
            progress = next(iter(self.progress.values())) if len(self.progress) == 1 else -1
        print(json.dumps(dict(count=len(self.active), size=size, progress=progress)), flush=True)


if __name__ == "__main__":
    directory = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD)
    watcher = Downloads(Path(directory) if directory else Path.home() / "Downloads")
    GLib.MainLoop().run()

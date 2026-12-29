pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.modules.theme

Singleton {
    id: root

    property int codexTasks: 0
    property double lastCodexCompletion: 0
    property string codexStatus: "Thinking"
    readonly property string codexIcon: Icons.sourceFor("codex-desktop", "utilities-terminal")

    property int antigravityTasks: 0
    property string antigravityStatus: "Thinking"
    readonly property string antigravityIcon: Icons.sourceFor("antigravity-ide", "utilities-terminal")

    function focusCodex() {
        const window = ToplevelManager.toplevels.values.find(t => t.appId === "codex-desktop");
        if (window) window.activate();
    }

    function focusAntigravity() {
        const window = ToplevelManager.toplevels.values.find(t => t.appId === "antigravity-ide");
        if (window) window.activate();
    }

    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/watch_codex.py"]
        stdout: SplitParser {
            onRead: line => {
                const status = JSON.parse(line);
                if (status.completed?.length) {
                    root.lastCodexCompletion = Date.now();
                    for (const title of status.completed)
                        Notifications.codexFinished(title);
                }
                root.codexTasks = status.active;
                root.codexStatus = status.label;
            }
        }
        onExited: code => {
            root.codexTasks = 0;
            if (code) console.warn("Codex watcher stopped", code);
        }
    }

    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/watch_antigravity.py"]
        stdout: SplitParser {
            onRead: line => {
                const status = JSON.parse(line);
                root.antigravityTasks = status.active;
                root.antigravityStatus = status.label;
            }
        }
        onExited: code => {
            root.antigravityTasks = 0;
            if (code) console.warn("Antigravity watcher stopped", code);
        }
    }

    property int downloads: 0
    property real progress: -1
    property real bytes: 0
    property var banner: null
    property var pending: []

    function sizeLabel(bytes: real): string {
        const unit = Math.min(3, Math.floor(Math.log(Math.max(1, bytes)) / Math.log(1024)));
        return (bytes / Math.pow(1024, unit)).toFixed(unit > 1 ? 1 : 0)
            + " " + ["B", "KB", "MB", "GB"][unit];
    }

    function announce(event) {
        if (banner) {
            pending.push(event);
            return;
        }
        banner = event;
        dismissTimer.elapsed = 0;
    }

    function dismiss() {
        dismissTimer.elapsed = 0;
        banner = pending.shift() ?? null;
    }

    Timer {
        id: dismissTimer
        property int elapsed: 0
        interval: 500
        repeat: true
        running: !!root.banner && !Notifications.popupList.length && !Visibilities.currentActiveModule
        onTriggered: {
            elapsed += interval;
            if (elapsed >= 6500) root.dismiss();
        }
    }

    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/watch_downloads.py"]
        stdout: SplitParser {
            onRead: line => {
                const data = JSON.parse(line);
                if (data.url) {
                    root.announce({title: data.name, url: data.url,
                        detail: root.sizeLabel(data.size) + " · " + data.folder});
                } else {
                    root.downloads = data.count;
                    root.progress = data.progress;
                    root.bytes = data.size;
                }
            }
        }
        onExited: code => {
            root.downloads = 0;
            if (code) console.warn("Download watcher stopped. Check PyGObject and Downloads directory.", code);
        }
    }
}

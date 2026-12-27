pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
    id: root

    property int codexTasks: 0
    property string codexStatus: "Thinking"
    readonly property string codexIcon: Quickshell.iconPath("codex-desktop", "utilities-terminal")

    function focusCodex() {
        const window = ToplevelManager.toplevels.values.find(t => t.appId === "codex-desktop");
        if (window) window.activate();
    }

    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/watch_codex.py"]
        stdout: SplitParser {
            onRead: line => {
                const status = JSON.parse(line);
                root.codexTasks = status.active;
                root.codexStatus = status.label;
                if (status.completed > 0)
                    root.announceCodex(status.completed);
            }
        }
        onExited: code => {
            root.codexTasks = 0;
            if (code) console.warn("Codex watcher stopped", code);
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

    function announceCodex(count: int) {
        Notifications.recordCodexCompletion(count);
        const previous = banner?.codexCount ? banner : pending.find(item => item.codexCount);
        const total = count + (previous?.codexCount ?? 0);
        const event = {
            codexCount: total,
            title: "Codex",
            detail: total === 1 ? "Task complete" : total + " tasks complete",
            icon: codexIcon,
            action: root.focusCodex
        };
        if (!previous) {
            announce(event);
        } else if (previous === banner) {
            banner = event;
            dismissTimer.elapsed = 0;
        } else {
            pending[pending.indexOf(previous)] = event;
        }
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
            if (elapsed >= (root.banner.codexCount ? 4500 : 6500)) root.dismiss();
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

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

    Component.onCompleted: ShellServices.send({service: "activities", op: "start"})

    Connections {
        target: ShellServices
        function onStopped() {
            root.codexTasks = 0;
            root.antigravityTasks = 0;
            ShellServices.send({service: "activities", op: "start"});
        }
        function onReply(service, data) {
            if (service !== "activities") return;
            if (data.error) {
                console.warn("Activities:", data.error);
                return;
            }
            if (data.agent === "codex") {
                if (data.completed?.length) {
                    root.lastCodexCompletion = Date.now();
                    for (const title of data.completed)
                        Notifications.codexFinished(title);
                }
                root.codexTasks = data.active;
                root.codexStatus = data.label;
            } else if (data.agent === "antigravity") {
                root.antigravityTasks = data.active;
                root.antigravityStatus = data.label;
            }
        }
    }

    Process {
        running: true
        command: ["python3", "-B", Quickshell.shellDir + "/scripts/watch_activities.py"]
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
            if (code) console.warn("Activity watcher stopped. Check PyGObject.", code);
        }
    }
}

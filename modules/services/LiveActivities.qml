pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.modules.theme

Singleton {
    id: root

    // Display only new Howdy outcomes for this user. Never consume sudo command logs.
    signal sudoFaceStarted(int pid)
    signal sudoFaceResult(int pid, bool matched)
    Process {
        running: true
        command: ["sh", "-c",
            'exec journalctl -b -q -n0 -f -o json --output-fields=_PID,MESSAGE _EXE=/usr/bin/sudo "_AUDIT_LOGINUID=$(id -u)" --grep="$1"',
            "ambxst-sudo-face", "^pam_howdy\\(sudo:auth\\): (Login approved$|Failure[, ])"]
        stdout: SplitParser {
            onRead: line => {
                const entry = JSON.parse(line);
                const pid = Number(entry._PID);
                if (!pid || typeof entry.MESSAGE !== "string")
                    return;
                if (entry.MESSAGE === "pam_howdy(sudo:auth): Login approved")
                    root.sudoFaceResult(pid, true);
                else if (entry.MESSAGE.startsWith("pam_howdy(sudo:auth): Failure"))
                    root.sudoFaceResult(pid, false);
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn("Cannot follow sudo Face Unlock results:", code);
        }
    }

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
            root.downloads = 0;
            ShellServices.send({service: "activities", op: "start"});
        }
        function onReply(service, data) {
            if (service === "sudo-face") {
                root.sudoFaceStarted(data);
                return;
            }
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
            } else if (data.url) {
                root.announce({title: data.name, url: data.url,
                    detail: root.sizeLabel(data.size) + " · " + data.folder});
            } else {
                root.downloads = data.count;
                root.progress = data.progress;
                root.bytes = data.size;
            }
        }
    }
}

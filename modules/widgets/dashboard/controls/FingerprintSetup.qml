pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.modules.design as UI
import qs.modules.globals
import qs.modules.notch
import qs.modules.theme
import qs.config

ColumnLayout {
    id: root
    spacing: UI.Design.inset
    readonly property string scripts: decodeURIComponent(Qt.resolvedUrl("../../../../scripts/").toString().replace("file://", ""))
    property var info: ({fingers: []})
    property var policy: ({})
    property int removing: 0
    property string setting: ""
    property string action: ""
    property string message: ""
    property bool authorizing: false
    property bool tested: false
    property int phase: FaceScan.Scanning
    property int step: 0
    readonly property bool scanning: action === "enroll" || action === "test"
    readonly property bool busy: task.running || probe.running
    readonly property bool ready: !!info.reader && info.fingers.length > 0
    readonly property var feedback: ({
        "stage-passed": "Lift your finger, then touch again at a slightly different angle.",
        "remove-and-retry": "Lift your finger before touching again.",
        "finger-not-centered": "Center your fingertip on the sensor.",
        "too-fast": "Hold your finger still a little longer.",
        "duplicate": "This finger is already registered.",
        "data-full": "The sensor is full. Remove a fingerprint first.",
        "no-match": "No match. Try a saved finger.",
        "timeout": "Scan timed out. Try again.",
        "changed": "Saved fingerprints changed. Check the list and try again.",
        "AlreadyInUse": "The sensor is busy. Try again in a moment.",
        "PermissionDenied": "Authorization cancelled or denied.",
        "NoSuchDevice": "No fingerprint sensor detected."
    })

    Binding {
        target: GlobalStates
        property: "biometricAuthorizationPending"
        value: root.authorizing
    }

    function refresh() {
        if (!busy)
            probe.running = true;
    }

    function cancel() {
        removing = 0;
        setting = "";
        if ((scanning || action === "delete") && task.running) {
            action = "";
            task.signal(15);
            authorizing = false;
            message = "Cancelled.";
        }
    }

    function run(kind: string, value: string) {
        if (busy)
            return;
        message = "";
        phase = FaceScan.Scanning;
        step = 0;
        action = kind;
        removing = 0;
        setting = "";
        const system = kind === "sudo" || kind === "polkit-1";
        authorizing = system || kind === "enroll" || kind === "delete";
        if (!system && !kind.startsWith("lock-"))
            tested = false;
        task.command = system
            ? ["/usr/bin/pkexec", "--disable-internal-agent", "/usr/bin/python3", "-I", "-S",
               scripts + "fingerprint_policy.py", kind, value]
            : ["/usr/bin/python3", "-I", scripts + "fingerprint.py", kind, value];
        task.running = true;
    }

    function update(data) {
        authorizing = false;
        if (data.error) {
            phase = FaceScan.Failure;
            message = feedback[data.error.replace(/^(enroll|verify)-/, "")] || "Could not finish. Try again.";
        } else if (data.stage) {
            if (data.stage === "enroll-stage-passed")
                step = Math.min(step + 1, info.stages - 1);
            message = data.stage === "started" ? "Rest your finger on the sensor."
                : feedback[data.stage.replace(/^(enroll|verify)-/, "")] || "Lift and touch again.";
        } else if (data.done) {
            tested = data.done === "test";
            phase = FaceScan.Success;
            message = tested ? "Fingerprint recognized." : data.done === "delete"
                ? "Fingerprint removed." : "Fingerprint saved. Test it before enabling authentication.";
        }
    }

    Component.onCompleted: refresh()
    onVisibleChanged: if (!visible) cancel()
    Connections {
        target: GlobalStates
        function onCommandPaletteVisibleChanged() {
            if (!GlobalStates.commandPaletteVisible)
                root.cancel();
            else if (root.visible)
                root.refresh();
        }
        function onLockscreenVisibleChanged() {
            if (GlobalStates.lockscreenVisible)
                root.cancel();
        }
    }

    Process {
        id: probe
        command: ["/usr/bin/python3", "-I", root.scripts + "fingerprint.py", "status"]
        stdout: SplitParser {
            onRead: line => {
                const data = JSON.parse(line);
                if (data.policy)
                    root.policy = data.policy;
                else if (data.reader) {
                    if (data.fingers.join() !== root.info.fingers.join())
                        root.tested = false;
                    root.info = data;
                } else if (data.error) {
                    root.info = {fingers: []};
                    root.message = root.feedback[data.error] || "Fingerprint service unavailable.";
                }
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.info = {fingers: []};
                root.message = "Check that fprintd and python-gobject are installed.";
            }
        }
    }

    Process {
        id: task
        stdout: SplitParser {
            onRead: line => {
                if (root.action && line.startsWith("{"))
                    root.update(JSON.parse(line));
            }
        }
        onExited: code => {
            root.authorizing = false;
            if (root.action && code !== 0) {
                root.phase = FaceScan.Failure;
                root.message = code === 126 ? "Cancelled." : "Action failed. Check authorization and PAM configuration.";
            } else if (root.action && !root.scanning && !root.message) {
                root.message = "Settings updated.";
            }
            root.action = "";
            Qt.callLater(root.refresh);
        }
    }

    component Caption: UI.UiLabel {
        Layout.fillWidth: true
        color: UI.Design.secondary
        font.pixelSize: UI.Design.bodySize - 1
        elide: Text.ElideNone
        wrapMode: Text.Wrap
    }

    RowLayout {
        spacing: UI.Design.inset
        Item {
            implicitWidth: 64
            implicitHeight: 64
            FaceScan {
                anchors.centerIn: parent
                fingerprint: true
                motion: root.scanning || root.phase !== FaceScan.Scanning ? Config.animDuration : 0
                phase: root.phase
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            UI.UiLabel {
                Layout.fillWidth: true
                font.pixelSize: UI.Design.bodySize + 4
                font.weight: Font.Bold
                text: root.action === "test" ? "Touch the sensor"
                    : root.action === "enroll" ? "Fingerprint " + root.info.nextSlot
                    : !root.info.reader ? "Fingerprint reader" : !root.ready ? "Set up fingerprint"
                    : root.info.fingers.length === 1 ? "1 saved fingerprint" : root.info.fingers.length + " saved fingerprints"
            }
            Caption { text: root.info.reader || (probe.running ? "Checking sensor…" : "Unavailable") }
        }
        UI.Pill {
            visible: root.ready && !root.scanning
            enabled: !root.busy
            text: "Test"
            onClicked: root.run("test", "any")
        }
        UI.Pill {
            visible: !root.scanning && (!root.info.reader || root.info.nextSlot > 0)
            enabled: !root.busy
            selected: true
            glyph: root.info.reader ? Icons.plus : ""
            text: root.info.reader ? "Add fingerprint" : "Retry"
            onClicked: {
                if (root.info.reader)
                    root.run("enroll", String(root.info.nextSlot));
                else
                    root.refresh();
            }
        }
        UI.Pill {
            visible: root.scanning
            text: "Cancel"
            onClicked: root.cancel()
        }
    }

    Caption {
        visible: !root.ready && !!root.info.reader && !root.scanning && !root.message
        text: "Use any finger. Touch and lift it each time the progress bar advances."
    }

    RowLayout {
        visible: root.action === "enroll"
        Layout.fillWidth: true
        spacing: UI.Design.inset
        Row {
            id: track
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                id: marks
                model: Math.min(32, Math.max(1, root.info.stages || 1))
                Rectangle {
                    required property int index
                    width: Math.max(1, (track.width + track.spacing) / marks.count - track.spacing)
                    height: 7
                    radius: height / 2
                    color: index < root.step ? UI.Design.accent : UI.Design.selected
                    Behavior on color { ColorAnimation { duration: UI.Design.feedbackMs } }
                }
            }
        }
        UI.UiLabel {
            text: root.step + " / " + (root.info.stages || 0)
            font.weight: Font.Bold
        }
    }

    Caption {
        visible: text.length > 0
        text: root.authorizing ? "Waiting for authorization…" : root.message
        color: root.phase === FaceScan.Failure ? Colors.error : UI.Design.secondary
    }

    ColumnLayout {
        visible: !root.scanning
        Layout.fillWidth: true
        spacing: UI.Design.gap
        Repeater {
            model: root.info.fingers
            RowLayout {
                required property int modelData
                Layout.fillWidth: true
                UI.Glyph { text: Icons.fingerprint; color: UI.Design.secondary }
                UI.UiLabel {
                    Layout.fillWidth: true
                    text: "Fingerprint " + parent.modelData
                }
                UI.Pill {
                    visible: root.removing === parent.modelData
                    text: "Cancel"
                    onClicked: root.removing = 0
                }
                UI.Pill {
                    enabled: !root.busy
                    text: root.removing === parent.modelData ? "Confirm removal" : "Remove"
                    foreground: root.removing === parent.modelData ? Colors.error : UI.Design.ink
                    onClicked: {
                        root.setting = "";
                        if (root.removing === parent.modelData)
                            root.run("delete", String(parent.modelData));
                        else
                            root.removing = parent.modelData;
                    }
                }
            }
        }
        Rectangle {
            visible: root.ready
            Layout.fillWidth: true
            implicitHeight: 1
            color: Qt.alpha(UI.Design.ink, 0.1)
        }
        Caption {
            visible: root.ready && !root.tested && !root.message
            text: "Test a saved finger to enable authentication."
        }
        Repeater {
            model: [{id: "lock", label: "Lock screen"}, {id: "sudo", label: "sudo"},
                    {id: "polkit-1", label: "Polkit"}]
            RowLayout {
                id: row
                required property var modelData
                readonly property string key: modelData.id
                readonly property bool active: !!root.policy[key]
                readonly property bool confirming: root.setting === key
                visible: root.ready || active
                Layout.fillWidth: true
                Layout.minimumHeight: 40
                UI.UiLabel { Layout.fillWidth: true; text: row.modelData.label }
                UI.Pill {
                    visible: row.confirming
                    text: "Cancel"
                    onClicked: root.setting = ""
                }
                UI.Pill {
                    enabled: !root.busy && (row.active || root.tested)
                    selected: row.confirming
                    text: row.confirming ? "Confirm" : row.active ? "Turn off" : "Enable"
                    onClicked: {
                        root.removing = 0;
                        if (!row.confirming && row.key !== "lock") {
                            root.setting = row.key;
                            return;
                        }
                        const value = row.active ? "off" : "on";
                        root.run(row.key === "lock" ? "lock-" + value : row.key, value);
                    }
                }
            }
        }
        Caption {
            visible: root.ready || !!root.setting
            text: root.setting ? "This changes the " + root.setting + " PAM policy for your account. Keep a recovery terminal open."
                : "Scanning starts when the screen locks. For sudo and Polkit, a saved finger can authorize access. Password fallback follows after up to 6 seconds of fingerprint scanning."
        }
    }
}

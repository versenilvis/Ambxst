pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Quickshell
import Quickshell.Io
import qs.modules.design as UI
import qs.modules.globals
import qs.modules.lockscreen
import qs.modules.notch
import qs.modules.services
import qs.modules.theme
import qs.config
import "../../../design/Symbols.js" as Symbols

ColumnLayout {
    id: root
    spacing: UI.Design.inset
    readonly property var info: auth.info
    property bool tested: false
    property string pendingEnable: ""
    property string result: ""

    property string setupMessage: ""
    property bool scanning: false
    property bool authorizing: false

    Binding {
        target: GlobalStates
        property: "biometricAuthorizationPending"
        value: root.authorizing
    }

    property bool enrollAfterPreview: false
    property int removing: -1
    readonly property bool busy: auth.busy || task.running || preview.stopping
    readonly property bool managing: !preview.active && !scanning && !enrollAfterPreview

    function cancelCamera() {
        removing = -1;
        pendingEnable = "";
        auth.cancel();
        enrollAfterPreview = false;
        preview.stop();
    }

    onVisibleChanged: if (!visible) cancelCamera()
    Connections {
        target: GlobalStates
        function onCommandPaletteVisibleChanged() {
            if (!GlobalStates.commandPaletteVisible)
                root.cancelCamera();
        }
        function onLockscreenVisibleChanged() {
            if (GlobalStates.lockscreenVisible)
                root.cancelCamera();
        }
    }

    function run(action: string) {
        if (action === "test" || (action.endsWith("-on") && !tested)) {
            pendingEnable = action === "test" ? "" : action;
            setupMessage = "";
            auth.scan();
            return;
        }
        if (action.startsWith("lock-") || action === "enroll-ui" || action.startsWith("remove:")) {
            tested = false;
            result = "";
            setupMessage = "";
            scanning = false;
            task.command = ["/usr/bin/python3", "-I", auth.script, action];
            authorizing = action === "enroll-ui" || action.startsWith("remove:");
            task.running = true;
            return;
        }
        Visibilities.setActiveModule("");
        Quickshell.execDetached(["/usr/bin/kitty", "--hold", "--title", "Ambxst · Face Unlock",
                        "/usr/bin/python3", "-I", auth.script, action]);
    }

    FaceAuth {
        id: auth
        onFinished: matched => {
            const action = root.pendingEnable;
            root.pendingEnable = "";
            root.tested = matched;
            root.result = matched ? "Face recognized" : "No match. Check your camera and model.";
            if (matched && action && root.visible && !GlobalStates.lockscreenVisible)
                root.run(action);
        }
        onInfoChanged: {
            root.removing = -1;
            root.tested = false;
            root.result = "";
        }
    }
    Process {
        id: task
        stdout: SplitParser {
            onRead: line => {
                if (line === "scanning") {
                    root.scanning = true;
                    root.authorizing = false;
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) root.setupMessage = text.trim()
        }
        onExited: code => {
            root.authorizing = false;
            root.scanning = false;
            if (command[3] === "enroll-ui" && code === 0)
                root.setupMessage = "Face saved. Use Add face again to capture a different view.";
            else if (command[3].startsWith("remove:") && code === 0)
                root.setupMessage = "Face removed.";
            else if (code !== 0 && !root.setupMessage)
                root.setupMessage = "Could not complete this action. Try again.";
            auth.refresh();
        }
    }

    component Caption: UI.UiLabel {
        Layout.fillWidth: true
        font.pixelSize: UI.Design.bodySize - 1
        color: UI.Design.secondary
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }

    component Group: UI.Surface {
        default property alias rows: contents.data
        Layout.fillWidth: true
        inset: true
        implicitHeight: contents.implicitHeight + UI.Design.gap * 2
        ColumnLayout {
            id: contents
            anchors.fill: parent
            anchors.margins: UI.Design.gap
            spacing: 0
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: UI.Design.gap
        Item {
            implicitWidth: 60
            implicitHeight: 60
            FaceScan {
                anchors.centerIn: parent
                motion: auth.busy || root.scanning || root.result ? Config.animDuration : 0
                phase: auth.busy || root.scanning || !root.result ? FaceScan.Scanning
                    : root.tested ? FaceScan.Success : FaceScan.Failure
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            UI.UiLabel {
                Layout.fillWidth: true
                font.pixelSize: UI.Design.bodySize + 3
                font.weight: Font.Bold
                text: root.scanning ? "Hold your position" : auth.busy ? "Verifying…"
                    : preview.active ? "Add face" : !root.info.installed ? "Set up Howdy"
                    : !root.info.count ? "No faces saved" : root.info.count === 1
                    ? "1 saved face" : root.info.count + " saved faces"
            }
            Caption {
                text: !root.info.device ? "Camera unavailable" : root.info.count && !root.info.ready
                    ? "Check Howdy configuration" : "Color camera · /dev/video0"
            }
        }
        UI.Pill {
            visible: root.managing && !!root.info.ready
            text: "Test"
            hint: "Test recognition"
            enabled: !root.busy && root.removing < 0
            onClicked: root.run("test")
        }
        UI.Pill {
            visible: root.managing
            text: root.info.installed ? "Add face" : "Install Howdy"
            glyph: Icons.plus
            selected: true
            enabled: !root.busy && root.removing < 0 && !!root.info.device
            onClicked: {
                if (!root.info.installed) {
                    root.run("install");
                    return;
                }
                root.setupMessage = "";
                root.result = "";
                root.tested = false;
                preview.start();
            }
        }
    }

    FacePreview {
        id: preview
        Layout.fillWidth: true
        script: auth.script
        onClosed: failed => {
            const enroll = root.enrollAfterPreview;
            root.enrollAfterPreview = false;
            if (failed)
                root.setupMessage = "Camera unavailable. Close other camera apps and retry.";
            else if (enroll && root.visible && !GlobalStates.lockscreenVisible)
                root.run("enroll-ui");
        }
    }

    RowLayout {
        visible: preview.active
        Layout.fillWidth: true
        enabled: !preview.stopping
        Item { Layout.fillWidth: true }
        UI.Pill {
            text: "Cancel"
            onClicked: root.cancelCamera()
        }
        UI.Pill {
            text: "Continue"
            selected: true
            enabled: preview.detection === "found"
            onClicked: {
                root.enrollAfterPreview = true;
                preview.stop();
            }
        }
    }

    Caption {
        visible: !preview.active && text.length > 0
        text: root.scanning ? "Stay in the position you chose until the scan finishes."
            : root.result || root.setupMessage
    }

    Group {
        visible: root.managing && root.info.count > 0
        Repeater {
            model: root.info.faces || []
            delegate: RowLayout {
                id: row
                required property var modelData
                readonly property bool confirming: root.removing === modelData.id
                readonly property string name: "Face " + (modelData.id + 1)
                Layout.fillWidth: true
                Layout.leftMargin: UI.Design.gap
                Layout.minimumHeight: 50
                spacing: UI.Design.gap
                UI.Glyph {
                    text: Icons.user
                    color: UI.Design.secondary
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    UI.UiLabel {
                        Layout.fillWidth: true
                        font.weight: Font.DemiBold
                        text: row.confirming ? "Delete " + row.name + "?" : row.name
                    }
                    Caption {
                        text: row.confirming ? (root.info.count === 1
                            ? "Use your password until you add a new face." : "This cannot be undone.")
                            : Qt.formatDateTime(new Date(row.modelData.time * 1000), "MMM d, yyyy · HH:mm")
                    }
                }
                UI.Pill {
                    symbol: !row.confirming
                    flat: !row.confirming
                    text: row.confirming ? "Delete" : Icons.trash
                    foreground: row.confirming ? Colors.error : UI.Design.secondary
                    hint: "Delete " + row.name
                    enabled: !root.busy && (row.confirming || root.removing < 0)
                    onClicked: {
                        root.setupMessage = "";
                        root.result = "";
                        if (!row.confirming) {
                            root.removing = row.modelData.id;
                            return;
                        }
                        root.removing = -1;
                        root.run("remove:" + row.modelData.id + ":" + row.modelData.time);
                    }
                }
                UI.Pill {
                    visible: row.confirming
                    text: "Cancel"
                    onClicked: root.removing = -1
                }
            }
        }
    }

    Caption {
        visible: root.managing
        text: "Use Face Unlock for"
        font.weight: Font.DemiBold
    }
    Group {
        visible: root.managing
        enabled: !root.busy && root.removing < 0
        Repeater {
            model: ["lock", "sudo"]
            delegate: T.AbstractButton {
                id: option
                required property string modelData
                readonly property bool active: !!root.info[modelData]
                Layout.fillWidth: true
                implicitHeight: 44
                enabled: active || !!root.info.ready
                hoverEnabled: true
                Accessible.role: Accessible.CheckBox
                Accessible.checked: active
                Accessible.name: text
                text: modelData === "lock" ? "Lock screen" : "sudo"
                onClicked: root.run(modelData + (active ? "-off" : "-on"))
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    radius: UI.Design.rowRadius
                    color: option.hovered ? UI.Design.selected : "transparent"
                    border.color: option.visualFocus ? UI.Design.accent : "transparent"
                }
                contentItem: RowLayout {
                    UI.Glyph {
                        Layout.leftMargin: UI.Design.gap
                        text: option.modelData === "lock" ? Icons.lock : Symbols.terminal
                        color: UI.Design.secondary
                    }
                    UI.UiLabel {
                        Layout.fillWidth: true
                        text: option.text
                    }
                    Rectangle {
                        Layout.rightMargin: UI.Design.gap
                        implicitWidth: 40
                        implicitHeight: 22
                        radius: height / 2
                        color: option.active ? UI.Design.accent : UI.Design.selected
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: width
                            radius: width / 2
                            x: option.active ? parent.width - width - 2 : 2
                            color: option.enabled ? UI.Design.ink : UI.Design.secondary
                            Behavior on x { NumberAnimation { duration: UI.Design.feedbackMs } }
                        }
                    }
                }
            }
        }
    }

    Caption {
        visible: root.managing
        text: !root.info.count ? "Password only until a face is added. Your switch settings are kept."
            : "A photo or lookalike may fool Howdy. Local sudo requests can start a scan."
    }
}

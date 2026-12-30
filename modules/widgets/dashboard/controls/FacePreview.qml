pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Widgets
import qs.modules.design as UI

RowLayout {
    id: root
    required property string script
    readonly property bool active: stream.running
    property string detection: ""
    property bool stopping: false
    property int missedFrames: 0
    signal closed(bool failed)

    visible: active
    spacing: UI.Design.inset

    function start() {
        if (!active && !stopping)
            stream.running = true;
    }

    function stop() {
        if (!active || stopping)
            return;
        stopping = true;
        frame.source = "";
        stream.signal(15);
    }

    Process {
        id: stream
        command: ["/usr/bin/python3", "-I", root.script, "preview"]
        stdout: SplitParser {
            onRead: line => {
                if (root.stopping || !stream.running)
                    return;
                const split = line.indexOf(" ");
                const state = line.slice(0, split);
                if (!["found", "multiple", "dark", "black", "angle", "missing"].includes(state))
                    return;
                // A single missed frame should not flash the button and instructions.
                if (root.detection === "found" && state === "missing" && root.missedFrames === 0) {
                    root.missedFrames = 1;
                    return;
                }
                root.missedFrames = 0;
                root.detection = state;
                frame.source = "data:image/jpeg;base64," + line.slice(split + 1);
            }
        }
        onExited: code => {
            const failed = !root.stopping && code !== 0;
            frame.source = "";
            root.detection = "";
            root.missedFrames = 0;
            root.stopping = false;
            // Quickshell clears running after emitting exited.
            Qt.callLater(() => root.closed(failed));
        }
    }

    ClippingRectangle {
        Layout.preferredWidth: 240
        Layout.preferredHeight: 180
        radius: UI.Design.rowRadius
        color: UI.Design.raised
        Image {
            id: frame
            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            cache: false
            retainWhileLoading: true
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: UI.Design.gap
        UI.UiLabel {
            Layout.fillWidth: true
            font.weight: Font.Bold
            text: {
                switch (root.detection) {
                case "found": return "Face detected";
                case "angle": return "Hard to detect";
                case "multiple": return "Multiple faces";
                case "dark": return "Too dark";
                case "black": return "Camera is dark";
                case "missing": return "No face detected";
                default: return "Opening camera…";
                }
            }
        }
        UI.UiLabel {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            color: UI.Design.secondary
            text: {
                switch (root.detection) {
                case "found": return "After approval, hold this same position for a few seconds.";
                case "angle": return "Move closer or angle the laptop toward you until the frame turns green.";
                case "multiple": return "Keep only your face in the frame.";
                case "black": return "Check the shutter and room lighting.";
                case "dark": return "Make sure your face is well lit.";
                default: return "Face the camera or look at your usual screen. Keep both eyes in view.";
                }
            }
        }
        UI.UiLabel {
            Layout.fillWidth: true
            color: UI.Design.secondary
            font.pixelSize: UI.Design.bodySize - 2
            text: "Mirrored · Color"
        }
    }
}

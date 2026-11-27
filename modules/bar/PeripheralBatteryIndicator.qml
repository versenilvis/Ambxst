pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.services
import qs.modules.components
import qs.modules.theme
import qs.config

Item {
    id: root

    required property var bar
    required property string deviceKind

    property bool vertical: bar.orientation === "vertical"
    property bool isHovered: false
    property bool layerEnabled: true
    property bool popupOpen: peripheralPopup.isOpen

    readonly property bool isMouse: deviceKind === "mouse"
    readonly property bool available: isMouse ? Battery.mouseAvailable : Battery.keyboardAvailable
    readonly property real percentage: isMouse ? Battery.mousePercentage : Battery.keyboardPercentage
    readonly property bool isCharging: isMouse ? Battery.mouseCharging : Battery.keyboardCharging
    readonly property string deviceName: isMouse ? Battery.mouseModel : Battery.keyboardModel
    readonly property url deviceSvg: Qt.resolvedUrl(isMouse ? "../../assets/icons/streamline/mouse.svg" : "../../assets/icons/streamline/keyboard.svg")

    readonly property color boldRed: Colors.red
    readonly property color boldYellow: Colors.yellow
    readonly property color boldGreen: Colors.green

    function getBatteryColor() {
        if (!root.available)
            return Colors.overBackground;

        const pct = root.percentage;
        if (pct <= 20)
            return boldRed;
        if (pct >= 80)
            return boldGreen;

        if (pct < 50) {
            const ratio = (pct - 20) / (50 - 20);
            return Qt.rgba(
                boldRed.r + (boldYellow.r - boldRed.r) * ratio,
                boldRed.g + (boldYellow.g - boldRed.g) * ratio,
                boldRed.b + (boldYellow.b - boldRed.b) * ratio,
                1
            );
        }
        const ratio = (pct - 50) / (80 - 50);
        return Qt.rgba(
            boldYellow.r + (boldGreen.r - boldYellow.r) * ratio,
            boldYellow.g + (boldGreen.g - boldYellow.g) * ratio,
            boldYellow.b + (boldGreen.b - boldYellow.b) * ratio,
            1
        );
    }

    visible: root.available
    Layout.preferredWidth: root.available ? 36 : 0
    Layout.preferredHeight: root.available ? 36 : 0
    Layout.fillWidth: root.available && vertical
    Layout.fillHeight: root.available && !vertical

    HoverHandler {
        onHoveredChanged: root.isHovered = hovered
    }

    StyledRect {
        id: buttonBg
        variant: root.popupOpen ? "primary" : "bg"
        backgroundOpacity: root.popupOpen ? -1 : 0
        anchors.fill: parent
        enableShadow: root.layerEnabled

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            radius: buttonBg.radius ?? 0
            visible: !root.popupOpen
            z: -1
        }

        Rectangle {
            anchors.fill: parent
            color: Styling.srItem("overprimary")
            opacity: root.popupOpen ? 0 : (root.isHovered ? 0.25 : 0)
            radius: parent.radius ?? 0

            Behavior on opacity {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration / 2
                }
            }
        }

        Item {
            id: progressCanvas
            anchors.centerIn: parent
            width: 32
            height: 32

            property real angle: (root.percentage / 100) * (360 - 2 * gapAngle)
            property real radius: 12
            property real lineWidth: 3
            property real gapAngle: 45

            Canvas {
                id: canvas
                anchors.fill: parent
                antialiasing: true

                onPaint: {
                    let ctx = getContext("2d");
                    ctx.reset();

                    let centerX = width / 2;
                    let centerY = height / 2;
                    let radius = progressCanvas.radius;
                    let lineWidth = progressCanvas.lineWidth;

                    ctx.lineCap = "round";

                    let baseStartAngle = (Math.PI / 2) + (progressCanvas.gapAngle * Math.PI / 180);
                    let progressAngleRad = progressCanvas.angle * Math.PI / 180;
                    let totalAngleRad = (360 - 2 * progressCanvas.gapAngle) * Math.PI / 180;

                    ctx.strokeStyle = Colors.outlineVariant;
                    ctx.lineWidth = lineWidth;
                    ctx.beginPath();
                    ctx.arc(centerX, centerY, radius, baseStartAngle + progressAngleRad, baseStartAngle + totalAngleRad, false);
                    ctx.stroke();

                    if (progressCanvas.angle > 0) {
                        ctx.strokeStyle = root.getBatteryColor();
                        ctx.lineWidth = lineWidth;
                        ctx.beginPath();
                        ctx.arc(centerX, centerY, radius, baseStartAngle, baseStartAngle + progressAngleRad, false);
                        ctx.stroke();
                    }
                }

                property var _repaintTriggers: [progressCanvas.angle, root.percentage, root.isCharging]
                on_RepaintTriggersChanged: canvas.requestPaint()
            }

            Behavior on angle {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: 400
                    easing.type: Easing.OutCubic
                }
            }
        }

        SvgIcon {
            anchors.centerIn: parent
            source: root.deviceSvg
            size: 14
            color: root.popupOpen ? buttonBg.item : Colors.overBackground

            Behavior on color {
                enabled: Config.animDuration > 0
                ColorAnimation {
                    duration: Config.animDuration / 2
                }
            }
        }

        // charging indicator in bottom arc gap
        SvgIcon {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.isCharging
            source: Qt.resolvedUrl("../../assets/icons/streamline/lightning.svg")
            size: 9
            color: root.popupOpen ? buttonBg.item : root.boldGreen
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: peripheralPopup.toggle()
        }

        StyledToolTip {
            visible: root.isHovered && !root.popupOpen
            tooltipText: root.deviceName + ": " + Math.round(root.percentage) + "%" + (root.isCharging ? " (Charging)" : "")
        }
    }

    BarPopup {
        id: peripheralPopup
        anchorItem: buttonBg
        bar: root.bar

        contentWidth: 210
        contentHeight: 76 + peripheralPopup.popupPadding * 2

        StyledRect {
            anchors.fill: parent
            anchors.margins: 4
            variant: "common"
            enableShadow: false
            radius: Styling.radius(0)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                Item {
                    width: 40
                    height: 40
                    Layout.alignment: Qt.AlignVCenter

                    Canvas {
                        id: popupCanvas
                        anchors.fill: parent
                        antialiasing: true

                        onPaint: {
                            let ctx = getContext("2d");
                            ctx.reset();
                            const cx = width / 2;
                            const cy = height / 2;
                            ctx.lineCap = "round";

                            ctx.strokeStyle = Colors.outlineVariant;
                            ctx.lineWidth = 4;
                            ctx.beginPath();
                            ctx.arc(cx, cy, 16, 0, 2 * Math.PI);
                            ctx.stroke();

                            if (root.percentage > 0) {
                                ctx.strokeStyle = root.getBatteryColor();
                                ctx.lineWidth = 4;
                                ctx.beginPath();
                                ctx.arc(cx, cy, 16, -Math.PI / 2, (-Math.PI / 2) + (root.percentage / 100 * 2 * Math.PI));
                                ctx.stroke();
                            }
                        }

                        property var _triggers: [root.percentage, root.isCharging, Colors.red, Colors.yellow, Colors.green]
                        on_TriggersChanged: popupCanvas.requestPaint()
                    }

                    SvgIcon {
                        anchors.centerIn: parent
                        source: root.isCharging ? Qt.resolvedUrl("../../assets/icons/streamline/lightning.svg") : root.deviceSvg
                        size: 13
                        color: root.isCharging ? Colors.green : Colors.overBackground
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 0

                    Text {
                        text: root.deviceName
                        font.family: Styling.defaultFont
                        font.pixelSize: Styling.fontSize(-2)
                        font.weight: Font.DemiBold
                        color: Colors.overBackground
                        opacity: 0.72
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        spacing: 6

                        Text {
                            text: Math.round(root.percentage) + "%"
                            font.family: Styling.defaultFont
                            font.pixelSize: 18
                            font.bold: true
                            color: Colors.overBackground
                        }

                        Text {
                            visible: root.isCharging
                            text: "Charging"
                            font.family: Styling.defaultFont
                            font.pixelSize: Styling.fontSize(-3)
                            font.weight: Font.Medium
                            color: Colors.green
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }
                }
            }
        }
    }
}

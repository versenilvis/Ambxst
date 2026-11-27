pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.services
import qs.modules.components
import qs.modules.theme
import qs.modules.globals
import qs.config

Item {
    id: root

    required property var bar

    property bool vertical: bar.orientation === "vertical"
    property bool isHovered: false
    property bool layerEnabled: true

    // Popup visibility state
    property bool popupOpen: batteryPopup.isOpen
    readonly property bool isLaptopOnly: Quickshell.screens.length === 1 && (Quickshell.screens[0]?.name ?? "").toLowerCase().startsWith("edp")

    readonly property color boldRed: Colors.red
    readonly property color boldYellow: Colors.yellow
    readonly property color boldGreen: Colors.green

    // Function to interpolate color between red, yellow, and green based on battery percentage
    function getBatteryColor() {
        if (!Battery.available)
            return Colors.overBackground;

        const pct = Battery.percentage;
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
        } else {
            const ratio = (pct - 50) / (80 - 50);
            return Qt.rgba(
                boldYellow.r + (boldGreen.r - boldYellow.r) * ratio,
                boldYellow.g + (boldGreen.g - boldYellow.g) * ratio,
                boldYellow.b + (boldGreen.b - boldYellow.b) * ratio,
                1
            );
        }
    }

    Layout.preferredWidth: 36
    Layout.preferredHeight: 36
    Layout.fillWidth: vertical
    Layout.fillHeight: !vertical

    HoverHandler {
        onHoveredChanged: root.isHovered = hovered
    }

    // Main button with circular progress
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

        // Background highlight on hover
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

        // Central battery glyph (or PowerProfile icon if no battery)
        BatteryGlyph {
            id: batteryGlyph
            anchors.centerIn: parent
            visible: Battery.available
            size: root.isLaptopOnly ? 16 : 14
            percentage: Battery.percentage
            isCharging: Battery.isPluggedIn
            showPercentage: root.isLaptopOnly
            color: root.popupOpen ? buttonBg.item : Colors.overBackground
            fillColor: root.popupOpen ? buttonBg.item : root.getBatteryColor()
            chargingColor: root.popupOpen ? buttonBg.item : Colors.green
        }

        Text {
            id: batteryIcon
            anchors.centerIn: parent
            visible: !Battery.available
            text: PowerProfile.getProfileIcon(PowerProfile.currentProfile)
            font.family: Icons.font
            font.pixelSize: 17
            color: root.popupOpen ? buttonBg.item : Colors.overBackground

            Behavior on color {
                enabled: Config.animDuration > 0
                ColorAnimation {
                    duration: Config.animDuration / 2
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: batteryPopup.toggle()
        }

        StyledToolTip {
            visible: root.isHovered && !root.popupOpen
            tooltipText: Battery.available ? ("Battery: " + Math.round(Battery.percentage) + "%" + (Battery.isCharging ? " (Charging)" : "")) : ("Power Profile: " + PowerProfile.getProfileDisplayName(PowerProfile.currentProfile))
        }
    }

    // Battery popup with Power Profiles
    BarPopup {
        id: batteryPopup
        anchorItem: buttonBg
        bar: root.bar

        contentWidth: 220
        contentHeight: 80 + batteryPopup.popupPadding * 2

        RowLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 6

            // LEFT SIDE: Main Battery Display (Ultra Compact)
            StyledRect {
                id: batteryMainCard
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 160
                variant: "common"
                enableShadow: false
                radius: Styling.radius(0)

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8

                    // Tiny circular progress
                    Item {
                        width: 40
                        height: 40
                        Layout.alignment: Qt.AlignVCenter

                        Canvas {
                            id: batteryPopupCanvas
                            anchors.fill: parent
                            onPaint: {
                                var ctx = getContext("2d");
                                ctx.reset();
                                var centerX = width/2; var centerY = height/2;
                                ctx.lineCap = "round";

                                // Background
                                ctx.strokeStyle = Colors.outlineVariant;
                                ctx.lineWidth = 4;
                                ctx.beginPath(); ctx.arc(centerX, centerY, 16, 0, 2*Math.PI); ctx.stroke();

                                // Fill
                                ctx.strokeStyle = root.getBatteryColor();
                                ctx.lineWidth = 4;
                                ctx.beginPath();
                                ctx.arc(centerX, centerY, 16, -Math.PI/2, (-Math.PI/2) + (Battery.percentage/100 * 2*Math.PI));
                                ctx.stroke();
                            }
                            property real batteryPercentage: Battery.percentage
                            onBatteryPercentageChanged: batteryPopupCanvas.requestPaint()
                        }

                        SvgIcon {
                            anchors.centerIn: parent
                            visible: Battery.available && Battery.isPluggedIn
                            source: Qt.resolvedUrl("../../assets/icons/streamline/lightning.svg")
                            size: 15
                            color: Colors.green
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !Battery.available || !Battery.isPluggedIn
                            text: PowerProfile.getProfileIcon(PowerProfile.currentProfile)
                            font.family: Icons.font
                            font.pixelSize: 16
                            color: Colors.overBackground
                        }
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: -2

                        Text {
                            text: Math.round(Battery.percentage) + "%"
                            font.family: Styling.defaultFont
                            font.pixelSize: 18
                            font.bold: true
                            color: Colors.overBackground
                        }

                        Text {
                            visible: Battery.timeToEmpty !== "" || Battery.timeToFull !== ""
                            text: Battery.isPluggedIn ? Battery.timeToFull : Battery.timeToEmpty
                            font.family: Styling.defaultFont
                            font.pixelSize: Styling.fontSize(-3)
                            color: Colors.overBackground
                            opacity: 0.6
                        }
                    }
                }
            }

            // RIGHT SIDE: Mini Power Profiles
            Item {
                Layout.preferredWidth: 36
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 2

                    Repeater {
                        model: PowerProfile.availableProfiles

                        delegate: StyledRect {
                            id: profileButton
                            required property string modelData
                            required property int index

                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            readonly property bool isSelected: PowerProfile.currentProfile === modelData
                            property bool buttonHovered: false

                            variant: isSelected ? "primary" : (buttonHovered ? "focus" : "common")
                            enableShadow: false
                            radius: Styling.radius(0)

                            Text {
                                anchors.centerIn: parent
                                text: PowerProfile.getProfileIcon(profileButton.modelData)
                                font.family: Icons.font
                                font.pixelSize: 12
                                color: profileButton.item
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: profileButton.buttonHovered = true
                                onExited: profileButton.buttonHovered = false
                                onClicked: PowerProfile.setProfile(profileButton.modelData)
                            }

                            StyledToolTip {
                                visible: profileButton.buttonHovered
                                tooltipText: PowerProfile.getProfileDisplayName(profileButton.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}

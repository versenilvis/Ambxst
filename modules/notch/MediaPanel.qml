pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.defaultview
import qs.config

Item {
    implicitHeight: media.hasValidPlayer ? media.expandedHeight - 16 : 154

    NotchMediaView {
        id: media
        anchors.fill: parent
        dashboardMode: true
        expandedState: true
        visible: hasValidPlayer
    }

    Item {
        id: idle
        anchors.fill: parent
        visible: !media.hasValidPlayer
        readonly property color accent: Colors.primary

        NotchAction {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            glyph: Audio.volumeIcon(Audio.volume, Audio.muted)
            hint: Audio.muted ? "Unmute" : "Mute"
            fill: Colors.surface
            onClicked: Audio.toggleMute()
        }

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -14
            spacing: 14
            Rectangle {
                width: 62
                height: width
                radius: width / 2
                color: Qt.alpha(idle.accent, 0.1)
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        anchors.centerIn: parent
                        width: 53 - index * 7
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.color: Qt.alpha(idle.accent, 0.18)
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 22
                    height: width
                    radius: width / 2
                    color: idle.accent
                    Rectangle {
                        anchors.centerIn: parent
                        width: 6
                        height: width
                        radius: width / 2
                        color: Colors.background
                    }
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    text: "Nothing playing"
                    font.family: Config.theme.font
                    font.pixelSize: Styling.fontSize(3)
                    font.weight: Font.Bold
                    color: Colors.overBackground
                }
                Text {
                    text: "Play music to see controls"
                    font.family: Config.theme.font
                    font.pixelSize: Styling.fontSize(-2)
                    color: Qt.alpha(Colors.overBackground, 0.68)
                }
            }
        }
        RowLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: 10
            Text {
                text: "Volume"
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-2)
                color: Colors.overBackground
            }
            Slider {
                id: volume
                hoverEnabled: true
                HoverHandler {
                    enabled: volume.enabled
                    cursorShape: volume.pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                }
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                Accessible.name: "Volume"
                enabled: !!Audio.sink
                value: Audio.volume
                onMoved: Audio.setVolume(value)
                padding: 0
                background: Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: volume.availableWidth
                    height: 6
                    radius: height / 2
                    color: Colors.surfaceBright
                    Rectangle {
                        width: parent.width * volume.visualPosition
                        height: parent.height
                        radius: parent.radius
                        color: idle.accent
                    }
                }
                handle: Rectangle {
                    x: volume.visualPosition * (volume.availableWidth - width)
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    scale: volume.pressed ? 1.4 : volume.hovered ? 1.2 : 1
                    Behavior on scale { NumberAnimation { duration: Config.animDuration / 3 } }
                    height: width
                    radius: width / 2
                    color: idle.accent
                }
            }
            Text {
                text: Math.round(Audio.volume * 100) + "%"
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-2)
                color: idle.accent
            }
        }
    }
}

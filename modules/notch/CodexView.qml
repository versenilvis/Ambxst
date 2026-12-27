pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.services
import qs.modules.theme
import qs.config

Item {
    id: root

    // Reserve equal side slots so changing the status never moves the logo.
    readonly property int sideWidth: logo.width + 26
    implicitWidth: Math.min(Screen.width * 0.65,
        Math.max(230, Math.ceil(longestStatus.advanceWidth) + 2 * sideWidth))
    implicitHeight: Config.notchTheme === "island" ? 36 : 40

    TextMetrics {
        id: longestStatus
        font: status.font
        text: "Displayed Codex status update"
    }

    Image {
        id: logo
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        source: LiveActivities.codexIcon
        sourceSize: Qt.size(22, 22)
        width: 22
        height: width
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: LiveActivities.focusCodex()
        }
    }

    Text {
        id: status
        anchors.centerIn: parent
        width: Math.max(0, root.width - 2 * root.sideWidth)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: LiveActivities.codexStatus
        textFormat: Text.PlainText
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(0)
        font.weight: Font.DemiBold
        color: Colors.overBackground
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Repeater {
            model: 3
            Rectangle {
                id: dot
                required property int index
                width: 4
                height: width
                radius: width / 2
                color: Colors.cyan
                SequentialAnimation on opacity {
                    running: root.visible && Config.animDuration > 0
                    loops: Animation.Infinite
                    PauseAnimation { duration: dot.index * 140 }
                    NumberAnimation { to: 0.25; duration: 360 }
                    NumberAnimation { to: 1; duration: 360 }
                    PauseAnimation { duration: (2 - dot.index) * 140 }
                }
            }
        }
    }
}

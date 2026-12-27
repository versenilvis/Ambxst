pragma ComponentBehavior: Bound

import QtQuick
import qs.config

Row {
    id: root

    required property color accent
    property color endColor: accent
    property bool playing: true
    height: 20
    spacing: 2

    Repeater {
        model: 5
        Rectangle {
            id: bar
            required property int index

            anchors.verticalCenter: parent.verticalCenter
            width: 3
            radius: width / 2
            color: Qt.tint(root.accent, Qt.alpha(root.endColor, index / 4))
            property real amplitude: 0
            readonly property int peak: [9, 15, 19, 13, 8][index]
            height: !root.playing ? 4 : Config.animDuration > 0 ? 4 + amplitude * (peak - 4) : peak

            SequentialAnimation on amplitude {
                running: root.visible && root.playing && Config.animDuration > 0
                loops: Animation.Infinite
                PauseAnimation { duration: bar.index * 75 }
                NumberAnimation { to: 1; duration: 270; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 400; easing.type: Easing.InOutSine }
                PauseAnimation { duration: (4 - bar.index) * 75 }
            }
        }
    }
}

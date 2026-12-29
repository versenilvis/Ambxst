pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

Slider {
    id: seek
    property color accent: Design.accent
    readonly property bool previewing: enabled && (pressed || seekHover.hovered)
    readonly property real hoverFraction: Math.max(0, Math.min(1,
        seekHover.point.position.x / Math.max(1, width)))
    readonly property real preview: pressed ? position : mirrored ? 1 - hoverFraction : hoverFraction
    HoverHandler {
        id: seekHover
        enabled: seek.enabled
        cursorShape: seek.pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    }
    hoverEnabled: true
    padding: 0
    implicitHeight: 30
    background: Item {
        id: ruler
        readonly property int ticks: Math.max(2, Math.floor(width / 7))
        readonly property int cursor: Math.round((seek.pressed ? seek.visualPosition
            : seek.hoverFraction) * (ticks - 1))
        Repeater {
            model: seek.visible ? ruler.ticks : 0
            Rectangle {
                required property int index
                readonly property real fraction: (index + 0.5) / ruler.ticks
                readonly property bool played: (seek.mirrored ? 1 - fraction : fraction) < seek.position
                readonly property bool pointed: seek.previewing && ruler.cursor === index
                x: Math.round(fraction * ruler.width - width / 2)
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: pointed ? 26 : index % 5 === 0 ? 20 : 14
                radius: width / 2
                color: pointed ? Design.ink : played ? seek.accent : Qt.alpha(Design.ink, 0.24)
                Behavior on height {
                    NumberAnimation { duration: Design.feedbackMs; easing.type: Easing.OutCubic }
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            color: "transparent"
            border.color: seek.accent
            radius: 5
            visible: seek.visualFocus
        }
    }
    handle: Item {}
}

pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.services
import qs.modules.widgets.hydration
import qs.config

Item {
    id: root

    required property bool expanded
    readonly property alias leftSide: leftRow
    readonly property alias rightSide: rightRow
    readonly property bool hovered: leftHover.hovered || rightHover.hovered

    height: Math.max(leftRow.height, rightRow.height)
    enabled: !expanded
    opacity: expanded ? 0 : 1
    visible: opacity > 0
    Behavior on opacity {
        NumberAnimation { duration: Config.animDuration / 2 }
    }

    Row {
        id: leftRow
        anchors.right: parent.left
        layoutDirection: Qt.RightToLeft
        HoverHandler { id: leftHover }
    }

    Row {
        id: rightRow
        anchors.left: parent.right
        leftPadding: HydrationService.enabled ? 8 : 0
        HoverHandler { id: rightHover }

        HydrationButton {
            visible: HydrationService.enabled
        }
    }
}

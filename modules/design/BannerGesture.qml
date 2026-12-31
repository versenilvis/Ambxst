pragma ComponentBehavior: Bound

import QtQuick

MouseArea {
    id: root

    required property int messageId
    required property string label
    signal opened()
    signal dismissed()
    property point origin
    property int pressedId
    property bool dragged: false
    property real lift: 0

    acceptedButtons: Qt.LeftButton
    preventStealing: true
    hoverEnabled: true
    cursorShape: pressed && dragged ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: opened()
    activeFocusOnTab: true
    Keys.onReturnPressed: opened()
    Keys.onSpacePressed: opened()
    Keys.onDeletePressed: dismissed()

    Behavior on lift {
        enabled: !root.pressed
        NumberAnimation { duration: Design.slideMs; easing.type: Easing.OutCubic }
    }

    onPressed: mouse => {
        pressedId = messageId;
        origin = mapToGlobal(mouse.x, mouse.y);
        dragged = false;
    }
    onPositionChanged: mouse => {
        if (!pressed)
            return;
        const pos = mapToGlobal(mouse.x, mouse.y);
        const dy = origin.y - pos.y;
        if (Math.hypot(pos.x - origin.x, dy) >= 6)
            dragged = true;
        if (dragged)
            lift = Math.max(0, Math.min(height, dy));
    }
    onCanceled: lift = 0
    onReleased: mouse => {
        const pos = mapToGlobal(mouse.x, mouse.y);
        const dy = origin.y - pos.y;
        const dx = Math.abs(pos.x - origin.x);
        lift = 0;
        if (pressedId !== messageId)
            return;
        if (dy >= 18 && dy > dx)
            dismissed();
        else if (!dragged && Math.hypot(dx, dy) < 6 && containsMouse)
            opened();
    }

    Rectangle {
        anchors.fill: parent
        radius: Design.innerRadius
        color: root.pressed && !root.dragged ? "#12ffffff" : "transparent"
        border.color: root.activeFocus ? Design.accent : "transparent"
    }
}

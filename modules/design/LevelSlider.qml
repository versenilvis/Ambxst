pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T

T.Slider {
    id: control

    property bool muted: false
    implicitHeight: Design.controlHeight
    implicitWidth: 160
    padding: 0
    stepSize: 0.01
    snapMode: T.Slider.SnapAlways
    hoverEnabled: true
    wheelEnabled: true
    focusPolicy: Qt.StrongFocus

    HoverHandler {
        enabled: control.enabled
        cursorShape: control.pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    }

    background: Item {
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: control.pressed || control.visualFocus ? 12 : 10
            radius: height / 2
            color: "#40ffffff"
            Behavior on height {
                NumberAnimation { duration: Design.feedbackMs; easing.type: Easing.OutCubic }
            }

            Rectangle {
                x: control.mirrored ? parent.width - width : 0
                width: parent.width * control.position
                height: parent.height
                radius: parent.radius
                color: control.muted ? "#80ffffff" : "white"
                Behavior on color { ColorAnimation { duration: Design.feedbackMs } }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -3
                radius: height / 2
                color: "transparent"
                border.color: Design.accent
                visible: control.visualFocus
            }
        }
    }
    handle: Item {}
}

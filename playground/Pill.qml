pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T

T.AbstractButton {
    id: control

    property color tint: "#f4d475"
    property bool selected: false
    property bool flat: false
    property bool symbol: false
    property bool filled: false
    property int pixels: symbol ? 18 : 14
    property int motion: 100
    property string hint: text
    Accessible.name: hint
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    implicitHeight: 36
    implicitWidth: symbol ? height : label.implicitWidth + 30
    opacity: enabled ? 1 : 0.45

    HoverHandler { cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    background: Rectangle {
        radius: height / 2
        color: control.selected ? control.tint
            : control.flat ? "transparent" : "#17ffffff"
        border.color: control.visualFocus ? "white" : "transparent"
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: control.down ? "#33000000" : control.hovered ? "#1effffff" : "transparent"
            Behavior on color { ColorAnimation { duration: control.motion } }
        }
    }
    contentItem: Text {
        id: label
        text: control.text
        font.family: control.symbol ? (control.filled ? "Phosphor-Fill" : "Phosphor-Bold") : "Inter"
        font.pixelSize: control.pixels
        font.weight: control.symbol ? Font.Normal : Font.DemiBold
        color: control.selected ? "#09090b" : "#f4f4f7"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}

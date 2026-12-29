pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T

T.AbstractButton {
    id: control

    property color tint: Design.accent
    property color foreground: selected ? "#090909" : Design.ink
    property bool selected: false
    property string glyph: ""
    property bool flat: false
    property bool symbol: false
    property bool filled: false
    property int pixels: symbol ? 18 : Design.bodySize
    property int motion: Design.feedbackMs
    property string hint: text
    Accessible.name: hint
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    implicitHeight: Design.controlHeight
    implicitWidth: symbol ? height : label.implicitWidth + (glyph ? 20 : 30)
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
            Behavior on color { ColorAnimation { duration: control.down || !Design.motion ? 0 : Math.max(0, control.motion) } }
        }
    }
    contentItem: Text {
        id: label
        leftPadding: control.glyph ? 22 : 0
        Glyph {
            visible: text !== ""
            x: control.symbol ? (parent.width - width) / 2 : 8
            anchors.verticalCenter: parent.verticalCenter
            text: control.symbol ? control.text : control.glyph
            filled: control.filled
            size: control.symbol ? control.pixels : 16
            color: label.color
        }
        text: control.symbol ? "" : control.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: Design.bodyFont
        font.pixelSize: control.pixels
        font.letterSpacing: control.font.letterSpacing
        font.weight: control.symbol ? Font.Normal : Font.DemiBold
        color: control.foreground
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}

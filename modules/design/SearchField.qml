pragma ComponentBehavior: Bound

import QtQuick
import "Symbols.js" as Symbols

FocusScope {
    id: root

    required property string placeholder
    property alias text: field.text
    signal step(int direction)
    signal accepted()

    implicitHeight: Design.controlHeight
    implicitWidth: 320
    function clear() { field.clear(); }

    Glyph {
        anchors.verticalCenter: parent.verticalCenter
        text: Symbols.search
        color: field.activeFocus ? Design.ink : Design.secondary
        size: 23
    }
    TextInput {
        id: field
        focus: true
        anchors.fill: parent
        anchors.leftMargin: 35
        anchors.rightMargin: reset.width + Design.gap
        verticalAlignment: TextInput.AlignVCenter
        color: Design.ink
        font.family: Design.displayFont
        font.pixelSize: Design.bodySize + 9
        clip: true
        Accessible.name: root.placeholder
        onAccepted: root.accepted()
        Keys.onDownPressed: event => {
            event.accepted = !inputMethodComposing;
            if (event.accepted) root.step(1);
        }
        Keys.onUpPressed: event => {
            event.accepted = !inputMethodComposing;
            if (event.accepted) root.step(-1);
        }
        UiLabel {
            visible: !field.text && !field.preeditText
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            font: field.font
            text: root.placeholder
            color: Design.secondary
        }
    }
    Pill {
        id: reset
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: !!field.text
        symbol: true
        flat: true
        text: Symbols.cancel
        hint: qsTr("Clear search")
        onClicked: { root.clear(); field.forceActiveFocus(); }
    }
}

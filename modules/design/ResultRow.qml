pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T
import "Symbols.js" as Symbols

T.AbstractButton {
    id: row

    required property bool current
    property string detail: ""
    property string glyph: ""
    property url logo
    property color tint: accent
    property color swatch: "transparent"
    property color accent: Design.accent
    property bool pinned: false

    implicitHeight: Math.max(60, copy.implicitHeight + Design.inset)
    implicitWidth: 260
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text
    Accessible.description: detail
    Accessible.selected: current
    HoverHandler { cursorShape: row.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    background: Rectangle {
        radius: Design.rowRadius
        color: row.down ? Design.selected : row.current ? Qt.alpha(row.accent, 0.18)
            : row.hovered ? Design.raised : "transparent"
        border.color: row.visualFocus ? row.accent : "transparent"
    }
    contentItem: Item {
        Rectangle {
            id: badge
            anchors.verticalCenter: parent.verticalCenter
            x: 11
            width: Design.controlHeight
            height: width
            radius: Math.min(10, Design.rowRadius)
            color: row.swatch.a ? row.swatch : Qt.alpha(row.tint, 0.14)
            Glyph {
                visible: !row.swatch.a && app.status !== Image.Ready
                anchors.centerIn: parent
                color: row.tint
                text: row.glyph
            }
            Image {
                id: app
                anchors.fill: parent
                source: row.logo
                sourceSize: Qt.size(width * 2, height * 2)
            }
        }
        Column {
            id: copy
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: badge.right
            anchors.leftMargin: 12
            anchors.right: pin.left
            anchors.rightMargin: Design.gap
            spacing: 3
            UiLabel {
                width: parent.width
                text: row.text
                font.pixelSize: Design.bodySize + 2
                font.weight: Font.DemiBold
            }
            UiLabel {
                visible: !!row.detail
                width: parent.width
                text: row.detail
                font.pixelSize: Design.bodySize - 1
                color: Design.secondary
            }
        }
        Glyph {
            id: pin
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 11
            visible: row.pinned
            text: Symbols.pin
            color: row.accent
            size: 15
            filled: true
        }
    }
}

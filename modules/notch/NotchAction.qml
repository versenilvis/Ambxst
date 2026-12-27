pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T
import qs.modules.components
import qs.modules.theme
import qs.config

T.AbstractButton {
    id: root

    required property string glyph
    property string hint: text
    property int iconSize: 17
    property bool filledIcon: false
    property color ink: Colors.overBackground
    property color fill: "transparent"
    property bool active: false
    property color accent: Colors.primary

    Accessible.name: hint
    hoverEnabled: true
    implicitWidth: contentItem.implicitWidth + 16
    implicitHeight: 34
    opacity: enabled ? 1 : 0.35
    HoverHandler {
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
    }

    background: Rectangle {
        radius: height / 2
        color: {
            const base = root.active ? Qt.alpha(root.accent, 0.16) : root.fill;
            return root.enabled && root.hovered
                ? Qt.tint(base, Qt.alpha(root.ink, root.down ? 0.2 : 0.11)) : base;
        }
        border.width: root.visualFocus ? 1 : 0
        border.color: root.accent
        Behavior on color { ColorAnimation { duration: Config.animDuration / 3 } }
    }
    contentItem: Item {
        implicitWidth: row.implicitWidth
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6
            scale: root.down ? 0.91 : root.enabled && root.hovered ? (root.text ? 1.04 : 1.11) : 1
            Behavior on scale {
                NumberAnimation {
                    duration: Config.animDuration * (root.down ? 0.22 : 0.55)
                    easing.type: Easing.OutCubic
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.glyph
                font.family: root.filledIcon ? Icons.fontFill : Icons.font
                font.pixelSize: root.iconSize
                color: root.active ? root.accent : root.ink
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: text.length > 0
                text: root.text
                textFormat: Text.PlainText
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-2)
                font.weight: Font.DemiBold
                color: root.active ? root.accent : root.ink
            }
        }
    }
    StyledToolTip {
        show: root.hovered && root.hint !== root.text && !root.down
        tooltipText: root.hint
    }
}

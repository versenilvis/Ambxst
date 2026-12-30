pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import qs.modules.components
import qs.modules.design as UI

RowLayout {
    id: root

    required property string label
    required property real sliderValue
    required property url svgSource
    property string icon: ""
    property bool muted: false
    property bool canMute: true
    signal valueChanged(real newValue)
    signal iconClicked()

    spacing: UI.Design.gap
    opacity: enabled ? 1 : 0.5

    T.AbstractButton {
        id: action
        enabled: root.canMute
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.name: (root.muted ? "Unmute " : "Mute ") + root.label
        Accessible.ignored: !root.canMute
        Layout.preferredWidth: UI.Design.controlHeight
        Layout.preferredHeight: UI.Design.controlHeight
        onClicked: root.iconClicked()
        StyledToolTip {
            show: action.hovered && action.enabled
            tooltipText: action.Accessible.name
        }
        HoverHandler { enabled: action.enabled; cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: height / 2
            color: action.down ? "#36ffffff" : action.hovered ? "#21ffffff" : "transparent"
            border.color: action.visualFocus ? UI.Design.accent : "transparent"
            Behavior on color { ColorAnimation { duration: action.down ? 0 : UI.Design.feedbackMs } }
        }
        contentItem: Item {
            readonly property color tint: root.muted ? UI.Design.accent : UI.Design.ink
            SvgIcon {
                anchors.centerIn: parent
                visible: source.toString() !== ""
                source: root.svgSource
                size: root.canMute ? 17 : 20
                color: parent.tint
            }
            UI.Glyph {
                anchors.centerIn: parent
                visible: root.svgSource.toString() === ""
                text: root.icon
                color: parent.tint
            }
        }
    }

    UI.LevelSlider {
        id: slider
        Layout.fillWidth: true
        Accessible.name: root.label
        muted: root.muted
        value: root.sliderValue
        onMoved: root.valueChanged(value)

        UI.UiLabel {
            visible: slider.enabled && (slider.hovered || slider.pressed || slider.visualFocus)
            x: Math.max(0, Math.min(slider.width - width, slider.visualPosition * slider.width - width / 2))
            anchors.bottom: parent.verticalCenter
            anchors.bottomMargin: UI.Design.gap
            font.pixelSize: UI.Design.bodySize - 2
            font.weight: Font.Bold
            font.features: ({"tnum": 1})
            text: Math.round((slider.pressed ? slider.value : root.sliderValue) * 100) + "%"
        }
    }
}

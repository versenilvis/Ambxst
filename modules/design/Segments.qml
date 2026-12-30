pragma ComponentBehavior: Bound
import QtQuick

Rectangle {
    id: root
    required property var labels
    required property int current
    property bool reduced: false
    property var icons: []
    property bool filledIcons: false
    property int pixels: Design.bodySize - 1
    property int cell: 0
    property int buttonFocus: Qt.StrongFocus
    property color selection: Design.selected
    property color selectedInk: Design.ink
    property color inactiveInk: Design.secondary
    signal chosen(int index)
    radius: height / 2
    implicitHeight: 38
    implicitWidth: row.width + 6
    color: Design.surface

    readonly property Item active: current >= 0 && current < buttons.count
        ? buttons.itemAt(current) : null
    Rectangle {
        readonly property bool fixedCell: root.cell > 0 && root.current >= 0 && root.current < root.labels.length
        x: 3 + (fixedCell ? root.current * root.cell : (root.active?.x ?? 0))
        y: 3
        property real naturalWidth: root.active?.width ?? 0
        width: fixedCell ? root.cell : naturalWidth
        height: root.height - 6
        radius: height / 2
        color: root.selection
        Behavior on x {
            enabled: Design.motion > 0 && !root.reduced && root.visible
            NumberAnimation { duration: Design.slideMs; easing.type: Easing.OutCubic }
        }
        Behavior on naturalWidth {
            enabled: root.cell === 0 && Design.motion > 0 && !root.reduced && root.visible
            NumberAnimation { duration: Design.slideMs; easing.type: Easing.OutCubic }
        }
    }
    Row {
        id: row
        x: 3; y: 3
        Repeater {
            id: buttons
            model: root.labels
            Pill {
                required property string modelData
                required property int index
                width: root.cell || implicitWidth
                height: root.height - 6
                text: modelData
                pixels: root.pixels
                font.letterSpacing: 0.3
                flat: true
                focusPolicy: root.buttonFocus
                motion: root.reduced ? 0 : Design.feedbackMs
                glyph: root.icons[index] ?? ""
                filled: root.filledIcons
                foreground: index === root.current ? root.selectedInk : root.inactiveInk
                Accessible.checked: index === root.current
                onClicked: root.chosen(index)
            }
        }
    }
}

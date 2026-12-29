pragma ComponentBehavior: Bound
import QtQuick
import "design"

Column {
    id: root

    required property int styleId
    required property color tint
    required property bool chosen
    readonly property string title: ["Focus", "Journal", "Orbit"][styleId]
    signal choose()
    width: 440
    spacing: 14
    Item {
        width: parent.width
        height: 50
        UiLabel {
            text: root.title
            font.pixelSize: 21
            font.weight: Font.DemiBold
        }
        UiLabel {
            y: 30
            text: ["Type & timeline", "Grouped surfaces", "Circular progress"][root.styleId]
            color: "#a7a7a7"
            font.pixelSize: 13
        }
        Pill {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.chosen ? "Selected" : "Choose"
            hint: "Choose " + root.title
            selected: root.chosen
            tint: root.tint
            onClicked: root.choose()
        }
    }
    DayCard { styleId: root.styleId; tint: root.tint }
    PlayerCard { styleId: root.styleId; tint: root.tint }
}

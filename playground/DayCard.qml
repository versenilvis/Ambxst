pragma ComponentBehavior: Bound
import QtQuick
import "design"
import "design/Symbols.js" as Symbols

Rectangle {
    id: card
    required property int styleId
    required property color tint
    readonly property bool journal: styleId === 1
    readonly property bool orbit: styleId === 2
    property bool event: true
    property int minutes: 870
    property int lead: 0
    property string saved: ""
    readonly property string payload: JSON.stringify([event, heading.text, body.text,
        event ? minutes : 0, event ? lead : 0])
    readonly property int inset: orbit ? 153 : 22
    readonly property string time: String(Math.floor(minutes / 60)).padStart(2, "0")
        + ":" + String(minutes % 60).padStart(2, "0")
    implicitWidth: 440
    implicitHeight: 248
    radius: journal ? 20 : 30
    color: journal ? "#0c0c0c" : "#000000"

    UiLabel {
        x: 22
        y: 21
        text: card.orbit ? "TUE 29 DEC" : "Tuesday, Dec 29"
        font.pixelSize: card.orbit ? 13 : 16
        font.weight: Font.DemiBold
        color: card.orbit ? card.tint : "#efefef"
    }
    Segments {
        anchors.right: parent.right
        anchors.rightMargin: 15
        y: 12
        height: 36
        cell: 65
        labels: ["Event", "Note"]
        current: card.event ? 0 : 1
        color: "#1d1d1d"
        selection: card.tint
        selectedInk: "#090909"
        inactiveInk: Design.ink
        onChosen: index => card.event = index === 0
    }
    Rectangle {
        visible: card.journal
        x: 16
        y: 60
        width: parent.width - 32
        height: 114
        color: "#191919"
        radius: 15
        Rectangle { x: 13; y: 16; width: 4; height: 82; radius: 2; color: card.tint }
    }
    ProgressRing {
        visible: card.orbit
        x: 18
        y: 65
        width: 114
        progress: card.event ? (card.minutes % 720 || 720) / 720 : 1
        tint: card.tint
        UiLabel {
            anchors.centerIn: parent
            text: card.event ? card.time : "29"
            font.pixelSize: card.event ? 25 : 40
            font.weight: Font.DemiBold
            font.features: ({"tnum": 1})
        }
        MouseArea {
            anchors.fill: parent
            enabled: card.event
            cursorShape: Qt.PointingHandCursor
            onClicked: card.minutes = (card.minutes + 15) % 1440
            onWheel: wheel => card.minutes = (card.minutes + 1440 + 15 * Math.sign(wheel.angleDelta.y)) % 1440
        }
    }
    Column {
        x: card.journal ? 46 : card.inset
        y: card.journal ? 76 : card.orbit ? 78 : 65
        width: card.width - x - 22
        spacing: 8
        TextInput {
            id: heading
            width: parent.width
            text: "Design review"
            font.family: Design.displayFont
            font.pixelSize: card.journal ? 21 : card.orbit ? 23 : 30
            font.weight: Font.DemiBold
            color: "#fafafa"
            selectionColor: card.tint
            selectedTextColor: "black"
            Accessible.name: "Title"
            clip: true
            onAccepted: body.forceActiveFocus()
            UiLabel { visible: !heading.text; text: "Title"; color: "#aaaaaa" }
        }
        TextEdit {
            id: body
            width: parent.width
            height: 46
            clip: true
            text: "Review the new player and refine the controls before Friday."
            font.family: Design.bodyFont
            font.pixelSize: 15
            color: "#b0b0b0"
            wrapMode: Text.Wrap
            selectionColor: card.tint
            selectedTextColor: "black"
            Accessible.name: "Notes"
            UiLabel { visible: !body.text; text: "Add details"; color: "#aaaaaa" }
        }
    }
    Rectangle {
        visible: card.styleId === 0
        x: 22; y: 171
        width: parent.width - 44; height: 1
        color: "#252525"
    }
    Row {
        x: 18; y: 190
        spacing: 7
        Pill {
            visible: card.event && card.orbit
            hint: "Back 15 minutes"
            text: "−"
            width: height
            pixels: 20
            onClicked: card.minutes = (card.minutes + 1425) % 1440
        }
        Pill {
            visible: card.event && card.orbit
            hint: "Advance by 15 minutes"
            text: "+"
            width: height
            pixels: 20
            onClicked: card.minutes = (card.minutes + 15) % 1440
        }
        Pill {
            visible: card.event && !card.orbit
            hint: "Advance by 15 minutes"
            text: card.time
            flat: true
            glyph: Symbols.clock
            onClicked: card.minutes = (card.minutes + 15) % 1440
        }
        Pill {
            visible: card.event
            hint: "Reminder"
            glyph: card.lead ? Symbols.bellRinging : Symbols.bell
            flat: true
            text: card.lead ? card.lead + " min before" : "Remind me"
            selected: card.lead > 0
            tint: card.tint
            onClicked: card.lead = [5, 15, 30, 0][[0, 5, 15, 30].indexOf(card.lead)]
        }
        UiLabel {
            visible: !card.event
            height: 36
            color: "#a5a5a5"
            text: "All-day note"
        }
    }
    Pill {
        anchors.right: parent.right
        anchors.rightMargin: 18
        y: 188
        height: 40
        width: 92
        text: card.saved === card.payload ? "Saved" : "Save"
        enabled: heading.text.trim().length > 0 && card.saved !== card.payload
        selected: true
        tint: card.tint
        onClicked: card.saved = card.payload
    }
}

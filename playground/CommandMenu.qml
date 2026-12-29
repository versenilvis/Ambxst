pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as C
import "design"
import "design/Symbols.js" as Symbols

Surface {
    id: root
    required property bool mono
    required property bool reduced
    required property url artwork
    required property var apps
    property int tab: 1
    property int filter: 0
    property int cursor: 0
    property var pinned: []
    property var enabledSettings: ["Wi-Fi", "Bluetooth"]
    property string feedback: ""
    readonly property bool clipboard: tab === 1
    readonly property bool narrow: width < 710
    readonly property color accent: mono ? "white" : Design.accent
    readonly property var kinds: ["All", "Links", "Color", "Image"]
    readonly property var clips: [
        {name: "Soft horizons", detail: "PNG image · Just now", type: "Image", icon: Symbols.image, tint: "#b79bff"},
        {name: "Design review", detail: "Text · 4 min ago", type: "Text", icon: Symbols.textT, tint: "#ffce74",
         value: "Check spacing in the player. Keep the custom device icons and test keyboard navigation at small widths."},
        {name: "Glisse", detail: "Link · 12 min ago", type: "Links", icon: Symbols.link, tint: "#7fbdff",
         value: "https://glisse.kelvinzhang.com/docs/components/sidebar"},
        {name: "#BCA7FF", detail: "Color · 23 min ago", type: "Color", icon: Symbols.paintBrush, tint: "#bca7ff"},
        {name: "Ambxst", detail: "Link · Yesterday", type: "Links", icon: Symbols.link, tint: "#7fbdff",
         value: "https://github.com/versenilvis/Ambxst"}
    ]
    readonly property var settings: [
        {name: "Wi-Fi", detail: "Network", icon: Symbols.wifiHigh, tint: "#72b4ff"},
        {name: "Bluetooth", detail: "Devices", icon: Symbols.bluetooth, tint: "#68c5ff"},
        {name: "Do Not Disturb", detail: "Notifications", icon: Symbols.moon, tint: "#ba9dff"},
        {name: "Mute audio", detail: "Sound", icon: Symbols.speakerHigh, tint: "#ff8a89"}
    ]
    readonly property var results: {
        const needle = search.text.trim().toLowerCase();
        const items = [apps, clips, settings][tab];
        return items.filter(e => (!clipboard || !filter || e.type === kinds[filter])
            && [e.name, e.detail, e.value].join(" ").toLowerCase().includes(needle));
    }
    readonly property var item: results[cursor] ?? null
    readonly property bool settingOn: !!item && enabledSettings.includes(item.name)
    readonly property bool isPinned: !!item && pinned.includes(item.name)
    readonly property int listWidth: narrow ? width - 24 : 302
    implicitHeight: narrow ? 780 : 520
    border.color: "#2b2b30"

    function toggle(list: var, name: string): var {
        return list.includes(name) ? list.filter(n => n !== name) : list.concat(name);
    }
    function activate() {
        if (!item) return;
        if (tab === 2) {
            enabledSettings = toggle(enabledSettings, item.name);
            return;
        }
        feedback = clipboard ? "Copied in demo" : item.name + " selected";
        clearFeedback.restart();
    }
    function move(step: int) {
        if (results.length) cursor = (cursor + step + results.length) % results.length;
    }
    onTabChanged: { search.clear(); filter = 0; cursor = 0; feedback = ""; }
    onFilterChanged: { cursor = 0; feedback = ""; }
    onCursorChanged: feedback = ""
    Timer { id: clearFeedback; interval: 1600; onTriggered: root.feedback = "" }

    SearchField {
        id: search
        objectName: "query"
        x: 25; y: 18
        width: parent.width - 41
        placeholder: ["Search apps", "Search clipboard", "Search settings"][root.tab]
        onTextChanged: { root.cursor = 0; root.feedback = ""; }
        onAccepted: root.activate()
        onStep: direction => root.move(direction)
    }
    Segments {
        x: 18; y: 67
        labels: ["Apps", "Clipboard", "Settings"]
        icons: [Symbols.apps, Symbols.clipboard, Symbols.gear]
        current: root.tab
        reduced: root.reduced
        onChosen: index => root.tab = index
    }
    UiLabel {
        visible: !root.narrow && (!root.clipboard || root.pinned.length > 0 || root.feedback !== "")
        anchors.right: parent.right; anchors.rightMargin: 26
        y: 78
        font.pixelSize: 13
        color: "#aaaab1"
        text: root.feedback || (root.clipboard ? root.pinned.length + " pinned" : root.results.length + " results")
    }
    Rectangle { x: 18; y: 118; width: parent.width - 36; height: 1; color: "#26262b" }
    Segments {
        visible: root.clipboard
        x: 14; y: 132; height: 34
        labels: root.kinds
        current: root.filter
        cell: 72
        selection: Qt.alpha(root.accent, 0.19)
        reduced: root.reduced
        onChosen: index => root.filter = index
    }
    ListView {
        id: list
        x: 12; y: root.clipboard ? 176 : 132
        width: root.listWidth
        height: root.narrow ? 185 : root.height - y - 18
        clip: true
        spacing: 3
        boundsBehavior: Flickable.StopAtBounds
        model: root.results
        currentIndex: root.cursor
        C.ScrollBar.vertical: C.ScrollBar {}
        delegate: ResultRow {
            required property int index
            required property var modelData
            width: list.width - 6
            text: modelData.name
            detail: modelData.detail
            glyph: modelData.icon
            logo: modelData.logo ?? ""
            tint: modelData.tint
            swatch: modelData.type === "Color" ? modelData.name : "transparent"
            accent: root.accent
            current: index === root.cursor
            pinned: root.clipboard && root.pinned.includes(modelData.name)
            onClicked: root.cursor = index
        }
        UiLabel {
            anchors.centerIn: parent
            visible: !root.item
            text: "No matches"
            color: "#aaaaaf"
        }
    }
    Surface {
        id: preview
        inset: true
        visible: !!root.item
        x: root.narrow ? 14 : root.listWidth + 21
        y: root.narrow ? list.y + list.height + 12 : 133
        width: parent.width - x - 14
        height: parent.height - y - 14
        readonly property var entry: root.item ?? ({})
        readonly property bool picture: entry.type === "Image"
        Item {
            id: stage
            x: 16; y: 16
            width: parent.width - 32; height: parent.height - 108
            C.Control {
                anchors.fill: parent
                visible: preview.picture || preview.entry.type === "Color"
                background: Rectangle {
                    color: preview.entry.type === "Color" ? preview.entry.name : "#151518"
                    radius: 12
                    Image {
                        anchors.fill: parent
                        visible: preview.picture
                        source: root.artwork
                        sourceSize.width: 1100
                        fillMode: Image.PreserveAspectFit
                    }
                }
            }
            Column {
                anchors.centerIn: parent
                width: parent.width - 32
                visible: !preview.picture && preview.entry.type !== "Color"
                spacing: 14
                Item {
                    width: parent.width; height: 72
                    Glyph {
                        anchors.centerIn: parent
                        visible: logo.status !== Image.Ready
                        text: preview.entry.icon ?? ""
                        color: preview.entry.tint ?? "white"
                        size: 48
                    }
                    Image {
                        id: logo
                        anchors.centerIn: parent
                        width: 72; height: 72
                        source: preview.entry.logo ?? ""
                        sourceSize: Qt.size(144, 144)
                    }
                }
                UiLabel {
                    width: parent.width
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 18
                    text: preview.entry.value ?? preview.entry.name ?? ""
                }
            }
        }
        Column {
            x: 20; y: parent.height - 63; spacing: 4
            width: actions.x - 26
            UiLabel { width: parent.width; text: preview.entry.name ?? ""; font.pixelSize: 17; font.weight: Font.DemiBold }
            UiLabel { width: parent.width; text: preview.entry.detail ?? ""; font.pixelSize: 13; color: "#aaaab3" }
        }
        Row {
            id: actions
            anchors.right: parent.right; anchors.rightMargin: 16
            y: parent.height - 62; spacing: 8
            Pill {
                visible: root.clipboard
                symbol: true; height: 40
                text: root.isPinned ? Symbols.unpin : Symbols.pin
                hint: root.isPinned ? "Unpin" : "Pin"
                selected: root.isPinned
                tint: root.accent
                onClicked: root.pinned = root.toggle(root.pinned, preview.entry.name)
            }
            Pill {
                height: 40
                selected: true
                tint: root.accent
                glyph: root.clipboard ? (root.feedback ? Symbols.accept : Symbols.copy) : ""
                text: root.clipboard ? (root.feedback ? "Copied" : "Copy")
                    : root.tab === 0 ? (root.feedback ? "Selected" : "Select")
                    : root.settingOn ? "Turn off" : "Turn on"
                onClicked: root.activate()
            }
        }
    }
}

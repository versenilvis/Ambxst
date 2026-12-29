pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as C
import Quickshell
import "design"
import "design/Symbols.js" as Symbols

FloatingWindow {
    id: window
    title: "Ambxst · Design Playground"
    color: "#191919"
    implicitWidth: 1440
    implicitHeight: 700
    minimumSize: Qt.size(460, 360)
    visible: true

    readonly property list<color> palette: ["#eacf73", "#c6baff", "#96d9b4"]
    property int accent: -1
    property bool mono: false
    property int section: 1
    readonly property bool gallery: section === 0
    readonly property bool menu: section === 1
    readonly property bool reduced: Quickshell.env("AMBXST_REDUCE_MOTION") === "1"
    property int chosen: -1
    Binding { target: Design; property: "motion"; value: window.reduced ? 0 : 300 }
    Shortcut { sequence: "Escape"; onActivated: Qt.quit() }
    Flickable {
        id: page
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: (window.menu ? command.y + command.height : window.gallery ? activities.y + activities.height : grid.y + grid.height) + 32
        readonly property real margin: window.menu ? command.x : window.gallery
            ? (width - Math.max(440, activities.count * 358 - 18)) / 2 : grid.x
        boundsBehavior: Flickable.StopAtBounds
        C.ScrollBar.vertical: C.ScrollBar {}

        Column {
            x: page.margin; y: 22
            spacing: 4
            UiLabel {
                text: "Design Playground"
                font.pixelSize: 26
                font.weight: Font.DemiBold
            }
            UiLabel { text: "Ambxst   /   Interactive demos"; font.pixelSize: 13; color: "#ababab" }
        }
        Row {
            id: swatches
            x: page.width - page.margin - width
            y: page.width < 1150 ? 88 : 32
            spacing: 6
            Pill {
                text: "Mono"
                selected: window.mono
                height: 32
                onClicked: window.mono = true
            }
            Pill {
                text: "Color"
                selected: !window.mono && (window.section !== 2 || window.accent < 0)
                tint: "#ededed"
                height: 32
                onClicked: { window.mono = false; window.accent = -1; }
            }
            Repeater {
                model: window.mono || window.section !== 2 || grid.columns === 1 ? [] : window.palette
                Pill {
                    required property color modelData
                    required property int index
                    hint: ["Gold", "Lavender", "Mint"][index]
                    symbol: true
                    height: 32
                    selected: window.accent === index
                    tint: modelData
                    text: selected ? Symbols.accept : ""
                    onClicked: window.accent = index
                    Rectangle {
                        anchors.centerIn: parent
                        visible: !parent.selected
                        width: 20; height: 20
                        radius: 10
                        color: parent.modelData
                    }
                }
            }
        }
        Segments {
            anchors.horizontalCenter: parent.horizontalCenter
            y: page.width < 1150 ? 136 : 29
            labels: ["Activities", "Super menu", "Calendar & Media"]
            current: window.section
            reduced: window.reduced
            onChosen: index => {
                page.contentY = 0;
                window.section = index;
            }
        }
        CommandMenu {
            id: command
            visible: window.menu
            width: Math.min(920, parent.width - 32)
            x: (parent.width - width) / 2
            y: page.width < 1150 ? 190 : 106
            mono: window.mono
            reduced: window.reduced
            artwork: "file://" + Quickshell.shellDir + "/../assets/wallpapers_example/05-ambxst-blobs-purple.png"
            apps: [
                {name: "Strata", detail: "Files", icon: Symbols.folder, tint: "#9bbaff", logo: Quickshell.iconPath("io.github.lgse.Strata", true)},
                {name: "Codex", detail: "Developer tools", icon: Symbols.terminal, tint: "#859bff", logo: Quickshell.iconPath("codex-desktop", true)},
                {name: "Brave", detail: "Browser", icon: Symbols.globe, tint: "#ff9767", logo: Quickshell.iconPath("brave-desktop", true)},
                {name: "Kitty", detail: "Terminal", icon: Symbols.terminal, tint: "#ffcc76", logo: Quickshell.iconPath("kitty", true)},
                {name: "OBS Studio", detail: "Recording", icon: Symbols.camera, tint: "#acb0bf", logo: Quickshell.iconPath("com.obsproject.Studio", true)}
            ]
        }
        Activities {
            id: activities
            visible: window.gallery
            y: page.width < 1150 ? 190 : 100
            width: page.width
            mono: window.mono
            reduced: window.reduced
        }
        Grid {
            id: grid
            visible: window.section === 2
            columns: Math.max(1, Math.min(3, Math.floor((page.width - 12) / 464)))
            x: (page.width - width) / 2
            y: page.width < 1150 ? 190 : 108
            spacing: 24
            Repeater {
                model: 3
                Direction {
                    required property int index
                    styleId: index
                    chosen: window.chosen === index
                    tint: window.mono ? "#ffffff" : window.palette[window.accent < 0 ? index : window.accent]
                    onChoose: window.chosen = index
                }
            }
        }
    }
}

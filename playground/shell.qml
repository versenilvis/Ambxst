pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as C
import Quickshell

FloatingWindow {
    id: window
    title: "Ambxst · Design Playground"
    color: "#19191f"
    implicitWidth: 1440
    implicitHeight: 700
    minimumSize: Qt.size(460, 360)
    visible: true

    readonly property list<color> palette: ["#eacf73", "#c6baff", "#96d9b4"]
    property int accent: -1
    property int chosen: -1
    Shortcut { sequence: "Escape"; onActivated: Qt.quit() }
    Flickable {
        id: page
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: grid.y + grid.height + 32
        boundsBehavior: Flickable.StopAtBounds
        C.ScrollBar.vertical: C.ScrollBar {}

        Column {
            x: grid.x; y: 26
            spacing: 4
            Label {
                text: "Design Playground"
                font.pixelSize: 26
                font.weight: Font.Bold
            }
            Label { text: "Ambxst   /   Calendar & Media"; font.pixelSize: 13; color: "#ababba" }
        }
        Row {
            id: swatches
            x: grid.x + grid.width - width
            y: grid.columns === 1 ? 92 : 36
            spacing: 6
            Pill {
                text: "Original"
                selected: window.accent < 0
                tint: "#e7e7ef"
                height: 32
                onClicked: window.accent = -1
            }
            Repeater {
                model: window.palette
                Pill {
                    required property color modelData
                    required property int index
                    hint: ["Gold", "Lavender", "Mint"][index]
                    symbol: true
                    height: 32
                    selected: window.accent === index
                    tint: modelData
                    text: selected ? "" : ""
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
        Grid {
            id: grid
            columns: Math.max(1, Math.min(3, Math.floor((page.width - 12) / 464)))
            x: (page.width - width) / 2
            y: columns === 1 ? 148 : 108
            spacing: 24
            Repeater {
                model: 3
                Direction {
                    required property int index
                    styleId: index
                    chosen: window.chosen === index
                    tint: window.palette[window.accent < 0 ? index : window.accent]
                    onChoose: window.chosen = index
                }
            }
        }
    }
}

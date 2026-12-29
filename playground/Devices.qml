pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import "design"
import "design/Symbols.js" as Symbols

Rectangle {
    id: root
    required property bool mono
    required property bool reduced
    readonly property bool wide: width >= 630
    property int selected: 0
    property int hoverIndex: -1
    readonly property var devices: [
        {name: "Laptop", icon: Symbols.batteryCharging, value: 84, status: "Charging", history: [32,30,29,27,28,35,44,52,60,69,76,84]},
        {name: "Mouse", icon: Symbols.mouse, value: 96, status: "Connected", history: [99,99,99,98,98,98,98,97,97,96,96,96]},
        {name: "Keyboard", icon: Symbols.keyboard, value: -1, status: "Not connected", history: []},
        {name: "Headphones", icon: Symbols.headphones, value: 18, status: "Low battery", history: [80,78,72,67,59,56,48,42,37,32,24,18]}
    ]
    readonly property var current: devices[hoverIndex < 0 ? selected : hoverIndex]
    function ink(value: int): color {
        return mono ? "white" : value < 20 ? "#ffb458" : "#99dab0";
    }
    radius: 28
    color: "#0c0c11"
    implicitWidth: 340
    implicitHeight: 144

    Row {
        x: root.wide ? 20 : 12
        y: root.wide ? 30 : 20
        spacing: root.wide ? 14 : 8
        Repeater {
            model: root.devices
            T.AbstractButton {
                id: slot
                required property int index
                required property var modelData
                readonly property bool connected: modelData.value >= 0
                width: root.wide ? 84 : 73
                height: width
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: modelData.name + ", " + modelData.status
                    + (connected ? ", " + modelData.value + "%" : "")
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: root.selected = index
                onVisualFocusChanged: if (visualFocus) root.selected = index
                onHoveredChanged: {
                    if (hovered) root.hoverIndex = index;
                    else if (root.hoverIndex === index) root.hoverIndex = -1;
                }
                background: Rectangle {
                    radius: width / 2
                    color: slot.down ? "#29ffffff" : slot.hovered ? "#12ffffff" : "transparent"
                    border.color: slot.visualFocus ? "white" : "transparent"
                }
                contentItem: Item {
                    ProgressRing {
                        anchors.centerIn: parent
                        width: slot.width - 8
                        thickness: 6
                        progress: Math.max(0, slot.modelData.value / 100)
                        tint: root.ink(slot.modelData.value)
                        track: slot.connected ? "#26262a" : "#16161b"
                        Glyph {
                            anchors.centerIn: parent
                            text: slot.modelData.icon
                            filled: true
                            size: slot.index === 0 ? 30 : 23
                            color: slot.connected ? "#efeff3" : "#525258"
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        visible: root.wide
        x: 420; y: 23; width: 1; height: 98; color: "#26262b"
    }
    Item {
        x: root.wide ? 445 : 16
        y: root.wide ? 22 : 101
        width: parent.width - x - 22
        height: root.wide ? 100 : 24
        UiLabel { text: root.current.name; font.pixelSize: root.wide ? 18 : 15; font.weight: Font.DemiBold }
        UiLabel {
            anchors.right: parent.right
            font.pixelSize: root.wide ? 19 : 15
            text: root.current.value < 0 ? "Not connected" : root.current.value + "%"
            color: root.current.value < 0 ? "#aaaaaf" : root.ink(root.current.value)
        }
        UiLabel {
            visible: root.wide
            y: 26; color: "#aaaab0"; font.pixelSize: 13
            text: root.current.value < 0 ? "No battery history" : root.current.status + "  ·  Last 12 hours"
        }
        Row {
            visible: root.wide
            y: 53; height: 46; spacing: 4
            Repeater {
                model: 12
                Rectangle {
                    required property int index
                    anchors.bottom: parent.bottom
                    width: 15
                    height: Math.max(3, (root.current.history[index] ?? 0) * 0.46)
                    radius: 3
                    color: root.current.value < 0 ? "#38383b" : root.ink(root.current.value)
                    opacity: index === 11 ? 1 : 0.45
                    Behavior on height {
                        enabled: !root.reduced && root.visible && root.wide
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
    }
}

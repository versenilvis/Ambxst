pragma ComponentBehavior: Bound
import QtQuick
import "design"
import "design/Symbols.js" as Symbols

Column {
    id: root
    required property bool mono
    required property bool reduced
    property int drinks: 5
    property bool playing: false
    property int position: 83
    property int remaining: 1125
    property bool running: false
    property int day: 0
    readonly property int count: Math.max(1, Math.min(3, Math.floor((width + 18) / 358)))
    spacing: 24

    function clock(t: int): string {
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.visible && (root.running || root.playing)
        onTriggered: {
            if (root.playing) root.position = (root.position + 1) % 238;
            if (root.running && --root.remaining === 0) root.running = false;
        }
    }

    Recorder {
        anchors.horizontalCenter: parent.horizontalCenter
        mono: root.mono
        reduced: root.reduced
    }

    component Tile: Rectangle {
        width: 340
        height: 144
        color: "black"
        radius: 28
        property color accent: "#ffffff"
        readonly property color ink: root.mono ? "#ffffff" : accent
    }
    component Caption: UiLabel {
        font.family: Design.bodyFont
        font.pixelSize: 13
        color: "#b8b8bd"
    }
    component Value: UiLabel {
        font.pixelSize: 34
        font.weight: Font.DemiBold
        font.features: ({"tnum": 1})
        font.letterSpacing: -0.6
    }
    Flow {
        width: root.count * 358 - 18
        spacing: 18
        anchors.horizontalCenter: parent.horizontalCenter
        Tile {
            id: focusTile
            accent: "#ffd469"
            Caption { x: 22; y: 18; text: "Focus"; color: focusTile.ink }
            Value { x: 21; y: 37; text: root.clock(root.remaining) }
            Pill {
                x: 270; y: 20
                height: 48
                symbol: true
                filled: true
                selected: true
                tint: focusTile.ink
                hint: root.running ? "Pause timer" : "Start timer"
                text: root.running ? Symbols.pause : Symbols.play
                onClicked: {
                    if (root.remaining === 0) root.remaining = 1500;
                    root.running = !root.running;
                }
            }
            Row {
                x: 22; y: 92
                height: 30
                spacing: 4
                Repeater {
                    model: 50
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 2
                        height: index % 5 === 0 ? 29 : 17
                        radius: 1
                        color: index < root.remaining / 30 ? focusTile.ink : "#363636"
                    }
                }
            }
        }
        Tile {
            id: music
            color: root.mono ? "#080808" : "#53232b"
            Cover { x: 18; y: 18; width: 68; height: 68; mono: root.mono; round: false; track: 0 }
            UiLabel { x: 100; y: 27; text: "Afterglow"; font.pixelSize: 22; font.weight: Font.DemiBold }
            Caption { x: 100; y: 55; text: "June Atlas"; font.pixelSize: 16; color: "#cfffffff" }
            Pill {
                x: 267; y: 26
                height: 50
                symbol: true
                flat: true
                filled: true
                pixels: 26
                hint: root.playing ? "Pause" : "Play"
                text: root.playing ? Symbols.pause : Symbols.play
                onClicked: root.playing = !root.playing
            }
            Rectangle {
                x: 16; y: 96; width: 308; height: 34; radius: 17
                color: "#45000000"
                Rectangle {
                    x: 14; y: 14; width: 220; height: 6; radius: 3
                    color: "#35ffffff"
                    Rectangle { width: parent.width * root.position / 238; height: 6; radius: 3; color: "white" }
                    MouseArea {
                        width: parent.width; height: 34; y: -14
                        cursorShape: Qt.PointingHandCursor
                        function seek(at: real) {
                            root.position = Math.max(0, Math.min(237, Math.round(238 * at / width)));
                        }
                        onPressed: mouse => seek(mouse.x)
                        onPositionChanged: mouse => { if (pressed) seek(mouse.x); }
                    }
                }
                Caption {
                    x: 246; y: 9
                    text: "−" + root.clock(238 - root.position)
                    color: "white"
                    font.features: ({"tnum": 1})
                }
            }
        }
        Tile {
            id: water
            accent: "#68d4ff"
            Caption { x: 22; y: 20; text: "Hydration"; color: water.ink }
            Value { x: 21; y: 39; text: root.drinks + " / 8" }
            Row {
                x: 21; y: 88
                spacing: 6
                Pill {
                    height: 36
                    text: "Drink"
                    tint: water.ink
                    selected: true
                    enabled: root.drinks < 8
                    onClicked: root.drinks++
                }
                Pill {
                    symbol: true
                    hint: "Undo drink"
                    text: Symbols.arrowCounterClockwise
                    enabled: root.drinks > 0
                    onClicked: root.drinks--
                }
            }
            Grid {
                x: 165; y: 34; columns: 4; spacing: 4
                Repeater {
                    model: 8
                    ProgressRing {
                        required property int index
                        width: 36; thickness: 4
                        id: drink
                        tint: water.ink
                        progress: index < root.drinks ? 1 : 0
                        UiLabel {
                            anchors.centerIn: parent
                            text: drink.index < root.drinks ? Symbols.accept : String(drink.index + 1)
                            font.family: drink.index < root.drinks ? Symbols.bold : Design.bodyFont
                            color: drink.index < root.drinks ? water.ink : "#858585"
                        }
                    }
                }
            }
        }
        Tile {
            id: agenda
            accent: "#ff9189"
            Caption {
                x: 20; y: 18
                color: agenda.ink
                text: root.day ? "WEDNESDAY" : "TUESDAY"
                font.weight: Font.Bold
            }
            Value { x: 20; y: 32; text: 29 + root.day; font.pixelSize: 58 }
            Caption { x: 22; y: 104; text: "December" }
            Rectangle { x: 127; y: 21; width: 3; height: 42; radius: 2; color: agenda.ink }
            Rectangle { x: 127; y: 80; width: 3; height: 42; radius: 2; color: root.mono ? "white" : "#bea5ff" }
            Repeater {
                model: 2
                Column {
                    id: entry
                    required property int index
                    x: 143; y: 21 + index * 59
                    spacing: 3
                    UiLabel {
                        text: ["Design review", "Team sync", "Studio time", "Final review"][entry.index + root.day * 2]
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                    Caption { text: entry.index === 0 ? "14:30 – 15:00" : "16:00 – 16:45" }
                }
            }
            Pill {
                x: 286; y: 53
                flat: true
                symbol: true
                hint: root.day ? "Previous day" : "Next day"
                text: root.day ? Symbols.caretLeft : Symbols.caretRight
                onClicked: root.day = 1 - root.day
            }
        }
        Devices {
            width: root.count === 3 ? 698 : 340
            height: 144
            mono: root.mono
            reduced: root.reduced
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import "design"
import "design/Symbols.js" as Symbols

Item {
    id: root
    required property bool mono
    required property bool reduced
    property bool expanded: true
    property bool paused: false
    property bool stopped: false
    property bool muted: false
    property bool camera: true
    property int seconds: 3
    property real progress: expanded ? 1 : 0
    readonly property color red: mono ? "#ffffff" : "#ff453a"
    implicitWidth: 436
    implicitHeight: 182

    Behavior on progress {
        enabled: !root.reduced
        SpringAnimation { spring: 5; damping: 0.42; epsilon: 0.001 }
    }
    Timer {
        running: root.visible && !root.paused && !root.stopped
        interval: 1000
        repeat: true
        onTriggered: root.seconds++
    }

    Rectangle {
        id: island
        anchors.horizontalCenter: parent.horizontalCenter
        y: (root.height - height) / 2
        width: 292 + root.progress * 144
        height: 44 + root.progress * 138
        radius: 22 + root.progress * 22
        color: "black"
        clip: true

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.expanded = !root.expanded
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        Row {
            x: 15 + 11 * root.progress
            y: 11 + 14 * root.progress
            spacing: 7
            Rectangle {
                width: 13; height: 13; radius: 7
                anchors.verticalCenter: parent.verticalCenter
                color: root.stopped || root.paused ? "#999999" : root.red
            }
            UiLabel {
                font.pixelSize: 17
                font.features: ({"tnum": 1})
                text: String(Math.floor(root.seconds / 60)).padStart(2, "0")
                    + ":" + String(root.seconds % 60).padStart(2, "0")
            }
        }
        UiLabel {
            x: 25; y: 45
            font.pixelSize: 36
            font.letterSpacing: -0.7
            text: root.stopped ? "Finished" : root.paused ? "Paused" : "Record 2"
            font.weight: Font.Bold
            opacity: buttons.opacity
        }
        Row {
            id: buttons
            x: 24; y: 105
            spacing: 10
            opacity: Math.max(0, (root.progress - 0.68) / 0.32)
            visible: opacity > 0
            enabled: root.expanded
            Repeater {
                model: 4
                Pill {
                    required property int index
                    height: 52
                    symbol: true
                    filled: true
                    pixels: 23
                    motion: root.reduced ? 0 : 90
                    selected: index === 0
                    tint: Qt.alpha(root.red, 0.20)
                    foreground: index === 0 ? root.red : "white"
                    enabled: index === 0 || !root.stopped
                    text: [root.stopped ? Symbols.play : Symbols.stop, root.paused ? Symbols.play : Symbols.pause,
                           root.muted ? Symbols.micSlash : Symbols.mic, root.camera ? Symbols.webcam : Symbols.webcamSlash][index]
                    hint: [root.stopped ? "Restart demo" : "Stop", root.paused ? "Resume" : "Pause",
                           root.muted ? "Unmute" : "Mute", root.camera ? "Hide preview" : "Show preview"][index]
                    onClicked: {
                        switch (index) {
                        case 0:
                            if (root.stopped) root.seconds = 0;
                            root.paused = false;
                            root.stopped = !root.stopped;
                            break;
                        case 1: root.paused = !root.paused; break;
                        case 2: root.muted = !root.muted; break;
                        case 3: root.camera = !root.camera; break;
                        }
                    }
                }
            }
        }
        Glyph {
            x: preview.x - 32
            y: 11
            text: root.muted ? Symbols.micSlash : Symbols.mic
            filled: true
            size: 21
            opacity: Math.max(0, 1 - root.progress * 3)
        }
        Item {
            id: preview
            x: island.width - width - 7 - root.progress * 9
            y: 7 + root.progress * 9
            width: 30 + root.progress * 99
            height: 30 + root.progress * 120
            Cover {
                anchors.fill: parent
                visible: root.camera
                mono: root.mono
                round: false
                track: 1
            }
            Rectangle {
                anchors.fill: parent
                radius: 15 + root.progress * 12
                color: "#202020"
                visible: !root.camera
                UiLabel {
                    anchors.centerIn: parent
                    text: Symbols.webcamSlash
                    font.family: Symbols.bold
                    font.pixelSize: 16 + root.progress * 12
                }
            }
        }
    }
}

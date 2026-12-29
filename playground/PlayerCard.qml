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
    property bool playing: false
    property int track: 0
    property int seconds: 83
    readonly property int duration: [238, 205, 188][track]
    readonly property real ratio: seconds / duration

    function skip(step: int) {
        track = (track + 3 + step) % 3;
        seconds = 0;
    }
    function stamp(s: int): string {
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    implicitWidth: 440
    implicitHeight: 220
    color: journal ? "#0c0c0c" : "#000000"
    radius: journal ? 20 : 30
    Timer {
        running: card.playing && card.visible
        repeat: true
        interval: 1000
        onTriggered: {
            if (++card.seconds >= card.duration) card.skip(1);
        }
    }
    ProgressRing {
        visible: card.orbit
        x: 20; y: 26
        width: 168
        tint: card.tint
        progress: card.ratio
    }
    Cover {
        id: cover
        x: card.orbit ? 32 : 22
        y: card.orbit ? 38 : 20
        width: card.orbit ? 144 : card.journal ? 84 : 66
        height: width
        round: card.orbit
        mono: card.tint === Qt.rgba(1, 1, 1, 1)
        track: card.track
    }
    Column {
        x: cover.x + cover.width + (card.orbit ? 40 : 16)
        y: card.orbit ? 37 : card.journal ? 26 : 29
        spacing: 4
        UiLabel {
            visible: card.journal
            color: card.tint
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 1.3
            text: "NOW PLAYING"
        }
        UiLabel {
            text: ["Afterglow", "Night Drive", "Open Water"][card.track]
            font.pixelSize: card.journal ? 21 : 24
            font.weight: Font.DemiBold
        }
        UiLabel {
            text: ["June Atlas", "Luca Vale", "Mira Lane"][card.track]
            color: "#aaaaaa"
            font.pixelSize: 16
        }
    }
    Item {
        id: timeline
        x: card.orbit ? 216 : 22
        y: card.orbit ? 98 : card.journal ? 114 : 97
        height: card.styleId === 0 ? 42 : 30
        width: card.width - x - 22
        UiLabel {
            height: parent.height
            color: "#c6c6c6"
            text: card.stamp(card.seconds)
            font.features: ({"tnum": 1})
            font.pixelSize: 13
        }
        UiLabel {
            height: parent.height
            anchors.right: parent.right
            color: "#c6c6c6"
            text: "−" + card.stamp(card.duration - card.seconds)
            font.features: ({"tnum": 1})
            font.pixelSize: 13
        }
        Item {
            x: 43
            width: parent.width - 94
            height: parent.height
            Rectangle {
                visible: card.styleId !== 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: scrub.containsMouse ? 9 : 6
                radius: 5
                color: "#292929"
                Rectangle { width: parent.width * card.ratio; height: parent.height; radius: 5; color: card.tint }
            }
            Repeater {
                model: card.styleId === 0 ? 61 : 0
                Rectangle {
                    required property int index
                    x: index * (parent.width - width) / 60
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 6 + 26 * Math.abs(Math.sin(index * 0.27) * Math.cos(index * 2.4))
                    radius: 2
                    color: index / 60 <= card.ratio ? card.tint : "#444444"
                }
            }
            MouseArea {
                id: scrub
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function seek(at: real) {
                    card.seconds = Math.round(card.duration * Math.max(0, Math.min(1, at / width)));
                }
                onPressed: mouse => seek(mouse.x)
                onPositionChanged: mouse => { if (pressed) seek(mouse.x); }
                onWheel: wheel => seek(width * (card.seconds + Math.sign(wheel.angleDelta.y) * 5) / card.duration)
            }
        }
    }
    Rectangle {
        x: card.orbit ? 212 : card.journal ? 16 : 22
        y: card.orbit ? 138 : card.journal ? 151 : 150
        width: card.width - x - (card.journal ? 16 : 22)
        height: 54
        color: card.journal && !cover.mono ? "#191919" : "transparent"
        radius: 16
        Row {
            anchors.centerIn: parent
            spacing: card.orbit ? 16 : 32
            Repeater {
                model: 3
                Pill {
                    required property int index
                    text: [Symbols.rewind, card.playing ? Symbols.pause : Symbols.play, Symbols.forward][index]
                    hint: ["Previous", card.playing ? "Pause" : "Play", "Next"][index]
                    symbol: true
                    filled: true
                    flat: true
                    height: 46
                    pixels: index === 1 ? (cover.mono ? 34 : 25) : 27
                    tint: card.tint
                    selected: index === 1 && !card.journal && !cover.mono
                    onClicked: {
                        if (index === 1) card.playing = !card.playing;
                        else card.skip(index - 1);
                    }
                }
            }
        }
    }
}

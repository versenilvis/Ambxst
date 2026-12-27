pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T
import qs.modules.services
import qs.modules.theme
import qs.config

Item {
    id: root

    implicitWidth: 408
    implicitHeight: Pomodoro.active ? 52 : 154

    component Pill: T.AbstractButton {
        id: button
        property bool selected: false
        property bool symbol: false
        hoverEnabled: true
        implicitHeight: 36
        implicitWidth: symbol ? height : contentItem.implicitWidth + 32
        scale: down ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: Config.animDuration / 3 } }
        background: Rectangle {
            radius: height / 2
            color: button.selected ? Pomodoro.accent : button.hovered ? Colors.surfaceBright : Colors.surface
            border.color: button.visualFocus ? Colors.overBackground : "transparent"
        }
        contentItem: Text {
            text: button.text
            color: button.selected ? Colors.background : Colors.overBackground
            font.family: button.symbol ? Icons.font : Config.theme.font
            font.pixelSize: button.symbol ? 18 : Styling.fontSize(0)
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    Item {
        anchors.fill: parent
        visible: !Pomodoro.active

        Repeater {
            model: ["Focus", "Break"]
            Pill {
                required property int index
                required property string modelData
                x: index === 0 ? 0 : root.width - width
                height: 28
                text: modelData
                selected: !Pomodoro.stopwatch && Pomodoro.resting === (index === 1)
                onClicked: {
                    Pomodoro.stopwatch = false;
                    Pomodoro.resting = index === 1;
                    Pomodoro.minutes = Pomodoro.resting ? 5 : 25;
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 5
            text: Pomodoro.stopwatch ? "Stopwatch" : "Pomodoro"
            color: Colors.overBackground
            opacity: 0.65
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-2)
        }

        Item {
            id: ruler
            width: parent.width
            y: 38
            height: 66
            clip: true
            enabled: !Pomodoro.stopwatch
            opacity: enabled ? 1 : 0.25
            readonly property real step: width / 40
            property real position: Pomodoro.minutes
            Behavior on position {
                enabled: !drag.pressed
                NumberAnimation { duration: Config.animDuration; easing.type: Easing.OutQuart }
            }

            Repeater {
                model: 60
                Item {
                    id: tick
                    required property int index
                    readonly property int minute: index + 1
                    readonly property real distance: Math.abs(minute - ruler.position)
                    x: ruler.width / 2 + (minute - ruler.position) * ruler.step
                    opacity: Math.max(0, 1 - Math.pow(distance / 21, 1.6))
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: tick.minute % 5 === 0 || tick.minute === Pomodoro.minutes
                        text: tick.minute
                        font.family: Config.theme.font
                        font.pixelSize: Styling.fontSize(-1)
                        font.bold: true
                        color: tick.minute === Pomodoro.minutes ? Colors.overBackground : Pomodoro.accent
                        opacity: tick.minute % 5 === 0 && tick.distance < 2 && tick.distance > 0 ? 0 : 1
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 49 - height
                        width: 3
                        radius: 1.5
                        height: tick.minute === Pomodoro.minutes ? 26 : tick.minute % 5 === 0 ? 22 : 15
                        color: tick.minute === Pomodoro.minutes ? Colors.overBackground : Pomodoro.accent
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 49
                text: "▲"
                color: Pomodoro.accent
                font.pixelSize: 12
            }
            MouseArea {
                id: drag
                anchors.fill: parent
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property real startX
                property int startMinute
                function select(value: real) {
                    Pomodoro.minutes = Math.max(1, Math.min(60, Math.round(value)));
                }
                onPressed: mouse => {
                    startX = mouse.x;
                    startMinute = Pomodoro.minutes;
                }
                onPositionChanged: mouse => {
                    if (pressed) select(startMinute + (startX - mouse.x) / ruler.step);
                }
                onReleased: mouse => {
                    if (Math.abs(startX - mouse.x) < 4)
                        select(startMinute + (mouse.x - width / 2) / ruler.step);
                }
                onWheel: wheel => select(Pomodoro.minutes + Math.sign(wheel.angleDelta.y))
            }
        }
    }

    Row {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Pomodoro.active ? 6 : 2
        spacing: 8
        Pill {
            selected: true
            height: 40
            symbol: Pomodoro.active
            text: Pomodoro.active ? (Pomodoro.paused ? Icons.play : Icons.pause)
                : Pomodoro.stopwatch ? "Start" : "Start Timer"
            Accessible.name: Pomodoro.active ? (Pomodoro.paused ? "Resume" : "Pause") : text
            onClicked: Pomodoro.active ? Pomodoro.togglePause() : Pomodoro.start()
        }
        Pill {
            visible: Pomodoro.active
            height: 40
            symbol: true
            text: Icons.stop
            Accessible.name: "Stop"
            onClicked: Pomodoro.stop()
        }
        Pill {
            visible: !Pomodoro.active && !Pomodoro.stopwatch
            height: 40
            symbol: true
            text: Pomodoro.audible ? Icons.speakerHigh : Icons.speakerSlash
            Accessible.name: "Toggle sound"
            onClicked: Pomodoro.audible = !Pomodoro.audible
        }
        Pill {
            visible: !Pomodoro.active
            height: 40
            symbol: true
            selected: Pomodoro.stopwatch
            text: Icons.timer
            Accessible.name: "Stopwatch"
            onClicked: Pomodoro.stopwatch = !Pomodoro.stopwatch
        }
    }

    Text {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        text: Pomodoro.label
        color: Pomodoro.accent
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(20)
        font.weight: Font.Bold
        font.features: {"tnum": 1}
    }
}

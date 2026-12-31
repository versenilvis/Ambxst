pragma ComponentBehavior: Bound

import QtQuick
import "design"
import "design/Symbols.js" as Symbols
import "corners"

// Isolated media transition study. Neither player controls a real session.
Rectangle {
    id: study

    width: 892
    height: 282
    color: "#1c1b22"
    property bool expanded: false
    property bool reduced: Qt.application.arguments.includes("--reduced")

    Shortcut { sequence: "Space"; onActivated: study.expanded = !study.expanded }
    Shortcut { sequence: "Escape"; onActivated: study.expanded = false }
    TapHandler { onTapped: study.expanded = !study.expanded }
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    component Artwork: Cover {
        track: 0
        mono: false
        round: false
        width: 144
        height: width
        transformOrigin: Item.TopLeft
    }

    component Sample: Item {
        id: sample
        required property bool continuous
        width: study.width / 2
        height: study.height
        readonly property int ms: study.reduced ? 0 : 300
        readonly property real extent: study.expanded ? 1 : 0
        property real progress: extent
        readonly property real reveal: Math.min(1, Math.max(0, (progress - 0.38) / 0.57))

        Behavior on progress {
            enabled: !study.reduced && sample.continuous
            SpringAnimation { spring: 5; damping: 0.405; epsilon: 0.001 }
        }

        // Mirror the current media hover curves at the default 300 ms setting.
        property real currentProgress: extent
        Behavior on currentProgress {
            enabled: !study.reduced && !sample.continuous
            NumberAnimation {
                duration: Math.round(sample.ms * (study.expanded ? 1.1 : 0.85))
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.2, 0.78, 0.23, 1, 1, 1]
            }
        }

        UiLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            text: sample.continuous ? "B    Chuyển động liền mạch" : "A    Hiện tại"
            font.weight: Font.DemiBold
            font.pixelSize: 16
        }

        Rectangle {
            y: 54
            width: parent.width
            height: parent.height - y
            color: "#494065"
        }

        Rectangle {
            id: island
            readonly property real p: sample.continuous ? sample.progress : sample.currentProgress
            y: 54
            anchors.horizontalCenter: parent.horizontalCenter
            width: 230 + (Math.min(378, sample.width - 48) - 230) * p
            height: 44 + 156 * p
            bottomLeftRadius: 20 + 16 * p
            bottomRightRadius: bottomLeftRadius
            color: "black"

            RoundCorner { anchors.right: parent.left; size: 20; corner: RoundCorner.TopRight }
            RoundCorner { anchors.left: parent.right; size: 20 }

            Item {
                anchors.fill: parent
                clip: true

                Item {
                    visible: !sample.continuous && opacity > 0
                    anchors.centerIn: parent
                    width: 198
                    height: 26
                    opacity: 1 - sample.extent
                    Behavior on opacity { NumberAnimation { duration: sample.ms / 3 } }
                    Artwork { scale: 26 / width }
                }

                Item {
                    width: sample.continuous ? island.width : Math.min(378, sample.width - 48)
                    height: 200
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: sample.continuous ? 0 : (island.height - height) / 2
                    opacity: sample.continuous ? sample.reveal : sample.extent
                    Behavior on opacity {
                        enabled: !sample.continuous
                        NumberAnimation { duration: sample.ms / 2; easing.type: Easing.OutQuad }
                    }
                    Artwork { x: 20; y: 20; visible: !sample.continuous; scale: 66 / width }
                    Column {
                        x: sample.continuous ? 56 + 44 * island.p : 100
                        y: sample.continuous ? 6 + 27 * island.p : 33
                        spacing: 2
                        UiLabel { text: "Afterglow"; font.pixelSize: 18; font.weight: Font.Bold }
                        UiLabel { text: "Coastline"; color: Design.secondary; font.pixelSize: 16 }
                    }
                    Row {
                        x: 20; y: 102; spacing: 10
                        opacity: sample.continuous ? Math.max(0, (sample.reveal - 0.4) / 0.6) : 1
                        UiLabel { text: "1:10"; color: Design.secondary }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.parent.width - 126
                            height: 9; radius: 5; color: Design.selected
                            Rectangle { width: parent.width * 0.37; height: parent.height; radius: 5; color: Design.ink }
                        }
                        UiLabel { text: "−1:59"; color: Design.secondary }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 143; spacing: 34
                        opacity: sample.continuous ? Math.max(0, (sample.reveal - 0.84) / 0.16) : 1
                        Repeater {
                            model: [Symbols.rewind, Symbols.pause, Symbols.forward]
                            Glyph { required property string modelData; text: modelData; filled: true; size: 34 }
                        }
                    }
                }

                Artwork {
                    visible: sample.continuous
                    x: 16 + 4 * island.p
                    y: 9 + 11 * island.p
                    scale: (26 + 40 * island.p) / width
                }
                Row {
                    x: parent.width - 42 - 4 * island.p
                    y: 14 + 31 * island.p
                    height: 16; spacing: 3
                    Repeater {
                        model: [4, 10, 16, 9, 6]
                        Rectangle {
                            required property int modelData
                            width: 3; height: modelData; radius: 2
                            color: "#ffaf95"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }
        }
    }

    Sample { continuous: false }
    Sample { continuous: true; x: width }
    Rectangle { anchors.centerIn: parent; width: 1; height: parent.height; color: "#26ffffff" }
}

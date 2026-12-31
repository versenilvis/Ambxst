pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "design"
import "corners"
import "design/Symbols.js" as Symbols

FloatingWindow {
    id: window
    title: "Ambxst · Notification preview"
    implicitWidth: 520
    implicitHeight: 260
    minimumSize: Qt.size(360, 260)
    color: "#191919"
    visible: true

    property int sample: 0
    readonly property var messages: [
        { name: "Telegram", icon: "telegram", title: "Minh Anh",
          body: "Mình gửi bạn bản thiết kế mới rồi nhé. Chiều nay mình xem cùng nhau được không?" },
        { name: "Codex", icon: "codex-desktop", title: "Thiết kế lại notch Ambxst",
          body: "Đã sửa lỗi điều hướng bằng phím mũi tên trong menu nguồn và kiểm tra lại trên Hyprland." }
    ]
    readonly property var message: messages[sample]
    Binding {
        target: Design
        property: "motion"
        value: Quickshell.env("AMBXST_REDUCE_MOTION") === "1" ? 0 : 300
    }
    Binding { target: Design; property: "bodyFont"; value: "SF Pro" }
    Shortcut { sequence: "Escape"; onActivated: Qt.quit() }

    Rectangle {
        width: parent.width
        height: 44
        color: "#392774"
    }
    Item {
        id: banner
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 44, 412)
        height: content.height + 24
        visible: !dismissed
        property bool dismissed: false
        readonly property bool expanded: hover.hovered || gesture.activeFocus
        Behavior on width { NumberAnimation { duration: Design.slideMs; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: Design.slideMs; easing.type: Easing.OutCubic } }
        activeFocusOnTab: true
        Accessible.name: window.message.title + " " + window.message.body
        Accessible.role: Accessible.AlertMessage
        HoverHandler { id: hover }
        RoundCorner {
            anchors.right: parent.left
            corner: RoundCorner.TopRight
            size: 20
        }
        RoundCorner {
            anchors.left: parent.right
            size: 20
        }
        Rectangle {
            anchors.fill: parent
            bottomLeftRadius: Design.panelRadius
            bottomRightRadius: Design.panelRadius
            color: "black"
        }
        Item {
            anchors.fill: parent
            clip: true
            Column {
                id: content
                transform: Translate { y: -gesture.lift }
                x: Design.inset + 2
                y: 12
                width: parent.width - 2 * x
                spacing: 9
                Row {
                    width: parent.width
                    spacing: 12
                    Item {
                        width: 40
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        Image {
                            id: logo
                            anchors.fill: parent
                            sourceSize: Qt.size(80, 80)
                            source: Quickshell.iconPath(window.message.icon, true)
                            fillMode: Image.PreserveAspectFit
                        }
                        Glyph {
                            anchors.centerIn: parent
                            visible: logo.status !== Image.Ready
                            text: Symbols.bell
                            size: 24
                        }
                    }
                    Column {
                        width: parent.width - 52
                        spacing: 2
                        Item {
                            width: parent.width
                            height: 20
                            UiLabel {
                                width: parent.width - status.width - Design.gap
                                text: window.message.title
                                font.pixelSize: Design.bodySize + 1
                                font.weight: Font.Bold
                            }
                            Item {
                                id: status
                                anchors.right: parent.right
                                width: window.sample ? 22 : age.width
                                height: parent.height
                                UiLabel {
                                    id: age
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !window.sample
                                    text: banner.expanded ? window.message.name + "  ·  now" : "now"
                                    color: Design.secondary
                                    font.pixelSize: Design.bodySize - 2
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 21
                                    height: width
                                    radius: width / 2
                                    color: "transparent"
                                    border.color: "#8ed9ae"
                                    border.width: 1.5
                                    visible: window.sample === 1
                                    Glyph {
                                        anchors.centerIn: parent
                                        text: Symbols.accept
                                        color: parent.border.color
                                        size: 13
                                    }
                                }
                            }
                        }
                        UiLabel {
                            width: parent.width
                            text: window.message.body
                            color: "#c2c2c7"
                            font.family: Design.bodyFont
                            font.weight: Font.Normal
                            wrapMode: Text.Wrap
                            maximumLineCount: banner.expanded ? 4 : 2
                            lineHeight: 1.02
                        }
                    }
                }
            }
        }
        BannerGesture {
            id: gesture
            anchors.fill: parent
            messageId: window.sample
            label: window.message.title
            onOpened: banner.dismissed = true
            onDismissed: banner.dismissed = true
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Design.inset
        spacing: Design.gap
        Segments {
            labels: ["Telegram", "Codex"]
            current: window.sample
            onChosen: index => {
                window.sample = index;
                banner.dismissed = false;
            }
        }
        Pill {
            text: "Replay"
            glyph: Symbols.arrowCounterClockwise
            onClicked: banner.dismissed = false
        }
    }
}

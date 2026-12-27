pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.services
import qs.modules.theme
import qs.config

Item {
    id: root

    readonly property var event: LiveActivities.banner
    readonly property bool codex: !!event?.codexCount
    implicitWidth: codex ? Math.max(238, Math.ceil(detail.implicitWidth) + 132) : 340
    implicitHeight: 68
    visible: !!event

    Rectangle {
        id: thumbnail
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        height: width
        radius: Styling.radius(10)
        color: root.codex ? "transparent" : Colors.surfaceBright
        Text {
            anchors.centerIn: parent
            visible: preview.status !== Image.Ready
            font.family: Icons.font
            font.pixelSize: 22
            text: root.codex ? Icons.terminal : (root.event?.glyph ?? Icons.arrowDown)
            color: Colors.overBackground
        }
        Image {
            id: preview
            anchors.fill: parent
            sourceSize: Qt.size(80, 80)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            source: root.event?.icon || (/\.(png|jpe?g|webp|gif)$/i.test(root.event?.title ?? "") ? root.event.url : "")
        }
    }

    Column {
        anchors.left: thumbnail.right
        anchors.leftMargin: 12
        anchors.right: check.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Text {
            width: parent.width
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            text: root.event?.title ?? ""
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(0)
            font.bold: true
            color: Colors.overBackground
        }
        Text {
            id: detail
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.event?.detail ?? ""
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-2)
            color: Colors.overBackground
            opacity: root.codex ? 0.82 : 0.7
        }
    }

    Rectangle {
        id: check
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: width
        radius: width / 2
        color: Qt.alpha(Colors.green, 0.12)
        border.color: Colors.green
        border.width: 2
        Text {
            anchors.centerIn: parent
            text: Icons.accept
            font.family: Icons.font
            font.pixelSize: 19
            color: Colors.green
        }
        NumberAnimation on scale {
            id: pop
            from: root.codex ? 0.65 : 0
            to: 1
            duration: Config.animDuration * (root.codex ? 1 : 1.6)
            easing.type: root.codex ? Easing.OutCubic : Easing.OutBack
        }
    }
    onEventChanged: if (event) pop.restart()

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.event?.url) Qt.openUrlExternally(root.event.url);
            else if (root.event?.action) root.event.action();
            LiveActivities.dismiss();
        }
    }
}

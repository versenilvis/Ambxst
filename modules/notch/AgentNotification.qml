pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.services
import qs.modules.theme
import qs.config

RowLayout {
    id: root

    required property var notification
    readonly property string agent: notification.completionAgent
    readonly property bool antigravity: agent === "Antigravity"
    readonly property string detail: (notification.body || "").replace(/\s+/g, " ").trim()
    spacing: 12

    AbstractButton {
        id: openTask
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        hoverEnabled: true
        Accessible.name: "Open in " + root.agent + " — " + root.notification.summary
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        onClicked: {
            if (!Notifications.attemptInvokeAction(root.notification.id, "default")) {
                if (root.antigravity) LiveActivities.focusAntigravity();
                else LiveActivities.focusCodex();
                Notifications.timeoutNotification(root.notification.id);
            }
        }
        background: Rectangle {
            radius: Styling.radius(2)
            color: Qt.alpha(Colors.overBackground, openTask.down ? 0.1 : openTask.hovered ? 0.05 : 0)
            border.width: openTask.visualFocus ? 1 : 0
            border.color: Colors.primary
        }
        contentItem: RowLayout {
            spacing: 12
            Image {
                source: root.antigravity ? LiveActivities.antigravityIcon : LiveActivities.codexIcon
                sourceSize: Qt.size(72, 72)
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                fillMode: Image.PreserveAspectFit
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text: root.notification.summary
                    textFormat: Text.PlainText
                    font.family: Config.theme.font
                    font.pixelSize: Styling.fontSize(0)
                    font.weight: Font.Bold
                    color: Colors.overBackground
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: root.detail
                    visible: text.length > 0 && text !== root.notification.summary
                    textFormat: Text.PlainText
                    font.family: Config.theme.font
                    font.pixelSize: Styling.fontSize(-2)
                    color: Qt.alpha(Colors.overBackground, 0.76)
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
        }
    }

    NotchAction {
        id: dismiss
        readonly property bool closing: hovered || visualFocus
        glyph: closing ? Icons.cancel : Icons.accept
        hint: "Dismiss " + root.agent + " notification"
        implicitWidth: 30
        implicitHeight: 30
        iconSize: 19
        ink: closing ? Colors.overBackground : Colors.green
        background: Rectangle {
            radius: width / 2
            color: Qt.alpha(dismiss.ink, dismiss.down ? 0.22 : 0.1)
            border.color: dismiss.ink
            border.width: 2
        }
        onClicked: Notifications.discardNotification(root.notification.id)
    }
}

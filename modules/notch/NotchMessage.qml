pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import qs.modules.design as UI
import qs.modules.notifications
import qs.modules.services
import qs.modules.theme
import "../notifications/notification_utils.js" as NotificationUtils

ColumnLayout {
    id: root

    required property var notification
    required property bool expanded
    required property int timeRevision
    readonly property bool critical: notification.urgency === NotificationUrgency.Critical
    readonly property bool antigravity: notification.completionAgent === "Antigravity"
    readonly property string age: (timeRevision,
        NotificationUtils.getFriendlyNotifTimeString(notification.time)).toLowerCase()
    readonly property string body: NotificationUtils.processNotificationBody(
        notification.body, notification.appName).trim()
    spacing: UI.Design.gap

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        NotificationAppIcon {
            size: 40
            radius: UI.Design.rowRadius
            appIcon: root.antigravity ? "antigravity-ide" : root.notification.appIcon
            image: root.antigravity ? LiveActivities.antigravityIcon : root.notification.image
            summary: root.notification.summary
            urgency: root.notification.urgency
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: UI.Design.gap

                UI.UiLabel {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.notification.summary || root.notification.appName
                    font.pixelSize: UI.Design.bodySize + 1
                    font.weight: Font.Bold
                    color: root.critical ? Colors.criticalText : "white"
                    maximumLineCount: 1
                }
                UI.UiLabel {
                    Layout.maximumWidth: root.width * 0.4
                    text: root.expanded && root.notification.appName
                        ? [root.notification.appName, root.age].filter(Boolean).join("  ·  ")
                        : root.age
                    font.pixelSize: UI.Design.bodySize - 2
                    color: "#ababaf"
                }
            }

            UI.UiLabel {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: text.length > 0
                text: root.expanded ? root.body : root.body.replace(/\s+/g, " ")
                color: "#c2c2c7"
                font.family: UI.Design.bodyFont
                font.weight: Font.Normal
                wrapMode: Text.Wrap
                maximumLineCount: root.expanded ? 4 : 2
                lineHeight: 1.02
            }
        }
    }
}

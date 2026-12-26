pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.modules.components
import qs.modules.services
import qs.modules.theme
import qs.config
import "notification_utils.js" as NotificationUtils

ColumnLayout {
    id: root

    required property var message
    readonly property var mail: NotificationUtils.mailActions(message)
    readonly property bool openMail: !!mail?.confirm && !mail.code
    property bool inboxOnly: false

    visible: !!mail?.code || !!mail?.url || openMail
    spacing: 6
    onMessageChanged: {
        feedback.stop();
        inboxOnly = false;
    }

    component ActionButton: Button {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredHeight: 32
        focusPolicy: Qt.NoFocus
        background: StyledRect {
            variant: parent.pressed ? "primary" : (parent.hovered ? "focus" : "common")
            radius: Styling.radius(-4)
        }
        contentItem: Text {
            text: parent.text
            textFormat: Text.PlainText
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-1)
            font.weight: Font.DemiBold
            color: parent.background.item
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideLeft
        }
    }

    Process {
        id: copyProcess
        command: ["wl-copy", "--sensitive"]
        property string pendingCode: ""
        onStarted: {
            write(pendingCode);
            stdinEnabled = false;
        }
        onExited: exitCode => {
            if (exitCode !== 0) console.warn("MailActions: wl-copy failed", exitCode);
            else if (pendingCode === root.mail?.code) feedback.restart();
            pendingCode = "";
        }
    }
    Timer { id: feedback; interval: 1600 }

    ActionButton {
        visible: !!root.mail?.code
        enabled: !copyProcess.running
        text: feedback.running ? qsTr("Copied ✓") : qsTr("Copy %1").arg(root.mail?.code ?? "")
        onClicked: {
            copyProcess.pendingCode = root.mail.code;
            copyProcess.stdinEnabled = true;
            copyProcess.running = true;
        }
    }
    ActionButton {
        visible: !!root.mail?.url
        text: qsTr("Verify ↗ %1").arg(root.mail?.host ?? "")
        onClicked: Qt.openUrlExternally(root.mail.url)
    }
    ActionButton {
        visible: root.openMail
        readonly property bool inbox: root.inboxOnly || root.message?.isCached
            || !root.message?.actions?.some(a => a.identifier === "default")
        text: inbox ? qsTr("Open Gmail ↗") : qsTr("Open email ↗")
        onClicked: {
            if (inbox) Qt.openUrlExternally("https://mail.google.com/");
            else if (!Notifications.attemptInvokeAction(root.message.id, "default", false))
                root.inboxOnly = true;
        }
    }
}

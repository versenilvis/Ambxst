pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.components
import qs.modules.design as UI
import qs.modules.services
import qs.modules.theme

Item {
    id: root

    required property WifiAccessPoint network
    property bool expanded: false
    property bool showProperties: false
    property string savedPassword: ""
    property bool revealPassword: false
    readonly property bool connected: network?.active ?? false
    readonly property bool connecting: NetworkService.wifiConnecting
        && NetworkService.wifiConnectTarget === network
    readonly property string band: !network?.frequency ? ""
        : network.frequency >= 5925 ? "6 GHz" : network.is5GHz ? "5 GHz" : "2.4 GHz"
    signal toggleRequested()

    implicitHeight: summary.height + (expanded ? details.implicitHeight + UI.Design.gap : 0)
    clip: true
    Behavior on implicitHeight {
        NumberAnimation { duration: UI.Design.slideMs; easing.type: Easing.OutCubic }
    }

    onExpandedChanged: {
        if (!expanded) {
            if (network) network.askingPassword = false;
            showProperties = false;
            passwordInput.text = "";
        }
    }

    onShowPropertiesChanged: {
        revealPassword = false;
        savedPassword = "";
        if (showProperties && network) {
            const ssid = network.ssid;
            NetworkService.getWifiPassword(ssid, pwd => {
                if (root.showProperties && root.network?.ssid === ssid) root.savedPassword = pwd;
            });
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.connected || root.expanded ? UI.Design.innerRadius : UI.Design.rowRadius
        color: summary.down ? "#2effffff" : summary.hovered ? "#20ffffff"
            : root.connected ? Qt.alpha(UI.Design.accent, 0.13)
            : root.expanded ? UI.Design.raised : "transparent"
        border.color: summary.visualFocus ? UI.Design.accent : "transparent"
        Behavior on color { ColorAnimation { duration: summary.down ? 0 : UI.Design.feedbackMs } }
    }

    AbstractButton {
        id: summary
        width: parent.width
        height: Math.max(root.connected ? 60 : 42, contentItem.implicitHeight + 8)
        leftPadding: 10
        rightPadding: 12
        hoverEnabled: true
        Accessible.name: (root.network?.ssid || "Hidden network") + (root.connected ? ", connected" : "")
        onClicked: root.toggleRequested()
        StyledToolTip {
            show: summary.hovered && ssid.truncated
            tooltipText: ssid.text
        }
        background: null
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        contentItem: RowLayout {
            spacing: 10
            Rectangle {
                implicitWidth: 32
                implicitHeight: 32
                radius: width / 2
                color: root.connected ? UI.Design.accent : "transparent"
                UI.Glyph {
                    anchors.centerIn: parent
                    readonly property int strength: root.network?.strength ?? 0
                    text: strength >= 70 ? Icons.wifiHigh : strength >= 40 ? Icons.wifiMedium
                        : strength > 0 ? Icons.wifiLow : Icons.wifiNone
                    size: 19
                    color: root.connected ? UI.Design.surface : UI.Design.ink
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                UI.UiLabel {
                    Layout.fillWidth: true
                    id: ssid
                    text: root.network?.ssid || "Hidden network"
                    font.weight: root.connected ? Font.Bold : Font.Medium
                    font.pixelSize: UI.Design.bodySize + (root.connected ? 1 : 0)
                }
                UI.UiLabel {
                    Layout.fillWidth: true
                    visible: root.connected || root.connecting
                    text: root.connecting ? "Connecting…" : "Connected"
                        + (root.band ? "  ·  " + root.band : "")
                    font.pixelSize: UI.Design.bodySize - 2
                    font.weight: Font.Normal
                    color: UI.Design.secondary
                }
            }
            UI.UiLabel {
                visible: !root.connected && !root.connecting && root.band !== ""
                text: root.band
                color: UI.Design.secondary
                font.pixelSize: UI.Design.bodySize - 2
                font.weight: Font.Normal
            }
            UI.Glyph {
                text: root.connected ? Icons.accept : Icons.lock
                opacity: root.connected || root.network?.isSecure ? 1 : 0
                size: root.connected ? 17 : 13
                color: root.connected ? UI.Design.accent : UI.Design.secondary
            }
            UI.Glyph {
                size: 13
                text: Icons.caretRight
                color: UI.Design.secondary
                rotation: root.expanded ? 90 : 0
                Behavior on rotation {
                    NumberAnimation { duration: UI.Design.slideMs; easing.type: Easing.OutCubic }
                }
            }
        }
    }

    ColumnLayout {
        id: details
        y: summary.height
        x: UI.Design.gap
        width: parent.width - 2 * x
        visible: root.expanded || root.height > summary.height
        enabled: root.expanded
        spacing: UI.Design.gap

        SearchInput {
            id: passwordInput
            Layout.fillWidth: true
            visible: root.network?.askingPassword ?? false
            placeholderText: "Enter password…"
            passwordMode: true
            implicitHeight: 40
            variant: "internalbg"
            onVisibleChanged: if (visible) Qt.callLater(focusInput)
            onAccepted: if (text.length) root.connect()
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.leftMargin: UI.Design.gap
            visible: root.showProperties
            columns: 2
            columnSpacing: UI.Design.gap
            rowSpacing: 5

            UI.UiLabel { text: "BSSID"; color: UI.Design.secondary }
            UI.UiLabel { Layout.fillWidth: true; text: root.network?.bssid || "Unknown" }
            UI.UiLabel { text: "Frequency"; color: UI.Design.secondary }
            UI.UiLabel {
                Layout.fillWidth: true
                text: root.network?.frequency ? root.network.frequency + " MHz" : "Unknown"
            }
            UI.UiLabel {
                visible: root.savedPassword !== ""
                text: "Password"
                color: UI.Design.secondary
            }
            RowLayout {
                visible: root.savedPassword !== ""
                Layout.fillWidth: true
                UI.UiLabel {
                    Layout.fillWidth: true
                    text: root.revealPassword ? root.savedPassword : "••••••••"
                    wrapMode: Text.WrapAnywhere
                }
                UI.Pill {
                    symbol: true
                    flat: true
                    hint: root.revealPassword ? "Hide password" : "Show password"
                    text: Icons.xeyes
                    onClicked: root.revealPassword = !root.revealPassword
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: UI.Design.gap
            UI.Pill {
                symbol: true
                text: Icons.info
                hint: "Network details"
                StyledToolTip { show: parent.hovered; tooltipText: parent.hint }
                selected: root.showProperties
                onClicked: root.showProperties = !root.showProperties
            }
            Item { Layout.fillWidth: true }
            UI.Pill {
                symbol: true
                visible: !root.connected
                text: Icons.trash
                foreground: Colors.error
                hint: "Forget network"
                StyledToolTip { show: parent.hovered; tooltipText: parent.hint }
                onClicked: NetworkService.deleteWifiNetwork(root.network.ssid)
            }
            UI.Pill {
                selected: !root.connected
                enabled: !root.connecting && (!passwordInput.visible || passwordInput.text.length > 0)
                text: root.connected ? "Disconnect" : root.connecting ? "Connecting…" : "Connect"
                onClicked: root.connected ? NetworkService.disconnectWifiNetwork() : root.connect()
            }
        }
    }

    function connect() {
        NetworkService.connectToWifiNetwork(network, passwordInput.visible ? passwordInput.text : "");
        passwordInput.text = "";
    }
}

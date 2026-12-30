pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import qs.modules.design as UI
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

Item {
    id: root

    property int maxContentWidth: 480
    readonly property int contentWidth: Math.min(width, maxContentWidth)
    readonly property real sideMargin: (width - contentWidth) / 2

    Component.onCompleted: {
        if (NetworkService.wifiEnabled) {
            NetworkService.rescanWifi();
        }
    }

    PanelTitlebar {
        id: titlebar
        width: root.contentWidth
        anchors.horizontalCenter: parent.horizontalCenter
        title: "Wi-Fi"
        statusText: NetworkService.wifiConnecting ? "Connecting..." : (NetworkService.wifiStatus === "limited" ? "Limited" : "")
        statusColor: NetworkService.wifiStatus === "limited" ? Colors.warning : Styling.srItem("overprimary")
        showToggle: true
        toggleChecked: NetworkService.wifiEnabled

        actions: [
            {
                icon: Icons.globe,
                tooltip: "Open captive portal",
                enabled: NetworkService.wifiStatus === "limited",
                onClicked: function () {
                    NetworkService.openPublicWifiPortal();
                }
            },
            {
                icon: Icons.popOpen,
                tooltip: "Network settings",
                onClicked: function () {
                    Quickshell.execDetached(["nm-connection-editor"]);
                }
            },
            {
                icon: Icons.sync,
                tooltip: "Rescan networks",
                enabled: NetworkService.wifiEnabled,
                loading: NetworkService.wifiScanning,
                onClicked: function () {
                    NetworkService.rescanWifi();
                }
            }
        ]

        onToggleChanged: checked => {
            NetworkService.enableWifi(checked);
            if (checked) {
                NetworkService.rescanWifi();
            }
        }
    }

    ListView {
        id: networkList
        anchors {
            top: titlebar.bottom
            topMargin: UI.Design.inset
            bottom: parent.bottom
            left: parent.left
            right: parent.right
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        UI.MenuWheel { view: networkList }
        spacing: UI.Design.gap / 2
        model: NetworkService.friendlyWifiNetworks

        delegate: Item {
            required property var modelData
            width: networkList.width
            height: networkItem.height

            WifiNetworkItem {
                id: networkItem
                width: root.contentWidth
                anchors.horizontalCenter: parent.horizontalCenter
                network: parent.modelData
                onToggleRequested: expanded = !expanded
            }
        }

        // Empty state
        Text {
            anchors.centerIn: parent
            visible: networkList.count === 0 && !NetworkService.wifiScanning
            text: NetworkService.wifiEnabled ? "No networks found" : "Wi-Fi is disabled"
            font.family: Config.theme.font
            font.pixelSize: Config.theme.fontSize
            color: Colors.overSurfaceVariant
        }
    }
}

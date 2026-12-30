pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.modules.design as UI
import qs.modules.services
import qs.modules.components
import qs.modules.theme
import qs.modules.globals
import qs.modules.widgets.dashboard.controls
import qs.config

Item {
    id: root

    required property var bar
    property bool vertical: bar.orientation === "vertical"
    property bool isHovered: false

    // Popup visibility state
    property bool popupOpen: wifiPopup.isOpen

    Layout.preferredWidth: vertical ? 36 : buttonBg.implicitWidth
    Layout.preferredHeight: vertical ? buttonBg.implicitHeight : 36
    Layout.fillWidth: vertical
    Layout.fillHeight: !vertical

    HoverHandler {
        onHoveredChanged: root.isHovered = hovered
    }

    StyledRect {
        id: buttonBg
        variant: root.popupOpen ? "primary" : "bg"
        anchors.fill: parent
        enableShadow: Config.showBackground

        implicitWidth: vertical ? 36 : rowLayout.implicitWidth + 24
        implicitHeight: vertical ? 36 : 36

        Rectangle {
            anchors.fill: parent
            color: Styling.srItem("overprimary")
            opacity: root.popupOpen ? 0 : (root.isHovered ? 0.25 : 0)
            radius: parent.radius ?? 0

            Behavior on opacity {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration / 2
                }
            }
        }

        RowLayout {
            id: rowLayout
            visible: !root.vertical
            anchors.centerIn: parent
            spacing: 8
            anchors.leftMargin: 12
            anchors.rightMargin: 12

            WifiGlyph {
                size: 15
                strength: NetworkService.networkStrength || NetworkService.active?.strength || 0
                connected: NetworkService.wifi || NetworkService.ethernet || (NetworkService.active !== null)
                enabled: NetworkService.wifiEnabled || NetworkService.ethernet
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
            }


            Text {
                readonly property string resolvedName: NetworkService.networkName || NetworkService.active?.ssid || ""
                visible: (NetworkService.wifi || NetworkService.active !== null) && resolvedName !== ""
                text: resolvedName
                font.family: Styling.defaultFont
                font.pixelSize: Config.theme.fontSize
                font.bold: true
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
            }
        }

        WifiGlyph {
            visible: root.vertical
            anchors.centerIn: parent
            size: 16
            strength: NetworkService.networkStrength || NetworkService.active?.strength || 0
            connected: NetworkService.wifi || NetworkService.ethernet || (NetworkService.active !== null)
            enabled: NetworkService.wifiEnabled || NetworkService.ethernet
            color: root.popupOpen ? buttonBg.item : Colors.overBackground
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: wifiPopup.toggle()
        }

        StyledToolTip {
            show: root.isHovered && !root.popupOpen
            tooltipText: {
                if (!NetworkService.wifiEnabled) return "Wifi Disabled";
                if (!NetworkService.wifi && !NetworkService.ethernet) return "Disconnected";
                if (NetworkService.ethernet) return "Ethernet Connected";
                return NetworkService.networkName || "Connected";
            }
        }
    }

    BarPopup {
        id: wifiPopup
        anchorItem: buttonBg
        bar: root.bar
        popupPadding: 12
        horizontalOffset: 20
        contentWidth: 332
        contentHeight: popupPadding * 2 + header.implicitHeight + UI.Design.gap
            + Math.min(350, Math.max(60, networkList.contentHeight))

        onIsOpenChanged: {
            if (isOpen && NetworkService.wifiEnabled) NetworkService.rescanWifi();
            if (!isOpen) {
                networkList.openNetwork = null;
                networkList.positionViewAtBeginning();
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: UI.Design.gap

            RowLayout {
                id: header
                Layout.fillWidth: true
                Layout.leftMargin: UI.Design.gap
                Layout.rightMargin: UI.Design.gap
                spacing: 4

                UI.UiLabel {
                    text: "Wi-Fi"
                    font.pixelSize: UI.Design.bodySize + 4
                    font.weight: Font.Bold
                }
                UI.UiLabel {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: NetworkService.wifiConnecting ? "Connecting…"
                        : NetworkService.wifiStatus === "limited" ? "Limited"
                        : NetworkService.wifiScanning ? "Scanning…" : ""
                    color: NetworkService.wifiStatus === "limited" ? Colors.warning : UI.Design.secondary
                    font.pixelSize: UI.Design.bodySize - 2
                }
                UI.Pill {
                    visible: NetworkService.wifiStatus === "limited"
                    text: Icons.globe
                    StyledToolTip { show: parent.hovered; tooltipText: parent.hint }
                    symbol: true
                    flat: true
                    hint: "Open captive portal"
                    foreground: Colors.warning
                    onClicked: NetworkService.openPublicWifiPortal()
                }
                UI.Pill {
                    text: Icons.sync
                    StyledToolTip { show: parent.hovered; tooltipText: parent.hint }
                    symbol: true
                    flat: true
                    hint: "Rescan networks"
                    enabled: NetworkService.wifiEnabled && !NetworkService.wifiScanning
                    onClicked: NetworkService.rescanWifi()
                }
                UI.Pill {
                    text: Icons.gear
                    StyledToolTip { show: parent.hovered; tooltipText: parent.hint }
                    symbol: true
                    flat: true
                    hint: "Network settings"
                    onClicked: Quickshell.execDetached(["nm-connection-editor"])
                }
                Switch {
                    id: wifiToggle
                    Accessible.name: "Wi-Fi"
                    Layout.leftMargin: UI.Design.gap
                    padding: 0
                    implicitWidth: indicator.implicitWidth
                    implicitHeight: UI.Design.controlHeight
                    checked: NetworkService.wifiEnabled
                    onToggled: {
                        NetworkService.enableWifi(checked);
                        if (checked) NetworkService.rescanWifi();
                    }
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    background: null
                    contentItem: null
                    indicator: Rectangle {
                        implicitWidth: 42
                        implicitHeight: 24
                        anchors.verticalCenter: parent.verticalCenter
                        radius: height / 2
                        color: wifiToggle.checked ? UI.Design.accent : UI.Design.selected
                        border.color: wifiToggle.visualFocus || wifiToggle.hovered
                            ? UI.Design.ink : "transparent"
                        Behavior on color { ColorAnimation { duration: UI.Design.feedbackMs } }
                        Rectangle {
                            x: 2 + wifiToggle.visualPosition * (parent.width - width - 4)
                            y: 2
                            width: height
                            height: parent.height - 4
                            radius: height / 2
                            color: wifiToggle.checked ? UI.Design.surface : UI.Design.ink
                            Behavior on x {
                                enabled: !wifiToggle.pressed
                                NumberAnimation { duration: UI.Design.slideMs; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }

            ListView {
                id: networkList
                property var openNetwork: null
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: NetworkService.friendlyWifiNetworks
                UI.MenuWheel { view: networkList }

                delegate: Column {
                    id: row
                    required property var modelData
                    required property int index
                    width: networkList.width

                    UI.UiLabel {
                        visible: row.index === (NetworkService.active ? 1 : 0)
                        width: parent.width
                        height: UI.Design.controlHeight
                        leftPadding: UI.Design.gap
                        text: NetworkService.active ? "Other Networks" : "Available Networks"
                        font.pixelSize: UI.Design.bodySize - 2
                        font.weight: Font.DemiBold
                        color: UI.Design.secondary
                    }

                    WifiNetworkItem {
                        width: parent.width
                        network: row.modelData
                        expanded: networkList.openNetwork === network
                        onToggleRequested: networkList.openNetwork = expanded ? null : network
                        onHeightChanged: {
                            if (expanded && wifiPopup.isOpen)
                                networkList.positionViewAtIndex(row.index, ListView.Contain);
                        }
                    }
                }

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                UI.UiLabel {
                    anchors.centerIn: parent
                    visible: networkList.count === 0
                    text: !NetworkService.wifiEnabled ? "Wi-Fi is off"
                        : NetworkService.wifiScanning ? "Looking for networks…" : "No networks found"
                    color: UI.Design.secondary
                }
            }
        }
    }
}

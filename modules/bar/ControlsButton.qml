pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.design as UI
import qs.modules.services
import qs.modules.components
import qs.modules.theme
import qs.config

Item {
    id: root

    required property var bar

    property bool vertical: bar.orientation === "vertical"
    property bool isHovered: false
    property bool layerEnabled: true

    // Popup visibility state (tracks intent, not animation)
    property bool popupOpen: controlsPopup.isOpen

    readonly property url outputIconSource: {
        if (Audio.muted)
            return Qt.resolvedUrl("../../assets/icons/streamline/volume-mute.svg");
        if (Audio.isHeadphones)
            return Qt.resolvedUrl("../../assets/icons/streamline/headphones.svg");
        return Qt.resolvedUrl("../../assets/icons/streamline/speaker.svg");
    }

    Layout.preferredWidth: 36
    Layout.preferredHeight: 36
    Layout.fillWidth: vertical
    Layout.fillHeight: !vertical

    HoverHandler {
        onHoveredChanged: root.isHovered = hovered
    }

    // Main button
    StyledRect {
        id: buttonBg
        variant: root.popupOpen ? "primary" : "bg"
        anchors.fill: parent
        enableShadow: root.layerEnabled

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

        SvgIcon {
            anchors.centerIn: parent
            source: Qt.resolvedUrl(Audio.isHeadphones
                ? "../../assets/icons/streamline/headphones.svg"
                : "../../assets/icons/streamline/speaker.svg")
            size: 16
            color: root.popupOpen ? buttonBg.item : Colors.overBackground
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: false
            cursorShape: Qt.PointingHandCursor
            onClicked: controlsPopup.toggle()
        }
    }

    // Controls popup
    BarPopup {
        id: controlsPopup
        anchorItem: buttonBg
        bar: root.bar
        popupPadding: UI.Design.inset
        onIsOpenChanged: if (isOpen) Brightness.refresh()
        contentWidth: 222
        contentHeight: slidersColumn.implicitHeight + popupPadding * 2

        ColumnLayout {
            id: slidersColumn
            anchors.fill: parent
            spacing: UI.Design.gap

            ControlSliderRow {
                Layout.fillWidth: true
                label: Audio.isHeadphones ? "Headphones" : "Speakers"
                enabled: !!Audio.sink?.audio
                svgSource: root.outputIconSource
                sliderValue: Audio.volume
                muted: Audio.muted
                onValueChanged: value => Audio.setVolume(value)
                onIconClicked: Audio.toggleMute()
            }

            ControlSliderRow {
                Layout.fillWidth: true
                label: "Microphone"
                enabled: !!Audio.source?.audio
                svgSource: Audio.micMuted ? "" : Qt.resolvedUrl("../../assets/icons/streamline/mic.svg")
                icon: Icons.micSlash
                sliderValue: Audio.micVolume
                muted: Audio.micMuted
                onValueChanged: value => Audio.setMicVolume(value)
                onIconClicked: Audio.toggleMicMute()
            }

            ControlSliderRow {
                Layout.fillWidth: true
                readonly property var currentMonitor: Brightness.getMonitorForScreen(root.bar.screen)
                label: "Brightness"
                enabled: Brightness.syncBrightness ? Brightness.monitors.some(m => m?.ready)
                    : !!currentMonitor?.ready
                canMute: false
                svgSource: Qt.resolvedUrl("../../assets/icons/streamline/brightness.svg")
                sliderValue: currentMonitor?.brightness ?? 0
                onValueChanged: value => {
                    if (Brightness.syncBrightness) {
                        for (const monitor of Brightness.monitors) {
                            if (monitor?.ready) monitor.setBrightness(value);
                        }
                    } else if (currentMonitor?.ready) {
                        currentMonitor.setBrightness(value);
                    }
                }
            }
        }
    }
}

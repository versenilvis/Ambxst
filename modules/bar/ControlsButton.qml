pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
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
        popupPadding: 16
        onIsOpenChanged: if (isOpen) Brightness.refresh()

        contentWidth: 220
        // Fixed height calculation to prevent expansion animation on first open
        // 3 rows * 36px + 2 gaps * 12px = 132px
        contentHeight: 132 + popupPadding * 2

        ColumnLayout {
            id: slidersColumn
            anchors.fill: parent
            spacing: 12

            // Volume Slider
            ControlSliderRow {
                id: volumeRow
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                Layout.rightMargin: 8

                svgSource: root.outputIconSource
                sliderValue: Audio.volume
                progressColor: Audio.muted ? Colors.outline : Styling.srItem("overprimary")
                wavy: true
                wavyAmplitude: Audio.muted ? 0.5 : 1.5 * sliderValue
                wavyFrequency: Audio.muted ? 1.0 : 8.0 * sliderValue

                onValueChanged: newValue => {
                    Audio.setVolume(newValue);
                }

                onIconClicked: {
                    Audio.toggleMute();
                }

                property real audioVol: Audio.volume
                onAudioVolChanged: {
                    volumeRow.sliderValue = Audio.volume;
                }
            }

            // Microphone Slider
            ControlSliderRow {
                id: micRow
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                Layout.rightMargin: 8

                svgSource: Audio.micMuted ? "" : Qt.resolvedUrl("../../assets/icons/streamline/mic.svg")
                icon: Icons.micSlash
                sliderValue: Audio.micVolume
                progressColor: Audio.micMuted ? Colors.outline : Styling.srItem("overprimary")
                wavy: true
                wavyAmplitude: Audio.micMuted ? 0.5 : 1.5 * sliderValue
                wavyFrequency: Audio.micMuted ? 1.0 : 8.0 * sliderValue

                onValueChanged: newValue => {
                    Audio.setMicVolume(newValue);
                }

                onIconClicked: {
                    Audio.toggleMicMute();
                }

                property real audioMicVol: Audio.micVolume
                onAudioMicVolChanged: {
                    micRow.sliderValue = Audio.micVolume;
                }
            }

            // Brightness Slider
            ControlSliderRow {
                id: brightnessRow
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                Layout.rightMargin: 8

                property var currentMonitor: Brightness.getMonitorForScreen(root.bar.screen)

                svgSource: Qt.resolvedUrl("../../assets/icons/streamline/brightness.svg")
                svgSize: 19
                sliderValue: currentMonitor?.brightness ?? 0.5
                progressColor: Styling.srItem("overprimary")
                wavy: true
                wavyAmplitude: 1.5 * sliderValue
                wavyFrequency: 8.0 * sliderValue
                iconRotation: (sliderValue / 1.0) * 180
                iconScale: 0.9 + (sliderValue / 1.0) * 0.15

                onValueChanged: newValue => {
                    if (Brightness.syncBrightness) {
                        for (let i = 0; i < Brightness.monitors.length; i++) {
                            let mon = Brightness.monitors[i];
                            if (mon && mon.ready) {
                                mon.setBrightness(newValue);
                            }
                        }
                    } else if (currentMonitor && currentMonitor.ready) {
                        currentMonitor.setBrightness(newValue);
                    }
                }

                onIconClicked: {}

                onCurrentMonitorChanged: {
                    if (currentMonitor) {
                        sliderValue = currentMonitor.brightness;
                    }
                }

                property real monitorBrightness: currentMonitor?.brightness ?? 0.0
                onMonitorBrightnessChanged: {
                    if (brightnessRow.currentMonitor) {
                        brightnessRow.sliderValue = brightnessRow.currentMonitor.brightness;
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        // Initialize values
        volumeRow.sliderValue = Audio.volume;
        micRow.sliderValue = Audio.micVolume;
        if (brightnessRow.currentMonitor?.ready)
            brightnessRow.sliderValue = brightnessRow.currentMonitor.brightness;
    }
}

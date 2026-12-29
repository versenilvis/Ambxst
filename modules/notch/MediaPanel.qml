pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.design as UI
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.defaultview

Item {
    readonly property string backdropUrl: media.hasValidPlayer ? media.mediaArtUrl : ""

    NotchMediaView {
        id: media
        anchors.fill: parent
        dashboardMode: true
        expandedState: true
        visible: hasValidPlayer
    }

    Item {
        id: idle
        anchors.fill: parent
        visible: !media.hasValidPlayer
        readonly property color accent: Colors.primary

        RowLayout {
            anchors.fill: parent
            anchors.bottomMargin: 52
            spacing: UI.Design.inset

            Rectangle {
                Layout.preferredWidth: 62
                Layout.preferredHeight: 62
                radius: UI.Design.innerRadius
                color: Qt.alpha(idle.accent, 0.14)
                UI.Glyph {
                    anchors.centerIn: parent
                    text: Icons.headphones
                    size: 34
                    color: idle.accent
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                UI.UiLabel {
                    Layout.fillWidth: true
                    text: "Nothing playing"
                    font.pixelSize: Styling.fontSize(3)
                    font.weight: Font.Bold
                }
                UI.UiLabel {
                    Layout.fillWidth: true
                    text: Audio.sink ? Audio.friendlyDeviceName(Audio.sink) : "No audio output"
                    color: UI.Design.secondary
                }
            }
            NotchAction {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 42
                glyph: Audio.volumeIcon(Audio.volume, Audio.muted)
                hint: Audio.muted ? "Unmute" : "Mute"
                enabled: !!Audio.sink
                active: Audio.muted
                fill: UI.Design.raised
                onClicked: Audio.toggleMute()
            }
        }
        RowLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: UI.Design.gap
            spacing: 12
            UI.RulerSlider {
                Layout.fillWidth: true
                Accessible.name: "Volume"
                enabled: !!Audio.sink
                accent: idle.accent
                value: Audio.volume
                onMoved: Audio.setVolume(value)
            }
            UI.UiLabel {
                text: Math.round(Audio.volume * 100) + "%"
                font.pixelSize: Styling.fontSize(8)
                font.weight: Font.DemiBold
                font.features: ({"tnum": 1})
                color: idle.accent
            }
        }
    }
}

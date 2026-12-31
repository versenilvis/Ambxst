pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.modules.notch
import qs.modules.services
import qs.modules.theme
import qs.config

Item {
    id: root

    required property var media
    readonly property bool compact: media.dashboardMode
    readonly property real progress: media.expansion

    function reveal(start: real): real {
        return Math.max(0, Math.min(1, (progress - start) / (1 - start)));
    }
    readonly property var player: media.player
    property string chooser: ""
    onVisibleChanged: if (!visible) chooser = ""
    onEnabledChanged: if (!enabled) chooser = ""
    readonly property string artist: {
        const value = media.detectedInfo.artist?.trim() || "";
        return /^(unknown( artist)?|youtube creator|spotify artist|soundcloud creator|facebook creator|x user)$/i.test(value) ? "" : value;
    }
    readonly property string sourceName: {
        const domain = media.detectedInfo.domain;
        if (domain === "youtube.com") return "YouTube";
        if (domain === "spotify.com") return "Spotify";
        return domain || player?.identity || "Media";
    }
    readonly property color accent: {
        const swatch = palette.colors.find(c => c.hslSaturation > 0.25);
        return swatch ? Qt.hsla(swatch.hslHue, 0.72, 0.79, 1) : Colors.primaryFixed;
    }
    readonly property real duration: Math.max(0, player?.length ?? 0)
    readonly property real elapsed: seek.pressed ? seek.value : Math.max(0, player?.position ?? 0)

    function time(seconds: real): string {
        const n = Math.floor(seconds);
        return (n >= 3600 ? Math.floor(n / 3600) + ":" : "")
            + String(Math.floor(n / 60) % 60).padStart(n >= 3600 ? 2 : 1, "0")
            + ":" + String(n % 60).padStart(2, "0");
    }

    ColorQuantizer {
        id: palette
        source: root.visible && root.progress > 0 && artwork.status === Image.Ready ? artwork.source : ""
        depth: 2
        rescaleSize: 24
    }
    Timer {
        running: root.visible && root.enabled && root.media.isPlaying && root.duration > 0 && !seek.pressed
        interval: 1000
        repeat: true
        onTriggered: root.player?.positionChanged()
    }
    WheelHandler {
        enabled: !root.chooser
        target: null
        onWheel: event => {
            if (event.angleDelta.y) Audio.setVolume(Audio.volume + Math.sign(event.angleDelta.y) * 0.03);
            event.accepted = true;
        }
    }

    component LabelText: Text {
        color: Colors.overBackground
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(-1)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
    }
    component PlayerAction: NotchAction {
        accent: root.accent
        ink: Colors.overBackground
        Layout.fillWidth: true
        Layout.preferredWidth: Math.min(44, (root.width - 28) / 5)
        Layout.preferredHeight: 44
    }

    ClippingRectangle {
        id: cover
        visible: !root.chooser
        x: 8 + 5 * root.progress
        y: root.compact ? 3 : Math.min((root.height - width) / 2, 1 + 12 * root.progress)
        width: root.compact ? 56 : 26 + 40 * root.progress
        height: width
        radius: Math.min(width * 0.31, Styling.radius(0))
        color: Qt.alpha(root.accent, 0.14)
        Image {
            id: artwork
            anchors.fill: parent
            source: root.media.mediaArtUrl
            onStatusChanged: {
                if (status === Image.Error && source.toString() === root.media.browserCover)
                    root.media.failedCover = root.media.browserCover;
            }
            sourceSize: Qt.size(144, 144)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Text {
            anchors.centerIn: parent
            visible: artwork.status !== Image.Ready
            text: Icons.headphones
            color: root.accent
            font.family: Icons.font
            font.pixelSize: 16 + 20 * root.progress
        }
    }

    NotchWave {
        id: wave
        visible: cover.visible
        anchors.right: parent.right
        anchors.rightMargin: 8 + 8 * root.progress
        anchors.verticalCenter: cover.verticalCenter
        playing: root.media.isPlaying
        accent: root.progress > 0 ? root.accent : Colors.primary
        endColor: Colors.blue
    }

    Column {
        opacity: root.reveal(0.38)
        visible: cover.visible && opacity > 0
        anchors.left: cover.right
        anchors.leftMargin: 13
        anchors.right: wave.left
        anchors.rightMargin: 10
        anchors.verticalCenter: cover.verticalCenter
        spacing: 1

        LabelText {
            width: parent.width
            text: root.media.detectedInfo.title
            font.pixelSize: Styling.fontSize(4)
            font.weight: Font.Bold
        }
        LabelText {
            width: parent.width
            text: root.artist || root.sourceName
            font.pixelSize: Styling.fontSize(3)
            color: Qt.alpha(Colors.overBackground, 0.72)
        }
    }

    RowLayout {
        opacity: root.reveal(0.76)
        visible: cover.visible && opacity > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.compact ? 61 : 66
        height: 22
        spacing: 9
        LabelText {
            color: Qt.alpha(Colors.overBackground, 0.8)
            text: root.time(root.elapsed)
            font.features: ({"tnum": 1})
        }
        Slider {
            id: seek
            readonly property real preview: pressed ? visualPosition
                : Math.max(0, Math.min(1, seekHover.point.position.x / Math.max(1, width)))
            HoverHandler {
                id: seekHover
                enabled: seek.enabled
                cursorShape: seek.pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            }
            Accessible.name: "Playback position"
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            enabled: root.duration > 0 && !!root.player?.canSeek
            hoverEnabled: true
            padding: 0
            to: root.duration || 1
            value: Math.min(to, Math.max(0, root.player?.position ?? 0))
            onPressedChanged: {
                if (!pressed && enabled && root.player?.canSeek) root.player.position = value;
            }
            onMoved: if (!pressed && root.player?.canSeek) root.player.position = value
            background: Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: seek.availableWidth
                height: seek.hovered || seek.pressed ? 15 : 12
                Behavior on height { NumberAnimation { duration: Config.animDuration / 3 } }
                radius: height / 2
                color: Qt.alpha(Colors.overBackground, 0.13)
                Rectangle {
                    width: parent.width * seek.visualPosition
                    height: parent.height
                    radius: parent.radius
                    color: seek.pressed ? root.accent
                        : Qt.alpha(Colors.overBackground, seek.hovered ? 0.88 : 0.58)
                    Behavior on color { ColorAnimation { duration: Config.animDuration / 3 } }
                }
                Rectangle {
                    x: seek.preview * (parent.width - width)
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: parent.height
                    radius: width / 2
                    color: Colors.overBackground
                    opacity: seek.enabled && (seekHover.hovered || seek.pressed) ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Config.animDuration / 4 } }
                }
            }
            handle: Item {}
            LabelText {
                visible: seek.enabled && (seekHover.hovered || seek.pressed)
                anchors.top: parent.bottom
                x: Math.max(0, Math.min(seek.width - width, seek.width * seek.preview - width / 2))
                text: root.time(root.duration * (seek.mirrored ? 1 - seek.preview : seek.preview))
                font.features: ({"tnum": 1})
                font.weight: Font.DemiBold
            }
        }
        LabelText {
            color: Qt.alpha(Colors.overBackground, 0.8)
            text: root.duration > 0 ? "−" + root.time(Math.max(0, root.duration - root.elapsed)) : "LIVE"
            font.features: ({"tnum": 1})
        }
    }
    ListView {
        id: options
        visible: root.chooser !== ""
        anchors.fill: parent
        anchors.margins: 10
        anchors.bottomMargin: 62
        clip: true
        readonly property bool outputs: root.chooser === "outputs"
        model: !visible ? null : outputs ? Audio.outputDevices : MprisController.filteredPlayers
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: ItemDelegate {
            id: option
            hoverEnabled: true
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            required property var modelData
            width: ListView.view.width
            height: 36
            highlighted: modelData === (options.outputs ? Audio.sink : root.player)
            text: options.outputs ? Audio.friendlyDeviceName(modelData)
                : [modelData.identity, modelData.trackTitle].filter(Boolean).join(" · ")
            contentItem: LabelText {
                text: option.text
                verticalAlignment: Text.AlignVCenter
                color: option.highlighted ? root.accent : Colors.overBackground
            }
            background: Rectangle {
                radius: height / 2
                color: Qt.alpha(Colors.overBackground, option.down ? 0.24
                    : option.hovered ? 0.16 : option.highlighted ? 0.09 : 0)
                Behavior on color { ColorAnimation { duration: Config.animDuration / 3 } }
            }
            onClicked: {
                if (options.outputs) Audio.setDefaultSink(modelData);
                else MprisController.setActivePlayer(modelData);
                root.chooser = "";
            }
        }
    }

    RowLayout {
        opacity: root.reveal(0.85)
        visible: opacity > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.compact ? 2 : 10
        spacing: 0
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        PlayerAction {
            glyph: Icons.bulletedList
            iconSize: 26
            ink: Qt.alpha(Colors.overBackground, 0.7)
            hint: "Media players"
            active: root.chooser === "players"
            onClicked: root.chooser = active ? "" : "players"
        }
        PlayerAction {
            filledIcon: true
            iconSize: 40
            glyph: Icons.rewind
            hint: root.player?.canGoPrevious ? "Previous" : "Back 10 seconds"
            enabled: !!root.player?.canGoPrevious || !!root.player?.canSeek
            onClicked: {
                if (root.player.canGoPrevious) root.player.previous();
                else root.player.position = Math.max(0, root.elapsed - 10);
            }
        }
        PlayerAction {
            filledIcon: true
            iconSize: 44
            glyph: root.media.isPlaying ? Icons.pause : Icons.play
            hint: root.media.isPlaying ? "Pause" : "Play"
            enabled: root.player?.canTogglePlaying ?? false
            onClicked: root.player.togglePlaying()
        }
        PlayerAction {
            filledIcon: true
            iconSize: 40
            glyph: Icons.forward
            hint: root.player?.canGoNext ? "Next" : "Forward 10 seconds"
            enabled: !!root.player?.canGoNext || (!!root.player?.canSeek && root.duration > 0)
            onClicked: {
                if (root.player.canGoNext) root.player.next();
                else root.player.position = Math.min(root.duration, root.elapsed + 10);
            }
        }
        PlayerAction {
            glyph: Audio.muted ? Icons.speakerSlash : Icons.laptop
            iconSize: 29
            ink: Qt.alpha(Colors.overBackground, 0.7)
            hint: "Audio output · " + Math.round(Audio.volume * 100) + "% · Right-click to mute"
            active: root.chooser === "outputs"
            enabled: Audio.outputDevices.length > 0
            onClicked: root.chooser = active ? "" : "outputs"
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: Audio.toggleMute()
            }
        }
    }
}

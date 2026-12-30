pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.modules.design as UI
import qs.modules.theme
import qs.modules.services

BaseWidget {
    id: root

    widgetId: "media"
    title: "Media"
    icon: Icons.player

    resizable: true
    defaultWidth: 212
    defaultHeight: 212
    minWidth: 160
    minHeight: 140
    width: defaultWidth
    height: defaultHeight

    defaultX: 260
    defaultY: 296

    hasCardBackground: false
    cornerRadius: Math.min(32, Math.max(20, Math.round(width * 0.095)))

    readonly property bool compact: height < 194 || width < 192
    readonly property bool wideMode: width >= Math.max(340, height * 1.42)
    readonly property bool expanded: height >= 310 && width >= 192
    readonly property int inset: compact ? 10 : UI.Design.inset
    property string chooser: ""
    onVisibleChanged: if (!visible) chooser = ""

    readonly property color accent: {
        const swatch = palette.colors.find(c => c.hslSaturation > 0.25);
        return swatch ? Qt.hsla(swatch.hslHue, 0.73, 0.76, 1) : Colors.primaryFixed;
    }
    readonly property var player: MprisController.activePlayer
    readonly property bool isPlaying: player?.playbackState === MprisPlaybackState.Playing

    property string lastTitle: ""
    property string lastArtist: ""
    property string lastAlbum: ""
    property string lastArtUrl: ""
    property string lastSourceArtUrl: ""
    property string savedBrowserCover: ""
    property string lastPlayerName: ""
    property real lastPosition: 0
    property real lastLength: 0

    readonly property string displayTitle: (player && player.trackTitle) ? player.trackTitle : (lastTitle || "Nothing Playing")
    readonly property string displayArtist: player ? player.trackArtist || displayPlayerName
        : lastArtist || (lastTitle ? displayPlayerName : "No media active")
    readonly property string browserCover: player?.trackTitle
        ? BrowserArtwork.forPlayer(player)
        : BrowserArtwork.forTrack(lastPlayerName, lastTitle, lastArtist)
    readonly property string displayArtUrl: savedBrowserCover ? lastArtUrl
        : (player?.trackTitle && player.trackArtUrl) ? player.trackArtUrl : lastArtUrl
    onBrowserCoverChanged: Qt.callLater(snapshotCurrentMedia)
    readonly property string displayPlayerName: (player && player.identity) ? player.identity : (lastPlayerName || "Media")
    readonly property real displayLength: player ? Math.max(0, player.length || 0) : lastLength
    readonly property real displayPosition: player ? player.position || 0 : lastPosition

    readonly property string cachePath: Quickshell.dataPath("last-media-widget.json")
    readonly property string cachedArtPath: Quickshell.dataPath("last-media-art")

    function formatDuration(sec) {
        const s = Math.max(0, Math.floor(sec || 0));
        const m = Math.floor(s / 60);
        const rem = s % 60;
        return m + ":" + (rem < 10 ? "0" + rem : rem);
    }

    function getSourceGlyph() {
        const name = displayPlayerName.toLowerCase();
        if (name.includes("spotify")) return Icons.spotify;
        if (name.includes("chrom")) return Icons.chromium;
        if (name.includes("firefox")) return Icons.firefox;
        if (name.includes("telegram")) return Icons.telegram;
        return Icons.player;
    }

    function cacheArtwork(url) {
        if (!url || artCacheProc.running) return;
        artCacheProc.sourceUrl = url;
        if (url.startsWith("file://") || url.startsWith("/")) {
            const path = url.startsWith("file://") ? decodeURIComponent(url.slice(7)) : url;
            artCacheProc.command = ["cp", "-f", "--", path, cachedArtPath];
        } else if (url.startsWith("http://") || url.startsWith("https://")) {
            artCacheProc.command = ["curl", "-fsSL", "--max-time", "5", "-o", cachedArtPath, "--", url];
        } else {
            return;
        }
        artCacheProc.running = true;
    }

    function snapshotCurrentMedia() {
        const live = !!player?.trackTitle;
        if (live) {
            if (lastTitle !== player.trackTitle || lastArtist !== (player.trackArtist || "")
                    || lastPlayerName !== (player.identity || "")) {
                lastSourceArtUrl = "";
                lastArtUrl = "";
                savedBrowserCover = "";
            }
            lastTitle = player.trackTitle;
            lastArtist = player.trackArtist || "";
            lastAlbum = player.trackAlbum || "";
            lastPlayerName = player.identity || "";
            if (player.length > 0) {
                lastLength = player.length;
                lastPosition = player.position || 0;
            }
        }

        // Artwork can arrive after the MPRIS metadata or outlive the browser tab.
        const incoming = browserCover || (!savedBrowserCover && live ? player.trackArtUrl : "");
        if (incoming && incoming !== lastSourceArtUrl && incoming !== savedBrowserCover) {
            lastSourceArtUrl = incoming;
            cacheArtwork(incoming);
        }
        if (live) saveLastMedia();
    }

    function saveLastMedia() {
        const json = JSON.stringify({
            title: lastTitle,
            artist: lastArtist,
            album: lastAlbum,
            artUrl: lastArtUrl,
            browserCover: savedBrowserCover,
            playerName: lastPlayerName,
            position: lastPosition,
            length: lastLength
        });
        cacheFile.setText(json);
    }

    FileView {
        id: cacheFile
        path: root.cachePath
        onLoaded: {
            if (root.player?.trackTitle) return;
            const raw = text();
            if (raw.trim().length > 0) {
                try {
                    const obj = JSON.parse(raw);
                    if (obj.title) root.lastTitle = obj.title;
                    if (obj.artist) root.lastArtist = obj.artist;
                    if (obj.album) root.lastAlbum = obj.album;
                    if (obj.artUrl) root.lastArtUrl = obj.artUrl;
                    root.savedBrowserCover = obj.browserCover || "";
                    if (obj.playerName) root.lastPlayerName = obj.playerName;
                    if (typeof obj.position === "number") root.lastPosition = obj.position;
                    if (typeof obj.length === "number") root.lastLength = obj.length;
                } catch (e) {}
            }
        }
    }

    Process {
        id: artCacheProc
        property string sourceUrl: ""
        running: false
        command: []
        onExited: exitCode => {
            if (sourceUrl !== root.lastSourceArtUrl) {
                root.cacheArtwork(root.lastSourceArtUrl);
            } else if (exitCode === 0) {
                root.savedBrowserCover = sourceUrl === root.browserCover ? sourceUrl : "";
                root.lastArtUrl = "";
                root.lastArtUrl = "file://" + root.cachedArtPath;
                root.saveLastMedia();
            }
        }
    }

    Component.onCompleted: {
        snapshotCurrentMedia();
    }

    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onTrackTitleChanged() { root.snapshotCurrentMedia(); }
        function onTrackArtistChanged() { root.snapshotCurrentMedia(); }
        function onTrackArtUrlChanged() { root.snapshotCurrentMedia(); }
        function onPlaybackStateChanged() { root.snapshotCurrentMedia(); }
    }

    onPlayerChanged: snapshotCurrentMedia()

    Timer {
        running: root.isPlaying && root.visible
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.player) {
                root.player.positionChanged();
                if (root.player.length > 0) {
                    root.lastPosition = root.player.position;
                    root.lastLength = root.player.length;
                }
            }
        }
    }

    ColorQuantizer {
        id: palette
        source: root.visible && cover.status === Image.Ready ? cover.source : ""
        depth: 2
        rescaleSize: 24
    }

    component Track: Slider {
        id: track
        property int thickness: 4
        padding: 0
        implicitHeight: 22
        hoverEnabled: true
        HoverHandler {
            enabled: track.enabled
            cursorShape: track.pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        }
        handle: Item {}
        background: Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: track.width
            height: track.thickness + (track.hovered || track.pressed || track.visualFocus ? 3 : 0)
            radius: height / 2
            color: "#40ffffff"
            Behavior on height { NumberAnimation { duration: UI.Design.feedbackMs } }
            Rectangle {
                width: parent.width * track.visualPosition
                height: parent.height
                radius: parent.radius
                color: "white"
            }
        }
    }

    component Transport: UI.Pill {
        symbol: true
        filled: true
        flat: true
        pixels: root.compact ? 19 : root.expanded ? 27 : 23
        implicitHeight: root.compact ? 32 : root.expanded ? 42 : 36
        foreground: "white"
        Layout.fillWidth: true
    }

    component Timestamp: UI.UiLabel {
        font.pixelSize: UI.Design.bodySize - 4
        font.features: ({"tnum": 1})
        color: "#cfffffff"
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.cardBg

        Image {
            id: cover
            anchors.fill: parent
            property string failedCover: ""
            source: !root.visible ? "" : root.browserCover && root.browserCover !== failedCover
                ? root.browserCover : root.displayArtUrl
            onStatusChanged: {
                if (status === Image.Error && source.toString() === root.browserCover)
                    failedCover = root.browserCover;
            }
            readonly property int resolution: Math.max(root.width, root.height) > 320 ? 1024 : 640
            sourceSize: Qt.size(resolution, resolution)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            mipmap: true
        }

        // Keep the artwork clear above the title and darken only the control area.
        Rectangle {
            anchors.fill: parent
            id: overlay
            readonly property color shade: Qt.tint("#100f13", Qt.alpha(root.accent, 0.16))
            readonly property real edge: Math.max(0, details.y / root.height)
            gradient: Gradient {
                GradientStop { position: Math.max(0, overlay.edge - 0.14); color: "transparent" }
                GradientStop { position: overlay.edge; color: Qt.alpha(overlay.shade, 0.44) }
                GradientStop { position: 1; color: Qt.alpha(overlay.shade, 0.84) }
            }
        }

        UI.Glyph {
            visible: cover.status !== Image.Ready && (root.wideMode || details.y > 56)
            x: ((root.wideMode ? details.x : root.width) - width) / 2
            y: ((root.wideMode ? root.height : details.y) - height) / 2
            size: Math.min(80, Math.round((root.wideMode ? details.x : details.y) * 0.55))
            text: root.getSourceGlyph()
            filled: true
            color: root.accent
        }
    }

    Column {
        id: details
        visible: !root.chooser
        anchors.right: parent.right
        anchors.rightMargin: root.inset
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.inset
        width: root.wideMode ? Math.round(root.width * 0.53) : root.width - 2 * root.inset
        spacing: root.expanded ? 6 : 2

        AbstractButton {
            id: metadata
            width: parent.width
            padding: 0
            hoverEnabled: true
            enabled: !!root.player
            Accessible.name: root.displayTitle + " · Media players"
            onClicked: root.chooser = "players"
            HoverHandler {
                enabled: metadata.enabled
                cursorShape: Qt.PointingHandCursor
            }
            contentItem: Column {
                spacing: 1
                UI.UiLabel {
                    width: parent.width
                    text: root.displayTitle
                    font.weight: Font.Bold
                    font.pixelSize: UI.Design.bodySize + (root.compact ? 0 : root.expanded ? 3 : 1)
                    color: metadata.hovered || metadata.visualFocus ? root.accent : "white"
                    maximumLineCount: root.expanded ? 2 : 1
                    wrapMode: Text.Wrap
                }
                UI.UiLabel {
                    width: parent.width
                    text: root.displayArtist
                    font.pixelSize: UI.Design.bodySize - (root.compact ? 3 : 2)
                    color: "#cfffffff"
                }
            }
        }

        Column {
            width: parent.width
            Track {
                id: seek
                width: parent.width
                thickness: root.expanded ? 6 : 4
                enabled: !!root.player?.canSeek && root.displayLength > 0
                Accessible.name: "Playback position"
                to: root.displayLength || 1
                value: root.displayLength > 0 ? root.displayPosition : 0
                onPressedChanged: if (!pressed && enabled && root.player?.canSeek)
                    root.player.position = value
                onMoved: if (!pressed && enabled) root.player.position = value
            }
            RowLayout {
                width: parent.width
                Timestamp {
                    Layout.fillWidth: true
                    text: root.displayLength > 0 ? root.formatDuration(seek.value) : "--:--"
                }
                Timestamp {
                    text: root.displayLength > 0 ? "−" + root.formatDuration(root.displayLength - seek.value) : "--:--"
                }
            }
        }

        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, 194)
            spacing: 3
            Transport {
                text: Icons.rewind
                hint: "Previous track"
                enabled: !!root.player?.canGoPrevious
                onClicked: root.player.previous()
            }
            Transport {
                text: root.isPlaying ? Icons.pause : Icons.play
                hint: root.isPlaying ? "Pause" : "Play"
                pixels: root.compact ? 23 : root.expanded ? 32 : 27
                enabled: !!root.player?.canTogglePlaying
                onClicked: root.player.togglePlaying()
            }
            Transport {
                text: Icons.forward
                hint: "Next track"
                enabled: !!root.player?.canGoNext
                onClicked: root.player.next()
            }
        }

        RowLayout {
            width: parent.width
            visible: root.expanded
            spacing: 5
            UI.Pill {
                symbol: true
                flat: true
                filled: true
                implicitHeight: 26
                pixels: 13
                foreground: "#cfffffff"
                text: Audio.muted ? Icons.speakerSlash : Icons.speakerLow
                hint: Audio.muted ? "Unmute" : "Mute"
                enabled: !!Audio.sink
                onClicked: Audio.toggleMute()
            }
            Track {
                Layout.fillWidth: true
                enabled: !!Audio.sink
                Accessible.name: "Volume"
                value: Math.min(1, Audio.volume)
                opacity: Audio.muted ? 0.45 : 1
                onMoved: Audio.setVolume(value)
            }
            UI.Glyph {
                text: Icons.speakerHigh
                size: 13
                filled: true
                color: "#cfffffff"
            }
        }
        UI.Pill {
            visible: root.expanded
            width: Math.min(parent.width, implicitWidth)
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: 24
            flat: true
            glyph: Icons.laptop
            text: Audio.sink ? Audio.friendlyDeviceName(Audio.sink) : "No audio output"
            hint: "Audio output · " + text
            pixels: UI.Design.bodySize - 3
            foreground: "#cfffffff"
            enabled: Audio.outputDevices.length > 0
            onClicked: root.chooser = "outputs"
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !!root.chooser
        radius: root.cornerRadius
        color: root.cardBg
        RowLayout {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.inset
            UI.UiLabel {
                Layout.fillWidth: true
                text: options.outputs ? "Audio output" : "Players"
                font.weight: Font.Bold
            }
            UI.Pill {
                implicitHeight: 26
                symbol: true
                text: Icons.cancel
                hint: "Back to playback"
                onClicked: root.chooser = ""
            }
        }
        ListView {
            id: options
            readonly property bool outputs: root.chooser === "outputs"
            anchors.top: header.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.inset
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: !visible ? null : outputs ? Audio.outputDevices : MprisController.filteredPlayers
            delegate: UI.Pill {
                required property var modelData
                width: options.width
                text: options.outputs ? Audio.friendlyDeviceName(modelData) : modelData.identity
                selected: modelData === (options.outputs ? Audio.sink : root.player)
                flat: true
                tint: root.accent
                onClicked: {
                    if (options.outputs) Audio.setDefaultSink(modelData);
                    else MprisController.setActivePlayer(modelData);
                    root.chooser = "";
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: "transparent"
        border.width: root.isResizing || root.isSelected ? 2 : 1
        border.color: root.isResizing || root.isSelected ? Colors.primary
            : Qt.alpha("white", root.isHovered && !root.locked ? 0.24 : 0.08)
    }
}

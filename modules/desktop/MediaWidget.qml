pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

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
    cornerRadius: 20

    readonly property bool wideMode: width > height * 1.45
    readonly property var player: MprisController.activePlayer
    readonly property bool isPlaying: player?.playbackState === MprisPlaybackState.Playing

    property string lastTitle: ""
    property string lastArtist: ""
    property string lastAlbum: ""
    property string lastArtUrl: ""
    property string lastSourceArtUrl: ""
    property string lastPlayerName: ""
    property real lastPosition: 0
    property real lastLength: 0

    readonly property string displayTitle: (player && player.trackTitle) ? player.trackTitle : (lastTitle || "Nothing Playing")
    readonly property string displayArtist: (player && player.trackArtist) ? player.trackArtist : (lastArtist || "No media active")
    readonly property string displayArtUrl: (player && player.trackArtUrl) ? player.trackArtUrl : lastArtUrl
    readonly property string displayPlayerName: (player && player.identity) ? player.identity : (lastPlayerName || "Media")
    readonly property real displayLength: (player && player.length > 0) ? player.length : lastLength
    readonly property real displayPosition: (player && player.length > 0) ? player.position : lastPosition
    readonly property real progressRatio: displayLength > 0 ? Math.max(0, Math.min(1, displayPosition / displayLength)) : 0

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
        if (!url || url.length === 0) return;
        const localPath = url.startsWith("file://") ? decodeURIComponent(url.slice(7)) : (url.startsWith("/") ? url : "");
        if (localPath.length > 0) {
            artCacheProc.command = [
                "sh", "-c",
                "mkdir -p \"$(dirname '" + cachedArtPath + "')\" && cp -f '" + localPath.replace(/'/g, "'\\''") + "' '" + cachedArtPath + "'"
            ];
            artCacheProc.running = true;
        } else if (url.startsWith("http://") || url.startsWith("https://")) {
            artCacheProc.command = [
                "sh", "-c",
                "mkdir -p \"$(dirname '" + cachedArtPath + "')\" && curl -fsSL --max-time 5 -o '" + cachedArtPath + "' '" + url.replace(/'/g, "'\\''") + "'"
            ];
            artCacheProc.running = true;
        }
    }

    function snapshotCurrentMedia() {
        if (!player || !player.trackTitle) return;
        const sameTrack = (lastTitle === (player.trackTitle || ""));
        lastTitle = player.trackTitle || "";
        lastArtist = player.trackArtist || "";
        lastAlbum = player.trackAlbum || "";
        lastPlayerName = player.identity || "";

        const incomingArt = player.trackArtUrl || "";
        if (incomingArt.length > 0) {
            if (incomingArt !== lastSourceArtUrl || lastArtUrl.length === 0) {
                lastSourceArtUrl = incomingArt;
                if (!lastArtUrl) lastArtUrl = incomingArt;
                cacheArtwork(incomingArt);
            }
        } else if (!sameTrack) {
            lastSourceArtUrl = "";
            lastArtUrl = "";
        }

        if (player.length > 0) {
            lastLength = player.length;
            lastPosition = player.position || 0;
        }
        saveLastMedia();
    }

    function saveLastMedia() {
        const json = JSON.stringify({
            title: lastTitle,
            artist: lastArtist,
            album: lastAlbum,
            artUrl: lastArtUrl,
            playerName: lastPlayerName,
            position: lastPosition,
            length: lastLength
        });
        saveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname '" + cachePath + "')\" && printf '%s' '" + json.replace(/'/g, "'\\''") + "' > '" + cachePath + "'"
        ];
        saveProc.running = true;
    }

    Process { id: saveProc; running: false; command: [] }

    Process {
        id: artCacheProc
        running: false
        command: []
        onExited: exitCode => {
            if (exitCode === 0) {
                // reset briefly so Image reloads updated cached file
                root.lastArtUrl = "";
                root.lastArtUrl = "file://" + root.cachedArtPath;
                root.saveLastMedia();
            }
        }
    }

    Process {
        id: loadProc
        running: false
        command: ["cat", root.cachePath]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim().length > 0) {
                    try {
                        const obj = JSON.parse(text);
                        if (obj.title) root.lastTitle = obj.title;
                        if (obj.artist) root.lastArtist = obj.artist;
                        if (obj.album) root.lastAlbum = obj.album;
                        if (obj.artUrl) root.lastArtUrl = obj.artUrl;
                        if (obj.playerName) root.lastPlayerName = obj.playerName;
                        if (typeof obj.position === "number") root.lastPosition = obj.position;
                        if (typeof obj.length === "number") root.lastLength = obj.length;
                    } catch (e) {}
                }
            }
        }
    }

    Component.onCompleted: {
        loadProc.running = true;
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

    ClippingRectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: "#0c0c11"

        // subtle ambient tint from album art
        Image {
            id: ambientArt
            anchors.fill: parent
            source: root.displayArtUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            mipmap: true
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: ambientArt
            blurEnabled: true
            blurMax: 48
            blur: 0.9
            opacity: root.displayArtUrl !== "" ? 0.20 : 0.0
        }

        // subtle top-left accent glow when no artwork
        Rectangle {
            visible: root.displayArtUrl === ""
            width: parent.width * 0.9
            height: width
            radius: width / 2
            x: -width * 0.35
            y: -height * 0.35
            color: Colors.primary
            opacity: root.isPlaying ? 0.12 : 0.05
        }

        GridLayout {
            anchors.fill: parent
            anchors.margins: 16
            columns: root.wideMode ? 2 : 1
            rows: root.wideMode ? 1 : 2
            columnSpacing: 14
            rowSpacing: 10

            // artwork + equalizer header
            Item {
                Layout.fillWidth: !root.wideMode
                Layout.fillHeight: root.wideMode
                Layout.preferredWidth: root.wideMode ? Math.max(72, root.height - 32) : parent.width
                Layout.preferredHeight: root.wideMode ? (root.height - 32) : Math.max(50, Math.min(72, Math.round(root.height * 0.32)))

                Item {
                    id: artBox
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(parent.height, parent.width)
                    height: width

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: root.wideMode ? 14 : 12
                        color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.12)

                        Image {
                            id: coverArt
                            anchors.fill: parent
                            source: root.displayArtUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            mipmap: true
                        }

                        // clean vinyl disc fallback when track has no cover art
                        Item {
                            anchors.fill: parent
                            visible: root.displayArtUrl === "" || coverArt.status === Image.Error

                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.66
                                height: width
                                radius: width / 2
                                color: "transparent"
                                border.width: 2
                                border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, root.isPlaying ? 0.6 : 0.3)
                            }

                            Text {
                                anchors.centerIn: parent
                                text: root.getSourceGlyph()
                                font.family: Icons.fontFill
                                font.pixelSize: Math.round(parent.width * 0.36)
                                color: root.isPlaying ? Colors.primary : Colors.overBackground
                                opacity: root.isPlaying ? 1.0 : 0.75
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: root.wideMode ? 14 : 12
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(255, 255, 255, 0.1)
                    }
                }
            }

            // metadata + progress
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 4

                Item { Layout.fillHeight: true }

                Text {
                    text: root.displayTitle
                    font.family: Styling.defaultFont
                    font.pixelSize: Math.max(13, Math.min(16, Math.round(root.height * 0.072)))
                    font.weight: Font.Bold
                    color: Colors.overBackground
                    elide: Text.ElideRight
                    maximumLineCount: root.height < 180 ? 1 : 2
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                Text {
                    text: root.displayArtist
                    font.family: Styling.defaultFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: Colors.outline
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                // progress bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    height: 3
                    radius: 1.5
                    color: Qt.rgba(255, 255, 255, 0.10)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.round(parent.width * root.progressRatio)
                        radius: 1.5
                        color: root.isPlaying ? Colors.primary : Colors.overBackground
                        opacity: root.isPlaying ? 1.0 : 0.45

                        Behavior on width {
                            enabled: Config.animDuration > 0
                            NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: root.displayLength > 0 ? root.formatDuration(root.displayPosition) : "--:--"
                        font.family: Styling.defaultFont
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: Colors.outline
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: root.displayLength > 0 ? root.formatDuration(root.displayLength) : "--:--"
                        font.family: Styling.defaultFont
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: Colors.outline
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: "transparent"
        border.width: (root.isResizing || root.isSelected) ? 2 : 1
        border.color: (root.isResizing || root.isSelected) ? Colors.primary : (root.isHovered && !root.locked ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.08))
    }
}

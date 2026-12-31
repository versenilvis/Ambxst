import QtQuick
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import qs.modules.widgets.dashboard.widgets
import qs.modules.theme
import qs.modules.services
import qs.modules.components
import qs.modules.bar.workspaces
import qs.config
import "media_detector.js" as MediaDetector

Item {
    id: notchMediaView

    property bool dashboardMode: false
    visible: dashboardMode || Visibilities.currentActiveModule === ""

    property var player: MprisController.activePlayer
    property bool expandedState: false

    property bool isPlaying: player?.playbackState === MprisPlaybackState.Playing

    readonly property var detectedInfo: MediaDetector.detectMedia(player, HyprlandData.windowList)
    readonly property bool hasValidPlayer: player !== null && detectedInfo.title !== "Unknown Track" && detectedInfo.title !== "Unknown" && detectedInfo.title !== ""

    readonly property string browserCover: BrowserArtwork.forPlayer(player)
    property string failedCover: ""
    readonly property string mediaArtUrl: {
        if (browserCover && browserCover !== failedCover) return browserCover;
        let domain = detectedInfo.domain;
        if (domain === "x.com") {
            let clipThumb = getClipboardTweetThumbnail(player);
            if (clipThumb !== "") return clipThumb;
            return "https://www.google.com/s2/favicons?domain=x.com&sz=128";
        }
        if (domain !== "" && domain !== "youtube.com" && domain !== "soundcloud.com" && domain !== "spotify.com") {
            return "https://www.google.com/s2/favicons?domain=" + encodeURIComponent(domain) + "&sz=128";
        }
        if (player?.trackArtUrl && player.trackArtUrl !== "") {
            return player.trackArtUrl;
        }
        if (domain && domain !== "") {
            return "https://www.google.com/s2/favicons?domain=" + encodeURIComponent(domain) + "&sz=128";
        }
        return "";
    }

    function getPlayerIcon(player) {
        if (!player) return Icons.player;
        const dbusName = (player.dbusName || "").toLowerCase();
        const desktopEntry = (player.desktopEntry || "").toLowerCase();
        const identity = (player.identity || "").toLowerCase();

        let domain = detectedInfo?.domain || "";
        let artist = ((detectedInfo?.artist || "") + " " + (player.trackArtist || "")).toLowerCase();
        let title = ((detectedInfo?.title || "") + " " + (player.trackTitle || "")).toLowerCase();
        let art = (player.trackArtUrl || "").toLowerCase();

        if (domain === "youtube.com" || artist.includes("vevo") || title.includes("vevo") || artist.includes("youtube") || title.includes("youtube") || identity.includes("youtube") || art.includes("ytimg") || art.includes("youtube.com"))
            return Icons.youtube;
        if (domain === "spotify.com" || dbusName.includes("spotify") || desktopEntry.includes("spotify") || identity.includes("spotify"))
            return Icons.spotify;

        if (dbusName.includes("chromium") || dbusName.includes("chrome") || desktopEntry.includes("chromium") || desktopEntry.includes("chrome"))
            return Icons.chromium;
        if (dbusName.includes("firefox") || desktopEntry.includes("firefox"))
            return Icons.firefox;
        if (dbusName.includes("telegram") || desktopEntry.includes("telegram") || identity.includes("telegram"))
            return Icons.telegram;
            
        return Icons.player;
    }
    
    // cross-reference clipboard cache to extract tweet video thumbnail if link was copied
    function getClipboardTweetThumbnail(player) {
        if (!player) return "";
        let title = (player.trackTitle || "").toLowerCase();
        if (!title.includes("on x") && !title.includes(" / x") && !title.includes("twitter")) {
            return "";
        }
        
        // clean player title for easier matching
        let cleanPlayerTitle = title
            .replace(/\b(on x|\/ x|twitter)\b/g, "")
            .replace(/https?:\/\/\S+/g, "")
            .replace(/[^a-z0-9]/g, "")
            .trim();
            
        if (cleanPlayerTitle === "") return "";
        
        for (let i = 0; i < ClipboardService.items.length; i++) {
            let item = ClipboardService.items[i];
            if (item.isFile || item.isImage) continue;
            
            let content = item.preview || "";
            if (content.includes("twitter.com") || content.includes("x.com")) {
                let cachedRaw = ClipboardService.linkPreviewCache[item.id];
                if (cachedRaw) {
                    try {
                        let meta = typeof cachedRaw === "string" ? JSON.parse(cachedRaw) : cachedRaw;
                        let tweetText = (meta.title || "").toLowerCase();
                        let cleanTweetText = tweetText
                            .replace(/https?:\/\/\S+/g, "")
                            .replace(/[^a-z0-9]/g, "")
                            .trim();
                            
                        if (cleanTweetText !== "" && (cleanPlayerTitle.includes(cleanTweetText) || cleanTweetText.includes(cleanPlayerTitle))) {
                            if (meta.image) return meta.image;
                        }
                    } catch(e) {}
                }
            }
        }
        return "";
    }
    
    // Target dimensions
    readonly property real collapsedWidth: Config.notchTheme === "island" ? 200 : 230
    readonly property real collapsedHeight: Config.notchTheme === "island" ? 36 : 40
    readonly property real expandedWidth: Math.min(378, Screen.width - 80)
    readonly property real expandedHeight: Math.max(200, Styling.fontSize(0) * 12 + 16)

    implicitWidth: expandedState && hasValidPlayer ? expandedWidth
        : hasValidPlayer ? collapsedWidth : (Config.notchTheme === "island" ? 180 : 200)
    implicitHeight: expandedState && hasValidPlayer ? expandedHeight : collapsedHeight

    // Only a media hover should morph the artwork. Other panels also resize the notch.
    property bool trackingPreview: false
    onExpandedStateChanged: if (expandedState && !dashboardMode) trackingPreview = true
    onHeightChanged: if (!expandedState && height <= collapsedHeight + 4) trackingPreview = false
    onVisibleChanged: if (!visible) trackingPreview = false
    readonly property real expansion: dashboardMode ? 1 : !trackingPreview ? 0
        : Math.max(0, Math.min(1, (height - collapsedHeight - 4) / (expandedHeight - collapsedHeight - 4)))

    AppleNowPlayingTab {
        media: notchMediaView
        anchors.fill: parent
        anchors.margins: notchMediaView.dashboardMode ? 0 : 8
        visible: notchMediaView.hasValidPlayer
        enabled: notchMediaView.expandedState
    }
}

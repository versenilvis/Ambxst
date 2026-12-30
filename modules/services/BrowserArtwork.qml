pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || ""
    property var covers: []

    FileView {
        path: root.runtime ? root.runtime + "/ambxst-artwork.json" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: root.covers = []
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.covers = Array.isArray(data) ? data : [];
            } catch (error) {
                root.covers = [];
                console.warn("BrowserArtwork: invalid cover index", error);
            }
        }
    }

    function normalize(value: string): string {
        return value.trim().toLowerCase().replace(/\s+/g, " ");
    }

    function forPlayer(player: var): string {
        return forTrack(player?.dbusName || "", player?.trackTitle || "", player?.trackArtist || "");
    }

    function forTrack(browser: string, track: string, performer: string): string {
        if (!track || !/chromium|chrome|ardia|brave|helium|microsoftedge/i.test(browser))
            return "";
        const title = normalize(track);
        const artist = normalize(performer);
        for (const item of covers) {
            if (!/^ambxst-cover-[0-9a-f]{32}\.jpg$/.test(item?.file) || !Array.isArray(item.titles))
                continue;
            if (artist && item.artist && normalize(item.artist) !== artist)
                continue;
            if (item.titles.some(t => typeof t === "string" && normalize(t) === title))
                return "file://" + runtime + "/" + item.file;
        }
        return "";
    }
}

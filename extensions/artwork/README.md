# Ambxst Artwork

Chromium Manifest V3 companion for the desktop Media widget on Linux.

1. Run `./extensions/artwork/install.sh` from the repository. The default browser is Ardia.
   For another Chromium browser, pass its **user data directory**, for example
   `./extensions/artwork/install.sh "$HOME/.config/BraveSoftware/Brave-Browser"`.
2. Open `chrome://extensions`, turn on Developer mode, choose **Load unpacked** and
   select this directory. Keep it in place. The extension ID is
   `llapkgagjliiejdjleajklppdldkaogg`.
3. Reload open media pages and play a video. Run
   `file "$XDG_RUNTIME_DIR"/ambxst-cover-*.jpg` to check the received resolutions.
   After changing the extension, reload it on the extensions page and refresh media tabs.

The content script runs on HTTP(S) pages and their embedded players, outside incognito.
Playback, title and poster changes trigger artwork selection. Sources include YouTube's
large thumbnail, Media Session artwork, video posters and social preview images.
If these fail, it tries a still from a readable video element, including Media Source
and HLS playback. It skips MediaStream sources and does not read frames from encrypted
media. CORS, missing metadata, site restrictions and low-resolution sources can limit
results. No playlist parsing or video downloading is required.

Image requests use anonymous CORS. Only JPEG data, title candidates and the artist are
sent to the local native host. The four most recent entries live in the user runtime
directory. The widget matches Chromium MPRIS titles and checks the artist if available.
Identical titles without artist metadata can be ambiguous. A mismatch or unreadable
cover falls back to normal MPRIS artwork. No extension is needed for native apps.

To uninstall, remove the extension in the browser, then remove
`NativeMessagingHosts/org.ambxst.artwork.json` from the selected browser directory.
Remove `~/.local/lib/ambxst/ambxst-artwork` when no browser uses it.

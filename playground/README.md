# Design Playground

From the repository root, run `qs -p playground/shell.qml`. This standalone
window uses SF Pro and Phosphor (Bold and Fill). Escape closes it.

The shared QML comes from [modules/design](../modules/design) through the
`design` symlink. See [DESIGN.md](../DESIGN.md) for usage and validation.

- Super menu opens on Clipboard. Try search, filters, arrow keys, pinning and
  the Apps and Settings tabs. Changes stay in memory. App icons come from
  the local icon theme. No real clipboard entries are read or changed.
- Compare Focus, Journal and Orbit. Choose highlights a direction locally.
- Activities shows live activity mockups in color. Click the recording title or preview to fold it,
  and the compact pill to expand it. All controls are simulated. The demo
  never accesses the microphone or camera. Set AMBXST_REDUCE_MOTION=1
  to disable the expansion spring and moving tab highlight.
- Switch to Calendar & Media to compare the original layouts. Mono is
  optional. Color reveals the accent swatches in multi-column layouts and
  restores the individual colors.
- Switch Event / Note, edit the sample text, step the time by 15 minutes
  and cycle the reminder. Save marks the current draft for this preview.
- Play, pause, skip or scrub a simulated track. No audio is played.

All state resets on exit. The preview has no connection to desktop services.
The examples use a fixed palette and type scale to keep comparisons repeatable.

Run the interaction tests with Qt 6 on Arch Linux:

```sh
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input playground/tests
```

Run `qs -p playground/Notifications.qml` to compare sample Telegram and Codex banners.
Hover or Tab into the banner to expand it. Click or drag up to hide the sample.
Replay restores it. Escape exits the preview.

Run `/usr/lib/qt6/bin/qml playground/NotchMotion.qml` for the isolated media motion study.
Click or press Space to reverse both transitions. Escape collapses them.
A approximates the current geometry and crossfade at 300 ms. B keeps one cover and
drives layout from a spring. The controls are illustrations. No player is connected.

# Design Playground

From the repository root, run `qs -p playground/shell.qml`. This standalone
window uses Inter and Phosphor (Bold and Fill). Escape closes it.

- Compare Focus, Journal and Orbit. Choose highlights a direction locally.
- Use the top swatches to compare layouts with the same accent. Original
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

# Ambxst interface guide

Use this guide for new UI and for the controls a task already touches. Preserve existing
layouts, shortcuts and behavior outside that scope. A playground variant is a proposal
until the user chooses it for the desktop.

## Visual references

| Reference | Keep | Where to apply it |
| --- | --- | --- |
| [Pomodoro](modules/notch/PomodoroPanel.qml) | Quiet header, prominent value, tactile ruler, one main action | Timers and focused tasks |
| [Calendar](modules/bar/clock/CalendarCard.qml) | Clear date hierarchy, compact two-column layout, color keyed to events | Calendar overview and dense panels |
| [Batteries](modules/desktop/BatteryWidget.qml) | Thin rings, custom device art, muted unavailable slots, details on hover | Device status and progress |
| [Super menu preview](playground/CommandMenu.qml) | Stable search, category selection, results and detail | Prototype for Apps, Clipboard and Settings |

The calendar reference is the overview. The note editor and media layouts are still
being explored. Keep the original 440 × 248 calendar footprint. Switch content in place.

## Visual decisions

- Use solid, quiet surfaces. Avoid Liquid Glass, blur, decorative gradients and repeated
  nested cards. Group related controls using proximity and alignment first.
- Use color to show purpose or state. Keep one primary accent per task. Use a second
  color when the data requires it, such as low battery. Pair color with text, an icon or
  a shape. Monochrome is a comparison mode.
- Give one value or title visual priority. Use medium body text, semibold controls and
  tabular digits for changing values. Respect the configured font and its size. The
  isolated playground uses SF Pro when installed. Do not bundle proprietary fonts.
- Keep the location of primary actions stable. Reserve pills for short actions or
  selection. Use quiet glyph buttons for secondary transport and toolbar actions.
- Keep custom icons, app logos and album art. Use the existing Phosphor family for
  missing symbols. Avoid substituting a generic glyph for a working custom asset.

## Building a view

Use `import qs.modules.design as UI` in the desktop shell. The standalone playground
uses `import "design"` through a symlink to the same directory. Keep the module free of
desktop services. The host supplies data, owns selection and handles commands.

| Type | Contract |
| --- | --- |
| `Design` | Reactive typography, ink, accent, surface, radius, spacing and duration defaults. The desktop binds them in [shell.qml](shell.qml). |
| `Surface` | Panel background. Set `inset` for a distinct secondary region. |
| `UiLabel` | Plain text with elision. Give long labels a width. |
| `Glyph` | Pass a symbol as `text`. The custom SVG wins when available. Set `custom` to an asset stem for an explicit override. |
| `Pill` | Text action with optional `glyph`. For icon only, set `symbol: true`, provide the glyph in `text` and give it a human-readable `hint`. |
| `Segments` | Bind `labels` and `current`, optionally `icons`. Handle `chosen(index)` in the owner. |
| `SearchField` | Bind `placeholder`, observe `text`, handle `step(direction)` and `accepted()`. Clear returns focus to the editor. |
| `ResultRow` | Pass `text`, `detail`, `current` and optional `logo`, `glyph`, `swatch` or `pinned`. Map service data at the call site. |
| `MenuWheel` | Attach to a menu Flickable via `view`. Accelerates mouse wheel steps while preserving pixel scrolling. |
| `RulerSlider` | Bind `value` and `to`, set an accessible name, and use `preview` (a fraction) while `previewing`. Commit seeks on release and volume changes on move. |
| `ProgressRing` | Pass a fraction from 0 to 1 and `tint`. Keep unknown progress on a separate indeterminate track. |

Example inside a panel with a local selection property:

```qml
UI.Segments {
    labels: [qsTr("Event"), qsTr("Note")]
    current: panel.page
    onChosen: index => panel.page = index
}
```

Check [modules/components](modules/components) before adding another primitive. Keep
`NotchAction` for notch-specific hints and interactions. Add reusable behavior to
[modules/design](modules/design) and register the type in its `qmldir` for Qt tools.
Keep domain-specific arrangements beside their feature. For example, battery slots
and hydration both compose rings. They own different data and interactions.

### Icons

[Symbols.js](modules/design/Symbols.js) holds the symbol codes shared with
[Icons.qml](modules/theme/Icons.qml). Use `Icons` in existing desktop views. Inside the
shared library use `import "Symbols.js" as Symbols`. Register a default custom SVG in
`Symbols.artwork` by its file stem from [Streamline](assets/icons/streamline). Preserve
context-specific art such as `BatteryGlyph` and the microphone mute slash. Keep logos
in the app icon resolver so missing assets can fall back without a checkerboard.

### Interaction and motion

- Give press feedback immediately. Commit a click on release. Let a drag track the
  pointer directly. Reversing a transition should continue from its current position.
- Move the selection highlight within a stable track. Keep text and art undistorted.
  Use the [Glisse sidebar](https://glisse.kelvinzhang.com/docs/components/sidebar)
  for grouping and interaction ideas. Use opaque backgrounds here.
- Use `Design.feedbackMs` for hover and `Design.slideMs` for selection changes.
  Honor zero duration and stop work when hidden. Avoid continuous idle animation.
- Use controls with keyboard focus, accessible names and a visible focus state.
  Avoid changing selection on incidental hover. Keep focus and pointer events inside
  an open overlay. Escape closes the deepest layer first.
- The Super menu and the notch shelf have separate owners. Preserve the clipboard
  history, pin and zoom behavior, IME input and shortcuts when migrating a real view.

## Review

Run the [playground](playground/README.md) and the commands below from the project root.
Check narrow and wide windows, a long title, missing art, hover, rapid reversals, keyboard
navigation and reduced motion. Validate real service behavior separately from previews.

```sh
/usr/lib/qt6/bin/qmllint -i modules/design/qmldir modules/design/*.qml playground/*.qml playground/tests/*.qml
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input playground/tests
AMBXST_REDUCE_MOTION=1 qs -p playground/shell.qml
```

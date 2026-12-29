<!-- <p align="center">
<img src="./assets/ambxst/ambxst-banner.png" alt="Ambxst Logo" style="width: 60%;" align="center" />
  <br>
An <i><b>Ax</b>tremely</i> customizable shell.
</p> -->




<h2><sub><img src="https://raw.githubusercontent.com/Tarikul-Islam-Anik/Animated-Fluent-Emojis/master/Emojis/Objects/Camera%20with%20Flash.png" alt="Camera with Flash" width="32" height="32" /></sub> Screenshots</h2>

<div align="center">
  <img width="100%" alt="image" src="https://github.com/user-attachments/assets/12ed750b-8756-450f-b1c6-88379e6bef48" />

  <br /><br />

  <img width="32%" alt="image" src="https://github.com/user-attachments/assets/e78a7c4e-bb9a-4d2d-8fc7-38a570013e69" />
  <img width="32%" alt="image" src="https://github.com/user-attachments/assets/72cf676c-f16f-41c2-9a64-972463475e0a" />
  <img width="32%" alt="image" src="https://github.com/user-attachments/assets/cd18b438-b5a4-4e29-b551-0e76412ebc54" />
</div>

---

<h2><sub><img src="https://raw.githubusercontent.com/Tarikul-Islam-Anik/Animated-Fluent-Emojis/master/Emojis/Objects/Package.png" alt="Package" width="32" height="32" /></sub> Installation</h2>

### Quick Install

Run the automated installer:

```bash
git clone https://github.com/versenilvis/Ambxst.git ~/.config/Ambxst
cd ~/.config/Ambxst
./install.sh
```

Or run directly via curl:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/versenilvis/Ambxst/main/install.sh)
```

### What does the installer do?

1. Detects your distribution (Arch, Fedora, Debian/Ubuntu, openSUSE, NixOS).
2. Installs required system tools and libraries (Hyprland, QuickShell, Rust/Cargo, pamixer, cliphist, hyprpicker, hypridle, hyprlock, grimblast).
3. Builds the Rust daemon, screenshot helper and shell services worker from `ambxst-daemon/`.
4. Creates executable symlinks for `ambxst` in `~/.local/bin` and `/usr/local/bin`.
5. Prepares configuration directories in `~/.config/Ambxst`.

### Requirements

* [QuickShell](https://github.com/quickshell-mirror/quickshell)
* [Hyprland](https://hyprland.org)
* [Rust & Cargo](https://www.rust-lang.org/) (for compiling `ambxst-daemon`)
* libical with development files for the calendar backend
* Fonts: `Inter`, `JetBrainsMono Nerd Font`

The QML services share a private JSON pipe to `ambxst-services` for shell state, notification history, calendar events, agent status and downloads. See the [backend benchmarks](docs/backend-benchmarks.md) for the comparison and reproduction steps.

---

<h2><sub><img src="https://raw.githubusercontent.com/Tarikul-Islam-Anik/Telegram-Animated-Emojis/main/Objects/Keyboard.webp" alt="Keyboard" width="32" height="32" /></sub> Keybindings & Shortcuts</h2>

### Calendar

Open the clock and select a day or use **+** for today. Write a note, switch to
**Event** to schedule an appointment or use the down arrow to import an
`.ics` file (up to 10 MB). Import copies events locally and updates matching UIDs
when you import again. It requires libical.

Both reminders start off, even if the file contains alarms. Choose a fixed local
time on the event date, a lead time of 1–1440 minutes, or both. Each reminder
can apply to all events with the same title, ignoring case and extra spaces.
Use **Repeat weekly** to create a recurring event. Ambxst must be running when
a reminder is due.

### Ambxst Shell Shortcuts

Configurable via `~/.config/Ambxst/binds.json` or through the Ambxst settings UI.

| Shortcut | Module | Description |
|---|---|---|
| `Super` (tap) | Command Palette / Launcher | Open app launcher and command palette |
| `Super + V` | Clipboard Manager | Open clipboard history with instant search |
| `Super + .` | Emoji Picker | Open emoji picker and copy directly |
| `Super + N` | Quick Notes | Open scratchpad and markdown notes |
| `Super + ,` | Wallpaper Selector | Browse and switch desktop wallpapers |
| `Super + Shift + C` | Settings Panel | Open Ambxst shell settings |
| `Super + Shift + A` | Google Lens | Visual search on screen crop |
| `Super + Shift + R` | Screen Recorder | Record screen region with audio toggle |
| `Super + Escape` | Power Menu | Lock, reboot, suspend, or shutdown |
| `Ctrl + Escape` | Pin Top Bar | Toggle top bar pin / auto-hide mode |
| `Alt + Tab` | Window Overview | Workspace window overview switcher |
| `Super + Alt + B` | Reload Shell | Reload Ambxst UI and restart daemon |
| `Super + Ctrl + Alt + B` | Quit Shell | Terminate Ambxst session |

### Hyprland Integration (`hyprland.lua`)

Default bindings configured in `hyprland.lua`:

| Shortcut | Action | Description |
|---|---|---|
| `Super + T` | Terminal | Launch ghostty terminal |
| `Super + B` | Browser | Launch browser |
| `Super + F` | File Manager | Launch strata file manager |
| `Super + C` | Code Editor | Launch Antigravity editor |
| `Super + Space` | Vicinae | Toggle Vicinae launcher |
| `Super + Q` | Close Window | Close current focused window |
| `Super + W` | Toggle Float | Center and float window at 70%x75% |
| `Super + M` | Exit | Exit Hyprland session |
| `Super + E` | Notifications | Toggle Ambxst notification center |
| `Super + P` | Color Picker | Hyprpicker copy hex color code |
| `Super + L` | Lock Screen | Lock session via hyprlock |
| `Super + S` | Screenshot Tool | Ambxst interactive area capture |
| `Print` | Full Screenshot | Save and copy fullscreen via grimblast |
| `Super + Print` | Active Screenshot | Save and copy active window via grimblast |
| `Super + 1..0` | Switch Workspace | Switch to workspace 1 to 10 |
| `Super + Shift + 1..0` | Move Workspace | Move focused window to workspace 1 to 10 |
| `Super + Scroll` | Cycle Workspaces | Cycle through workspaces |
| `Super + Mouse Left` | Move Window | Drag floating window |
| `Super + Mouse Right` | Resize Window | Resize window |
| `Super + Shift + Arrows`| Resize Step | Precise window resizing |

### Optional locked startup (Hyprland + SDDM)

This is a session lock, not a display-manager login. With SDDM autologin, your
programs can run behind the lock. Keep the usual `ambxst` autostart in Hyprland.

1. Check that `Hyprland --help` lists `--locked-cmd` and `ambxst` is on the
   session PATH. Save your work, run `ambxst startup-lock` and verify you can
   unlock with your password before changing the session.
2. From the checkout, install the additional session:
   `sudo install -Dm644 scripts/ambxst-locked.desktop /usr/local/share/wayland-sessions/ambxst-locked.desktop`.
3. Log out and select **Hyprland (Ambxst Startup Lock)** in SDDM. For autologin,
   set `Session=ambxst-locked.desktop` under `[Autologin]` in the active SDDM
   configuration only after testing. Do not run `ambxst locked-session` from
   inside the running desktop.

If the locker fails, Hyprland can stay locked. From a TTY (Ctrl+Alt+F3), log in,
restore the previous SDDM session (usually `Session=hyprland.desktop`) and reboot.
The standard Hyprland session file is not modified.

### Audio & Brightness Keys

| Key | Action |
|---|---|
| `XF86AudioRaiseVolume` | Increase master volume |
| `XF86AudioLowerVolume` | Decrease master volume |
| `XF86AudioMute` | Toggle audio mute |
| `XF86AudioMicMute` | Toggle microphone mute |
| `XF86AudioPlay` | Play / Pause active media player |
| `XF86AudioNext` | Next media track |
| `XF86AudioPrev` | Previous media track |
| `XF86MonBrightnessUp` | Increase display brightness (+5%) |
| `XF86MonBrightnessDown` | Decrease display brightness (-5%) |

---

<h2><sub><img src="https://raw.githubusercontent.com/Tarikul-Islam-Anik/Telegram-Animated-Emojis/main/Objects/Magnifying%20Glass%20Tilted%20Left.webp" alt="Search" width="32" height="32" /></sub> Command Palette Prefixes</h2>

When opening the launcher with `Super`, type these prefixes followed by a space to jump instantly into tabs:

* `cc ` or `clip `: Switch directly to Clipboard History
* `ee ` or `emoji `: Switch directly to Emoji Picker
* `settings `, `setting `, or `config `: Open Ambxst Settings
* `audio `, `sound `, or `vol `: Open Audio mixer and volume controls
* `nn `: Switch directly to Quick Notes

---

<h2><sub><img src="https://raw.githubusercontent.com/Tarikul-Islam-Anik/Animated-Fluent-Emojis/master/Emojis/Objects/Hammer%20and%20Wrench.png" alt="CLI" width="32" height="32" /></sub> CLI Usage (`ambxst`)</h2>

Ambxst provides a fast CLI tool to control the shell, daemon, and system via IPC:

```bash
# Launch Ambxst
ambxst

# Fast IPC trigger for specific modules
ambxst run dashboard-widgets     # Launcher
ambxst run dashboard-clipboard   # Clipboard history
ambxst run dashboard-emoji       # Emoji picker
ambxst run dashboard-notes       # Notes
ambxst run notifications         # Notification center
ambxst run powermenu             # Power menu
ambxst run overview              # Window overview
ambxst run screenshot            # Screenshot tool
ambxst run screenrecord          # Screen recorder
ambxst run lens                  # Google Lens search
ambxst run toggle-bar            # Toggle top bar pin

# System controls
ambxst lock                      # Lock screen
ambxst screen on|off             # Turn display on/off via DPMS
ambxst suspend                   # Suspend system

# Brightness management
ambxst brightness 75             # Set brightness to 75%
ambxst brightness +10            # Increase brightness by 10%
ambxst brightness -5 HDMI-A-1    # Decrease HDMI-A-1 by 5%
ambxst brightness -s             # Save current brightness
ambxst brightness -r             # Restore saved brightness
ambxst brightness -l             # List monitors

# Lifecycle
ambxst reload                    # Restart shell and daemon
ambxst quit                      # Stop Ambxst
ambxst update                    # Pull git changes and recompile ambxst-daemon
```

QML/JS edits do not trigger automatic reload by default. Run `ambxst reload` to
apply them, or run `AMBXST_DEV_WATCH=1 ambxst reload` to enable development hot reload.

---

<h2><sub><img src="https://raw.githubusercontent.com/Tarikul-Islam-Anik/Telegram-Animated-Emojis/main/Activity/Sparkles.webp" alt="Sparkles" width="32" height="32" /></sub> Features</h2>

* [x] Rust daemon (`ambxst-daemon`) with native Wayland clipboard monitoring and SQLCipher history
* [x] Customizable UI components & themes
* [x] Deep Hyprland desktop integration
* [x] Command palette & app launcher
* [x] Clipboard manager with instant search
* [x] Quick markdown notes
* [x] Wallpaper switcher
* [x] Emoji picker
* [x] System monitor & resource graphs
* [x] Media controller with MPRIS
* [x] Notification center with cached image thumbnails
* [x] Shared screenshot selection for OCR and QR/barcode scanning; magnified color picker
* [x] Wi-Fi & Bluetooth management
* [x] Audio mixer & EasyEffects integration
* [x] Screen capture & screen recording
* [x] Google Lens visual search
* [x] Color picker
* [x] Power menu & lockscreen
* [x] Multi-monitor support & per-monitor brightness control

---

<h2><sub><img src="https://raw.githubusercontent.com/Tarikul-Islam-Anik/Animated-Fluent-Emojis/master/Emojis/Smilies/Alien%20Monster.png" alt="Alien Monster" width="32" height="32" /></sub> Configuration & Architecture</h2>

All user configurations are stored under `~/.config/Ambxst`:

* `config/`: JSON configuration files for themes, bar, dock, notch, workspaces, system, and performance.
* `binds.json`: User keybinding mappings.
* `ambxst-daemon`: Standalone Rust daemon handling clipboard history (SQLCipher), hardware brightness control, system telemetry, and IPC pipe synchronization.

**Clipboard upgrades:** The first run migrates the existing SQLite history and its image files. Older daemons cannot open the encrypted database. For backups, stop the daemon and keep both `~/.local/share/Ambxst/clipboard.db` and `~/.local/share/Ambxst/clipboard.key` secure. Losing the key makes the history unreadable; access to both files allows decryption. Image previews are materialized in `$XDG_RUNTIME_DIR/ambxst-clipboard`. Notification history is separate and is not encrypted.

To customize keybindings, edit `~/.config/Ambxst/binds.json` or open the settings UI (`Super + Shift + C`).

set positional-arguments

# Show available commands
default:
    @just --list

# Start the shell from this checkout
run:
    qs -p shell.qml

# Restart the running shell and daemon
reload:
    ./cli.sh reload

# Show recent shell messages
logs lines="100":
    @qs log -p shell.qml -t "$1"

# Follow shell logs
follow:
    @qs log -p shell.qml -f

# List running Quickshell instances
status:
    @qs list --all

# Send a module command, e.g. just open dashboard-clipboard
open module:
    @qs -p shell.qml ipc call ambxst run "$1"

# Preview a notch event, e.g. just preview charging
preview kind:
    @qs -p shell.qml ipc call notchEvents preview "$1"

# Preview a fingerprint match in the notch
fingerprint:
    @just preview fingerprint

# Preview a rejected fingerprint in the notch
fingerprint-fail:
    @just preview fingerprint-fail

# Preview successful face recognition
faceid:
    @qs -p shell.qml ipc call notchEvents preview faceid

# Preview failed face recognition
faceid-fail:
    @qs -p shell.qml ipc call notchEvents preview faceid-fail

# Open the design playground
playground:
    qs -p playground/shell.qml

# Open the playground with reduced motion
reduced:
    AMBXST_REDUCE_MOTION=1 qs -p playground/shell.qml

# Discover components with just export --list --gif, or see just export --help
export *args:
    @python3 scripts/export-component.py "$@"

# Lint shared QML and previews
lint:
    /usr/lib/qt6/bin/qmllint -i modules/design/qmldir modules/design/*.qml modules/notch/FaceScan.qml playground/*.qml playground/tests/*.qml

# Run the Qt interaction tests without opening a window
test:
    QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input playground/tests

# Run clipboard, mail, screenshot and trash regression tests
test-scripts:
    python3 -B scripts/test-face-auth.py
    python3 -B scripts/test-fingerprint.py
    node scripts/test-clipboard-filters.cjs
    node scripts/test-mail-actions.cjs
    node scripts/test-screenshot-geometry.cjs
    bash scripts/test-desktop-trash.sh

# Run UI lint and regression tests
check: lint test test-scripts

# Build the Rust backend without installing it
build:
    cargo build --release --manifest-path ambxst-daemon/Cargo.toml

# Run the Rust backend tests
test-rust:
    cargo test --manifest-path ambxst-daemon/Cargo.toml

# Check the local color camera and Howdy configuration without capturing frames
face-status:
    @python3 scripts/face-auth.py status

# Install Howdy 3 and its CPU dependencies on Arch Linux
face-install:
    @python3 scripts/face-auth.py install

# Configure the color camera and add a model for the current account
face-enroll:
    @python3 scripts/face-auth.py enroll

# Remove only Ambxst's sudo face policy
face-sudo-off:
    @python3 scripts/face-auth.py sudo-off

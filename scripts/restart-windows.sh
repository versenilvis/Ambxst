#!/usr/bin/env bash
set -eu

fail() {
    notify-send -u critical -a Ambxst "Restart to Windows" "$1"
    exit 1
}

helper=/usr/local/sbin/ambxst-restart-windows
if [[ -x $helper ]]; then
    # Run through the user manager even when the shell inherited NoNewPrivs.
    systemd-run --user --quiet --wait --collect /usr/bin/sudo -n -- "$helper" && exit 0
    case $? in
        11) fail "A restart to Windows is already in progress." ;;
        12) fail "Cannot read UEFI boot entries. Check efibootmgr." ;;
        13) fail "Expected one active Windows Boot Manager entry." ;;
        14) fail "A one-time boot is already scheduled. No changes made." ;;
        15) fail "Could not select Windows for the next boot." ;;
        16) fail "Restart failed. Windows may still start on the next boot." ;;
        17) fail "Restart failed. Check other login sessions and shutdown inhibitors." ;;
        *) fail "Could not run the Windows restart helper. Check its sudo policy." ;;
    esac
fi

# Resolve the active firmware entry each time. Boot numbers can change after updates.
entries=$(LC_ALL=C efibootmgr) || fail "Cannot read UEFI boot entries. Check efibootmgr."
windows=$(sed -nE 's/^Boot([0-9A-Fa-f]{4})\*[[:space:]]+Windows Boot Manager([[:space:]].*)?$/\1/p' <<<"$entries")
[[ $windows =~ ^[[:xdigit:]]{4}$ ]] || fail "Expected one active Windows Boot Manager entry."
[[ $entries != *BootNext:* ]] || fail "A one-time boot is already scheduled. No changes made."

# A reload from a sandboxed terminal can leave QuickShell with NoNewPrivs.
# Only delegate the authorization prompt, never run the whole script as root.
firmware_write() {
    local -a launcher=()
    if grep -Eq '^NoNewPrivs:[[:space:]]+1$' /proc/self/status; then
        launcher=(systemd-run --user --quiet --wait --collect)
    fi
    "${launcher[@]}" /usr/bin/pkexec --disable-internal-agent /usr/bin/efibootmgr "$@" >/dev/null
}

firmware_write --bootnext "$windows" || {
    status=$?
    [[ $status == 126 ]] && exit 0
    fail "Could not select Windows. Check the desktop authorization agent and user service manager."
}

if ! systemctl reboot; then
    # Never clear a different one-time entry set in the meantime.
    if LC_ALL=C efibootmgr | grep -iqx "BootNext: $windows"; then
        firmware_write --delete-bootnext \
            || fail "Restart failed. Windows may still start on the next boot."
    fi
    fail "Restart failed. Save your work and check for applications blocking restart."
fi

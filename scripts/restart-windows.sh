#!/usr/bin/env bash
set -eu

fail() {
    notify-send -u critical -a Ambxst "Restart to Windows" "$1"
    exit 1
}

# Resolve the active firmware entry each time. Boot numbers can change after updates.
entries=$(LC_ALL=C efibootmgr) || fail "Cannot read UEFI boot entries. Check efibootmgr."
windows=$(sed -nE 's/^Boot([0-9A-Fa-f]{4})\*[[:space:]]+Windows Boot Manager([[:space:]].*)?$/\1/p' <<<"$entries")
[[ $windows =~ ^[[:xdigit:]]{4}$ ]] || fail "Expected one active Windows Boot Manager entry."
[[ $entries != *BootNext:* ]] || fail "A one-time boot is already scheduled. No changes made."

# Only the firmware write needs administrator privileges.
pkexec /usr/bin/efibootmgr --bootnext "$windows" >/dev/null || {
    status=$?
    [[ $status == 126 ]] && exit 0
    if grep -Eq '^NoNewPrivs:[[:space:]]+1$' /proc/self/status; then
        fail "This shell cannot request administrator privileges. Log out and sign back in."
    fi
    fail "Could not select Windows. Check administrator authorization."
}

if ! systemctl reboot; then
    # Never clear a different one-time entry set in the meantime.
    if LC_ALL=C efibootmgr | grep -iqx "BootNext: $windows"; then
        pkexec /usr/bin/efibootmgr --delete-bootnext >/dev/null \
            || fail "Restart failed. Windows may still start on the next boot."
    fi
    fail "Restart failed. Save your work and check for applications blocking restart."
fi

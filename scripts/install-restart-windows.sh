#!/usr/bin/env bash
# Run as the desktop user. Only the installation requires authentication.
set -eu
cd "$(dirname "$0")"
uid=$(id -u)
[[ $uid != 0 ]] || { echo "Run this installer as your desktop user." >&2; exit 1; }
bash -n ambxst-restart-windows
installer=$(cat <<'INSTALL'
set -eu
export PATH=/usr/bin
helper=/usr/local/sbin/ambxst-restart-windows
rule=/etc/sudoers.d/ambxst-restart-windows
[[ $1 =~ ^[0-9]+$ && $1 == "$PKEXEC_UID" ]]
umask 077
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$2" >"$tmp/helper"
printf '#%s ALL=(root) NOPASSWD: NOSETENV: %s ""\n' "$1" "$helper" >"$tmp/rule"
visudo -cf "$tmp/rule"
setpriv --reuid="$1" --regid="$(id -g "$1")" --init-groups --no-new-privs --reset-env \
    /usr/bin/busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanReboot
if [[ -e $helper || -e $rule ]]; then
    # Upgrade only our existing installation for the same user.
    [[ -f $helper && ! -L $helper ]] && cmp -s "$tmp/rule" "$rule" || {
        echo "Unexpected helper or sudo policy. No changes made." >&2
        exit 1
    }
    visudo -c
    sudo -l -U "$(id -nu "$1")" "$helper"
    install -o root -g root -m 755 "$tmp/helper" "$helper"
    exit 0
fi
install -o root -g root -m 755 "$tmp/helper" "$helper"
trap 'rm -rf "$tmp"; rm -f "$helper" "$rule"' EXIT
install -o root -g root -m 440 "$tmp/rule" "$rule"
visudo -c
sudo -l -U "$(id -nu "$1")" "$helper"
trap 'rm -rf "$tmp"' EXIT
INSTALL
)
systemd-run --user --quiet --wait --collect --expand-environment=no --pipe /usr/bin/pkexec --disable-internal-agent \
    /usr/bin/bash -c "$installer" install-restart-windows "$uid" "$(cat ambxst-restart-windows)"

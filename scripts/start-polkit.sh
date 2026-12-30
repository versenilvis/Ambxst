#!/usr/bin/env bash
# Keep the authorization agent independent of desktop reloads.
root=$(cd -- "$(dirname -- "$0")/.." && pwd) || exit 1
ulimit -c 0
qs -p "$root/polkit.qml"
exec env QT_STYLE_OVERRIDE=Fusion QT_QUICK_CONTROLS_STYLE=Fusion /usr/lib/polkit-kde-authentication-agent-1

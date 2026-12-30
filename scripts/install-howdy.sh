#!/usr/bin/env bash
# Arch Linux. Pin the reviewed AUR recipes and build only CPU dlib.
set -euo pipefail
cache="${XDG_CACHE_HOME:-$HOME/.cache}/ambxst/howdy"
mkdir -p "$cache"
package() (
    cd "$cache"
    if [[ ! -d "$1/.git" ]]; then
        git clone "https://aur.archlinux.org/$1.git" "$1"
    fi
    cd "$1"
    git show "$2:PKGBUILD" > PKGBUILD
    if [[ $1 == python-dlib ]]; then
        sed -i 's/^_build_cuda=1$/_build_cuda=0/' PKGBUILD
        grep -qx '_build_cuda=0' PKGBUILD
    else
        git restore --source="$2" howdy.install polkit-agent-helper-howdy.conf
    fi
    if [[ $mode == prepare ]]; then
        makepkg --verifysource
    else
        makepkg --syncdeps --install --needed
    fi
)
mode=${1:-install}
if ! pacman -T python-dlib >/dev/null; then
    package python-dlib 801d63608dfee7f02a7f11374821c3e1ebed1a08
fi
package howdy 1351011b47b3efdefaefbfa48c6041e68c132076

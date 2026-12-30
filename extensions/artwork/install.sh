#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
profile=${1:-"${XDG_CONFIG_HOME:-$HOME/.config}/ardia"}
cargo build --locked --release --manifest-path ambxst-daemon/Cargo.toml --bin ambxst-artwork
dest="$HOME/.local/lib/ambxst"
install -Dm755 ambxst-daemon/target/release/ambxst-artwork "$dest/ambxst-artwork"
mkdir -p "$profile/NativeMessagingHosts"
python3 - "$dest/ambxst-artwork" "$profile/NativeMessagingHosts/org.ambxst.artwork.json" <<'PY'
import base64, hashlib, json, pathlib, sys
key = json.loads(pathlib.Path("extensions/artwork/manifest.json").read_text())["key"]
digest = hashlib.sha256(base64.b64decode(key)).hexdigest()[:32]
extension = "".join(chr(97 + int(n, 16)) for n in digest)
pathlib.Path(sys.argv[2]).write_text(json.dumps({
    "name": "org.ambxst.artwork",
    "description": "Ambxst desktop artwork",
    "path": sys.argv[1],
    "type": "stdio",
    "allowed_origins": [f"chrome-extension://{extension}/"]
}, indent=4))
PY
echo "Load unpacked extension: $PWD/extensions/artwork"

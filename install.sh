#!/bin/bash
# Put the 16K files into the official GE-Proton: install.sh [FILES_DIR] [DEST_DIR]
# GE_ARCHIVE=file skips the download. Never changes an existing Proton.
set -euo pipefail
GE=GE-Proton11-19
NAME=$GE-16K
F=$(realpath "${1:-$(dirname "$0")/files}")
DEST=${2:-$HOME/.local/share/Steam/compatibilitytools.d}
SUM=694e99ec883d267c88fdc01c3eb6b2eb1e0ea3d6ce4dd14411778150f3b6aa532a850ee13374dd6a5f4bd47cb176e69be8f12ea1bc647c576b86810ccf6be131

[ "$(uname -m)" = aarch64 ] || { echo "this is only for ARM64 Linux" >&2; exit 1; }
[ ! -e "$DEST/$NAME" ] || { echo "$DEST/$NAME already exists" >&2; exit 1; }
if [ -f "$F/SHA256SUMS" ]; then (cd "$F" && sha256sum -c --quiet SHA256SUMS); fi
mkdir -p "$DEST"
T=$(mktemp -d "$DEST/.16k.XXXX"); trap 'rm -rf "$T"' EXIT
A=${GE_ARCHIVE:-$T/ge.tar.gz}
[ -f "$A" ] || { echo "downloading $GE (about 650 MB)"
  curl -fL --progress-bar -o "$A" "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/$GE/$GE-aarch64.tar.gz"; }
echo "$SUM  $A" | sha512sum -c --quiet
tar xf "$A" -C "$T"
P=$T/$GE-aarch64
install -m 755 "$F/ntdll.so" "$P/files/lib/wine/aarch64-unix/"
for d in "$P"/files/{lib/wine/aarch64-windows,share/default_pfx_arm64/drive_c/windows/system32}; do
  cp -f "$F"/lib{arm64ec,wow64}fex.dll "$d/"
done
sed -i "s/\"$GE-aarch64\" .*/\"$NAME\"/; s/\"display_name\" .*/\"display_name\" \"$GE (16K)\"/" "$P/compatibilitytool.vdf"
sed -i '/require_tool_appid/d' "$P/toolmanifest.vdf"
mv "$P" "$DEST/$NAME"
echo "installed: $DEST/$NAME"

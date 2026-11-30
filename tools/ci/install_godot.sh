#!/usr/bin/env bash
# Installs the Godot editor (and with --templates the export templates) of the
# version pinned in tools/ci/toolchain.env and verifies the SHA512 of every
# download. A mismatch is exit 1 with "godot checksum mismatch".
#   tools/ci/install_godot.sh [--templates]
#   INSTALL_DIR  where `godot` goes (default /usr/local/bin; sudo when not writable)
#   TEMPLATES_DIR  default ~/.local/share/godot/export_templates/<version>.stable
#   TOOLCHAIN_ENV  alternative env file (tests only)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
source "${TOOLCHAIN_ENV:-$here/toolchain.env}"
want_templates=0
[ "${1:-}" = "--templates" ] && want_templates=1
INSTALL_DIR="${INSTALL_DIR:-/usr/local/bin}"
TEMPLATES_DIR="${TEMPLATES_DIR:-$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable}"
base="https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-stable"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fetch() {  # fetch <file> <sha512>
	curl -fsSL --retry 3 -o "$tmp/$1" "$base/$1"
	if ! echo "$2  $tmp/$1" | sha512sum -c --quiet - ; then
		echo "godot checksum mismatch: $1 (expected $2)" >&2
		exit 1
	fi
}

zip="Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
fetch "$zip" "$GODOT_SHA512_LINUX"
unzip -q "$tmp/$zip" -d "$tmp/editor"
sudo=""
[ -w "$INSTALL_DIR" ] || sudo="sudo"
$sudo mkdir -p "$INSTALL_DIR"
$sudo mv "$tmp/editor/Godot_v${GODOT_VERSION}-stable_linux.x86_64" "$INSTALL_DIR/godot"
echo "installed godot ${GODOT_VERSION} to $INSTALL_DIR/godot"

if [ $want_templates -eq 1 ]; then
	tpz="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
	fetch "$tpz" "$GODOT_TEMPLATES_SHA512"
	unzip -q "$tmp/$tpz" -d "$tmp/tpl"
	mkdir -p "$TEMPLATES_DIR"
	mv "$tmp"/tpl/templates/* "$TEMPLATES_DIR/"
	echo "installed export templates to $TEMPLATES_DIR"
fi

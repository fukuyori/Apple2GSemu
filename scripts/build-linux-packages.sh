#!/usr/bin/env bash
# build-linux-packages.sh
# Build the .deb package of the Apple IIgs emulator, on the Linux it is for.
#
# Packaging never builds: run scripts/build-release.sh first. Requires Forth
# Sigma in PATH, for its license files, and dpkg-deb. The ROMs and the disks are not included.
#
#   /usr/bin/apple2gs           the executable; it holds the Sigma runtime
#   /usr/share/doc/apple2gs     copyright (LICENSE), README.txt and licenses
#
# Usage:
#   ./scripts/build-linux-packages.sh [options]
#
# Options:
#   -h, --help   Show this help
#
# Output:
#   dist/apple2gs-<version>-linux-<arch>.deb

set -euo pipefail
# Run from the repository root regardless of where the script lives
cd "$(dirname "$0")/.."
source scripts/release-parts.sh

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
        *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
done

[[ "$(uname -s)" == Linux ]] || fail "the package is built on Linux."
command -v dpkg-deb > /dev/null || fail "dpkg-deb not found in PATH."

VERSION=$(release_version)
ARCH=$(dpkg --print-architecture)
echo "=== Apple IIgs Emulator Linux Package Build ==="
echo "Version: $VERSION ($ARCH)"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ROOT="$STAGE/root"
DOC="$ROOT/usr/share/doc/apple2gs"

echo ""
echo "Building .deb ..."
umask 022
install -D -m 755 build/app/apple2gs "$ROOT/usr/bin/apple2gs"
install -D -m 644 LICENSE "$DOC/copyright"
install -D -m 644 packaging/README-linux.txt "$DOC/README.txt"
install -d -m 755 "$ROOT/DEBIAN"
copy_licenses "$DOC/licenses"
chmod 644 "$DOC"/licenses/*

# The runtime is static. It loads the recommended and suggested packages when
# they are there: sound, the windows for disks and gamepads, gamepads.
cat > "$ROOT/DEBIAN/control" <<EOF
Package: apple2gs
Version: $VERSION
Architecture: $ARCH
Maintainer: fukuyori <fukuyori@users.noreply.github.com>
Installed-Size: $(du -sk --apparent-size "$ROOT/usr" | cut -f1)
Recommends: libpulse0 | libasound2t64 | libasound2, tk
Suggests: libsdl3-0
Section: otherosfs
Priority: optional
Homepage: https://github.com/fukuyori/Apple2GSemu
Description: Apple IIgs (ROM 01) emulator written in Forth
 Runs System 6.0.1, applications and games of the Apple IIgs, with sound.
 Hard disks (2IMG), 3.5-inch and 5.25-inch disks, the keyboard, the mouse
 and a gamepad are supported.
 .
 The ROMs and the disks of the Apple IIgs are not included.
EOF

OUTPUT_DIR=dist
mkdir -p "$OUTPUT_DIR"
DEB_OUT="$OUTPUT_DIR/apple2gs-$VERSION-linux-$ARCH.deb"
# xz: older versions of dpkg do not read zstd, the default of Ubuntu.
dpkg-deb --root-owner-group -Zxz --build "$ROOT" "$STAGE/apple2gs.deb"
install -m 644 "$STAGE/apple2gs.deb" "$DEB_OUT"

echo ""
echo "=== Done ==="
echo "Package: $DEB_OUT ($(du -h "$DEB_OUT" | cut -f1))"
echo "SHA256 $(sha256sum "$DEB_OUT" | cut -d ' ' -f 1)"

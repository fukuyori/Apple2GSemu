#!/usr/bin/env bash
# build-zip.sh
# Make the ZIP package of the Apple IIgs emulator, on Linux and macOS. On
# Windows, use build-zip.ps1.
#
# Packaging never builds: run scripts/build-release.sh first. Requires Forth
# Sigma in PATH, for its license files, and zip. The ROMs and the disks are not
# included.
#
# Usage:
#   ./scripts/build-zip.sh [options]
#
# Options:
#   --sign, -Sign   macOS only: the package must be signed. Its executable is
#                   that of Sigma, which already has a Developer ID signature;
#                   it is checked and kept. Linux has no such signatures.
#   -h, --help      Show this help
#
# Output:
#   dist/apple2gs-<version>-linux-<arch>.zip
#   dist/apple2gs-<version>-macos-arm64.zip

set -euo pipefail
# Run from the repository root regardless of where the script lives
cd "$(dirname "$0")/.."
source scripts/release-parts.sh

SIGN=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --sign|-Sign) SIGN=1; shift ;;
        -h|--help)    sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
        *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
done

case "$(uname -sm)" in
    "Linux x86_64")  SYSTEM=linux; NAME=linux-amd64 ;;
    "Linux aarch64") SYSTEM=linux; NAME=linux-arm64 ;;
    "Darwin arm64")  SYSTEM=macos; NAME=macos-arm64 ;;
    *) fail "this script makes the ZIP for Linux, and for macOS on Apple silicon." ;;
esac
command -v zip > /dev/null || fail "zip not found in PATH."
if [[ $SIGN -eq 1 && $SYSTEM == linux ]]; then
    fail "--sign is only for macOS."
fi

VERSION=$(release_version)
echo "=== Apple IIgs Emulator ZIP Package Build ==="
echo "Version: $VERSION ($NAME)"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
FOLDER="apple2gs-$VERSION"
ROOT="$STAGE/$FOLDER"
umask 022
mkdir -p "$ROOT"

if [[ $SYSTEM == macos ]]; then
    PROGRAM=bin/apple2gs
    cp -R build/app/bin build/app/lib "$ROOT/"
    if [[ $SIGN -eq 1 ]]; then
        check_sigma "$ROOT/lib/apple2gs/sigma"
        echo "Signed: lib/apple2gs/sigma"
    fi
else
    PROGRAM=apple2gs
    cp build/app/apple2gs "$ROOT/"
fi
cp LICENSE "$ROOT/LICENSE.txt"
copy_licenses "$ROOT/licenses"

# The README of the installed package, without its folders and its removal.
{
    echo "展開したフォルダーで使います。下の説明の apple2gs は ./$PROGRAM と読み替えてください。"
    echo "削除する時は、このフォルダーを消します。~/Apple2gs の保存は残ります。"
    echo ""
    sed -e '/^■ 削除/,/^■ ライセンス/{/^■ ライセンス/!d;}' \
        -e 's#^/usr.*/share/doc/apple2gs の.*#LICENSE.txt と licenses フォルダーをご覧ください。#' "packaging/README-$SYSTEM.txt"
} > "$ROOT/README.txt"
if grep -q '/usr/' "$ROOT/README.txt"; then
    fail "packaging/README-$SYSTEM.txt has folders that this script does not know."
fi
find "$ROOT" -type d -exec chmod 755 {} +
find "$ROOT" -type f ! -perm -100 -exec chmod 644 {} +

echo "Building .zip ..."
OUT="dist/apple2gs-$VERSION-$NAME.zip"
mkdir -p dist
(cd "$STAGE" && zip -q -r -X package.zip "$FOLDER")
mv -f "$STAGE/package.zip" "$OUT"

echo ""
echo "=== Done ==="
echo "Package: $OUT ($(du -h "$OUT" | cut -f1))"
if [[ $SYSTEM == macos ]]; then shasum -a 256 "$OUT"; else sha256sum "$OUT"; fi

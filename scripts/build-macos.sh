#!/bin/bash
# Make the signed macOS installer package from the result of build-release.sh, on a Mac with Apple silicon.
# It builds nothing, takes no options and does not notarize; scripts/notarize-macos.sh does that afterwards.
#
#   scripts/build-release.sh
#   scripts/build-macos.sh
#   scripts/notarize-macos.sh
#
# Needs the signed Forth Sigma in PATH, its license files in /usr/local/share/doc/sigma, the command line tools of
# Xcode and a "Developer ID Installer" identity in the keychain.
#
# The package holds the executable of Sigma as it is, with its own signature, and the source of the player:
#   /usr/local/bin/apple2gs          a shell script that starts the two
#   /usr/local/lib/apple2gs          sigma, apple2gs.fs and the Tcl files of the windows
#   /usr/local/share/doc/apple2gs    README.txt, LICENSE.txt and the notices in licenses
#
# Output: dist/apple2gs-VERSION-macos-arm64.pkg (signed)
set -euo pipefail
cd "$(dirname "$0")/.."

source scripts/release-parts.sh

[[ "$(uname -sm)" == "Darwin arm64" ]] || fail "the package is built on a Mac with Apple silicon."
version=$(release_version)
identity=$(security find-identity -v | sed -n 's/.*"\(Developer ID Installer: [^"]*\)".*/\1/p' | head -1)
[[ -n "$identity" ]] || fail "no \"Developer ID Installer\" identity was found in the keychain."
echo "Version:  $version"
echo "Identity: $identity"

work=$(mktemp -d "${TMPDIR:-/tmp}/apple2gs-pkg.XXXXXX")
trap 'rm -rf "$work"' EXIT
root="$work/root"
lib="$root/usr/local/lib/apple2gs"
doc="$root/usr/local/share/doc/apple2gs"
start="$root/usr/local/bin/apple2gs"
mkdir -p "$doc"

# ── 1. The files of the package ──────────────────────────────────────────
cp -R build/app/bin build/app/lib "$root/usr/local/"
cp packaging/README-macos.txt "$doc/README.txt"
cp LICENSE "$doc/LICENSE.txt"
copy_licenses "$doc/licenses"
find "$root" -type d -exec chmod 755 {} +
find "$root" -type f -exec chmod 644 {} +
chmod 755 "$start" "$lib/sigma"
xattr -cr "$root" # or pkgbuild would make ._ files of the extended attributes

# The copy must still be signed, and the program must run from any folder with the version of the package.
check_sigma "$lib/sigma"
said=$(cd "$work" && HOME="$work" "$start" -V) || fail "the program does not start. $said"
[[ "$said" == "Apple IIgs Emulator $version" ]] || fail "the program gives \"$said\", not version $version."

# ── 2. The signed package ────────────────────────────────────────────────
echo "Building the signed package ..."
name="apple2gs-$version-macos-arm64.pkg"
pkgbuild --root "$root" --identifier io.github.fukuyori.apple2gs --version "$version" --install-location / \
  --ownership recommended --sign "$identity" --timestamp "$work/$name"
pkgutil --check-signature "$work/$name"
mkdir -p dist
mv -f "$work/$name" "dist/$name"
shasum -a 256 "dist/$name"
echo "Next: scripts/notarize-macos.sh"

#!/bin/bash
# Notarize and staple the signed macOS installer package. It builds and signs nothing, and takes no options.
#
#   scripts/notarize-macos.sh
#
# build-macos.sh runs it at its end. Run it alone to try the notarization again.
# Works on dist/apple2gs-VERSION-macos-arm64.pkg, with the version of the file VERSION, and prints its SHA-256.
# Needs the command line tools of Xcode and a keychain profile, stored once with
#   xcrun notarytool store-credentials notarytool --apple-id ID --team-id TEAM
# The profiles notarytool, sigma and notary are tried.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "Error: $*" >&2; exit 1; }

version=$(tr -d '[:space:]' < VERSION)
package="dist/apple2gs-$version-macos-arm64.pkg"
[[ -f "$package" ]] || fail "$package was not found. Build the signed package first."
signature=$(pkgutil --check-signature "$package") || fail "$package has no valid signature.
$signature"
[[ "$signature" == *"Developer ID Installer:"* ]] || fail "$package is not signed with a Developer ID Installer."

if xcrun stapler validate "$package" > /dev/null 2>&1; then
  echo "$package is already notarized and stapled."
else
  profile= tried=
  for name in notarytool sigma notary; do
    if said=$(xcrun notarytool history --keychain-profile "$name" 2>&1); then profile=$name; break; fi
    tried+="$name: $said"$'\n'
  done
  [[ -n "$profile" ]] || fail "no profile for the notarization works.
$tried"

  echo "Submitting $package with the profile $profile. It takes some minutes."
  # On a rejection the result still names the submission, so its log can be shown.
  result=$(xcrun notarytool submit "$package" --keychain-profile "$profile" --wait --output-format json) || true
  status=$(plutil -extract status raw -o - - <<< "$result" 2> /dev/null) || fail "notarytool gave no result. $result"
  if [[ "$status" != Accepted ]]; then
    id=$(plutil -extract id raw -o - - <<< "$result" 2> /dev/null) &&
      xcrun notarytool log "$id" --keychain-profile "$profile" >&2 || true
    fail "the notarization ended with \"$status\"."
  fi
  xcrun stapler staple "$package"
fi

spctl --assess --type install -vv "$package"
shasum -a 256 "$package"

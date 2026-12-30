# Shared by build-linux-packages.sh, build-macos.sh and build-zip.sh. Defines functions only.

fail() { echo "Error: $*" >&2; exit 1; }

# The version of the file VERSION, after a check that the program of build-release.sh is there and has it.
release_version() {
    local version said home
    version=$(tr -d '[:space:]' < VERSION)
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "VERSION must hold one version number, such as 0.1.0."
    [[ -f build/app/apple2gs ]] || fail "build/app/apple2gs not found. Build it first: scripts/build-release.sh"
    home=$(mktemp -d)
    said=$(HOME="$home" build/app/apple2gs -V) || true
    rm -rf "$home"
    [[ "$said" == "Apple IIgs Emulator $version" ]] ||
        fail "the program gives '$said', not version $version. Build it again: scripts/build-release.sh"
    echo "$version"
}

# Copies the notices of the project and of Sigma, whose runtime is in the package, to the folder $1.
# Those of Sigma are in the documents of its package, or beside its executable (ZIP).
copy_licenses() {
    local sigma folder name
    sigma=$(command -v sigma) || fail "sigma not found in PATH. Its license files are needed."
    sigma=$(dirname "$(readlink -f "$sigma")")
    mkdir -p "$1"
    cp licenses/* "$1/"
    for folder in "$sigma/../share/doc/sigma" "$sigma/../../share/doc/sigma" /usr/local/share/doc/sigma /usr/share/doc/sigma "$sigma"; do
        for name in copyright LICENSE; do
            if [[ -f "$folder/$name" && -f "$folder/THIRD_PARTY_NOTICES.md" ]]; then
                cp "$folder/$name" "$1/FORTH-Sigma-LICENSE"
                cp "$folder/THIRD_PARTY_NOTICES.md" "$1/FORTH-Sigma-THIRD_PARTY_NOTICES.md"
                return
            fi
        done
    done
    fail "the license files of Forth Sigma were not found. Install its package."
}

# macOS: the notarization needs the executable signed with a Developer ID, a time stamp and the hardened runtime.
check_sigma() {
    local said
    codesign --verify --strict "$1" || fail "the signature of $1 is not valid."
    said=$(codesign --display --verbose=4 "$1" 2>&1)
    grep -q '^Authority=Developer ID Application:' <<< "$said" || fail "$1 is not signed with a Developer ID."
    grep -q '^Timestamp=' <<< "$said" || fail "$1 is not signed with a time stamp."
    grep -q '^CodeDirectory .*flags=[^ ]*(.*runtime.*)' <<< "$said" || fail "$1 is not signed with the hardened runtime."
}

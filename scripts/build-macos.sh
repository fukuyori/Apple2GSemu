#!/bin/bash
# Build the signed macOS installer package of the standalone player, on a Mac with Apple silicon.
# It takes no options and does not notarize; scripts/notarize-macos.sh does that afterwards.
#
#   scripts/build-macos.sh
#   scripts/notarize-macos.sh
#
# Needs the signed Forth Sigma in PATH, its license files in /usr/local/share/doc/sigma, the command line tools of
# Xcode and a "Developer ID Installer" identity in the keychain.
#
# An executable made by SAVESYS cannot be signed: its program is behind the end of the Mach-O file. So the package
# holds the executable of Sigma as it is, with its own signature, and the Forth source of the player beside it:
#   /usr/local/bin/apple2gs          a shell script that starts the two
#   /usr/local/lib/apple2gs          sigma, apple2gs.fs and the Tcl files of the windows
#   /usr/local/share/doc/apple2gs    README.txt, LICENSE.txt and the notices in licenses
#
# Output: dist/apple2gs-VERSION-macos-arm64.pkg (signed)
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "Error: $*" >&2; exit 1; }

# The notarization needs the executable signed with a Developer ID, a time stamp and the hardened runtime.
check_sigma() {
  local said
  codesign --verify --strict "$1" || fail "the signature of $1 is not valid."
  said=$(codesign --display --verbose=4 "$1" 2>&1)
  grep -q '^Authority=Developer ID Application:' <<< "$said" || fail "$1 is not signed with a Developer ID."
  grep -q '^Timestamp=' <<< "$said" || fail "$1 is not signed with a time stamp."
  grep -q '^CodeDirectory .*flags=[^ ]*(.*runtime.*)' <<< "$said" || fail "$1 is not signed with the hardened runtime."
}

[[ "$(uname -sm)" == "Darwin arm64" ]] || fail "the package is built on a Mac with Apple silicon."
version=$(tr -d '[:space:]' < VERSION)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "VERSION must hold one version number, such as 0.1.0."
sigma=$(command -v sigma) || fail "sigma was not found. Install Forth Sigma and put it in PATH."
notices=/usr/local/share/doc/sigma
for file in "$notices/LICENSE" "$notices/THIRD_PARTY_NOTICES.md"; do
  [[ -f "$file" ]] || fail "$file was not found. Install the package of Forth Sigma for macOS."
done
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
mkdir -p "$lib" "$doc/licenses" "$root/usr/local/bin"
cp "$sigma" "$lib/sigma" # the file itself, also when sigma is a link

# ── 1. The Forth source of the player ────────────────────────────────────
echo "Making the source ..."
# In the package the Tcl files are beside the source, wherever the program is started. The path is made in the heap,
# so that the addresses of the player, which --resume needs, do not depend on it.
cat > "$work/source.fs" <<'FORTH'
\ The player of the macOS package. Made by scripts/build-macos.sh; started by the script apple2gs.
: GS-PKG-FILE { name size | path length -- address length } \ the content of a file beside this one
 S" APPLE2GS_LIB" GETENV DUP 0= ABORT" APPLE2GS_LIB is not set. Start the program with apple2gs."
 DUP size + 1+ TO length length ALLOCATE THROW TO path
 DUP >R path SWAP MOVE [CHAR] / path R@ + C! name path R> + 1+ size MOVE
 path length SLURP-FILE path FREE THROW ;
FORTH
# The lists of source files and of words to leave out are those of app-source.ps1, as for the other systems.
/usr/bin/perl - "$version" >> "$work/source.fs" <<'PERL'
use strict; use warnings;
my $version = shift;
sub slurp {
  my ($path) = @_;
  open my $f, '<:raw', $path or die "$path: $!\n";
  local $/; my $text = <$f>; $text =~ s/^\xEF\xBB\xBF//; return $text;
}
sub expand { # the lines of a source file with the files it includes in their places
  my @lines;
  for my $line (split /\r?\n/, slurp($_[0]), -1) {
    if ($line =~ /^INCLUDE (\S+)(.*)$/i) {
      my ($file, $rest) = ($1, $2);
      push @lines, expand($file);
      push @lines, $rest if $rest =~ /\S/;
    } elsif ($line =~ /^(\[UNDEFINED\] \S+ \[IF\]) INCLUDE (src\/\S+) \[THEN\]$/) {
      my ($if, $file) = ($1, $2);
      push @lines, $if, expand($file), '[THEN]';
    } else { push @lines, $line }
  }
  return @lines;
}
my $script = slurp('scripts/app-source.ps1'); $script =~ s/\r\n/\n/g;
sub one {
  my ($pattern, $what) = @_;
  my @found = $script =~ /$pattern/g;
  die "$what was not found once in scripts/app-source.ps1.\n" if @found != 1;
  return $found[0];
}
sub quoted { return $_[0] =~ /'([^']+)'/g }
my @machine = quoted(one(qr/\$machine=\@\((.*?)\)/s, 'The list $machine'));
my @app = quoted(one(qr/\$app=\@\((.*?)\)/s, 'The list $app'));
my @unused = split ' ', one(qr/\$script:playerAppUnused=\@'\n(.*?)\n'\@/s, 'The list of unused words');
my @lines = quoted(one(qr/\$lines=\@\((.*?GS-STATE-LOW')\)/s, 'The start of the source'));
my $extra = one(qr/\$lines\+='(CREATE GS-STATE-EXTRA [^']+)'/s, 'The state area');
for my $name (@machine) {
  push @lines, expand("src/$name.fs");
  push @lines, 'ALSO GS DEFINITIONS DECIMAL' if $name eq 'apple2gs';
}
push @lines, $extra, ": GS-APP-VERSION S\" $version\" ;";
push @lines, expand("src/$_.fs") for @app;
my $text = join("\n", @lines) . "\n";
my %end = ('\\' => "\n", '(' => ')', 'S"' => '"', '."' => '"', 'ABORT"' => '"');
for my $name (@unused) {
  my @found;
  push @found, [$-[0], $+[0]] while $text =~ /(?<!\S): \Q$name\E(?=\s)/g;
  die "$name must be defined once in the player source.\n" if @found != 1;
  my ($from, $at) = @{$found[0]};
  while (1) {
    pos($text) = $at;
    $text =~ /\G\s*(\S+)/g or die "The definition of $name has no end.\n";
    $at = pos($text);
    my $word = uc $1;
    last if $word eq ';';
    next unless exists $end{$word};
    $at = index($text, $end{$word}, $at) + 1 or die "The definition of $name has no end.\n";
  }
  substr($text, $from, $at - $from) = '';
}
my $files = $text =~ s/S" src\/([\w-]+\.tcl)" SLURP-FILE/S" $1" GS-PKG-FILE/g;
die "The source of the player reads files in a way that this script does not know.\n"
  if !$files || $text =~ /S" src\/|SLURP-FILE|^[^\\\n]*\bINCLUDED? /m;
binmode STDOUT; print $text;
PERL
# A saved state is only for the build that made it. The source marks that with the time at which it is loaded, here
# at every start; so take a number from what decides the addresses, the source and Sigma.
mark='UTIME DROP CONSTANT GS-STATE-BUILD'
[[ "$(grep -cF "$mark" "$work/source.fs")" == 1 ]] || fail "the mark of the build was not found once in src/state.fs."
build=$(cat "$work/source.fs" "$lib/sigma" | shasum -a 256 | cut -c1-14)
{ sed "s/$mark/$((16#$build)) CONSTANT GS-STATE-BUILD/" "$work/source.fs"; printf 'GS-APP-MAIN\nBYE\n'; } > "$lib/apple2gs.fs"

# ── 2. The files of the package ──────────────────────────────────────────
for file in $(sed -n 's/.*S" \([A-Za-z0-9_-]*\.tcl\)" GS-PKG-FILE.*/\1/p' "$lib/apple2gs.fs"); do
  cp "src/$file" "$lib/"
done
# argv[0] is the script: the list of start scripts starts the program again with it. The end of the input makes
# QUIT end the program with exit code 1 instead of waiting for Forth at the terminal.
cat > "$start" <<'START'
#!/bin/bash
# Starts the Apple IIgs emulator: Forth Sigma with the source of the player.
self="$0"
while [ -L "$self" ]; do
  link="$(readlink "$self")"
  case "$link" in /*) self="$link" ;; *) self="$(dirname "$self")/$link" ;; esac
done
folder="$(cd "$(dirname "$self")" && pwd)" || exit 1
export APPLE2GS_LIB="${folder%/bin}/lib/apple2gs"
exec -a "$folder/$(basename "$self")" "$APPLE2GS_LIB/sigma" -m256M "$APPLE2GS_LIB/apple2gs.fs" "$@" < /dev/null
START
cp packaging/README-macos.txt "$doc/README.txt"
cp LICENSE "$doc/LICENSE.txt"
cp licenses/* "$doc/licenses/"
cp "$notices/LICENSE" "$doc/licenses/FORTH-Sigma-LICENSE"
cp "$notices/THIRD_PARTY_NOTICES.md" "$doc/licenses/FORTH-Sigma-THIRD_PARTY_NOTICES.md"
find "$root" -type d -exec chmod 755 {} +
find "$root" -type f -exec chmod 644 {} +
chmod 755 "$start" "$lib/sigma"
xattr -cr "$root" # or pkgbuild would make ._ files of the extended attributes

# The copy must still be signed, and the program must run from any folder with the version of the package.
check_sigma "$lib/sigma"
said=$(cd "$work" && HOME="$work" "$start" -V) || fail "the program does not start. $said"
[[ "$said" == "Apple IIgs Emulator $version" ]] || fail "the program gives \"$said\", not version $version."

# ── 3. The signed package ────────────────────────────────────────────────
echo "Building the signed package ..."
name="apple2gs-$version-macos-arm64.pkg"
pkgbuild --root "$root" --identifier io.github.fukuyori.apple2gs --version "$version" --install-location / \
  --ownership recommended --sign "$identity" --timestamp "$work/$name"
pkgutil --check-signature "$work/$name"
mkdir -p dist
mv -f "$work/$name" "dist/$name"
shasum -a 256 "dist/$name"
echo "Next: scripts/notarize-macos.sh"

#!/usr/bin/env bash
# build-release.sh
# Build the Apple IIgs emulator, on Linux and macOS. On Windows, use
# build-release.ps1.
#
# Only builds, and signs nothing. The packages are made from the result by
# build-linux-packages.sh, build-macos.sh and build-zip.sh. Requires Forth Sigma in PATH, and Perl. The lists of source
# files and of words to leave out are those of app-source.ps1.
#
# Usage:
#   ./scripts/build-release.sh [options]
#
# Options:
#   --source-only PATH   Write the Forth source to PATH and stop
#   -h, --help           Show this help
#
# Output, on Linux:
#   build/app/apple2gs           the executable; it holds the Sigma runtime
#
# Output, on macOS, where an executable made by SAVESYS cannot be signed (its
# program is behind the end of the Mach-O file):
#   build/app/bin/apple2gs       a shell script that starts Sigma
#   build/app/lib/apple2gs       sigma as it is, with its own signature,
#                                apple2gs.fs and the Tcl files of the windows
#   build/app/apple2gs           a link to bin/apple2gs

set -euo pipefail
# Run from the repository root regardless of where the script lives
cd "$(dirname "$0")/.."

SOURCE_ONLY=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --source-only)
            if [[ $# -lt 2 ]]; then echo "Error: $1 needs a value." >&2; exit 1; fi
            SOURCE_ONLY="$2"; shift 2 ;;
        -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
        *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
done

VERSION=$(tr -d '[:space:]' < VERSION)
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Error: VERSION must hold one version number, such as 0.1.0." >&2
    exit 1
fi

# ── The Forth source of the player, in one file ──────────────────────────
write_source() { # with "mac": for the source that is loaded at every start
    perl - "$VERSION" "${1:-}" <<'PERL'
use strict; use warnings;
my ($version, $mac) = @ARGV;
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
        } elsif ($mac && $line =~ /^(\[UNDEFINED\] \S+ \[IF\]) INCLUDE (src\/\S+) \[THEN\]$/) {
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
my $text = join("\n", @lines);
# Leave out the definitions of the unused words, up to their ";" outside strings and comments.
my %end = ('\\' => "\n", '(' => ')', 'S"' => '"', '."' => '"', 'ABORT"' => '"');
for my $name (@unused) {
    my @found;
    push @found, [$-[0], $+[0]] while $text =~ /(?<!\S): \Q$name\E(?=\s)/g;
    die "$name must be defined once in the player source, not " . @found . " times.\n" if @found != 1;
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
if ($mac) {
    my $files = $text =~ s/S" src\/([\w-]+\.tcl)" SLURP-FILE/S" $1" GS-PKG-FILE/g;
    die "The source of the player reads files in a way that this script does not know.\n"
        if !$files || $text =~ /S" src\/|SLURP-FILE|^[^\\\n]*\bINCLUDED? /m;
}
binmode STDOUT; print $text, "\n";
PERL
}

if [[ -n "$SOURCE_ONLY" ]]; then
    write_source > "$SOURCE_ONLY"
    exit 0
fi

case "$(uname -s)" in
    Linux|Darwin) ;;
    *) echo "Error: use scripts/build-release.ps1 on Windows." >&2; exit 1 ;;
esac
if ! command -v sigma > /dev/null; then
    echo "Error: sigma not found in PATH. Install Forth Sigma first." >&2
    exit 1
fi

echo "=== Apple IIgs Emulator Build ==="
echo "Version: $VERSION"

# Sigma takes paths from the repository root, so the working folder is in it.
mkdir -p build/app
STAGE=$(mktemp -d build/app-build.XXXXXX)
trap 'rm -rf "$STAGE"' EXIT

# ── Linux: one executable ────────────────────────────────────────────────
build_linux() {
    write_source > "$STAGE/parts.fs"
    printf "INCLUDE %s/parts.fs\n' GS-APP-MAIN APP-ENTRY!\nSAVESYS %s/apple2gs\nBYE\n" "$STAGE" "$STAGE" > "$STAGE/build.fs"
    # The executable starts with the memory size it was saved with.
    if ! sigma -m256M "$STAGE/build.fs" < /dev/null || [[ ! -s "$STAGE/apple2gs" ]]; then
        echo "Error: building the executable failed." >&2
        exit 1
    fi
    chmod 755 "$STAGE/apple2gs"
    mv -f "$STAGE/apple2gs" build/app/apple2gs
}

# ── macOS: Sigma, the source and the script that starts them ─────────────
build_macos() {
    local lib="$STAGE/lib/apple2gs" mark='UTIME DROP CONSTANT GS-STATE-BUILD' build file
    mkdir -p "$lib" "$STAGE/bin"
    cp "$(command -v sigma)" "$lib/sigma" # the file itself, also when sigma is a link
    # The Tcl files are beside the source, wherever the program is started. The path is made in the heap, so that
    # the addresses of the player, which --resume needs, do not depend on it.
    cat > "$STAGE/source.fs" <<'FORTH'
\ The player for macOS. Made by scripts/build-release.sh; started by the script apple2gs.
: GS-PKG-FILE { name size | path length -- address length } \ the content of a file beside this one
 S" APPLE2GS_LIB" GETENV DUP 0= ABORT" APPLE2GS_LIB is not set. Start the program with apple2gs."
 DUP size + 1+ TO length length ALLOCATE THROW TO path
 DUP >R path SWAP MOVE [CHAR] / path R@ + C! name path R> + 1+ size MOVE
 path length SLURP-FILE path FREE THROW ;
FORTH
    write_source mac >> "$STAGE/source.fs"
    # A saved state is only for the build that made it. The source marks that with the time at which it is loaded,
    # here at every start; so take a number from what decides the addresses, the source and Sigma.
    if [[ "$(grep -cF "$mark" "$STAGE/source.fs")" != 1 ]]; then
        echo "Error: the mark of the build was not found once in src/state.fs." >&2
        exit 1
    fi
    build=$(cat "$STAGE/source.fs" "$lib/sigma" | shasum -a 256 | cut -c1-14)
    { sed "s/$mark/$((16#$build)) CONSTANT GS-STATE-BUILD/" "$STAGE/source.fs"; printf 'GS-APP-MAIN\nBYE\n'; } > "$lib/apple2gs.fs"
    for file in $(sed -n 's/.*S" \([A-Za-z0-9_-]*\.tcl\)" GS-PKG-FILE.*/\1/p' "$lib/apple2gs.fs"); do
        cp "src/$file" "$lib/"
    done
    # argv[0] is the script: the list of start scripts starts the program again with it. The end of the input makes
    # QUIT end the program with exit code 1 instead of waiting for Forth at the terminal.
    cat > "$STAGE/bin/apple2gs" <<'START'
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
    chmod 755 "$STAGE/bin/apple2gs" "$lib/sigma"
    rm -rf build/app/bin build/app/lib
    mv "$STAGE/bin" "$STAGE/lib" build/app/
    ln -sfn bin/apple2gs build/app/apple2gs
}

if [[ "$(uname -s)" == Darwin ]]; then build_macos; else build_linux; fi

SAID=$(HOME="$PWD/$STAGE" build/app/apple2gs -V) || true
if [[ "$SAID" != "Apple IIgs Emulator $VERSION" ]]; then
    echo "Error: the program gives '$SAID', not version $VERSION." >&2
    exit 1
fi

echo ""
echo "=== Done ==="
echo "Program: build/app/apple2gs"

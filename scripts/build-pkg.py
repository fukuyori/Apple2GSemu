#!/usr/bin/env python3
"""Build the macOS installer package of the standalone player, on a Mac with Apple silicon.

Needs Python 3.8, the signed Forth Sigma in PATH and the command line tools of Xcode.
Writes dist/apple2gs-VERSION-macos-arm64.pkg and prints its SHA-256.

An executable made by SAVESYS cannot be signed: its program is behind the end of the Mach-O file. So the package
holds the executable of Sigma as it is, with its own signature, and the Forth source of the player beside it:

  /usr/local/bin/apple2gs              a shell script that starts the two
  /usr/local/lib/apple2gs              sigma, apple2gs.fs and the Tcl files of the windows
  /usr/local/share/doc/apple2gs        README.txt, LICENSE.txt and the notices in licenses

  python3 scripts/build-pkg.py                     without a signature, for a trial (…-unsigned.pkg)
  python3 scripts/build-pkg.py --sign              signed, notarized and stapled, for distribution
  python3 scripts/build-pkg.py --sign --skip-notarize

--sign needs a "Developer ID Installer" identity in the keychain, and for the notarization a profile stored once with
  xcrun notarytool store-credentials notarytool --apple-id ID --team-id TEAM
The profiles notarytool, sigma and notary are tried when --profile is not given. No password is taken here.
"""
import argparse, hashlib, importlib.util, json, os, platform, re, shutil, subprocess, sys, tempfile

sys.dont_write_bytecode = True  # no __pycache__ in scripts/
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IDENTIFIER = 'io.github.fukuyori.apple2gs'
LEAST_MACOS = '11.0'  # that of Sigma
# In the package the Tcl files are beside the source, wherever the program is started. The path is made in the heap,
# so that the addresses of the player, which --resume needs, do not depend on it.
PRELUDE = r'''\ The player of the macOS package. Made by scripts/build-pkg.py; started by the script apple2gs.
: GS-PKG-FILE { name size | path length -- address length } \ the content of a file beside this one
 S" APPLE2GS_LIB" GETENV DUP 0= ABORT" APPLE2GS_LIB is not set. Start the program with apple2gs."
 DUP size + 1+ TO length length ALLOCATE THROW TO path
 DUP >R path SWAP MOVE [CHAR] / path R@ + C! name path R> + 1+ size MOVE
 path length SLURP-FILE path FREE THROW ;
'''
# argv[0] is the script: the list of start scripts starts the program again with it. The end of the input makes
# QUIT end the program with exit code 1 instead of waiting for Forth at the terminal.
START = '''#!/bin/bash
# Starts the Apple IIgs emulator: Forth Sigma with the source of the player.
self="$0"
while [ -L "$self" ]; do
  link="$(readlink "$self")"
  case "$link" in /*) self="$link" ;; *) self="$(dirname "$self")/$link" ;; esac
done
folder="$(cd "$(dirname "$self")" && pwd)" || exit 1
export APPLE2GS_LIB="${folder%/bin}/lib/apple2gs"
exec -a "$folder/$(basename "$self")" "$APPLE2GS_LIB/sigma" -m256M "$APPLE2GS_LIB/apple2gs.fs" "$@" < /dev/null
'''
DISTRIBUTION = '''<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>Apple IIgs Emulator {version}</title>
    <license file="LICENSE.txt"/>
    <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
    <domains enable_localSystem="true"/>
    <volume-check><allowed-os-versions><os-version min="{least}"/></allowed-os-versions></volume-check>
    <choices-outline><line choice="default"><line choice="{id}"/></line></choices-outline>
    <choice id="default"/>
    <choice id="{id}" visible="false"><pkg-ref id="{id}"/></choice>
    <pkg-ref id="{id}" version="{version}" onConclusion="none">component.pkg</pkg-ref>
</installer-gui-script>
'''


def fail(text):
    sys.exit('Error: ' + text)


def run(command, timeout=300, **options):
    made = subprocess.run(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout, **options)
    text = made.stdout.decode('utf-8', 'replace')
    if made.returncode:
        fail(f'{os.path.basename(command[0])} ended with {made.returncode}.\n{text}')
    return text


def player(sigma):
    """The Forth source of the player for the package, its version, and the Tcl files it reads."""
    spec = importlib.util.spec_from_file_location('build_app', os.path.join(ROOT, 'scripts', 'build-app.py'))
    build_app = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(build_app)
    text, version = build_app.player_source()
    # A file that is included in the middle of a line: "[UNDEFINED] NAME [IF] INCLUDE src/file.fs [THEN]".
    inner = re.compile(r'^(\[UNDEFINED\] \S+ \[IF\]) INCLUDE (src/\S+) \[THEN\]$', re.M)
    while inner.search(text):
        text = inner.sub(lambda m: m.group(1) + '\n' + '\n'.join(build_app.expand(m.group(2))) + '\n[THEN]', text)
    files = re.findall(r'S" src/([\w-]+\.tcl)" SLURP-FILE', text)
    text = re.sub(r'S" src/([\w-]+\.tcl)" SLURP-FILE', r'S" \1" GS-PKG-FILE', text)
    if not files or re.search(r'S" src/|SLURP-FILE|^[^\\\n]*\bINCLUDED? ', text, re.M):
        fail('the source of the player reads files in a way that this script does not know.')
    # A saved state is only for the build that made it. The source marks that with the time at which it is loaded, here
    # at every start; so take a number from what decides the addresses, the source and Sigma.
    mark = 'UTIME DROP CONSTANT GS-STATE-BUILD'
    if text.count(mark) != 1:
        fail('the mark of the build was not found once in src/state.fs.')
    with open(sigma, 'rb') as f:
        build = hashlib.sha256((PRELUDE + text).encode() + f.read()).digest()
    text = text.replace(mark, f'{int.from_bytes(build[:7], "big")} CONSTANT GS-STATE-BUILD')
    return PRELUDE + text + 'GS-APP-MAIN\nBYE\n', version, files


def check_sigma(sigma):
    """The notarization needs the executable signed with a Developer ID, a time stamp and the hardened runtime."""
    run(['codesign', '--verify', '--strict', sigma])
    said = run(['codesign', '--display', '--verbose=4', sigma])
    for what, pattern in (('a Developer ID', r'^Authority=Developer ID Application:'), ('a time stamp', r'^Timestamp='),
                          ('the hardened runtime', r'^CodeDirectory .*flags=\S*\(.*runtime.*\)')):
        if not re.search(pattern, said, re.M):
            fail(f'{sigma} is not signed with {what}. Install the package of Forth Sigma for macOS.')


def identity(given):
    if given:
        return given
    found = re.findall(r'"(Developer ID Installer: [^"]*)"', run(['security', 'find-identity', '-v']))
    if not found:
        fail('no "Developer ID Installer" identity was found in the keychain. Give one with --installer-identity.')
    return found[0]


def profile(given):
    """The profile for the notarization, checked before any work."""
    for name in [given] if given else ['notarytool', 'sigma', 'notary']:
        if not subprocess.run(['xcrun', 'notarytool', 'history', '--keychain-profile', name], stdin=subprocess.DEVNULL,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120).returncode:
            return name
    fail('no profile for the notarization works. Store one with "xcrun notarytool store-credentials", or give its name with --profile.')


def notarize(package, name):
    print('Waiting for the notarization. It takes some minutes.', flush=True)
    made = subprocess.run(['xcrun', 'notarytool', 'submit', package, '--keychain-profile', name, '--wait', '--output-format', 'json'],
                          stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, timeout=3600)
    try:
        result = json.loads(made.stdout)
    except ValueError:
        fail('notarytool gave no result.\n' + made.stdout.decode('utf-8', 'replace'))
    if result.get('status') != 'Accepted':
        if result.get('id'):
            subprocess.run(['xcrun', 'notarytool', 'log', result['id'], '--keychain-profile', name], timeout=300)
        fail(f'the notarization ended with "{result.get("status")}".')
    run(['xcrun', 'stapler', 'staple', package])
    print(run(['spctl', '--assess', '--type', 'install', '-vv', package]).strip())


def main():
    parser = argparse.ArgumentParser(description='Build the macOS installer package of the standalone player.')
    parser.add_argument('--sign', action='store_true', help='sign, notarize and staple the package')
    parser.add_argument('--skip-notarize', action='store_true', help='with --sign: only sign')
    parser.add_argument('--installer-identity', metavar='NAME', default=os.environ.get('INSTALLER_IDENTITY'),
                        help='the "Developer ID Installer: …" identity (default: $INSTALLER_IDENTITY, or the one in the keychain)')
    parser.add_argument('--profile', metavar='NAME', default=os.environ.get('NOTARY_PROFILE'),
                        help='the keychain profile of notarytool (default: $NOTARY_PROFILE, or a common name that works)')
    parser.add_argument('--sigma', default='sigma', help='the Forth Sigma to use (default: sigma in PATH)')
    parser.add_argument('--notices', metavar='DIR', default='/usr/local/share/doc/sigma', help='the folder with the license files of Forth Sigma')
    parser.add_argument('--output', metavar='DIR', default=os.path.join(ROOT, 'dist'), help='where the package goes (default: dist)')
    options = parser.parse_args()
    if platform.system() != 'Darwin' or platform.machine() != 'arm64':
        fail('the package is built on a Mac with Apple silicon.')
    if options.skip_notarize and not options.sign:
        parser.error('--skip-notarize needs --sign')
    sigma = shutil.which(options.sigma) or fail(f'{options.sigma} was not found. Install Forth Sigma and put it in PATH.')
    sigma = os.path.realpath(sigma)
    check_sigma(sigma)
    notices = [os.path.join(options.notices, name) for name in ('LICENSE', 'THIRD_PARTY_NOTICES.md')]
    for file in notices:
        os.path.isfile(file) or fail(f'{file} was not found. Give the folder with --notices.')
    installer = identity(options.installer_identity) if options.sign else None
    notary = profile(options.profile) if options.sign and not options.skip_notarize else None
    source, version, windows = player(sigma)
    name = f'apple2gs-{version}-macos-arm64' + ('' if options.sign else '-unsigned') + '.pkg'
    os.makedirs(options.output, exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        root, resources = os.path.join(work, 'root'), os.path.join(work, 'resources')
        lib, doc = 'usr/local/lib/apple2gs/', 'usr/local/share/doc/apple2gs/'
        files = {lib + 'sigma': sigma, doc + 'README.txt': os.path.join(ROOT, 'packaging/README-macos.txt'),
                 doc + 'LICENSE.txt': os.path.join(ROOT, 'LICENSE'), doc + 'licenses/FORTH-Sigma-LICENSE': notices[0],
                 doc + 'licenses/FORTH-Sigma-THIRD_PARTY_NOTICES.md': notices[1]}
        files.update({lib + window: os.path.join(ROOT, 'src', window) for window in windows})
        for file in sorted(os.listdir(os.path.join(ROOT, 'licenses'))):
            files[doc + 'licenses/' + file] = os.path.join(ROOT, 'licenses', file)
        for target, file in files.items():
            os.makedirs(os.path.dirname(os.path.join(root, target)), exist_ok=True)
            shutil.copyfile(file, os.path.join(root, target))
        start = os.path.join(root, 'usr/local/bin/apple2gs')
        os.makedirs(os.path.dirname(start))
        for path, text in ((start, START), (os.path.join(root, lib, 'apple2gs.fs'), source)):
            with open(path, 'w', encoding='utf-8', newline='\n') as f:
                f.write(text)
        for folder, _, names in os.walk(root):
            os.chmod(folder, 0o755)
            for file in names:
                path = os.path.join(folder, file)
                os.chmod(path, 0o755 if path in (start, os.path.join(root, lib, 'sigma')) else 0o644)
        # Without extended attributes: pkgbuild would make ._ files of them.
        run(['xattr', '-cr', root])
        # The copy must still be signed, and the program must run from any folder with the version of the package.
        check_sigma(os.path.join(root, lib, 'sigma'))
        said = run([start, '-V'], cwd=work, env={**os.environ, 'HOME': work}).strip()
        if said != f'Apple IIgs Emulator {version}':
            fail(f'the program gives "{said}", not version {version}.')
        run(['pkgbuild', '--root', root, '--identifier', IDENTIFIER, '--version', version, '--install-location', '/',
             '--ownership', 'recommended', os.path.join(work, 'component.pkg')])
        os.makedirs(resources)
        shutil.copyfile(os.path.join(ROOT, 'LICENSE'), os.path.join(resources, 'LICENSE.txt'))
        with open(os.path.join(work, 'distribution.xml'), 'w', encoding='utf-8') as f:
            f.write(DISTRIBUTION.format(version=version, least=LEAST_MACOS, id=IDENTIFIER))
        made = os.path.join(work, name)
        run(['productbuild', '--distribution', os.path.join(work, 'distribution.xml'), '--resources', resources, '--package-path', work]
            + (['--sign', installer, '--timestamp'] if installer else []) + [made])
        if installer:
            run(['pkgutil', '--check-signature', made])
        if notary:
            notarize(made, notary)
        package = os.path.join(os.path.abspath(options.output), name)
        shutil.copyfile(made, package)
    with open(package, 'rb') as f:
        print(package + '\nSHA256 ' + hashlib.sha256(f.read()).hexdigest())


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Build the Debian package of the standalone player, on the Linux it is for.

Needs Python 3.8, Forth Sigma in PATH and dpkg-deb. Writes dist/apple2gs_VERSION_ARCH.deb and prints its SHA-256.
The executable is made by build-app.py from the current source, or taken as it is with --program.

  /usr/bin/apple2gs                    the executable; it holds the Sigma runtime
  /usr/share/doc/apple2gs              copyright (LICENSE), README.txt and the notices in licenses

  python3 scripts/build-deb.py
  python3 scripts/build-deb.py --notices DIR    where LICENSE (or copyright) and THIRD_PARTY_NOTICES.md of Sigma are
"""
import argparse, hashlib, os, platform, re, shutil, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ARCHITECTURES = {'x86_64': 'amd64', 'aarch64': 'arm64', 'arm64': 'arm64'}
DESCRIPTION = '''Apple IIgs (ROM 01) emulator written in Forth
 Runs System 6.0.1, applications and games of the Apple IIgs, with sound.
 Hard disks (2IMG), 3.5-inch and 5.25-inch disks, the keyboard, the mouse
 and a gamepad are supported.
 .
 The ROMs and the disks of the Apple IIgs are not included.'''


def fail(text):
    sys.exit('Error: ' + text)


def run(command, **options):
    made = subprocess.run(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=300, **options)
    text = made.stdout.decode('utf-8', 'replace')
    if made.returncode:
        fail(f'{os.path.basename(command[0])} ended with {made.returncode}.\n{text}')
    return text


def notices(sigma, given):
    """The license files of Sigma: beside the executable (ZIP), or in the documents of its Debian package."""
    folder = os.path.dirname(os.path.realpath(sigma))
    places = [given] if given else [folder, os.path.join(folder, '../doc'), os.path.join(folder, '../../share/doc/sigma'),
                                    '/usr/share/doc/sigma']
    for place in places:
        for name in ('LICENSE', 'copyright'):
            files = os.path.join(place, name), os.path.join(place, 'THIRD_PARTY_NOTICES.md')
            if all(os.path.isfile(f) for f in files):
                return files
    fail('LICENSE and THIRD_PARTY_NOTICES.md of Forth Sigma were not found in ' + ', '.join(map(os.path.normpath, places))
         + '. Give their folder with --notices.')


def main():
    parser = argparse.ArgumentParser(description='Build the Debian package of the standalone player.')
    parser.add_argument('--sigma', default='sigma', help='the Forth Sigma to use (default: sigma in PATH)')
    parser.add_argument('--notices', metavar='DIR', help='the folder with the license files of Forth Sigma')
    parser.add_argument('--program', metavar='FILE', help='package this executable instead of building one')
    parser.add_argument('--output', metavar='DIR', default=os.path.join(ROOT, 'dist'), help='where the package goes (default: dist)')
    parser.add_argument('--maintainer', default=os.environ.get('DEB_MAINTAINER') or 'fukuyori <fukuyori@users.noreply.github.com>')
    options = parser.parse_args()
    if platform.system() != 'Linux':
        fail('the package is built on Linux, for the Linux it runs on.')
    arch = ARCHITECTURES.get(platform.machine()) or fail(f'no package is made for {platform.machine()}.')
    if not re.fullmatch(r'[^<>\n]+ <[^<>\s]+>', options.maintainer):
        fail('--maintainer must be "Name <address>".')
    sigma = shutil.which(options.sigma) or fail(f'{options.sigma} was not found. Install Forth Sigma and put it in PATH.')
    shutil.which('dpkg-deb') or fail('dpkg-deb was not found.')
    with open(os.path.join(ROOT, 'VERSION'), encoding='utf-8') as f:
        version = f.read().strip()
    if not re.fullmatch(r'\d+\.\d+\.\d+', version):
        fail('VERSION must hold one version number, such as 0.1.0.')
    license_file, third_party = notices(sigma, options.notices)
    program = options.program
    if not program:
        run([sys.executable, os.path.join(ROOT, 'scripts/build-app.py'), '--sigma', sigma])
        program = os.path.join(ROOT, 'build/app/apple2gs')
    os.makedirs(options.output, exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        root = os.path.join(work, 'root')
        files = {'usr/bin/apple2gs': program, 'usr/share/doc/apple2gs/copyright': os.path.join(ROOT, 'LICENSE'),
                 'usr/share/doc/apple2gs/README.txt': os.path.join(ROOT, 'packaging/README-linux.txt'),
                 'usr/share/doc/apple2gs/licenses/FORTH-Sigma-LICENSE': license_file,
                 'usr/share/doc/apple2gs/licenses/FORTH-Sigma-THIRD_PARTY_NOTICES.md': third_party}
        for name in sorted(os.listdir(os.path.join(ROOT, 'licenses'))):
            files['usr/share/doc/apple2gs/licenses/' + name] = os.path.join(ROOT, 'licenses', name)
        for name, source in files.items():
            target = os.path.join(root, name)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copyfile(source, target)
        # The packaged executable must run, with the version of the package.
        command = os.path.join(root, 'usr/bin/apple2gs')
        os.chmod(command, 0o755)
        said = run([command, '-V'], env={**os.environ, 'LOCALAPPDATA': work}).strip()
        if said != f'Apple IIgs Emulator {version}':
            fail(f'the executable gives "{said}", not version {version}.')
        size = sum((os.path.getsize(source) + 1023) // 1024 for source in files.values())
        os.makedirs(os.path.join(root, 'DEBIAN'))
        # The runtime is static. What it loads when it is there: sound, the windows for disks and gamepads, gamepads.
        control = (f'Package: apple2gs\nVersion: {version}\nArchitecture: {arch}\nMaintainer: {options.maintainer}\n'
                   f'Installed-Size: {size}\nRecommends: libpulse0 | libasound2t64 | libasound2, tk\nSuggests: libsdl3-0\n'
                   'Section: otherosfs\nPriority: optional\nHomepage: https://github.com/fukuyori/Apple2GSemu\n'
                   f'Description: {DESCRIPTION}\n')
        with open(os.path.join(root, 'DEBIAN/control'), 'w', encoding='utf-8', newline='\n') as f:
            f.write(control)
        for folder, _, names in os.walk(root):
            os.chmod(folder, 0o755)
            for name in names:
                os.chmod(os.path.join(folder, name), 0o755 if os.path.join(folder, name) == command else 0o644)
        # xz: older versions of dpkg do not read zstd, the default of Ubuntu.
        package = os.path.join(os.path.abspath(options.output), f'apple2gs_{version}_{arch}.deb')
        made = os.path.join(work, 'made.deb')
        run(['dpkg-deb', '--root-owner-group', '-Zxz', '--build', root, made])
        shutil.copyfile(made, package)
    with open(package, 'rb') as f:
        print(package + '\nSHA256 ' + hashlib.sha256(f.read()).hexdigest())


if __name__ == '__main__':
    main()

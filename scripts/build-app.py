#!/usr/bin/env python3
"""Build the standalone player as one executable, without PowerShell.

Needs only Python 3.8 and Forth Sigma in PATH. Writes build/app/apple2gs (apple2gs.exe on Windows), the same
as build-app.ps1, for use on this computer. The names of the source files and of the words to leave out are
read from app-source.ps1, so there is one list for both.

  python3 scripts/build-app.py
  python3 scripts/build-app.py --source-only build/parts.fs    write the Forth source and stop
"""
import argparse, hashlib, json, os, re, shutil, subprocess, sys, uuid

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WINDOWS = os.name == 'nt'


def read(path):
    with open(os.path.join(ROOT, path), encoding='utf-8-sig', newline='') as f:
        return f.read()


def one(pattern, text, what):
    found = re.findall(pattern, text, re.S)
    if len(found) != 1:
        sys.exit(f'{what} was found {len(found)} times in scripts/app-source.ps1, not once.')
    return found[0]


def expand(path):
    """The lines of a source file with the files it includes in their places."""
    for line in re.split(r'\r?\n', read(path)):
        match = re.match(r'INCLUDE (\S+)(.*)$', line, re.I)
        if match:
            yield from expand(match.group(1))
            if match.group(2).strip():
                yield match.group(2)
        else:
            yield line


ENDS = {'\\': '\n', '(': ')', 'S"': '"', '."': '"', 'ABORT"': '"'}


def remove_word(text, name):
    """The text without the definition of one word."""
    found = list(re.finditer(r'(?:(?<=\s)|(?<![\s\S])): ' + re.escape(name) + r'(?=\s)', text))
    if len(found) != 1:
        sys.exit(f'{name} must be defined once in the player source, not {len(found)} times.')
    at, token = found[0].end(), re.compile(r'\s*(\S+)')
    while True:
        match = token.match(text, at)
        if not match:
            sys.exit(f'The definition of {name} has no end.')
        at, word = match.end(), match.group(1).upper()
        if word == ';':
            return text[:found[0].start()] + text[at:]
        if word in ENDS:
            at = text.find(ENDS[word], at) + 1
            if not at:
                sys.exit(f'The definition of {name} has no end.')


def player_source():
    script = read('scripts/app-source.ps1').replace('\r\n', '\n')
    names = lambda key: re.findall(r"'([^']+)'", one(r'\$' + key + r'=@\((.*?)\)', script, f'The list ${key}'))
    unused = one(r"\$script:playerAppUnused=@'\n(.*?)\n'@", script, 'The list of unused words').split()
    head = re.findall(r"'([^']+)'", one(r'\$lines=@\((.*?GS-STATE-LOW\')\)', script, 'The start of the source'))
    extra = one(r"\$lines\+='(CREATE GS-STATE-EXTRA [^']+)'", script, 'The state area')
    version = read('VERSION').strip()
    if not re.fullmatch(r'\d+\.\d+\.\d+', version):
        sys.exit('VERSION must hold one version number, such as 0.1.0.')
    lines = head
    for name in names('machine'):
        lines += expand(f'src/{name}.fs')
        if name == 'apple2gs':
            lines.append('ALSO GS DEFINITIONS DECIMAL')
    lines += [extra, f': GS-APP-VERSION S" {version}" ;']
    for name in names('app'):
        lines += expand(f'src/{name}.fs')
    text = '\n'.join(lines)
    for name in unused:
        text = remove_word(text, name)
    return text + '\n', version


def write(path, text):
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(text)


def main():
    parser = argparse.ArgumentParser(description='Build the standalone player without PowerShell.')
    parser.add_argument('--sigma', default='sigma', help='the Forth Sigma to use (default: sigma in PATH)')
    parser.add_argument('--source-only', metavar='FILE', help='write the Forth source to FILE and stop')
    options = parser.parse_args()
    text, version = player_source()
    if options.source_only:
        write(options.source_only, text)
        return
    sigma = shutil.which(options.sigma)
    if not sigma:
        sys.exit(f'{options.sigma} was not found. Install Forth Sigma and put it in PATH.')
    relative = 'build/app-build-' + uuid.uuid4().hex
    work = os.path.join(ROOT, relative)
    target = os.path.join(ROOT, 'build', 'app', 'apple2gs.exe' if WINDOWS else 'apple2gs')
    os.makedirs(work)
    try:
        write(os.path.join(work, 'parts.fs'), text)
        write(os.path.join(work, 'build.fs'),
              f"INCLUDE {relative}/parts.fs\n' GS-APP-MAIN APP-ENTRY!\nSAVESYS {relative}/new.exe\nBYE\n")
        new = os.path.join(work, 'new.exe')
        # The executable starts with the memory size it was saved with.
        try:
            made = subprocess.run([sigma, '-m256M', f'{relative}/build.fs'], cwd=ROOT, stdin=subprocess.DEVNULL,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
        except subprocess.TimeoutExpired:
            sys.exit('Building the player timed out.')
        if made.returncode or not os.path.isfile(new):
            sys.exit('Building the player failed.\n' + made.stdout.decode('utf-8', 'replace'))
        if not WINDOWS:
            os.chmod(new, 0o755)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        os.replace(new, target)
        # The executable looks for it in its own folder. A copy that is the same may be in use, so it is left alone.
        sdl, beside = (os.path.join(os.path.dirname(p), 'SDL3.dll') for p in (sigma, target))
        if WINDOWS and os.path.isfile(sdl) and not (os.path.isfile(beside) and digest(sdl) == digest(beside)):
            shutil.copyfile(sdl, beside)
    finally:
        shutil.rmtree(work)
    print(json.dumps({'success': True, 'version': version, 'file': target, 'bytes': os.path.getsize(target),
                      'sha256': digest(target)}, indent=2, ensure_ascii=False))


def digest(path):
    with open(path, 'rb') as f:
        return hashlib.sha256(f.read()).hexdigest().upper()


if __name__ == '__main__':
    main()

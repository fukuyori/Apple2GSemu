"""The tests of the standalone player for tests/test.py. No window is opened and no save of the user is touched.

Each test builds an executable from the source of the player and a main program of tests/app/, starts it many
times with files made here, and checks its text, its exit code and the files it leaves. LOCALAPPDATA, where the
player keeps its settings and saves, is a folder of the test in every run.
"""
import datetime, hashlib, json, os, random, re, shutil, struct, subprocess, sys, tempfile, threading, time, zipfile, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WINDOWS = os.name == 'nt'
join = os.path.join


class Failure(Exception):
    pass


class Skip(Exception):
    pass


TESTS = {}
NEEDS = {}  # what a test cannot go without: rom, wish


def test(name, *needs):
    def add(make):
        TESTS[name], NEEDS[name] = make, needs
    return add


# Windows for changing disks and for the keys run hidden in Tk for some seconds, and locks are taken by the clock.
ALONE = ('app-disks', 'app-pad', 'app-save')

source, source_lock = [], threading.Lock()


def player_source():
    with source_lock:
        if not source:
            # The scripts that build the player also make its source: PowerShell on Windows, Bash elsewhere.
            with tempfile.TemporaryDirectory(dir=join(ROOT, 'build')) as folder:
                path = join(folder, 'parts.fs')
                if WINDOWS:
                    command = ['pwsh', '-NoProfile', '-Command', "$ErrorActionPreference='Stop'; . ./scripts/app-source.ps1; "
                               f"New-PlayerAppSource $PWD.Path 'build/{os.path.basename(folder)}'"]
                else:
                    command = ['bash', 'scripts/build-release.sh', '--source-only', path]
                made = subprocess.run(command, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
                if made.returncode or not os.path.isfile(path):
                    raise Failure('the source of the player was not made: ' + made.stdout.decode('utf-8', 'replace'))
                source.append(read_text(path))
        return source[0]


def read(path):
    with open(path, 'rb') as f:
        return f.read()


def read_text(path):
    return read(path).decode('utf-8') if os.path.isfile(path) else ''


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f:
        f.write(data.encode('utf-8') if isinstance(data, str) else data)
    return path


def flip(data, at, bits=1):
    changed = bytearray(data)
    changed[at] ^= bits
    return bytes(changed)


def put(data, at, value):
    changed = bytearray(data)
    changed[at:at + len(value)] = value
    return bytes(changed)


def image(blocks):
    """An empty 2IMG disk in ProDOS order."""
    return struct.pack('<4s4sHHIIIII', b'2IMG', b'TEST', 64, 1, 1, 0, blocks, 64, blocks * 512).ljust(64, b'\0') + bytes(blocks * 512)


def listing(folder):
    """Every file under a folder with the hash of its content."""
    return {join(top, n): hashlib.sha256(read(join(top, n))).hexdigest() for top, _, names in os.walk(folder) for n in names}


def folders(path):
    return [join(path, n) for n in sorted(os.listdir(path)) if os.path.isdir(join(path, n))]


def found(text, word):
    """What follows a word at the start of each of its lines, or after other output on it."""
    return [m.strip() for m in re.findall(word + r' ([^\n]*)', text)]


class Program:
    """A program that starts as soon as a slot is free; now=True: at once, for those that must run together."""

    def __init__(self, app, command, environment, now):
        self.app, self.command, self.now = app, command, now
        self.environment = {**os.environ, 'LOCALAPPDATA': app.path('local'), **environment}
        self.process, self.killed, self.exit, self.text, self.error = None, False, None, '', ''
        self.lock = threading.Lock()
        self.thread = threading.Thread(target=self.run, daemon=True)
        self.thread.start()

    def run(self):
        if self.now:
            return self.go()
        with self.app.slots:
            self.go()

    def go(self):
        flags = {'creationflags': subprocess.CREATE_NO_WINDOW} if WINDOWS else {}
        start = time.monotonic()
        with self.lock:
            if self.killed:
                return
            try:
                self.process = subprocess.Popen(self.command, cwd=ROOT, env=self.environment, stdin=subprocess.DEVNULL,
                                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, **flags)
            except OSError as why:
                self.error = str(why)
                return
        try:
            out, err = self.process.communicate(timeout=self.app.limit)
        except subprocess.TimeoutExpired:
            self.process.kill()
            out, err = self.process.communicate()
            self.error = f'took more than {self.app.limit} seconds'
        self.exit = self.process.returncode
        self.text = (out + err).decode('utf-8', 'replace').replace('\r', '')
        self.app.seconds += time.monotonic() - start

    def wait(self):
        self.thread.join()
        if self.error:
            raise Failure(f'{" ".join(self.command)}: {self.error}\n{self.text}')
        return self

    def running(self):
        return self.process is not None and self.process.poll() is None

    def kill(self):
        with self.lock:
            self.killed = True
        if self.running():
            self.process.kill()
        self.thread.join()


class App:
    """What one test works with: its folder, its executable and the count of its checks."""

    def __init__(self, work, options, sigma, slots):
        self.relative, self.work, self.options, self.sigma, self.slots = work, join(ROOT, work), options, sigma, slots
        self.limit, self.checks, self.seconds, self.programs, self.report = options.timeout, 0, 0.0, [], []
        self.program = ''
        self.rom, self.mcu_rom = self.file(options.rom), self.file(options.mcu_rom)
        self.machine = ['--rom', self.rom, '--mcu-rom', self.mcu_rom]

    def file(self, name):
        return os.path.abspath(name) if name else ''

    def path(self, *names):
        return join(self.work, *names)

    def new(self, name, data):
        return write(self.path(name), data)

    def check(self, good, message):
        self.checks += 1
        if not good:
            raise Failure(message)

    def start(self, arguments=(), environment={}, program='', now=False):
        started = Program(self, [program or self.program, *arguments], environment, now)
        self.programs.append(started)
        return started

    def close(self):
        for program in self.programs:
            program.killed = True  # those that wait for a slot do not start any more
        for program in self.programs:
            program.kill()

    def build(self, name, text='', player=True):
        """Makes name.exe of tests/app/name.fs, or of the text, after the source of the player."""
        target = f'{self.relative}/{name}.exe'
        if player:
            self.new('parts.fs', player_source())
            text = f'INCLUDE {self.relative}/parts.fs\n' + text
        if 'T-MAIN ' not in text:
            text += f'INCLUDE tests/app/{name}.fs\n'
        self.new(f'{name}.fs', f"{text}' T-MAIN APP-ENTRY!\nSAVESYS {target}\nBYE\n")
        made = self.start(['-m256M', f'{self.relative}/{name}.fs'], program=self.sigma)
        return made, self.path(f'{name}.exe')

    def built(self, building):
        made, path = building
        made.wait()
        if made.exit or not os.path.isfile(path):
            raise Failure(f'Building the player failed.\n{made.text}')
        if not WINDOWS:
            os.chmod(path, 0o755)
        self.program = path
        return path

    def pram(self):
        """The settings image of --pram, or one with nothing but a mark at the place the tests look at."""
        return self.file(self.options.pram) or self.new('pram-input.bin', put(bytes(256), 200, b'\7'))

    def until(self, condition, seconds=60):
        end = time.monotonic() + seconds
        while time.monotonic() < end and not condition():
            time.sleep(0.05)
        return condition()


def run(name, work, options, sigma, slots):
    """Runs one test; returns the count of its checks, its seconds and what it reports."""
    for path in (options.rom, options.mcu_rom) if 'rom' in NEEDS[name] else ():
        if not os.path.isfile(path):
            raise Skip(f'needs {path}')
    # Forth Sigma also finds wish in other places: of Git for Windows, Homebrew and MacPorts.
    if 'wish' in NEEDS[name] and not WINDOWS and not (os.environ.get('SIGMA_WISH') or shutil.which('wish') or any(
            os.path.isfile(p + '/bin/wish') for p in ('/opt/homebrew', '/usr/local', '/opt/local'))):
        raise Skip('needs wish (Tcl/Tk)')
    app = App(work, options, sigma, slots)
    try:
        TESTS[name](app)
    finally:
        app.close()
    # The executables and the states of the machine are large.
    for top, _, names in os.walk(app.work):
        for n in names:
            if n.endswith('.exe') or n == 'state.bin' or re.fullmatch(r'slot-\d\.bin', n):
                os.remove(join(top, n))
    return app.checks, app.seconds, app.report


@test('app-cli')
def cli(app):
    """The command line. Without the rest of the player."""
    version = read_text(join(ROOT, 'VERSION')).strip()
    app.built(app.build('cli', f': GS-APP-VERSION S" {version}" ;\n', player=False))
    running = []

    def case(arguments, code, contains, excludes=()):
        running.append((app.start(arguments), arguments, code, contains, excludes))

    least = ['--rom', 'r.bin', '--mcu-rom', 'm.bin']
    need = least + ['--pram', 'p.bin']
    options = ['--rom', '--mcu-rom', '--pram', '--disk', '--floppy35', '--floppy525', '--char-rom', '--state-dir', '--script',
               '--resume', '--no-save', '--no-sound', '--interleave3', '--help', '-V']
    title = f'Apple IIgs Emulator {version}'
    # The help lists every option the program knows, and wins over errors.
    case(['--help'], 0, options + [title], ['START', 'apple2gs: '])
    case(['--bad', '--help'], 0, ['使い方'], ['不明'])
    case(['-V'], 0, [title + '\n'], ['使い方'])
    case(need + ['-V'], 0, [title + '\n'], ['使い方', 'START'])
    case(need + ['--version'], 1, ['不明な指定です: --version'], ['START'])
    known = re.findall(r'S" (-[A-Za-z0-9-]+)" GS-APP-OPTION:', read_text(join(ROOT, 'src', 'app-cli.fs')))
    app.check(known == options, 'This test does not cover the same options as src/app-cli.fs.')
    # What is missing is named.
    case([], 1, ['必要な指定がありません: --rom', '必要な指定がありません: --mcu-rom', '使い方: apple2gs'], ['必要な指定がありません: --pram'])
    case(['--rom', 'r.bin', '--pram', 'p.bin'], 1, ['必要な指定がありません: --mcu-rom'],
         ['必要な指定がありません: --rom', '必要な指定がありません: --pram'])
    # The settings may be left out.
    case(least, 0, ['START', '--rom=[r.bin]\n', '--mcu-rom=[m.bin]\n'], ['--pram=', '必要'])
    case(least + ['--pram'], 1, ['値がありません: --pram'], ['START'])
    # Values arrive unchanged, in any order.
    case(need, 0, ['START', '--rom=[r.bin]\n', '--mcu-rom=[m.bin]\n', '--pram=[p.bin]\n'], ['--disk=', '--no-save='])
    case(['--no-sound', '--floppy525', 'a b.dsk', '--pram', '日本語 フォルダー/設 定.bin', '--mcu-rom', 'C:\\x y\\m.bin', '--rom', '-r'], 0,
         ['START', '--floppy525=[a b.dsk]\n', '--pram=[日本語 フォルダー/設 定.bin]\n', '--mcu-rom=[C:\\x y\\m.bin]\n', '--rom=[-r]\n',
          '--no-sound=[]'])
    case(need + ['--disk', 'h.zip', '--floppy35', 'f.2mg', '--char-rom', 'c.bin', '--state-dir', 's', '--resume', '--interleave3'], 0,
         ['--disk=[h.zip]\n', '--floppy35=[f.2mg]\n', '--char-rom=[c.bin]\n', '--state-dir=[s]\n', '--resume=[]', '--interleave3=[]'])
    # Without the reader of the script the program only takes its name.
    case(need + ['--script', 's.boot'], 0, ['START'], ['不明'])
    case(need + ['--script'], 1, ['値がありません: --script'], ['START'])
    # Mistakes.
    case(need + ['--bad'], 1, ['不明な指定です: --bad', '--help'], ['START'])
    case(need + ['game.2mg'], 1, ['不明な指定です: game.2mg'], ['START'])
    case(need + [''], 1, ['不明な指定です: '], ['START'])
    case(need + ['--ROM'], 1, ['不明な指定です: --ROM'], ['START'])
    case(need + ['--disk'], 1, ['値がありません: --disk'], ['START'])
    case(need + ['--disk', ''], 1, ['値がありません: --disk'], ['START'])
    case(need + ['--disk', '--no-save'], 1, ['値がありません: --disk'], ['START'])
    case(need + ['--rom', 'r2.bin'], 1, ['同じ指定が2回あります: --rom'], ['START'])
    case(need + ['--floppy35', 'f.2mg'], 1, ['--floppy35には--diskも必要です。'], ['START'])
    case(need + ['--no-save', '--state-dir', 's'], 1, ['--no-saveと--state-dirは一緒に使えません。'], ['START'])
    case(need + ['--no-save', '--resume'], 1, ['--no-saveと--resumeは一緒に使えません。'], ['START'])
    check_cases(app, running)


def check_cases(app, running):
    """Exit code, texts that must be there and texts that must not, for each run."""
    for program, what, code, contains, excludes in running:
        result = program.wait()
        app.check(result.exit == code, f'exit {result.exit}, expected {code}: {what}\n{result.text}')
        for text in contains:
            app.check(text in result.text, f"missing '{text}': {what}\n{result.text}")
        for text in [*excludes, 'DEPTH']:
            app.check(text not in result.text, f"unexpected '{text}': {what}\n{result.text}")


# The step whose screen shows it, what it proves, and lines expected in this order.
MONITOR = (
    (0, 'startup screen', ['Check startup device!']),
    (4, 'Control-Reset reaches BASIC', [r'^\]']),
    (5, 'BASIC calculates', [r'^\]print 6\*7$', '^42$', r'^\]']),
    (7, 'BASIC runs a program', [r'^\]10 print 123\*1000$', r'^\]run$', '^123000$', r'^\]']),
    (8, 'CALL -151 enters the Monitor', [r'^\]call -151$', r'^\*']),
    (10, 'the Monitor stores and shows memory', [r'^\*300:a9 c1 20 ed fd 60$', r'^\*300\.305$', '^00/0300:A9 C1 20 ED FD 60', r'^\*']),
    (11, 'the Monitor disassembles', ['00/0300: A9 C1 +LDA +#C1', '00/0302: 20 ED FD +JSR +FDED', '00/0305: 60 +RTS', r'^\*']),
    (12, 'the Monitor runs code', [r'^\*300g$', '^A$', r'^\*']),
    (14, 'Control-C returns to BASIC with the program kept', [r'^\]list$', r'10 +PRINT 123 \* 1000', r'^\]']),
    (15, 'the Monitor is entered again', [r'^\]call -151$', r'^\*']),
    (20, 'the macOS chord is Control-Reset too', [r'^\*', r'^\]list$', r'10 +PRINT 123 \* 1000', r'^\]']),
    (21, 'an empty game port reads 255', [r'^\]print pdl\(0\) - 5$', '^250$', r'^\]']))
# The step, then what the 65C816 reads just before the key change of the step: Command (C061), Option (C062), a key is held (C010).
MONITOR_KEYS = ['21 0 0 0', '22 0 0 1', '23 1 0 1', '24 1 1 1', '25 0 1 1', '26 0 0 1', '27 0 0 0', '28 1 0 0', '29 1 0 1', '30 0 0 1']


@test('monitor-basic', 'rom')
def monitor_basic(app):
    """BASIC and the Monitor of the real ROM, used with keys on the ADB keyboard, on the fast and on the older 65C816."""
    app.built(app.build('monitor'))
    for core, program in [(core, app.start(app.machine, {'T_REFERENCE': core})) for core in ('', '1')]:
        text = program.wait().text
        app.check(program.exit == 0 and found(text, 'END') == ['1 0'], f'The player did not end by itself.\n{text[-1500:]}')
        keys = '0 -1' if sys.platform == 'darwin' else '-1 0'
        app.check(found(text, 'F1') == [keys], f"The disk window with Control+F1 and Option+F1: {found(text, 'F1')}")
        screens, step = {}, -1
        for line in text.split('\n'):
            if line.startswith('MB-STEP '):
                step = int(line.split()[1])
                screens[step] = []
            elif re.match(r'MB\| .*\|$', line):
                screens[step].append(line[4:-1].rstrip())
        app.check(found(text, 'MB-SWITCHES') == MONITOR_KEYS, f"Command and Option with another key held: {found(text, 'MB-SWITCHES')}")
        for step, what, patterns in MONITOR:
            lines = iter(screens.get(step, []))
            good = all(any(re.search(p, line, re.I) for line in lines) for p in patterns)
            app.check(good, f"{what} ({'older' if core else 'fast'} core), step {step}:\n" + '\n'.join(screens.get(step, [])))


@test('app-reset', 'rom')
def reset(app):
    """Control-Reset while the guest uses the interrupts of keyboard and mouse: the ROM must start again. With --disk of
    System 6 also from the Finder, which must come back with the same picture; --pictures says when it is there (4300)."""
    app.built(app.build('reset'))
    disk, at = app.file(app.options.disk), app.options.pictures or 4300
    runs = [app.start(app.machine, {'T_AT': '400', 'T_ENABLE': enable, 'T_AFTER': '600'}) for enable in ('0', '84')]
    if disk:
        runs.append(app.start([*app.machine, '--disk', disk], {'T_AT': str(at), 'T_ENABLE': '0', 'T_AFTER': str(at - 1)}))
    for number, program in enumerate(runs):
        text = program.wait().text
        app.check(program.exit == 0 and found(text, 'END') == ['0 0'], f'run {number} did not end by itself.\n{text[-1500:]}')
        shows = [line.split() for line in found(text, 'SHOW')]
        app.check(len(shows) == 2, f'run {number}: {shows}')
        if number < 2:
            prompts = [part.count('\n| ]') for part in text.split('SHOW ')[1:]]
            app.check(prompts == [0, 1], f'BASIC after the reset, run {number}: {prompts}\n{text}')
            app.check(number == 0 or (shows[0][1] == '84' and shows[1][1] != '84'), f'the interrupts of C027: {shows}')
        else:
            app.check(shows[0][2] == shows[1][2] == '128' and shows[0][3] == shows[1][3], f'the Finder comes back: {shows}')


@test('app-script', 'rom')
def script(app):
    """The start script: settings, mistakes, and commands run by the real ROM."""
    app.built(app.build('script'))
    count, running = [0], []

    def start(text, options=(), do='show'):
        count[0] += 1
        return app.start(['--script', app.new(f's{count[0]}.boot', text), *options], {'T_DO': do})

    def case(text, options, code, contains, excludes=()):
        running.append((start(text, options), f"{text[:300]!r} {options}", code, contains, excludes))

    # The long runs with the ROM go on while the short ones are checked.
    app.new('a.dsk', bytes(143360))
    app.new('b.dsk', put(bytes(143360), 0, b'\1'))
    machine = f'ROM "{app.rom}"\nMCU-ROM "{app.mcu_rom}"\nNO-SAVE\n'
    typed = start(machine + '''WAIT "Check startup device"
RESET
TIMEOUT 30000
WAIT "]"
TYPE "PRINT 6*7"
WAIT "42"
TYPE "PR#3"
SLEEP 1000
TYPE "PRINT "a+B";CHR$(33)"
WAIT "a+B!"
KEY SHIFT+1
KEY z
KEY +
KEY RETURN
WAIT "ERROR"''', do='9000')
    late = start(machine + 'TIMEOUT 2000\nWAIT "no such text"\nRESET', do='1000')
    swap = start(machine + 'FLOPPY525 "a.dsk"\nSLEEP 100\nINSERT 525 "b.dsk"\nEJECT 35\nKEY COMMAND+OPTION+A 200', do='1000')
    out = start(machine + 'FLOPPY525 "a.dsk"\nEJECT 525', do='1000')
    gone = start(machine + 'SLEEP 0\nINSERT 525 "none.dsk"', do='1000')

    least, here = 'ROM "r"\nMCU-ROM "m"\n', app.path('')
    # Settings; names are relative to the folder of the script.
    case(least, [], 0, [f'--rom=[{here}r]', f'--mcu-rom=[{here}m]', 'COMMANDS 0'], ['--disk='])
    case('\ufeff# x\r\n\r\n  ROM   "日 本/r"  \r\nMCU-ROM "C:\\m"\r\nDISK "/d"\r\nFLOPPY35 "\\f"\r\nCHAR-ROM "..\\c"\r\nNO-SOUND\r\n'
         'INTERLEAVE3\r\nPRAM "p"\r\nRESUME', [], 0,
         [f'--rom=[{here}日 本/r]', '--mcu-rom=[C:\\m]', '--disk=[/d]', '--floppy35=[\\f]', f'--char-rom=[{here}..\\c]', '--no-sound=[]',
          '--interleave3=[]', f'--pram=[{here}p]', '--resume=[]'])
    case(least, ['--rom', 'other', '--disk', 'd'], 0, ['--rom=[other]', f'--mcu-rom=[{here}m]', '--disk=[d]'])
    case(least + 'FLOPPY525 "f"\nSTATE-DIR "s"\nWAIT "x"', [], 0, [f'--floppy525=[{here}f]', f'--state-dir=[{here}s]', 'COMMANDS -1'])
    case('', ['--rom', 'r', '--mcu-rom', 'm'], 0, ['--rom=[r]'])
    # Mistakes name the line, before anything starts.
    case('ROM "r"', [], 1, ['必要な指定がありません: --mcu-rom'], ['COMMANDS'])
    case(least + 'FLOPPY35 "f"', [], 1, ['--floppy35には--diskも必要です。'])
    case(least + 'RESUME\nRESET', [], 1, ['--resumeと、スクリプトの操作は一緒に使えません。'])
    case(least + 'RESET', ['--resume'], 1, ['一緒に使えません'])
    twice, form, unknown, key = '同じ設定が2回あります', '書き方が違います', '不明な命令です', '入力できない文字かキーです'
    for line, why in (
            ('MCU-ROM "x"', twice), ('NO-SAVE x', form), ('DISK d', form), ('DISK ""', form), ('DISK "', form), ('rom "x"', unknown),
            ('SCRIPT "x"', unknown), ('HELP', unknown), ('JUMP 1', unknown), ('WAIT "a', form), ('WAIT ""', form), ('SLEEP', form),
            ('SLEEP 1x', form), ('SLEEP -1', form), ('SLEEP 12345678', form), ('RESET 1', form), ('KEY', key), ('KEY F1', key),
            ('KEY COMMAND+', key), ('KEY A x', form), ('TYPE "あ"', key), ('INSERT 3 "a"', form), ('INSERT 35', form),
            ('EJECT 35 "a"', form), (f'WAIT "{"a" * 81}"', form)):
        case(f'{least}\n# x\n{line}', [], 1, [f'スクリプトの5 行目: {why}'], ['COMMANDS'])
    case(least + 'RESET\nDISK "d"', [], 1, ['スクリプトの4 行目: 設定は、最初の操作より前に書きます'])
    case(least + 'KEY +\nKEY COMMAND++ 100\nKEY SHIFT+CONTROL+ESC\nTYPE ""\nTYPE "a"b \\~|"\nTIMEOUT 9999999\nEJECT 525\n'
         f'WAIT "{"a" * 80}"', [], 0, ['COMMANDS -1'])
    case('#' * 16385, [], 1, ['ファイルの大きさが違います'])
    check_cases(app, running)
    result = app.start(['--script', app.path('none')], {'T_DO': 'show'}).wait()
    app.check(result.exit == 1 and 'ファイルを開けません' in result.text, f'no script: {result.text}')

    # The commands.
    ended = 'スクリプトが終わりました。'
    result = typed.wait()
    app.check(result.exit == 0 and ended in result.text and 'HELD 0 ON 0 FRONT -1' in result.text, f'typing: {result.text}')
    for part in ('a+B!', ']!z+'):
        app.check(part in result.text, f'typing, {part}: {result.text}')
    result = late.wait()
    app.check(result.exit == 0 and 'スクリプトの5 行目: 時間内に文字が表示されませんでした' in result.text
              and 'このまま操作できます' in result.text and ended not in result.text, f'timeout: {result.text}')
    result = swap.wait()
    app.check(result.exit == 0 and all(t in result.text for t in (ended, 'DRIVES none b.dsk', 'HELD 0')), f'insert: {result.text}')
    result = out.wait()
    app.check(result.exit == 0 and all(t in result.text for t in (ended, 'DRIVES none none')), f'eject: {result.text}')
    result = gone.wait()
    app.check(result.exit == 0 and 'スクリプトの5 行目: ディスクを入れられません' in result.text, f'no disk: {result.text}')


@test('app-save', 'rom')
def save(app):
    """What the player keeps between runs."""
    app.built(app.build('keeper'))
    pram = app.pram()
    first = read(pram)[200]
    disk, other = app.new('disk.2mg', image(32)), app.new('other.2mg', image(33))
    floppy35, floppy525 = app.new('floppy35.2mg', image(1600)), app.new('floppy525.dsk', bytes(143360))
    base = app.machine + ['--pram', pram]
    floppies = ['--floppy35', floppy35, '--floppy525', floppy525]
    media = ['--disk', disk] + floppies

    def start(state, options, value=0, end=0, ready='', now=False):
        return app.start(base + options + (['--state-dir', state] if state else []),
                         {'T_VALUE': str(value), 'T_END': str(end), 'T_READY': ready}, now=now)

    def keeper(state, options, value=0, end=0, now=False):
        return start(state, options, value, end, now=now).wait()

    def good(result, code, text, message):
        app.check(result.exit == code and text in result.text and 'DEPTH' not in result.text,
                  f'{message}: exit {result.exit}, {result.text}')

    exists = os.path.exists
    # Each run finds what the last one wrote; the two slots take turns.
    state = app.path('state 保存')
    good(keeper(state, media, 11), 0, 'FOUND 0 0 0 ', 'the first run starts from the files')
    set1 = folders(state)[0]
    one, two = join(set1, '1'), join(set1, '2')
    app.check(exists(join(one, 'save.dat')) and not exists(two) and not exists(join(set1, 'lock')),
              'the first save is in slot 1 and the lock is gone')
    good(keeper(state, media, 22), 0, 'FOUND 11 11 11 ', 'the second run')
    app.check(exists(join(two, 'save.dat')) and not exists(join(two, 'save.new')), 'the second save is in slot 2')
    before = listing(one)
    good(keeper(state, media), 0, 'FOUND 22 22 22 ', 'the third run')
    app.check(listing(one) != before, 'the third save is in slot 1 again')
    good(keeper(state, media, 33), 0, 'FOUND 22 22 22 ', 'a run without changes keeps the state')
    # The saved files are ordinary images: the original with only the written part changed.
    app.check(read(join(two, 'disk.2mg')) == put(read(disk), 64 + 5 * 512, bytes([33] * 512)), 'the saved disk is a complete 2IMG')
    app.check(read(join(two, 'floppy35.2mg')) == put(read(floppy35), 64 + 1500 * 512, bytes([33] * 512)),
              'the saved 3.5-inch disk is a complete 2IMG')
    app.check(read(join(two, 'floppy525.dsk')) == put(read(floppy525), 20 * 4096, bytes([33] * 4096)),
              'the saved 5.25-inch disk is a complete image')

    # Which save belongs to which files: the content decides, not the name.
    copy = app.new('copy.2mg', read(disk))
    good(keeper(state, ['--disk', copy] + floppies), 0, 'FOUND 33 33 33 ', 'the same content under another name')
    good(keeper(state, ['--disk', other] + floppies, 44), 0, 'FOUND 0 0 0 ', 'another disk has a save of its own')
    good(keeper(state, ['--disk', disk], 55), 0, 'FOUND 0 ', 'the disk alone has a save of its own')
    good(keeper(state, [], 66), 0, f'SET {first} FOUND ', 'no disk at all')
    app.check(len(folders(state)) == 4, 'four sets of files, four folders')
    good(keeper(state, media), 0, 'FOUND 33 33 33 ', 'the first set is unchanged by the others')

    # The settings are one text file for every run, whatever the disks and --state-dir are.
    local = app.path('settings 設定')
    settings, last = join(local, 'Apple2gs', 'settings.txt'), [None]

    def setter(options, value=0, end=0, ready='', now=False):
        return app.start(app.machine + options, {'T_VALUE': str(value), 'T_END': str(end), 'T_READY': ready, 'LOCALAPPDATA': local}, now=now)

    def setting(options, value, end, code, text, message):
        last[0] = setter(options, value, end).wait()
        good(last[0], code, text, message)

    def kept():
        line = re.search(r'^PRAM ([0-9A-F]{512}) ', read_text(settings), re.M)
        return bytes.fromhex(line.group(1))[200] if line else -1

    setting(media, 71, 0, 0, 'SET 0 FOUND 0 0 0 ', 'no settings yet')
    app.check(kept() == 71, 'the settings are written')
    setting(media, 72, 0, 0, 'SET 71 FOUND 71 71 71 ', 'the settings are read, and changing them does not lose the disks')
    app.check(len(folders(join(local, 'Apple2gs'))) == 1, 'one folder for one set of disks')
    app.check(not any(os.path.basename(f) == 'pram.bin' for f in listing(join(local, 'Apple2gs'))), 'no settings among the saved disks')
    setting(media + ['--pram', pram], 80, 0, 0, f'SET {first} FOUND 72 72 72 ', '--pram is for this run, with the same disks')
    setting(media + ['--no-save'], 81, 0, 0, 'SET 72 FOUND 0 0 0 ', '--no-save reads the settings')
    app.check(kept() == 72, 'neither of them wrote the settings')
    setting(['--disk', other, '--state-dir', app.path('state4')], 73, 2, 1, 'SET 72 FOUND 0 ',
            'other disks and another folder have the same settings')
    app.check(kept() == 73, 'the settings are kept after an error')
    # Killed programs: what was set is in the file already. Two at the same time leave one good file.
    ready1, ready2, pad = app.path('ready1'), app.path('ready2'), 'PAD common ' + '2C' * 40
    write(settings, read(settings) + f'{pad}\r\n# note\r\n'.encode())
    pair = [setter(['--disk', disk], 74, 5, ready1, True), setter(['--disk', other], 74, 5, ready2, True)]
    app.check(app.until(lambda: exists(ready1) and exists(ready2)), 'two programs have changed the settings')
    for program in pair:
        program.kill()
    text = read_text(settings)
    app.check(kept() == 74 and pad in text and '# note' in text and len(re.findall('^PRAM ', text, re.M)) == 1,
              f'written before the end: {text}')
    # Damage: the usual values, a message, and the old file under another name.
    bad, unread = join(local, 'Apple2gs', 'settings.bad'), '設定を読めない'
    broken = re.sub(r'^PRAM ..', 'PRAM G0', text, flags=re.M)
    write(settings, broken)
    setting(media, 75, 0, 0, 'SET 0 FOUND ', 'a damaged line')
    app.check(unread in last[0].text and kept() == 75 and 'PAD common' in read_text(settings) and read_text(bad) == broken,
              f'only that line is lost: {last[0].text}')
    write(settings, 'something else')
    setting(media, 76, 0, 0, 'SET 0 FOUND ', 'another file in its place')
    app.check(unread in last[0].text and kept() == 76 and read_text(bad) == 'something else', 'the usual values in a new file')
    write(settings, b'\xef\xbb\xbf' + read(settings))
    setting(media, 0, 0, 0, 'SET 76 FOUND ', 'a file saved with the mark of UTF-8')
    write(settings, b'\xef')
    setting(media, 0, 0, 0, 'SET 0 FOUND ', 'a file of one byte')
    os.remove(settings)
    os.mkdir(settings)
    setting(media, 77, 0, 0, 'SET 0 FOUND ', 'a folder in place of the file')
    app.check('設定を保存できませんでした' in last[0].text, f'the reason is shown: {last[0].text}')

    # No save: neither read nor written.
    before = listing(state)
    good(keeper('', media + ['--no-save'], 77), 0, 'FOUND 0 0 0 ', '--no-save starts from the files')
    # After an error, or when the guest stops the CPU, the last save stays.
    good(keeper(state, media, 77, 2), 1, '番号 -4999', 'an error')
    good(keeper(state, media, 77, 3), 1, '保存していません', 'a stopped CPU')
    good(keeper(state, media, 77, 4), 1, '保存できませんでした', 'a disk command that failed')
    app.check(listing(state) == before, 'none of these runs changed a save')

    # Only one run at a time for one set of files; a run that was killed leaves nothing to clean up. The player keeps
    # a second run away only on Windows (USER_GUIDE.md), so the checks of that are left out elsewhere.
    ready = app.path('ready')
    holder = start(state, media, 0, 1, ready, True)
    app.check(app.until(lambda: exists(ready)), 'the first of two runs is going')
    if WINDOWS:
        good(keeper(state, media, 88, now=True), 1, '別のapple2gsで使用中', 'the second run with the same files')
    good(keeper(state, ['--disk', disk], now=True), 0, 'FOUND 55 ', 'a run with other files at the same time')
    app.check(holder.running(), 'the first run goes on')
    holder.kill()
    app.check(exists(join(set1, 'lock')), 'the killed run left its lock')
    good(keeper(state, media), 0, 'FOUND 33 33 33 ', 'the next run after a killed one')
    # Four programs take the lock again and again: no two may have it at the same time.
    # Then the same with every attempt of the four in the same microsecond.
    for step in (0, 10000) if WINDOWS else ():
        at = str(time.time_ns() // 1000 + 1500000)
        many = [app.start(base + media + ['--state-dir', app.path('race')], {'T_AT': at, 'T_STEP': str(step)}, now=True) for _ in range(4)]
        took = sorted((int(a), int(b)) for p in many for a, b in re.findall(r'TOOK (\d+) (\d+)', p.wait().text))
        # One that comes late may take the lock after another gave it back; only times that overlap are wrong.
        end = overlaps = 0
        for start_time, end_time in took:
            overlaps += start_time < end
            end = max(end, end_time)
        app.check(len(took) >= 50 and not overlaps,
                  f'the lock has one owner (step {step}): {len(took)} taken, {overlaps} while another had it')

    # A save that did not finish has no record: the one before it is used, and its slot is written again.
    state2 = app.path('state2')
    keeper(state2, media, 1)
    keeper(state2, media, 2)
    set2 = folders(state2)[0]
    one, two = join(set2, '1'), join(set2, '2')
    os.remove(join(two, 'save.dat'))
    write(join(two, 'disk.2mg'), b'\1\2\3')
    write(join(two, 'save.new'), b'\1\2\3')
    good(keeper(state2, media, 3), 0, 'FOUND 1 1 1 ', 'after a save that did not finish')
    good(keeper(state2, media), 0, 'FOUND 3 3 3 ', 'the slot was written again')
    # A save that cannot be written: the last one stays.
    older, newer = sorted((one, two), key=save_number)
    os.remove(join(older, 'floppy35.2mg'))
    os.mkdir(join(older, 'floppy35.2mg'))
    good(keeper(state2, media, 4), 1, '保存できませんでした。前回の保存は残っています', 'a save that fails')
    good(keeper(state2, media, 0, 3), 1, 'FOUND 3 3 3 ', 'the save before the failed one')
    os.rmdir(join(older, 'floppy35.2mg'))
    good(keeper(state2, media, 5), 0, 'FOUND 3 3 3 ', 'saving works again')

    # Damage is reported, never passed over in silence, and nothing is changed.
    newer, older = older, newer
    for file in ('disk.2mg', 'floppy35.2mg', 'floppy525.dsk', 'save.dat'):
        path = join(newer, file)
        intact = read(path)
        for name, damaged in ((f'{file} with one bit changed', flip(intact, 100)), (f'{file} cut short', intact[:-1]),
                              (f'{file} too long', intact + b'\0')):
            write(path, damaged)
            before = listing(set2)
            result = keeper(state2, media, 9)
            good(result, 1, '保存データを読めません', name)
            app.check(newer.replace('\\', '/') in result.text.replace('\\', '/'), f'{name} names the folder: {result.text}')
            app.check(listing(set2) == before, f'{name} changes nothing')
        write(path, intact)
    os.rename(newer, app.path('moved'))
    good(keeper(state2, media), 0, 'FOUND 3 3 3 ', 'the other save, after the damaged folder is moved away')
    # A folder that cannot be made.
    good(keeper(app.new('blocked', b'\1'), media), 1, '保存先のフォルダーを作れません', 'a file in place of the folder')


def save_number(slot):
    return struct.unpack_from('<q', read(join(slot, 'save.dat')), 8)[0]


def marked(app):
    """Disks that differ in the byte the programs show: the path of each by its letter."""
    disks = {n: app.new(f'{n}.2mg', put(image(1600), 64 + 1500 * 512, bytes([v]))) for n, v in (('a', 1), ('b', 2), ('c', 3))}
    disks.update({n: app.new(f'{n}.dsk', put(bytes(143360), 20 * 4096, bytes([v]))) for n, v in (('d', 4), ('f', 5))})
    disks['hard'] = app.new('hard.2mg', image(32))
    return disks


@test('app-slots', 'rom')
def slots(app):
    """The five saved states: F1 saves, F2 and F3 choose, F4 goes back. After going back, the machine must do the same
    as it did after the save: in the same run, in a later one, and after disks were changed."""
    app.built(app.build('slots'))
    disk = marked(app)
    a, b, d, f = (disk[n] for n in 'abdf')
    disks = ['--disk', disk['hard'], '--floppy35', a, '--floppy525', d]

    def start(state, *steps, options=disks):
        keep = ['--state-dir', app.path(state)] if state else ['--no-save']
        return app.start(app.machine + options + keep, {'T_DO': '|'.join(steps)})

    def text_of(program, name):
        result = program.wait()
        app.check(result.exit == 0, f'{name}: exit {result.exit}, {result.text}')
        return result.text

    def same(items, expected, name):
        app.check(items == expected, f'{name}: {" / ".join(items)}')

    say = 'Apple IIgs Emulator - スロット '
    # First runs, independent of each other.
    one = start('one', '60', 'w2=9', 'k58', 't', '60', 's', '?', f'>2={b}', '400', 'w2=7', '?', 'k61', 't', '?', '60', 's')
    two = start('two', 'w2=6', f'>2={b}', f'>3={f}', '400', 'w2=7', 'w3=8', '?', 'k58', '60', 's')
    pending = start('pending', '60', f'>2={b}', '100', 'k58', '300', '?', 's', '<2', '400', 'k61', '300', '?', 's')
    ring = start('ring', *'k59 t k58 k59 k59 k59 t k59 t k60 t k60 k60 k60 t k61 t k60 t s k61 t s'.split())
    off = start('', 'k58', 't', 'k61', 't')
    system = app.options.disk and start('system', '600', 'k58', '300', 's', '500', 'k61', '300', 's',
                                        options=['--disk', app.file(app.options.disk)])
    text = text_of(one, 'one run')
    sums = found(text, 'SUM')
    app.check(len(sums) == 2 and sums[0] and sums[0] == sums[1], f'the same after going back: {sums}')
    first = sums[0]
    app.report.append(f'SUM {first}')
    same(found(text, 'SHOW'), ['9 a.2mg 4 d.dsk kept 2 listed 2', '7 b.2mg 4 d.dsk kept 3 listed 3', '9 a.2mg 4 d.dsk kept 2 listed 2'],
         'the disks go back too')
    same(found(text, 'TITLE'), [f'{say}1: 保存しました', f'{say}1: 戻しました'], 'what the title says')
    text = text_of(two, 'changed disks')
    second = found(text, 'SUM')[0]
    same(found(text, 'SHOW'), ['7 b.2mg 8 f.dsk kept 4 listed 4'], 'changed disks')
    text = text_of(pending, 'a change under way')
    sums = found(text, 'SUM')
    same(found(text, 'SHOW'), ['2 b.2mg 4 d.dsk kept 3 listed 3'] * 2, 'a disk that was on its way')
    app.check(sums[0] == sums[1], f'a change under way: {sums}')
    text = text_of(ring, 'the slots')
    sums = found(text, 'SUM')
    same(found(text, 'TITLE'), [say + t for t in ('2: 空', '5: 空', '1: 空', '5: 空', '2: 保存あり', '2: 戻しました', '1: 空',
                                                  '1: 保存がありません')], 'the slots go round')
    app.check(sums[0] == sums[1], 'an empty slot changes nothing')
    same(found(text_of(off, 'without saves'), 'TITLE'), [f'{say}1: --no-saveの時は使えません'] * 2, 'without saves')
    if system:
        sums = found(text_of(system, 'a system'), 'SUM')
        app.check(sums[0] and sums[0] == sums[1], f'a system: {sums}')
        app.report.append(f'system SUM {sums[0]}')
    # Later runs. The save at the end of a run has changed the disks in between.
    between = start('two', '?', 'w2=3', '?')
    later = start('one', 'w2=5', 'k61', '?', '60', 's')
    same(found(text_of(between, 'between'), 'SHOW'), ['6 a.2mg 4 d.dsk kept 2 listed 4', '3 a.2mg 4 d.dsk kept 2 listed 4'],
         'the run between')
    text = text_of(later, 'a later run')
    same(found(text, 'SHOW'), ['9 a.2mg 4 d.dsk kept 2 listed 2'], 'a later run')
    same(found(text, 'SUM'), [first], 'a later run')
    text = text_of(start('two', 'k61', '?', '60', 's', f'>2={a}', f'>3={d}', '400', '?', f'>2={b}', '400', '?'), 'disks in no drive')
    same(found(text, 'SUM'), [second], 'changed disks in a later run')
    same(found(text, 'SHOW'), ['7 b.2mg 8 f.dsk kept 4 listed 4', '6 a.2mg 4 d.dsk kept 4 listed 4', '7 b.2mg 4 d.dsk kept 4 listed 4'],
         'the other disks are as they were at the save')
    same(found(text_of(start('two', '?', f'>3={f}', f'>2={b}', '400', '?'), 'the save after it'), 'SHOW'),
         ['6 a.2mg 4 d.dsk kept 2 listed 4', '7 b.2mg 8 f.dsk kept 2 listed 4'], 'the save after it')
    # Files that cannot be used change nothing; a save that fails keeps the one before. Each case has its own folder.
    file = next(p for p in listing(app.path('one')) if os.path.basename(p) == 'slot-1.bin')
    good, name = read(file), os.path.basename(os.path.dirname(file))
    broken = '保存した状態が壊れています'
    cases = []
    for case, data, why in (('mark', flip(good, 0), broken), ('build', flip(good, 9), '別の版のapple2gsで保存したものです'),
                            ('data', flip(good, 1000000), broken), ('short', good[:-1], broken)):
        write(app.path(case, name, 'slot-1.bin'), data)
        cases.append((case, why, start(case, '5', 's', 'k61', 't', 's')))
    full = app.path('full', name)
    os.makedirs(join(full, 'slot-1.new', 'x'))
    write(join(full, 'slot-1.bin'), good)
    failed = start('full', '5', 'k58', 't', '5')
    for case, why, program in cases:
        text = text_of(program, case)
        sums = found(text, 'SUM')
        same(found(text, 'TITLE'), [f'{say}1: {why}'], case)
        app.check(sums[0] == sums[1], f'{case} changes nothing')
    same(found(text_of(failed, 'no room'), 'TITLE'), [f'{say}1: 保存できませんでした'], 'no room')
    app.check(read(join(full, 'slot-1.bin')) == good, 'the state of before is still there')
    app.check(not any(p.endswith('.new') for p in listing(app.path('one'))), 'nothing is left over')


@test('app-state', 'rom')
def state(app):
    """--resume: one run goes on without a stop, one saves at the same point, and one starts from that save. The memory
    of the first and the last must be the same after the same number of pictures. Then the files to be refused."""
    app.built(app.build('state'))
    o, pictures = app.options, app.options.pictures or 300
    disk, floppy35, floppy525 = (app.file(n) for n in (o.disk, o.floppy35, o.floppy525))
    small, blank = app.new('small.2mg', image(32)), app.new('blank.dsk', bytes(143360))
    base = app.machine + ['--pram', app.pram()]

    def start(folder, options, mode, first=0, next_=0, until=0, hold=0):
        return app.start(base + options + ['--state-dir', folder],
                         {'T_MODE': str(mode), 'T_FIRST': str(first), 'T_NEXT': str(next_), 'T_UNTIL': str(until), 'T_HOLD': str(hold)})

    def lines(result, name):
        return [m.strip() for m in re.findall(rf'^{name} ([^\n]*)', result.text, re.M)] or ['']

    # Name, options, pictures before the save and again after it, transfer to wait for, input held.
    cases = [('blank disks', ['--disk', small, '--floppy525', blank], 60, 0, 0)]
    if disk:
        cases += [('hard disk', ['--disk', disk], pictures, 0, 0), ('hard disk transfer', ['--disk', disk], pictures // 2, 1, 0),
                  ('input held', ['--disk', disk], pictures, 0, 1)]
        if floppy35:
            cases += [('3.5-inch', ['--disk', disk, '--floppy35', floppy35], pictures, 0, 0),
                      ('3.5-inch transfer', ['--disk', small, '--floppy35', floppy35], pictures // 2, 2, 0)]
    if floppy525:
        cases += [('5.25-inch transfer', ['--floppy525', floppy525], pictures // 2, 2, 0)]
    started = []
    for i, (name, options, first, until, hold) in enumerate(cases, 1):
        numbers = (first, first, until, hold)
        started.append((start(app.path(f'straight{i}'), options, 0, *numbers), start(app.path(f'case{i}'), options, 1, *numbers)))
    resumes = []
    for i, ((name, options, first, until, hold), (_, saving)) in enumerate(zip(cases, started), 1):
        saved = saving.wait()
        app.check(saved.exit == 0 and '保存しました' in saved.text, f'{name}: saving, {saved.text}')
        if until:
            app.check(lines(saved, 'REACHED')[0] == str(until), f'{name}: the save is in the middle')
        resumes.append(start(app.path(f'case{i}'), options + ['--resume'], 2, first, first, until, hold))
    for (name, _, _, _, hold), (going, _), resuming in zip(cases, started, resumes):
        straight, resumed = going.wait(), resuming.wait()
        app.check(straight.exit == 0 and resumed.exit == 0, f'{name}: {straight.text} / {resumed.text}')
        sums = lines(straight, 'SUM')[0], lines(resumed, 'SUM')[0]
        app.check(sums[0] and sums[0] == sums[1], f'{name}: the same memory, {sums}')
        app.report.append(f'{name}: {sums[0]}')
        if hold:
            held, after = lines(straight, 'HELD')[0], lines(resumed, 'HELD')[0]
            app.check(re.match('2 [1-9]', held), f'{name}: held before the save, {held}')
            app.check(after == '0 0 0', f'{name}: nothing stays held after it, {after}')

    # What is refused, and that the disks then still start as before.
    folder = app.path('refused')
    os.mkdir(folder)

    def player(more, mode):
        return start(folder, ['--disk', small] + more, mode, 2, 2).wait()

    def refused(name, text):
        before = listing(folder)
        result = player(['--resume'], 2)
        app.check(result.exit == 1 and text in result.text and '--resumeを付けなければ' in result.text,
                  f'{name}: exit {result.exit}, {result.text}')
        app.check(listing(folder) == before, f'{name} changes nothing')

    none, broken, exists = '状態がありません', '壊れています', os.path.exists
    refused('no save', none)
    app.check(player([], 1).exit == 0, 'the first save')
    top = folders(folder)[0]
    app.check(exists(join(top, '1', 'state.bin')), 'the state is in slot 1')
    app.check(player(['--resume'], 1).exit == 0, 'going on and saving again')
    app.check(exists(join(top, '2', 'state.bin')) and not exists(join(top, '1', 'state.bin')) and exists(join(top, '1', 'save.dat')),
              'only the newest save has a state')
    file = join(top, '2', 'state.bin')
    good = read(file)
    for name, data, why in (
            ('another mark', flip(good, 0), broken), ('another executable', flip(good, 9), '別の版'),
            ('the state of another save', flip(good, 16), none), ('another heap size', flip(good, 24), broken),
            ('another CRC', flip(good, 32), broken), ('one bit of the data', flip(good, 1000000), broken),
            ('the last bit', flip(good, len(good) - 1), broken), ('cut short', good[:-1], broken),
            ('only a part of the header', good[:21], broken), ('too long', good + b'\0', broken)):
        write(file, data)
        refused(name, why)
    os.remove(file)
    refused('no state', none)
    app.check(player([], 0).exit == 0, 'without --resume the saved disks start')
    result = app.start(base + ['--no-save', '--resume']).wait()
    app.check(result.exit == 1 and '一緒に使えません' in result.text, f'--no-save with --resume: {result.text}')
    # A state that cannot be written: the disks are saved all the same.
    path, record = join(top, '1', 'state.bin'), join(top, '1', 'save.dat')
    if exists(path):
        os.remove(path)
    os.mkdir(path)
    before = read(record)
    result = player([], 1)
    app.check(result.exit == 0 and '状態は保存できませんでした' in result.text and '保存しました' in result.text and read(record) != before,
              f'no room for the state: {result.text}')


def tcl_path(path):
    return '{' + path.replace('\\', '/') + '}'


def swapping(app):
    """What both tests of changing disks use."""
    app.built(app.build('swap'))
    disk = marked(app)

    def start(state, options, *steps, more={}):
        keep = ['--state-dir', app.path(state)] if state else ['--no-save']
        return app.start(app.machine + options + keep, {'T_DO': '|'.join(steps), **more})

    def shows(program, expected, name):
        result = program.wait()
        items = found(result.text, 'SHOW')
        app.check(result.exit == 0 and items == expected, f'{name}: exit {result.exit}, {" / ".join(items)}\n{result.text}')
        return result

    return disk, ['--disk', disk['hard'], '--floppy35', disk['a'], '--floppy525', disk['d']], start, shows


@test('app-disks', 'rom', 'wish')
def disks(app):
    """Changing the floppy disks while the player runs. The window for it runs in Tk but stays hidden."""
    disk, options, start, shows = swapping(app)
    a, b, d, f = (disk[n] for n in 'abdf')
    bad, po, short = app.new('bad.2mg', image(32)), app.new('x.po', bytes(143360)), app.new('y.dsk', bytes(1000))

    # Independent of each other: at the same time.
    changes = start('', options, '?', f'>2={b}', '?', '100', '?', '400', '?', f'>3={f}', '400', '?', '<2', '190', '?', '400', '?')
    kept = start('', options, 'w2=9', 'w3=8', f'>2={b}', f'>3={f}', '400', '?', f'>2={a}', f'>3={d}', '400', '?')
    empty = start('', ['--disk', disk['hard']], '?', f'>2={b}', f'>3={f}', '400', '?')
    refused = start('', options, f'>2={bad}', f'>3={po}', f'>3={short}', f'>2={app.path("none.2mg")}', '400', '?')
    late = start('', options, f'>2={b}', 'b', '?', '400', '?')
    back = start('', options, f'>2={b}', '<2', f'>2={a}', '400', '?', 'e', '?', f'>2={a}', '400', '?')
    shows(changes, ['1 a.2mg 4 d.dsk kept 2 listed 2', '1 a.2mg 4 d.dsk kept 3 listed 3', '-1 none 4 d.dsk kept 3 listed 3',
                    '2 b.2mg 4 d.dsk kept 3 listed 3', '2 b.2mg 5 f.dsk kept 4 listed 4', '-1 none 5 f.dsk kept 3 listed 3',
                    '-1 none 5 f.dsk kept 3 listed 3'], 'a change takes three seconds without a disk')
    shows(kept, ['2 b.2mg 5 f.dsk kept 4 listed 4', '9 a.2mg 8 d.dsk kept 2 listed 2'], 'the changes of a disk come back with it')
    shows(empty, ['-1 none -1 none kept 0 listed 0', '2 b.2mg 5 f.dsk kept 2 listed 2'], 'drives that were empty at the start')
    result = shows(refused, ['1 a.2mg 4 d.dsk kept 2 listed 2'], 'files that cannot be used')
    app.check(result.text.count('REFUSED') == 4, f'four refusals: {result.text}')
    shows(late, ['1 a.2mg 4 d.dsk kept 3 listed 3', '2 b.2mg 4 d.dsk kept 3 listed 3'], 'no change while the guest writes')
    shows(back, ['1 a.2mg 4 d.dsk kept 2 listed 2', '-1 none 4 d.dsk kept 2 listed 2', '1 a.2mg 4 d.dsk kept 2 listed 2'],
          'the disk that is in, and one that the guest put out')

    # The window: choose files in it, look at what it says, put a disk out, close it. Then without wish.
    texts, named = app.path('texts.txt'), app.new('ディスク 2.2mg', read(b))
    tcl = f'''
proc ::t-line {{role}} {{string cat [.disks.d$role.now cget -text] | [.disks.d$role.next cget -text] | [.disks.d$role.b.eject instate disabled]}}
proc ::t-write {{}} {{set f [open {tcl_path(texts)} a]; fconfigure $f -encoding utf-8; puts $f [::t-line 2]; puts $f [::t-line 3]; close $f}}
proc ::t-choose {{role path}} {{set ::gsdisk::ask [list ::t-answer $path]; .disks.d$role.b.choose invoke}}
proc ::t-answer {{path args}} {{return $path}}
after 100 {{::t-write; ::t-choose 2 {tcl_path(named)}}}
after 600 {{::t-write; ::t-choose 3 {tcl_path(short)}}}
after 1100 {{::t-write; ::t-choose 3 {{}}; .disks.d3.b.eject invoke}}
after 1600 {{::t-write; .disks.close invoke}}
'''
    shows(start('', options, 'T', '?', '400', '?', more={'T_TCL': tcl}),
          ['1 a.2mg 4 d.dsk kept 3 listed 3', '2 2.2mg -1 none kept 3 listed 3'], 'files chosen in the window')
    chosen = 'a.2mg|この画面を閉じると交換します: ディスク 2.2mg|0'
    said = read_text(texts).replace('\r', '').split('\n')[:-1]
    app.check(said == ['a.2mg||0', 'd.dsk||0', chosen, 'd.dsk||0', chosen, 'd.dsk|ファイルの大きさが違います|0', chosen,
                       'd.dsk|この画面を閉じると取り出します|0'], f'what the window says: {" / ".join(said)}')
    result = shows(start('', options, 'T', '5', '?', more={'SIGMA_WISH': 'no-such-wish'}), ['1 a.2mg 4 d.dsk kept 2 listed 2'],
                   'no wish: the machine goes on')
    app.check('Tcl/Tk (wish) が必要です' in result.text, f'no wish: a message, {result.text}')

    # With System 6 and two 3.5-inch disks: the guest system reads the disk by itself.
    o = app.options
    if o.disk and o.floppy35 and o.second:
        hard, first, second = ['--disk', app.file(o.disk)], ['--floppy35', app.file(o.floppy35)], f'>2={app.file(o.second)}'
        runs = {'stay': start('', hard + first, '5000', '1200'), 'change': start('', hard + first, '5000', second, '1200'),
                'later': start('', hard, '5000', second, '1200'), 'none': start('', hard, '5000', '1200')}
        picture = {}
        for name, program in runs.items():
            result = program.wait()
            app.check(result.exit == 0, f'{name}: {result.text}')
            picture[name] = found(result.text, 'PICTURE')[0]
            app.report.append(f'{name}: {picture[name]}')
        app.check(picture['stay'] != picture['change'], f'System 6 shows the new disk: {picture}')
        app.check(picture['none'] != picture['later'], f'System 6 shows a disk in a drive that was empty: {picture}')


@test('app-disks-save', 'rom')
def disks_save(app):
    """What a save keeps of disks that were changed, over several runs."""
    disk, options, start, shows = swapping(app)
    a, b, c, f = (disk[n] for n in 'abcf')

    def again(more, steps, expected, name):
        shows(start('kept', options + more, *steps), expected, name)

    again([], ['w2=11', f'>2={b}', '400', 'w2=12', f'>2={c}', f'>3={f}', '400', 'w3=13', '?'], ['3 c.2mg 13 f.dsk kept 5 listed 5'],
          'the first run')
    top = folders(app.path('kept'))[0]
    names = ' '.join(sorted(os.listdir(join(top, '1'))))
    app.check(names == 'disk.2mg disks.dat floppy35.2mg floppy525.dsk save.dat state.bin swap-2.2mg swap-3.2mg swap-4.dsk',
              f'the files of the save: {names}')
    app.check(read(join(top, '1', 'swap-2.2mg')) == put(read(b), 64 + 1500 * 512, bytes([12] * 512)),
              'a disk that was changed is a complete 2IMG')
    again(['--resume'], ['?', f'>2={b}', '400', '?'], ['3 c.2mg 13 f.dsk kept 2 listed 5', '12 b.2mg 13 f.dsk kept 2 listed 5'],
          '--resume goes on with the disks of the end')
    again([], ['?', f'>2={b}', f'>3={f}', '400', '?', f'>2={a}', '400', '?'],
          ['11 a.2mg 4 d.dsk kept 2 listed 5', '12 b.2mg 13 f.dsk kept 2 listed 5', '11 a.2mg 13 f.dsk kept 2 listed 5'],
          'a normal start uses the disks of the command line, with their changes')
    again([], ['<2', '400', '?'], ['-1 none 4 d.dsk kept 1 listed 5'], 'ending with an empty drive')
    again(['--resume'], ['?', f'>2={b}', '400', '?'], ['-1 none 4 d.dsk kept 1 listed 5', '12 b.2mg 4 d.dsk kept 2 listed 5'],
          '--resume with an empty drive')
    for path, value in ((a, 1), (b, 2), (c, 3)):
        app.check(read(path)[64 + 1500 * 512] == value, 'the original file is never written')
    # Damage of the list and of a kept disk; a save without a list, from an older version.
    slot = max((join(top, '1'), join(top, '2')), key=save_number)
    file = join(slot, 'disks.dat')
    good = read(file)
    write(file, flip(good, 100))
    result = start('kept', options, '?').wait()
    app.check(result.exit == 1 and '保存データを読めません' in result.text, f'a damaged list: {result.text}')
    write(file, good)
    file = join(slot, 'swap-2.2mg')
    good = read(file)
    write(file, put(good, 5000, b'\x09'))
    result = start('kept', options, f'>2={b}', '400', '?').wait()
    app.check(result.exit == 1 and 'REFUSED' in result.text and '保存できませんでした' in result.text
              and found(result.text, 'SHOW')[0].startswith('11 a.2mg'), f'a damaged disk: {result.text}')
    write(file, good)
    os.remove(join(slot, 'disks.dat'))
    again([], ['?'], ['11 a.2mg 4 d.dsk kept 2 listed 2'], 'a save without a list')


@test('app-pad', 'rom', 'wish')
def pad(app):
    """The gamepad: its keys, the files of the keys, and the window. No gamepad is needed and no window appears."""
    app.built(app.build('pad'))
    a, b = (app.new(f'{n}.dsk', put(bytes(143360), 0, bytes([v]))) for n, v in (('a', 1), ('b', 2)))
    hard = app.new('hard.2mg', image(32))

    def pad_name(path):
        data = read(path)
        return f'{zlib.crc32(data):08X}-{len(data):X}'

    # Each run has a settings file of its own, under the folder that stands for LOCALAPPDATA.
    def settings(state):
        return app.path(state, 'Apple2gs', 'settings.txt')

    def pads(state, files, end='\n'):
        lines = ['APPLE2GS-SETTINGS 1', '# by hand', 'OTHER kept']
        for name in sorted(files):
            lines.append(f'PAD {name} {bytes(files[name].get(i, 0) for i in range(40)).hex().upper()}')
        write(settings(state), end.join(lines) + end)

    def start(state, options, steps, more={}):
        return app.start(app.machine + options, {'T_DO': '|'.join(steps), 'LOCALAPPDATA': app.path(state), **more})

    def shows(program, expected, name):
        result = program.wait()
        items = found(result.text, 'SHOW')
        app.check(result.exit == 0 and items == expected, f'{name}: exit {result.exit}, {" / ".join(items)}\n{result.text}')

    def mask(*held):
        return f'm{sum(1 << part for part in held)}'

    # Button 1: Space. Hat up: arrow. Stick up: the same arrow. Button 2: Command.
    common = {'common': {0: 44, 1: 231, 32: 82, 38: 82}}
    pads('keys', common)
    keys = start('keys', [], ['5', '?', 'm1', '2', '?', 'm3', '2', '?', mask(32), '2', '?', mask(32, 38), '2', '?', mask(38), '2', '?',
                              'm0', '2', '?', 'm1', '2', 'k44', 'm0', '2', '?', 'k0', '2', '?', 'm1', '2', 'f0', 'm0', '2', '?', 'f1', '2',
                              '?', 'm4', '2', '?'])
    # The keypad: two directions are the key between them, from the hat, the stick or both; Command beside it.
    pads('keypad', {'common': {0: 231, 32: 96, 33: 94, 34: 90, 35: 92, 36: 92, 37: 94, 38: 96, 39: 90}})
    steps = ['5']
    for held in ((32,), (32, 33), (33,), (33, 34), (34, 35), (35, 32), (0, 38, 37), (39, 36), (32, 37), ()):
        steps += [mask(*held), '2', '?']
    keypad = start('keypad', [], steps + [mask(32, 33), '2', 'k96', '2', '?', 'k97', 'm0', '2', '?', 'k0', '2', '?'])
    # The joystick: the real position of the stick, all the way for the hat, the middle without focus, and it stays when its disk goes out.
    pads('joystick', {pad_name(a): {0: 231, 4: 4, 32: 240, 33: 241, 34: 242, 35: 243, 36: 243, 37: 241, 38: 240, 39: 242}, 'common': {4: 5}})
    steps = ['5', 'J', 'j00', 'j165535', '2', 'J', 'j040000', 'j120000', '2', 'J', 'j032768', 'j132768']
    for held in ((32, 33), (34, 35), (37,), (0, 4)):
        steps += [mask(*held), '2', 'J']
    joystick = start('joystick', ['--floppy525', a, '--state-dir', app.path('elsewhere')],
                     steps + ['?', 'j00', '2', 'J', 'f0', '2', 'J', 'f1', '2', 'J', '<3', '200', 'J', '?'])
    pads('disks', {'common': {0: 4}, pad_name(a): {0: 5}, pad_name(hard): {0: 6}})
    disk = start('disks', ['--disk', hard, '--floppy525', a],
                 ['2', 'm1', '2', '?', '<3', '200', '?', f'>3={b}', '200', '?', f'>3={a}', '400', '?'])
    press = ['2', 'm1', '2', '?']
    only = start('disks', ['--floppy525', b], press)
    pads('none', {})
    none = start('none', [], press)
    hard_keys = start('disks', ['--disk', hard], press)
    pads('short', {'common': {0: 44}})
    write(settings('short'), read_text(settings('short'))[:90] + '\n')
    short = start('short', [], press)
    # The window: what it offers, a button that is pressed, a choice, the usual keys, save; then remove.
    texts = app.path('texts.txt')
    codes = '::t-write {*}[lrange $::gspad::codes 0 4] {*}[lrange $::gspad::codes 32 39]'
    tcl = f'''
proc ::t-write {{args}} {{set f [open {tcl_path(texts)} a]; fconfigure $f -encoding utf-8; puts $f [join $args |]; close $f}}
''' + '''proc ::bgerror {message} {::t-write ERROR $message; sigma_event c}
after 50 {rename ::gspad::start ::gspad::t-start
 proc ::gspad::start {} {rename ::toplevel ::t-top; proc ::toplevel {w} {::t-top $w; wm withdraw $w}; ::gspad::t-start; rename ::toplevel {}; rename ::t-top ::toplevel}}
after 100 {.disks.pad invoke}
after 700 {::t-write [llength $::gspad::targets] [.pad.target get] [.pad.list selection] [.pad.e.now cget -text] [.pad.e.key get]
 .pad.e.key set Tab; ::gspad::assign; ::t-write [lindex $::gspad::codes 2] [.pad.b.remove instate disabled]; .pad.b.save invoke}
after 900 {.disks.pad invoke; .pad.target current 0; ::gspad::choose; ::t-write [.pad.note cget -text]
 .pad.e.jkli invoke; CODES
 .pad.e.keypad invoke; CODES
 .pad.e.joystick invoke; CODES [.pad.list set 33 key] [.pad.list set 0 key] [.pad.list set 1 key]
 .pad.e.arrows invoke; CODES; .pad.b.save invoke}
after 1100 {.disks.pad invoke; ::t-write [.pad.target get] [.pad.b.remove instate disabled]; .pad.target current 1; ::gspad::choose; .pad.b.remove invoke}
after 1300 {.disks.pad invoke; ::t-write {*}[.pad.target cget -values]; .pad.b.cancel invoke}
after 1500 {.disks.close invoke}
'''.replace('CODES', codes)
    pads('window', common, '\r\n')
    window = start('window', ['--disk', hard, '--floppy525', a], ['2', 'm4', 'T', '2', '?', 'm1', '2', '?'], {'T_TCL': tcl})

    shows(keys, ['map 44', '44 map 44', '44 231 map 44', '82 map 44', '82 map 44', '82 map 44', 'map 44', '44 map 44', 'map 44',
                 '44 map 44', 'map 44', 'map 44'], 'the keys of the gamepad')
    shows(keypad, ['96 map 231', '97 map 231', '94 map 231', '91 map 231', '89 map 231', '95 map 231', '97 231 map 231', '89 map 231',
                   '97 map 231', 'map 231', '96 97 map 231', '97 map 231', 'map 231'], 'the corners of the keypad')
    shows(joystick, ['joy 128 128', 'joy 0 255', 'joy 156 78', 'joy 255 0', 'joy 0 255', 'joy 128 128', 'joy 128 128', '4 231 map 231',
                     'joy 0 128', 'joy 128 128', 'joy 0 128', 'joy 0 128', '4 231 map 231'], 'the joystick')
    shows(disk, ['5 map 5'] * 4, 'the keys of the disk at the start stay')
    shows(only, ['4 map 4'], 'a disk without keys of its own')
    shows(none, ['map 0'], 'no keys at all')
    shows(hard_keys, ['6 map 6'], 'the hard disk alone has its keys')
    shows(short, ['map 0'], 'a line cut short')
    shows(window, ['44 map 231', '231 map 231'], 'the keys saved in the window are used at once')
    names = 'Command|Option' if sys.platform == 'darwin' else 'Command（左Alt）|Option（右Alt）'
    said, own = read_text(texts).replace('\r', '').strip().split('\n'), '起動ディスク: a.dsk'
    app.check(said == ['2|すべてのディスク（使用中）|2|ボタン 3|なし', '43|0', 'この対象には、まだ設定がありません。',
                       '231|230|44|40|0|12|15|14|13|13|15|12|14', '231|230|44|40|0|96|94|90|92|92|94|96|90',
                       f'231|230|44|40|0|240|241|242|243|243|241|240|242|ジョイスティック→|{names}', '231|230|44|40|0|82|79|81|80|80|79|82|81',
                       f'{own}（使用中）|0', f'{own}（使用中）|すべてのディスク'], f'what the window says: {said}')
    file = read_text(settings('window'))
    line = bytes([231, 230, 44, 40] + [0] * 28 + [82, 79, 81, 80, 80, 79, 82, 81]).hex().upper()
    app.check(file.startswith('APPLE2GS-SETTINGS 1\n# by hand') and '\nOTHER kept' in file
              and f'\nPAD {pad_name(a)} {line} # a.dsk\n' in file and 'PAD common' not in file, f'the file of the window: {file}')
    app.check(not os.path.exists(app.path('elsewhere', 'gamepads')), 'nothing of the keys in the folder of --state-dir')


@test('app-pick', 'wish')
def pick(app):
    """The list of start scripts: what it shows, what it remembers, how it starts a script and what it says after a
    failure. The window runs in Tk but stays hidden. The second process is a stand-in that shows its arguments."""
    app.built(app.build('pick'))
    folder = 'ゲーム [1] {a}'
    for name, text in ((f'{folder}/a.boot', '# 最初の説明\r\n# 2行目\r\nROM "x"\r\n'),
                       (f'{folder}/b keys.boot', '\n# 操作つき\nROM "x"\nTYPE "RUN"\n'), (f'{folder}/c.boot', 'ROM "x"\nRESUME\n'),
                       (f'{folder}/d bad.boot', '\ufeff# 失敗する\nROM "x"\n'), (f'{folder}/e quiet.boot', 'ROM "x"\n'),
                       (f'{folder}/note.txt', 'no'), ('other/z.boot', '# 別\nNO-SAVE\n')):
        app.new(name, text)
    os.mkdir(app.path('empty'))
    games, empty = (app.path(n).replace('\\', '/') for n in (folder, 'empty'))
    common = r'''proc ::t {args} {set f [open $::env(T_OUT) a]; fconfigure $f -encoding utf-8; puts $f [join $args |]; close $f}
proc ::rows {} {set r {}; foreach i [.pick.list children {}] {lappend r [join [.pick.list item $i -values] =]}; join $r ,}
proc ::state {} {list [file tail [lindex [.pick.list selection] 0]] $::gspick::resume [.pick.resume instate disabled] [.pick.b.run instate disabled] [.pick.note cget -text]}
proc ::pick {name} {.pick.list selection set [list [file join $::gspick::folder $name]]; update}
set ::turn [expr {[file exists $::env(T_OUT)] ? [llength [split [string trim [read [set f [open $::env(T_OUT)]]][close $f]] \n]] : 0}]
update
'''

    # Each start has a settings folder and an output of its own.
    def environment(state, tcl, out=''):
        return {'LOCALAPPDATA': app.path(state), 'T_OUT': app.path(f'{out or state}.txt'), 'T_TCL': common + tcl}

    def start(state, tcl, more={}, out=''):
        return app.start([], {**environment(state, tcl, out), **more})

    def said(name):
        return read_text(app.path(f'{name}.txt')).replace('\r', '').strip()

    def settings(state):
        return read_text(app.path(state, 'Apple2gs', 'settings.txt'))

    change = f'proc ::ask {{args}} {{return {{{games}}}}}; set ::gspick::ask ::ask; ::gspick::change; update'
    first = start('first', change + '; ::t {*}[::state] [::rows]; ::pick a.boot; ::t {*}[::state]; ::pick {b keys.boot}; ::t {*}[::state]; '
                  '::pick c.boot; ::t {*}[::state]; sigma_event c')
    blank = start('blank', f'proc ::ask {{args}} {{return {{{empty}}}}}; set ::gspick::ask ::ask; ::gspick::change; update; '
                  '::t {*}[::state]; ::gspick::run; proc ::ask {args} {return {}}; ::gspick::change; sigma_event c')
    resume = start('resume', change + '; ::pick a.boot; .pick.resume invoke; ::gspick::run')
    keys = start('keys', change + '; ::pick a.boot; .pick.resume invoke; ::pick {b keys.boot}; ::gspick::run; ::gspick::run')
    always = start('always', change + '; ::pick c.boot; ::gspick::run')
    # After a failure the list comes back with the reason and the same script; then another one runs.
    failed = start('failed', 'if {$::turn == 0} {' + change + '; ::pick {d bad.boot}; ::t first; ::gspick::run} elseif {$::turn == 1} '
                   '{::t {*}[::state]; ::pick {e quiet.boot}; ::gspick::run} else {::t {*}[::state]; ::pick a.boot; ::gspick::run}')
    none = start('none', '', {'SIGMA_WISH': 'no-such-wish'})
    app.new('broken/Apple2gs/settings.txt', 'APPLE2GS-SETTINGS 1\nSTART zz}{[exit]\nOTHER kept\n')
    broken = start('broken', f'::t ok; {change}; sigma_event c')

    def ends(program, text, message):
        result = program.wait()
        app.check(result.exit == 0 and result.text.strip() == text, f'{message}: {result.exit} {result.text}')

    ends(first, 'SHOWN', 'closing the list')
    app.check(said('first') == 'a.boot|0|0|0||最初の説明=a.boot,操作つき=b keys.boot,c=c.boot,失敗する=d bad.boot,e quiet=e quiet.boot\n'
              'a.boot|0|0|0|\nb keys.boot|0|1|0|\nc.boot|1|1|0|', f'the list: {said("first")}')
    code = games.encode().hex().upper()
    app.check(settings('first') == f'APPLE2GS-SETTINGS 1\nSTART {code} # {games}\n', f'the folder is kept: {settings("first")}')
    result = blank.wait()
    app.check(result.exit == 0 and said('blank') == '|0|1|1|このフォルダーに起動スクリプト(.boot)がありません。「変更…」で選んでください。',
              f'an empty folder: {said("blank")} {result.text}')
    ends(resume, f'CHILD <--script> <{games}/a.boot> <--resume>\nSHOWN', 'with --resume')
    ends(keys, f'CHILD <--script> <{games}/b keys.boot>\nSHOWN', 'a script with keys, never with --resume, once')
    ends(always, f'CHILD <--script> <{games}/c.boot>\nSHOWN', 'RESUME is in the script')
    result = failed.wait()
    app.check(result.exit == 0 and said('failed') == f'first\nd bad.boot|0|0|0|CHILD <--script> <{games}/d bad.boot>\n理由はこれです\n'
              f'e quiet.boot|0|0|0|CHILD <--script> <{games}/e quiet.boot>', f'back to the list: {said("failed")} / {result.text}')
    app.check(f'<{games}/a.boot>' in result.text and f' # {games}/a.boot\n' in settings('failed'), 'another script after the failures')
    ends(none, 'NO WINDOW', 'without wish')
    result = broken.wait()
    app.check(result.exit == 0 and said('broken') == 'ok'
              and settings('broken') == f'APPLE2GS-SETTINGS 1\nOTHER kept\nSTART {code} # {games}\n',
              f'a damaged line: {result.text} {settings("broken")}')
    # The next start opens where the last one was; found through the PATH as well.
    start('failed', '::t {*}[::state]; sigma_event c', out='again').wait()
    app.check(said('again') == 'a.boot|0|0|0|', f'the last script is chosen: {said("again")}')
    shell = [join(os.environ['SystemRoot'], 'System32', 'cmd.exe'), '/d', '/c', 'pick'] if WINDOWS else ['/bin/sh', '-c', 'pick.exe']
    result = app.start(shell[1:], {**environment('path', change + '; ::pick a.boot; ::gspick::run'),
                                   'PATH': app.work + os.pathsep + os.environ['PATH']}, shell[0]).wait()
    app.check(result.exit == 0 and 'CHILD <--script>' in result.text, f'started by name: {result.text}')


def make_zip(app, name, entries, method=zipfile.ZIP_DEFLATED):
    with zipfile.ZipFile(app.path(name), 'w', method) as archive:
        for entry, data in entries:
            archive.writestr(entry, data)
    return app.path(name)


def long_zip(data, extra):
    """More bytes after the packed data of a ZIP with one entry, as many ZIPs of Apple IIgs disks have."""
    directory = struct.unpack_from('<I', data, len(data) - 6)[0]
    new = data[:directory] + bytes(extra) + data[directory:]
    packed = struct.unpack_from('<I', data, directory + 20)[0]
    new = put(new, directory + extra + 20, struct.pack('<I', packed + extra))
    return put(new, len(new) - 6, struct.pack('<I', directory + extra))


@test('app-load', 'rom')
def load(app):
    """How the player loads its files and powers the machine on. One executable is the player itself, made to stop where
    its window would open; the other runs a fixed number of pictures and writes the result. With --disk and
    --floppy35 the result is compared with run-player.ps1, on Windows."""
    o, pictures = app.options, app.options.pictures or 600
    seconds, epoch = 3849984000, datetime.datetime(1904, 1, 1)
    dates = [datetime.datetime(*d) for d in (
        (1904, 1, 1, 0, 0, 0), (1904, 2, 29, 23, 59, 59), (1999, 12, 31, 23, 59, 59), (2000, 2, 29, 12, 0, 0), (2000, 3, 1, 0, 0, 1),
        (2026, 12, 26, 16, 45, 30), (2040, 2, 6, 6, 28, 15), (2040, 2, 6, 6, 28, 16), (2100, 3, 1, 1, 2, 3))]
    words = ' '.join(f'{d.second} {d.minute} {d.hour} {d.day} {d.month} {d.year} GS-APP-RTC-SECONDS U.' for d in dates)
    # The first stops with -4873: the native part is marked as in use.
    builds = [app.build('player', ': T-MAIN TRUE GS-PLAYER-NATIVE-BOUND ! GS-APP-MAIN ;\n'),
              app.build('bounded', f'{seconds} CONSTANT T-SECONDS {pictures} CONSTANT T-PICTURES\n: T-DATES {words} ;\n')]
    player, bounded = (app.built(b) for b in builds)
    app.check(player and bounded, 'both programs are built')
    pram, char_rom, disk, floppy35, floppy525 = app.pram(), *(app.file(n) for n in (o.char_rom, o.disk, o.floppy35, o.floppy525))
    inputs = [p for p in (app.rom, app.mcu_rom, pram, char_rom, disk, floppy35, floppy525) if p]
    before = [read(p) for p in inputs]

    # The guest clock starts from the host's local time.
    expected = ' '.join(str(int((d - epoch).total_seconds()) % 2 ** 32) for d in dates)
    text = app.start(['--help'], program=bounded).wait().text
    app.check(f'DATES {expected} ' in text, f'clock seconds: expected {expected} in {text}')

    # Files that must be refused, each with the reason, exit code 1 and no window.
    small = image(32)
    missing, folder = app.path('ありません.2mg'), app.work
    good = app.new('small.2mg', small)
    good_zip = make_zip(app, 'good.ZIP', [('readme.txt', b'\1\2'), ('folder/A.2MG', small)])
    pattern = random.Random(1)
    noise = put(image(64), 64, bytes(pattern.getrandbits(8) for _ in range(20000)))
    source = read(make_zip(app, 'source.zip', [('a.2mg', noise)]))
    directory = struct.unpack_from('<I', source, len(source) - 6)[0]
    one = read(make_zip(app, 'one.zip', [('a.2mg', small)]))
    long = app.new('long.zip', long_zip(one, 4))
    stored = make_zip(app, 'stored.zip', [('a.2mg', small)], zipfile.ZIP_STORED)
    disk525, short = app.new('blank.dsk', bytes(143360)), app.new('short.2mg', bytes(63))
    base = {'--rom': app.rom, '--mcu-rom': app.mcu_rom, '--pram': pram}

    def zip_(name, at, value, size):  # the directory ends the file, so its fields can be changed one by one
        return app.new(name, put(source, directory + at, value.to_bytes(size, 'little')))

    cannot, size, rom = 'ファイルを開けません', 'ファイルの大きさが違います', '対応しているROMではありません'
    not_image, no_zip, broken = '使えるディスクイメージではありません', 'ZIPを読めません', '壊れています'
    most = 0xffffffff
    # Linux and macOS open a folder like a file, so there its size is what is wrong.
    cases = [
        ('ROM missing', '--rom', missing, cannot), ('ROM folder', '--rom', folder, cannot if WINDOWS else size), ('ROM size', '--rom', good, size),
        ('ROM content', '--rom', app.new('bad.rom', flip(read(app.rom), 100)), rom), ('MCU ROM size', '--mcu-rom', app.rom, size),
        ('MCU ROM content', '--mcu-rom', app.new('bad.mcu', flip(read(app.mcu_rom), 100)), rom), ('PRAM size', '--pram', short, size),
        ('character ROM', '--char-rom', app.new('bad.chr', bytes(16384)), rom), ('disk missing', '--disk', missing, cannot),
        ('disk size', '--disk', short, size), ('disk header', '--disk', app.new('zero.2mg', bytes(4096)), not_image),
        ('disk cut short', '--disk', app.new('cut.2mg', small[:8001]), not_image),
        ('ZIP missing', '--disk', app.path('none-here.zip'), cannot), ('not a ZIP', '--disk', app.new('text.zip', bytes(300)), no_zip),
        ('ZIP without 2IMG', '--disk', make_zip(app, 'none.zip', [('readme.txt', b'\1\2')]), '2IMGがありません'),
        ('ZIP with two', '--disk', make_zip(app, 'two.zip', [('a.2mg', small), ('b.2mg', small)]), '2IMGが2つ以上'),
        ('damaged ZIP', '--disk', app.new('damaged.zip', flip(source, 5000, 255)), broken),
        ('ZIP too long', '--disk', app.new('longer.zip', long_zip(one, 5)), broken),
        ('ZIP CRC', '--disk', zip_('crc.zip', 16, 1, 4), broken), ('ZIP size', '--disk', zip_('size.zip', 24, 32831, 4), broken),
        ('ZIP large size', '--disk', zip_('large.zip', 24, most, 4), size),
        ('ZIP packed size', '--disk', zip_('packed.zip', 20, most, 4), no_zip),
        ('ZIP place', '--disk', zip_('place.zip', 42, most, 4), no_zip), ('ZIP wrong place', '--disk', zip_('wrong.zip', 42, 1, 4), no_zip),
        ('ZIP name length', '--disk', zip_('name.zip', 28, 65535, 2), no_zip),
        ('ZIP directory', '--disk', zip_('directory.zip', 0, 0, 4), no_zip), ('ZIP method', '--disk', zip_('method.zip', 10, 12, 2), no_zip),
        ('ZIP encrypted', '--disk', zip_('encrypted.zip', 8, 1, 2), no_zip), ('3.5-inch size', '--floppy35', good, not_image),
        ('5.25-inch order', '--floppy525', app.new('blank.po', bytes(143360)), '.dskと.doだけ'),
        ('5.25-inch size', '--floppy525', app.new('short.dsk', bytes(143359)), size)]

    def flat(options):
        return [part for pair in options.items() for part in pair]

    runs = [(name, why, f'({option} {path})', {**base, **({'--disk': good} if option == '--floppy35' else {}), option: path})
            for name, option, path, why in cases]
    # Good files get as far as the window. The settings may be left out.
    files = {**base, '--disk': good_zip, '--floppy525': disk525}
    runs.append(('good files', '番号 -4873', 'エラーで終了しました', files))
    runs.append(('no PRAM file', '番号 -4873', 'エラーで終了しました', {k: v for k, v in files.items() if k != '--pram'}))
    runs = [(name, why, shown, app.start(flat(options) + ['--no-save'], program=player)) for name, why, shown, options in runs]
    for name, why, shown, program in runs:
        result = program.wait()
        app.check(result.exit == 1, f'{name}: exit {result.exit}, {result.text}')
        app.check(why in result.text and shown in result.text, f'{name}: {result.text}')
        app.check(len(result.text.strip().split('\n')) == 1, f'{name}: one line, {result.text}')

    def start(name, options):
        os.mkdir(app.path(name))
        return app.start(flat({**base, **options}) + ['--state-dir', app.path(name)], program=bounded)

    # The same small disk, plain and in a ZIP; a blank disk does not start, but every part is connected.
    names = {'plain': good, 'zipped': good_zip, 'long': long, 'stored': stored}
    runs = {name: start(name, {'--disk': path, '--floppy525': disk525}) for name, path in names.items()}
    plain = runs['plain'].wait()
    app.check(plain.exit == 0, f'the player with these files ended with an error: {plain.text}')
    app.report.append(plain.text.strip())
    result = runs['zipped'].wait()
    app.check(result.exit == 0 and result.text == plain.text, f'the ZIP gives the same run: {result.text}')
    for name in ('long', 'stored'):
        result = runs[name].wait()
        app.check(result.exit == 0 and result.text == plain.text and read(app.path(name, 'disk')) == small,
                  f'the same run from {name}: {result.text}')
    app.check(read(app.path('plain', 'disk')) == small, 'the unused disk is written back unchanged')
    app.check(read(app.path('plain', 'floppy525')) == read(disk525), 'the unused 5.25-inch disk is written back unchanged')
    for name in ('disk', 'floppy525', 'pram', 'frame'):
        app.check(read(app.path('plain', name)) == read(app.path('zipped', name)), f'the ZIP gives the same {name}')

    # The player always connects a 3.5-inch drive; run-player.ps1 does so only for a disk, and the ROM sees the difference.
    if disk and floppy35 and WINDOWS and shutil.which('pwsh'):
        options = {'--disk': disk, '--floppy35': floppy35, '--floppy525': floppy525, '--char-rom': char_rom}
        running = start('compare', {k: v for k, v in options.items() if v})
        command = ['-NoProfile', '-File', join(ROOT, 'tests', 'run-player.ps1'), '-Headless', '-NoPersistence', '-FastTicks', '238944',
                   '-WaitMilliseconds', '0', '-MaxSlices', str(pictures), '-RtcSeconds', str(seconds), '-Rom', app.rom,
                   '-McuRom', app.mcu_rom, '-Pram', pram, '-StorageImage', disk, '-Floppy35Image', floppy35, '-Sigma', app.sigma]
        command += (['-CharacterRom', char_rom] if char_rom else []) + (['-Floppy525Image', floppy525] if floppy525 else [])
        made = app.start(command, program=shutil.which('pwsh')).wait()
        if made.exit:
            raise Failure(f'run-player.ps1 failed.\n{made.text}')
        reference = json.loads(made.text[made.text.index('\n{\n'):])  # after the lines of progress
        result = running.wait()
        app.check(result.exit == 0, f'the player with these files ended with an error: {result.text}')
        report = json.loads(read(reference['report']).decode('utf-8-sig'))
        log = re.search(r'^PLAYER-SNAPSHOT ([^\r\n]+)', read_text(report['log']), re.M).group(1).strip()
        snapshot = found(result.text, 'SNAPSHOT')[0]
        app.check(snapshot and snapshot == log, f'CPU state: {snapshot} / {log}')
        app.report.append(f'compared with run-player.ps1: {snapshot}')
        frames = join(reference['work'], 'diagnostic')
        pairs = {'pram': reference['persistence']['pramOutput'], 'disk': report['storage']['export']['Image'],
                 'frame': join(frames, next(n for n in sorted(os.listdir(frames)) if n.startswith('frame-') and n.endswith('.raw'))),
                 'floppy35': reference['floppy35']['export']}
        if floppy525:
            pairs['floppy525'] = reference['floppy525']['export']
        for name, path in pairs.items():
            app.check(read(app.path('compare', name)) == read(path), f'{name} is the same as with run-player.ps1')
    app.check([read(p) for p in inputs] == before, 'the input files are unchanged')

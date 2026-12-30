#!/usr/bin/env python3
"""Run the automatic tests of tests/ with Forth Sigma, on Windows, macOS and Linux.

Needs only Python 3.8 and Forth Sigma in PATH. The tests of the standalone player (test_app.py) and those with
the firmware also need the ROMs in roms/, some of them wish of Tcl/Tk; without these they are skipped.

  python3 tests/test.py                 all tests that open no window
  python3 tests/test.py cpu mmu         these tests
  python3 tests/test.py --list          the names
  python3 tests/test.py cpu-vectors cpu-decimal     65C816 test cases from the net, 70 MB, kept in build/
  python3 tests/test.py --window        also the tests that open a small window for a short time
  python3 tests/test.py app-state --disk HD.2mg --floppy35 A.2mg     more cases, with disks of your own

A test passes when each of its programs ends with exit code 0, prints its PASS line and writes nothing to stderr.
The output is kept in build/test/NAME/. The run fails if a source file changes while it lasts.
"""
import argparse, concurrent.futures, hashlib, json, math, os, re, shutil, struct, subprocess, sys, threading, time, traceback

sys.dont_write_bytecode = True  # no __pycache__ in tests/
import test_app, test_data
from test_app import Failure, Skip
from test_data import Program

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROM, MCU_ROM = 'roms/ROM', 'roms/341s0345.bin'
ROM_SHA256 = '34cd454c6201bfd26839d6ace2ff6b1231e09d6279e49b4890311756dc3825fb'
MCU_ROM_SHA256 = '3afbe899e4b4de8013bac5af45cf5ee7ed7e3513f3d303fe4ad798e318964b7c'


def file(name, marker='', path='', memory=''):
    return [Program(marker or name.upper() + '-PASS', path or f'tests/{name}.fs', memory=memory)]


# One program each. The marker is NAME-PASS and the file tests/NAME.fs unless given here.
SIMPLE = '''adb adb-bus adb-keyboard-independent adb-keyboard-state adb-keyboard-state-independent adb-mouse
adb-mouse-independent annunciator border border-integration bus disk-control doc empty-slot-io input-host-poll
input-host-state-independent input-keyboard input-mouse iwm langsel machine mcu-adb-timing mmu mmu-bus mmu-shadow
phase-clock scc shr shr-independent shr-integration slot speaker storage storage-firmware storage-guest-independent
storage-irq-independent unpopulated-ram unpopulated-rom video-cache video-order video-render video-static
video-timing'''.split()
TESTS = {name: lambda work, options, name=name: file(name) for name in SIMPLE}
for name, marker, path, memory in (
        ('adb-mouse-coalescing', 'MOUSE-COALESCING-PASS', '', '128M'),
        ('bus-trace', '', 'tests/cpu/cycle-vectors/trace.fs', ''),
        ('c02c-read', '', '', '128M'),
        ('clock', 'RTC-PASS', '', ''),
        ('doc-mix', '', '', ''),
        ('floppy35-drive', '', '', '128M'),
        ('floppy525-drive', '', '', '128M'),
        ('gcr', '', '', '128M'),
        ('gcr35', '', '', '128M'),
        ('host-reset', '', '', '128M'),
        ('input-host-layout', 'INPUT-LAYOUT-PASS', '', ''),
        ('interrupts', 'IRQ-PASS', '', ''),
        ('iwm-clock', 'IWM-Q3-PASS', '', ''),
        ('iwm-flux', '', '', '128M'),
        ('mcu-cpu', '', 'tests/mcu/cpu.fs', ''),
        ('mcu-machine', 'MCU-DEVICE-PASS', 'tests/mcu/machine.fs', ''),
        ('player', '', '', '128M'),
        ('player-mouse-policy', '', '', '128M'),
        ('player-pace', '', '', '128M'),
        ('player-storage-drain', '', '', '128M'),
        ('rom-diagnostic', 'ROM-DIAGNOSTIC-TEST-PASS', 'tests/rom/diagnostic-test.fs', ''),
        ('synthetic-floppy', '', '', '128M'),
        ('timing-index', 'EVENT-INDEX-DIFF-PASS', '', '128M'),
        ('video-host', 'VIDEO-HOST-SMOKE-PASS', 'tests/video-host-smoke.fs', ''),
        ('video-integration', '', '', ''),
        ('video-rgb-host-data', 'RGB-HOST-DATA-PASS', '', ''),
        ('video-rgb-host-native', 'RGB-HOST-NATIVE-PASS', '', '')):
    TESTS[name] = lambda work, options, a=(name, marker, path, memory): file(*a)

WINDOW = ('video-host', 'video-integration', 'video-rgb-host-native')  # these open a window
ALONE = WINDOW + ('player-pace',) + test_app.ALONE  # these depend on real time, so nothing else runs beside them
# The longest ones start first, so that the end does not wait for them.
LONG = ('disk-read-fast', 'app-slots', 'floppy35-read', 'floppy525', 'monitor-basic', 'mcu-fast', 'video-batch', 'shr-batch', 'cpu-fast', 'doc-batch', 'storage-firmware', 'mmu-maps', 'c02c-read')


def test(name):
    return lambda make: TESTS.setdefault(name, make)


def several(names, marker, path):
    return [Program(marker.format(n.upper()), path.format(n), part=n) for n in names]


@test('cpu')
def cpu(work, options):
    return several(('semantics', 'arithmetic', 'optimization', 'bus-order'), 'CPU-{}-PASS', 'tests/cpu/{}.fs')


@test('p0')
def p0(work, options):
    return several(('capabilities', 'tasks'), 'P0-{}-PASS', 'tests/p0/{}.fs')


@test('compat-clock')
def compat_clock(work, options):
    return several(('compat-clock', 'timing-optimization'), '{}-PASS', 'tests/{}.fs')


def parts(name, values):
    """Several runs of one file with other constants before it: random cases, compared with the older code."""
    return [Program(name.upper() + '-PASS', part=f'part{i}', memory='256M',
                    text=''.join(f': {word} {value} ;\n' for word, value in v.items()) + f'INCLUDE tests/{name}.fs\n')
            for i, v in enumerate(values, 1)]


def flag(value):
    return 'TRUE' if value else 'FALSE'


@test('cpu-fast')
def cpu_fast(work, options):
    n = options.cases or 5000
    return parts('cpu-fast', [{'CF-SEED': i, 'CF-CASES': max(1, n // 250) if i > 4 else n,
                               'CF-FLOAT': flag(i % 2 == 0), 'CF-OPS': flag(i > 4)} for i in range(1, 7)])


@test('doc-batch')
def doc_batch(work, options):
    return parts('doc-batch', [{'DB-SEED': i, 'DB-CASES': options.cases or 600} for i in range(1, 5)])


@test('mmu-maps')
def mmu_maps(work, options):
    return parts('mmu-maps', [{'MM-SEED': i, 'MM-CASES': options.cases or 2000, 'MM-LOCAL': flag(i % 2 == 0)}
                              for i in range(1, 5)])


@test('shr-batch')
def shr_batch(work, options):
    n = options.cases or 25
    return parts('shr-batch', [{'XB-PART': i % 3, 'XB-SEED': i + 1, 'XB-CASES': max(1, n // 5) if i % 3 == 2 else n}
                               for i in range(8)])


@test('video-batch')
def video_batch(work, options):
    return parts('video-batch', [{'YB-SEED': i, 'YB-CASES': options.cases or 20} for i in range(1, 7)])


def machine_rom(path, sha256):
    """The path, if the ROM these tests are made for is there."""
    if not os.path.isfile(os.path.join(ROOT, path)):
        raise Skip(f'needs {path}')
    if digest(os.path.join(ROOT, path)) != sha256:
        raise Failure(f'{path} is not the ROM this test is made for.')
    return path


LOAD_ROM = """VARIABLE T-FILE
: T-LOAD { buffer size -- } ( path length -- )
R/O BIN OPEN-FILE THROW T-FILE ! buffer size T-FILE @ READ-FILE THROW size <> IF -4641 THROW THEN
T-FILE @ CLOSE-FILE THROW ;
"""


@test('mcu-firmware')
def mcu_firmware(work, options):
    return [Program('MCU-FIRMWARE-PASS', text=f'''INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu/cpu.fs INCLUDE src/adb-glu.fs INCLUDE src/mcu/machine.fs
{LOAD_ROM}S" {machine_rom(MCU_ROM, MCU_ROM_SHA256)}" GS-MCU-ROM 3072 T-LOAD
INCLUDE tests/mcu/firmware.fs
''')]


@test('host-reset-firmware')
def host_reset_firmware(work, options):
    return [Program('HOST-RESET-FIRMWARE-PASS', memory='128M', text=f'''INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu.fs
{LOAD_ROM}S" {machine_rom(ROM, ROM_SHA256)}" GS-ROM 131072 T-LOAD
S" {machine_rom(MCU_ROM, MCU_ROM_SHA256)}" GS-MCU-ROM 3072 T-LOAD
INCLUDE tests/host-reset-firmware.fs
''')]


@test('mcu-fast')
def mcu_fast(work, options):
    """The MCU many instructions at once against one at a time. Random programs must go on where the real source stops,
    so they run with a copy that has other words at those places."""
    def edited(name, *edits):
        with open(os.path.join(ROOT, 'src', name), encoding='utf-8') as f:
            text = f.read()
        for old, new in edits:
            if text.count(old) != 1:
                raise Failure(f'src/{name} has {text.count(old)} places like this, not one: {old}')
            text = text.replace(old, new)
        test_app.write(os.path.join(ROOT, work, name), text)

    edited('mcu/cpu.fs', ('IF DROP GS-MCU-ILLEGAL THROW THEN', 'IF THEN'),
           ('ENDOF\n  GS-MCU-ILLEGAL THROW\n ENDCASE ;', 'ENDOF\n ENDCASE ;'))
    edited('mcu/machine.fs', ('8 = AND IF GS-MCU-DEVICE-UNSUPPORTED THROW THEN', '8 = AND IF 1 GS-MCU-RESET-ASSERTIONS +! THEN'),
           ('- + C@ EXIT THEN\n GS-MCU-DEVICE-UNSUPPORTED THROW ;', '- + C@ EXIT THEN\n address 90 XOR 255 AND ;'),
           ('GS-MCU-DEVICE-IRQS EXIT THEN GS-MCU-DEVICE-UNSUPPORTED THROW ;', 'GS-MCU-DEVICE-IRQS EXIT THEN ;'))
    edited('mcu.fs', *((f'INCLUDE src/mcu/{n}.fs', f'INCLUDE {work}/mcu/{n}.fs') for n in ('cpu', 'machine')))
    with open(os.path.join(ROOT, 'tests/mcu-fast.fs'), encoding='utf-8') as f:
        text = f.read().replace('INCLUDE src/mcu.fs', f'INCLUDE {work}/mcu.fs')
    return [Program('MCU-FAST-PASS', part=f'part{seed}', memory='256M',
                    text=f': MF-SEED {seed} ;\n: MF-CASES {options.cases or 600} ;\n{text}') for seed in range(1, 5)]


@test('storage-independent')
def storage_independent(work, options):
    head = struct.pack('<4s4sHHIIIII', b'2IMG', b'SIT1', 64, 1, 1, 0, 3, 64, 1536).ljust(64, b'\0')
    data = bytes((41 + block * 61 + i * 13 + (i >> 8) * 19) & 255 for block in range(3) for i in range(512))
    with open(os.path.join(ROOT, work, 'replacement.2mg'), 'wb') as f:
        f.write(head + data)
    return [Program('STORAGE-INDEPENDENT-PASS', text=f': SI-REPLACEMENT-PATH S" {work}/replacement.2mg" ;\n'
                                                     'INCLUDE tests/storage-independent.fs\n')]


# What a test checks beside the PASS line. Each gets the text of all its programs.
def check_doc_mix(text):
    """The volume table in the source against the formula it was made from."""
    match = re.search(r'^DOC-LEVELS\s*(.+?)\s*$', text, re.M)
    table = [int(v) for v in match.group(1).split()] if match else []
    if len(table) != 256 or table[0]:
        raise Failure('The DOC level table is missing or has a wrong size or start.')
    conductance = lambda volume: (2.77 * math.log(1 + math.exp((volume - 22.1) / 2.77))) ** 1.104
    for volume in range(1, 256):
        level = (conductance(volume) * 1.0042 / conductance(255) - 0.0042) * 65280
        if abs(table[volume] - level) > 0.5001:
            raise Failure(f'DOC level {volume} is {table[volume]}, expected {level}.')


def check_coalescing(text):
    match = re.search(r'^MOUSE-COALESCING-SUMMARY ([^\r\n]+)', text, re.M)
    if not match or len(match.group(1).split()) != 26 or match.group(1).split()[0] != '1':
        raise Failure('The summary of the coalescing test has another form.')


CHECKS = {'doc-mix': check_doc_mix, 'adb-mouse-coalescing': check_coalescing}


TESTS.update(test_data.TESTS)
TESTS.update(test_app.TESTS)


def digest(path):
    with open(path, 'rb') as f:
        return hashlib.sha256(f.read()).hexdigest()


def fingerprint(sigma):
    files = [sigma, os.path.join(ROOT, 'VERSION')]
    files += [os.path.join(ROOT, 'scripts', n) for n in ('build-release.ps1' if os.name == 'nt' else 'build-release.sh', 'app-source.ps1')]
    files += [os.path.join(ROOT, 'tests', n) for n in ('test.py', 'test_app.py', 'test_data.py')]
    for top in ('src', 'tests'):
        for folder, _, names in os.walk(os.path.join(ROOT, top)):
            files += [os.path.join(folder, n) for n in names if n.endswith(('.fs', '.tcl'))]
    return {f: digest(f) for f in sorted(files)}


def run(program, work, sigma, limit, slots):
    """Runs one program and returns its text; its output is kept beside it."""
    path = program.path
    if program.text:
        path = f'{work}/{program.part}.fs'
        with open(os.path.join(ROOT, path), 'w', encoding='utf-8', newline='\n') as f:
            f.write(program.text)
    command = [sigma] + ([f'-m{program.memory}'] if program.memory else []) + [path]
    flags = {'creationflags': subprocess.CREATE_NO_WINDOW} if os.name == 'nt' else {}
    with slots:
        start = time.monotonic()
        try:
            done = subprocess.run(command, cwd=ROOT, stdin=subprocess.DEVNULL, capture_output=True, timeout=limit, **flags)
            code, out, err = done.returncode, done.stdout, done.stderr
        except subprocess.TimeoutExpired as late:
            code, out, err = None, late.stdout or b'', late.stderr or b''
        program.seconds = time.monotonic() - start
    for kind, data in (('stdout', out), ('stderr', err)):
        with open(os.path.join(ROOT, work, f'{program.part}.{kind}.log'), 'wb') as f:
            f.write(data)
    out, err = (d.decode('utf-8', 'replace').replace('\r\n', '\n') for d in (out, err))
    why = (f'took more than {limit} seconds' if code is None else f'exit code {code}' if code else
           'wrote to stderr' if err.strip() else f'did not print {program.marker}' if program.marker not in out else '')
    if why:
        raise Failure(f'{path}: {why}\n{out[-1500:]}\n{err[-1500:]}'.rstrip())
    return out


def run_test(name, options, sigma, slots):
    work = f'build/test/{name}'
    shutil.rmtree(os.path.join(ROOT, work), ignore_errors=True)
    os.makedirs(os.path.join(ROOT, work))
    result, programs = {'name': name, 'result': 'PASS', 'output': ''}, []
    try:
        if name in test_app.TESTS:
            checks, seconds, report = test_app.run(name, work, options, sigma, slots)
            result.update(summary=f'{checks} checks', seconds=round(seconds, 1), output='\n'.join(report))
            return result
        programs = TESTS[name](work, options)
        programs, after = programs if isinstance(programs, tuple) else (programs, CHECKS.get(name))
        with concurrent.futures.ThreadPoolExecutor(len(programs)) as pool:
            jobs = [pool.submit(run, p, work, sigma, options.timeout, slots) for p in programs]
        text = ''.join(job.result() for job in jobs)
        found = after(text) if after else None  # a test may give its own summary
        result['output'] = text.strip()
        counts = re.findall(r'-CHECKS (\d+)\s*$', text, re.M)
        lines = [l.strip() for l in text.splitlines() if 'PASS' in l]
        result['summary'] = found or (f'{sum(map(int, counts))} checks' if counts else '; '.join(lines))
    except Skip as why:
        result.update(result='SKIP', summary=str(why))
    except Failure as why:
        result.update(result='FAIL', summary=str(why))
    except Exception:  # a mistake in the test, or a file that is not there; the other tests go on
        result.update(result='FAIL', summary=traceback.format_exc())
    result['seconds'] = round(sum(p.seconds for p in programs), 1)  # without the time spent waiting for a slot
    return result


def main():
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding='utf-8', errors='replace')
    parser = argparse.ArgumentParser(description='Run the automatic tests with Forth Sigma.')
    parser.add_argument('names', nargs='*', metavar='NAME', help='tests to run (default: all that open no window and fetch nothing)')
    parser.add_argument('--list', action='store_true', help='print the names and stop')
    parser.add_argument('--window', action='store_true', help='also run the tests that open a small window')
    parser.add_argument('--sigma', default='sigma', help='the Forth Sigma to use (default: sigma in PATH)')
    parser.add_argument('--jobs', type=int, default=max(1, min(8, (os.cpu_count() or 2) // 2)),
                        help='programs to run at the same time (default: half of the processors, at most 8)')
    parser.add_argument('--cases', type=int, default=0, help='random cases for the tests that have them')
    parser.add_argument('--timeout', type=int, default=300, help='seconds for one program (default: 300)')
    more = parser.add_argument_group('files of your own', 'They are only read. Disks add cases to the app-... tests.')
    more.add_argument('--rom', default=os.path.join(ROOT, ROM), help=f'default: {ROM}')
    more.add_argument('--mcu-rom', default=os.path.join(ROOT, MCU_ROM), help=f'default: {MCU_ROM}')
    more.add_argument('--char-rom', default='', help='app-load: character ROM for the comparison')
    more.add_argument('--pram', default='', help='256-byte settings image (default: an empty one)')
    more.add_argument('--disk', default='', help='2IMG or ZIP that starts a system (System 6 for app-disks)')
    more.add_argument('--floppy35', default='', help='2IMG of 800 KB, also for floppy35 and floppy35-media')
    more.add_argument('--second', default='', help='app-disks: another 2IMG of 800 KB')
    more.add_argument('--floppy525', default='', help='.dsk or .do, also for floppy525 and gcr525')
    more.add_argument('--pictures', type=int, default=0, help='app-state and app-load: guest pictures to run, 60 for each second')
    options = parser.parse_args()
    if options.list:
        print('\n'.join(n + ('  (window)' if n in WINDOW else '  (fetches test cases, only by name)' if n in test_data.FETCH else '') for n in sorted(TESTS)))
        return 0
    for path in (getattr(options, n) for n in ('char_rom', 'pram', 'disk', 'floppy35', 'second', 'floppy525')):
        if path and not os.path.isfile(path):
            parser.error(f'no such file: {path}')
    unknown = [n for n in options.names if n not in TESTS]
    if unknown:
        parser.error(f'no such test: {" ".join(unknown)}')
    if options.jobs < 1 or options.cases < 0 or options.timeout < 1:
        parser.error('--jobs and --timeout must be at least 1, --cases at least 0')
    sigma = shutil.which(options.sigma)
    if not sigma:
        sys.exit(f'{options.sigma} was not found. Install Forth Sigma and put it in PATH.')
    names = list(dict.fromkeys(options.names)) or [n for n in sorted(TESTS) if (options.window or n not in WINDOW) and n not in test_data.FETCH]
    start, before, results = time.monotonic(), fingerprint(sigma), []
    slots, lock = threading.Semaphore(options.jobs), threading.Lock()

    def one(name):
        result = run_test(name, options, sigma, slots)
        with lock:
            results.append(result)
            print(f"{result['result']} {name:32} {result['seconds']:6.1f} s  {result['summary']}", flush=True)

    names.sort(key=lambda n: LONG.index(n) if n in LONG else len(LONG))
    with concurrent.futures.ThreadPoolExecutor(options.jobs) as pool:
        for job in [pool.submit(one, n) for n in names if n not in ALONE]:
            job.result()
    for name in names:
        if name in ALONE:
            one(name)
    unchanged = fingerprint(sigma) == before
    count = {k: sum(r['result'] == k for r in results) for k in ('PASS', 'FAIL', 'SKIP')}
    with open(os.path.join(ROOT, 'build/test/results.json'), 'w', encoding='utf-8', newline='\n') as f:
        json.dump({'sigma': sigma, 'sigmaSha256': before[sigma], 'sourcesUnchanged': unchanged, 'count': count,
                   'tests': sorted(results, key=lambda r: r['name'])}, f, ensure_ascii=False, indent=1)
    if not unchanged:
        print('FAIL: a source file, a test or Sigma changed during the run.')
    print(f"{count['PASS']} passed, {count['FAIL']} failed, {count['SKIP']} skipped in {time.monotonic() - start:.0f} s")
    return 0 if unchanged and not count['FAIL'] else 1


if __name__ == '__main__':
    sys.exit(main())

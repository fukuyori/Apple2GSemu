"""The tests of scripts/test.py that need data first: disk images made here, and test cases of the 65C816 from the net.

A function gets the folder of its test and the options. It returns its programs, or these and a function that
checks what they left. No file of the user is written: the tests work with copies.
"""
import concurrent.futures, hashlib, json, os, random, re, struct, urllib.request

from test_app import Failure, flip, put, read, write

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
join = os.path.join
TESTS = {}


def test(name):
    return lambda make: TESTS.setdefault(name, make)


class Program:
    """One run of Sigma: a file of tests/ (path) or a text written to build/test/NAME/PART.fs."""

    def __init__(self, marker, path='', text='', part='run', memory=''):
        self.marker, self.path, self.text, self.part, self.memory = marker, path, text, part, memory
        self.seconds = 0.0


class Folder:
    """The folder of a test. Paths are given to Forth from the root of the repository."""

    def __init__(self, work):
        self.work, self.inputs = work, {}

    def new(self, name, data):
        """A file the programs only read."""
        write(join(ROOT, self.work, name), data)
        self.inputs[name] = data
        return f'{self.work}/{name}'

    def empty(self, name):
        """A file for a program to fill."""
        write(join(ROOT, self.work, name), b'')
        return f'{self.work}/{name}'

    def read(self, name):
        return read(join(ROOT, self.work, name))

    def same(self, name, expected, message):
        if self.read(name) != expected:
            raise Failure(f'{message} ({self.work}/{name})')

    def unchanged(self):
        for name, data in self.inputs.items():
            self.same(name, data, 'A program changed its input.')


def path_words(**paths):
    """Forth words that give the paths."""
    return ''.join(f': {word.replace("_", "-")} S" {path}" ;\n' for word, path in paths.items())


def path_table(word, paths, error):
    cases = ''.join(f'{i} OF S" {path}" ENDOF\n' for i, path in enumerate(paths))
    return f': {word} CASE\n{cases}{error} THROW ENDCASE ;\n'


def noise(seed, length):
    return random.Random(seed).getrandbits(8 * length).to_bytes(length, 'little')


def image(data, creator=b'TST1', offset=64, version=1, flags=0, metadata=(0, 0, 0, 0)):
    head = struct.pack('<4s4sHHIIIIIIIII', b'2IMG', creator, 64, version, 1, flags, len(data) // 512, offset, len(data), *metadata)
    return head.ljust(offset, b'\0') + data


def u16(data, at, value):
    return put(data, at, struct.pack('<H', value))


def u32(data, at, value):
    return put(data, at, struct.pack('<I', value))


LOCKED = 1 << 31


def own_floppy35(options):
    """The bytes of --floppy35 without its lock, or of an image made here, and where its data start."""
    if not options.floppy35:
        return image(noise(3851, 819200)), 64
    data = read(options.floppy35)
    if len(data) < 819264 or data[:4] != b'2IMG' or struct.unpack_from('<I', data, 12)[0] != 1 or struct.unpack_from('<I', data, 20)[0] != 1600:
        raise Failure('--floppy35 must be a 2IMG of 800 KB in ProDOS order.')
    offset = struct.unpack_from('<I', data, 24)[0]
    if not 64 <= offset <= len(data) - 819200:
        raise Failure('The data of --floppy35 are not inside the file.')
    return u32(data, 16, struct.unpack_from('<I', data, 16)[0] & ~LOCKED), offset


def own_floppy525(options):
    data = read(options.floppy525) if options.floppy525 else bytes((i + i // 256 * 7) & 255 for i in range(143360))
    if len(data) != 143360:
        raise Failure('--floppy525 must have 143360 bytes.')
    return data


# Magnetic tracks

def track(period, offsets, count=None):
    """A track as floppy-track.fs keeps it in a file."""
    values = [period, len(offsets) if count is None else count, *offsets]
    return b'GSFT1LE\0' + struct.pack(f'<{len(values)}q', *values)


@test('floppy-track')
def floppy_track(work, options):
    folder, good = Folder(work), track(20, [3])
    bad = {'magic': flip(good, 0, 71), 'short-header': good[:23], 'short-offsets': track(20, [3], 2), 'period-zero': track(0, []),
           'period-negative': track(-1, []), 'period-never': track(1 << 62, []), 'count-capacity': track(20, [], 131073),
           'unsorted': track(20, [11, 3]), 'duplicate': track(20, [3, 3]), 'offset-negative': track(20, [-1]),
           'offset-period': track(20, [20]), 'trailing': good + b'\xff'}
    text = path_words(FTT_EXPORT_PATH=folder.empty('roundtrip.gsft'), FTT_EMPTY_PATH=folder.new('empty.gsft', track(17, [])))
    text += f'{len(bad)} CONSTANT FTT-BAD-COUNT\n'
    text += path_table('FTT-BAD-PATH', [folder.new(f'bad-{n}.gsft', d) for n, d in bad.items()], -4919)

    def after(output):
        folder.unchanged()
        folder.same('roundtrip.gsft', track(20, [0, 4, 11, 18]), 'The exported track is wrong.')
    return [Program('FLOPPY-TRACK-PASS', text=text + 'INCLUDE tests/floppy-track.fs\n', memory='128M')], after


@test('gcr525')
def gcr525(work, options):
    folder, data = Folder(work), own_floppy525(options)
    text = path_words(G5_INPUT_PATH=folder.new('input.dsk', data), G5_SHORT_PATH=folder.new('short.dsk', bytes(143359)),
                      G5_SAME_PATH=folder.empty('same.dsk'), G5_CHANGED_PATH=folder.empty('changed.dsk'))
    text += f"VARIABLE G5-RAMP {'FALSE' if options.floppy525 else 'TRUE'} G5-RAMP !\nINCLUDE tests/gcr525.fs\n"

    def after(output):
        folder.unchanged()
        folder.same('same.dsk', data, 'The image changed on its way through the tracks.')
        folder.same('changed.dsk', data[:139264] + b'\x5a' * 4096, 'The saved change is wrong.')
    return [Program('GCR525-PASS', text=text, memory='128M')], after


@test('floppy525')
def floppy525(work, options):
    folder, data = Folder(work), own_floppy525(options)
    text = path_words(A5_INPUT_PATH=folder.new('input.dsk', data), A5_OUTPUT_PATH=folder.empty('output.dsk'),
                      A5_DAMAGED_PATH=folder.empty('damaged.dsk'), A5_RAW_PATH=folder.empty('raw.gsft'),
                      A5_35_PATH=folder.new('synthetic.2mg', image(noise(3893, 819200))))

    def after(output):
        folder.unchanged()
        # Track 17, sector 5 on the disk is position 5 of the DOS order: 35 mod 15.
        folder.same('output.dsk', put(data, (17 * 16 + 5) * 256, bytes((i * 7 ^ 90) & 255 for i in range(256))), 'The saved image is wrong.')
        folder.same('damaged.dsk', b'', 'A damaged track was saved.')
    # Part 0: reading, writing and saving. Part 1: beside a 3.5-inch drive. 2-4: whole intervals against single steps.
    return [Program('FLOPPY525-PASS', part=f'part{part}', memory='256M', text=f'{text}: A5-PART {part} ;\nINCLUDE tests/floppy525.fs\n')
            for part in range(5)], after


@test('floppy35-read')
def floppy35_read(work, options):
    """All tracks and random use of the IWM: reading at once against single steps."""
    folder = Folder(work)
    text = path_words(FR_MEDIA_PATH=folder.new('synthetic.2mg', image(noise(3847, 819200))))
    return [Program('F35-READ-PASS', part=f'part{part}', memory='256M', text=f'{text}: FR-PART {part} ;\nINCLUDE tests/floppy35-read.fs\n')
            for part in range(5)], lambda output: folder.unchanged()


@test('disk-read-fast')
def disk_read_fast(work, options):
    """Guest code that polls a turning disk: the short way of the fast core, the way through the devices, the reference core."""
    folder = Folder(work)
    text = path_words(DR_MEDIA_PATH=folder.new('synthetic.2mg', image(noise(3847, 819200))), DR_525_PATH=folder.new('synthetic.dsk', noise(3893, 143360)))
    return [Program('DISK-READ-FAST-PASS', part=f'part{seed}', memory='256M', text=f'{text}: DR-SEED {seed} ;\n: DR-CASES {options.cases or 12} ;\nINCLUDE tests/disk-read-fast.fs\n')
            for seed in range(1, 5)], lambda output: folder.unchanged()


def check_raw(folder, name):
    data = folder.read(name)
    if len(data) < 24 or data[:8] != b'GSFT1LE\0':
        raise Failure(f'{name} is not a track.')
    period, count = struct.unpack_from('<qq', data, 8)
    if not 0 < period < 1 << 62 or not 0 < count <= 131072 or len(data) != 24 + count * 8:
        raise Failure(f'{name} has a wrong size or period.')
    offsets = (-1, *struct.unpack_from(f'<{count}q', data, 24), period)
    if any(a >= b for a, b in zip(offsets, offsets[1:])):
        raise Failure(f'The changes of {name} are not in order inside the period.')


@test('floppy35')
def floppy35(work, options):
    """Reading, writing and restoring through the IWM."""
    folder = Folder(work)
    data, offset = own_floppy35(options)
    text = path_words(FA_INPUT_PATH=folder.new('private.2mg', data), FA_EXPORT_PATH=folder.empty('changed.2mg'),
                      FA_RAW_PATH=folder.empty('changed.gsft'), FA_FAILED_PATH=folder.empty('rejected.2mg'),
                      FA_INVALID_RAW_PATH=folder.empty('invalid.gsft'), FA_RESTORED_PATH=folder.empty('restored.2mg'),
                      FA_REDONE_PATH=folder.empty('redone.2mg'))

    def after(output):
        folder.unchanged()
        changed = put(data, offset, bytes((i * 37 + 83) & 255 for i in range(512)))
        folder.same('changed.2mg', changed, 'The export differs outside the written block.')
        folder.same('restored.2mg', data, 'The restored track did not give the first image.')
        folder.same('redone.2mg', changed, 'Writing again gave another image.')
        folder.same('rejected.2mg', b'', 'A refused export left bytes.')
        check_raw(folder, 'changed.gsft')
        check_raw(folder, 'invalid.gsft')
    return [Program('FLOPPY35-PASS', text=text + 'INCLUDE tests/floppy35.fs\n', memory='128M')], after


@test('floppy35-media')
def floppy35_media(work, options):
    """Sectors of 800 KB images: changes, saving, and images that must be refused."""
    folder = Folder(work)
    # Space, comment and creator data around the disk data must stay as they are.
    filler = bytes((i * 19 + 71) & 255 for i in range(256 + 819200 + 73))
    blocks = b''.join(bytes((block * 37 + i * 7 + 3) & 255 for i in range(512)) for block in range(1600))
    made = put(put(filler, 0, image(b'', flags=0x15A, offset=256, metadata=(64, 17, 128, 11))[:48]), 256, blocks)
    made = u32(u32(made, 20, 1600), 28, 819200)
    own, offset = own_floppy35(options)
    bad = {'magic': flip(made, 0, 50), 'header': u16(made, 8, 63), 'version': u16(made, 10, 2), 'format': u32(made, 12, 0),
           'blocks': u32(made, 20, 1599), 'data-length': u32(made, 28, 819199), 'data-offset': u32(made, 24, 63),
           'data-overflow': u32(made, 24, (1 << 32) - 1), 'comment-overlap': u32(made, 32, 256), 'creator-overlap': u32(made, 40, 70),
           'metadata-outside': u32(made, 32, 1 << 31), 'empty-offset': u32(made, 36, 0), 'short': bytes(819263),
           'oversize': made[:64].ljust((64 << 20) + 1, b'\0')}
    locked = u32(own, 16, struct.unpack_from('<I', own, 16)[0] | LOCKED)
    text = path_words(F35T_INPUT_PATH=folder.new('synthetic.2mg', made), F35T_REAL_PATH=folder.new('own.2mg', own),
                      F35T_PROTECTED_PATH=folder.new('locked.2mg', locked),
                      F35T_EXPECT_PATH=folder.new('own-data.bin', own[offset:offset + 819200]),
                      F35T_EXPORT_PATH=folder.empty('synthetic-export.2mg'), F35T_REAL_EXPORT_PATH=folder.empty('own-export.2mg'))
    text += f'{len(made)} CONSTANT F35T-INPUT-SIZE\n{len(bad)} CONSTANT F35T-BAD-COUNT\n'
    text += path_table('F35T-BAD-PATH', [folder.new(f'bad-{n}.2mg', d) for n, d in bad.items()], -4959)

    def after(output):
        folder.unchanged()
        expected = made
        for block, value in ((0, 165), (12, 90), (1599, 60)):
            expected = put(expected, 256 + block * 512, bytes([value]) * 512)
        folder.same('synthetic-export.2mg', expected, 'The export changed something else than the three blocks.')
        at = offset + 13 * 512
        folder.same('own-export.2mg', put(own, at, bytes(b ^ 165 for b in own[at:at + 512])), 'The export differs outside the one block.')
        os.remove(join(ROOT, work, 'bad-oversize.2mg'))
    return [Program('FLOPPY35-MEDIA-PASS', text=text + 'INCLUDE tests/floppy35-media.fs\n', memory='128M')], after


@test('player-floppy35')
def player_floppy35(work, options):
    """The 3.5-inch disk of the player: saving, tracks that cannot be saved as blocks, and the end."""
    folder = Folder(work)
    data = image(bytes((i * 13 + 3) & 255 for i in range(819200)), b'Roku', version=1)
    raw = [folder.empty(f'raw-{side}-{i:03}.gsft') for side in range(2) for i in range(160)]
    text = path_words(PFT_INPUT_PATH=folder.new('input.2mg', data), PFT_SAVE1_PATH=folder.empty('normal.2mg'),
                      PFT_SAVE2_PATH=folder.empty('close-error.2mg'), PFT_FAILURE_PATH=folder.empty('invalid.2mg'))
    text += 'VARIABLE PFT-RAW-SET\nCREATE PFT-RAW-XTS 320 CELLS ALLOT\n'
    for i, path in enumerate(raw):
        text += f": PFT-RAW-{i:03} S\" {path}\" ;\n' PFT-RAW-{i:03} PFT-RAW-XTS {i} CELLS + !\n"
    text += ''': PFT-RAW-PATH { index | bank -- address length }
index 0< index 160 >= OR IF -4972 THROW THEN
PFT-RAW-SET @ TO bank bank 0< bank 1 > OR IF -4972 THROW THEN
PFT-RAW-XTS bank 160 * index + CELLS + @ EXECUTE ;
INCLUDE tests/player-floppy35.fs
'''

    def after(output):
        folder.unchanged()
        for name in ('normal.2mg', 'close-error.2mg'):
            folder.same(name, data, 'The saved image differs from the first one.')
        folder.same('invalid.2mg', b'', 'Damaged data reached the image.')
        for name in ('raw-0-159.gsft', 'raw-1-000.gsft', 'raw-1-159.gsft'):
            saved = folder.read(name)
            if len(saved) != 24 or saved[:8] != b'GSFT1LE\0' or saved[16:] != bytes(8):
                raise Failure(f'{name} is not an empty track.')
    return [Program('PLAYER-FLOPPY35-PASS', text=text, memory='128M')], after


# Hard disk images

def blocks_image(blocks=3, offset=64, metadata=False, **more):
    data = b''.join(bytes((block * 37 + i * 7 + 3) & 255 for i in range(512)) for block in range(blocks))
    end = offset + len(data)
    made = image(data, b'TEST', offset, metadata=(end, 5, end + 5, 7) if metadata else (0, 0, 0, 0), **more)
    return made + (b'note!creator' if metadata else b'')


@test('media')
def media(work, options):
    """2IMG images: changes kept beside the image, saving, images that must be refused, and too little memory."""
    folder, good = Folder(work), blocks_image()
    version0 = blocks_image(offset=128, metadata=True, version=0)
    bad = {'short-header': bytes(16), 'magic': flip(good, 0, 50), 'header52': u16(good, 8, 52), 'version': u16(good, 10, 2),
           'format0': u32(good, 12, 0), 'zero-blocks': u32(good, 20, 0), 'count': u32(good, 20, 4), 'before-header': u32(good, 24, 32),
           'past-eof': u32(good, 24, 128), 'comment-before-data': u32(u32(good, 32, 64), 36, 1),
           'comment-past-eof': u32(u32(good, 32, len(good)), 36, 1), 'creator-before-comment': u32(u32(good, 40, 64), 44, 1),
           'reserved': flip(good, 63), 'metadata-overlap': u32(blocks_image(offset=128, metadata=True), 40, 1668),
           'over-limit': good.ljust((64 << 20) + 1, b'\0')}
    # As large as a ProDOS disk can be, less one block: with 32 MB of memory there is no room for a second one.
    first, last = noise(1, 512), noise(2, 512)
    large = folder.new('large.2mg', image(first + bytes(65532 * 512) + last))
    refused = ''.join(f' S" {folder.new(f"{n}.2mg", d)}" MT-BAD-MOUNT\n' for n, d in bad.items())
    first, last = folder.new('large-first.bin', first), folder.new('large-last.bin', last)
    text = f'''INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
: MT-GOOD S" {folder.new('good.2mg', good)}" GS-MEDIA-MOUNT ;
: MT-LOCKED S" {folder.new('locked.2mg', blocks_image(flags=LOCKED))}" GS-MEDIA-MOUNT ;
: MT-METADATA S" {folder.new('metadata.2mg', blocks_image(offset=128, metadata=True))}" GS-MEDIA-MOUNT ;
: MT-V0 S" {folder.new('version0.2mg', version0)}" GS-MEDIA-MOUNT ;
: MT-MISSING S" {work}/missing.2mg" GS-MEDIA-MOUNT ;
: MT-LARGE S" {large}" GS-MEDIA-MOUNT ;
INCLUDE tests/media.fs
'''
    run = f''': MT-INVALIDS
{refused} ;
: MT-EXPORT S" {folder.empty('export.2mg')}" W/O BIN OPEN-FILE THROW MT-FILE !
 MT-FILE @ GS-MEDIA-EXPORT-TO 0 MT= MT-FILE @ CLOSE-FILE THROW ;
: MT-EXPORT-READONLY S" {folder.new('read-only.2mg', b'')}" R/O BIN OPEN-FILE THROW MT-FILE !
 MT-FILE @ GS-MEDIA-EXPORT-TO 5 MT= MT-FILE @ CLOSE-FILE THROW
 GS-MEDIA-DIRTY @ 1 MT= GS-MEDIA-LAST-IOR @ 0<> TRUE MT= ;
: MT-LARGE-FIRST S" {first}" MT-EXPECTED-FILE 0 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-EXPECTED ;
: MT-LARGE-RUN
 MT-LARGE GS-MEDIA-BLOCKS @ 65534 MT= MT-LARGE-FIRST
 S" {last}" MT-EXPECTED-FILE 65533 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-EXPECTED
 MT-PATTERN 65533 MT-WRITE-BUFFER GS-MEDIA-WRITE 0 MT= GS-MEDIA-DIRTY @ 1 MT=
 65533 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-PATTERN MT-LARGE-FIRST
 S" {last}" MT-EXPECTED-FILE
 512 0 DO GS-MEDIA-BASE @ 64 + 65533 512 * + I + C@ MT-EXPECTED I + C@ MT= LOOP
 65534 MT-BUFFER GS-MEDIA-READ 2 MT= GS-MEDIA-DIRTY @ 1 MT=
 GS-MEDIA-UNMOUNT ;
: MT-RUN
 MT-NO-MEDIA MT-BASIC MT-COW MT-BOUNDS MT-LOCK MT-VERSION0 MT-FAILURES MT-INVALIDS
 MT-METADATA MT-EXPORT-PREP MT-V0 MT-EXPORT-PREP MT-EXPORT-READONLY MT-EXPORT MT-SNAPSHOT-CHECK
 GS-MEDIA-UNMOUNT MT-LARGE-RUN
 DEPTH 0 MT= ." MEDIA-CHECKS " MT-CHECKS @ . CR ." MEDIA-PASS" CR ;
MT-RUN BYE
'''
    memory = '''VARIABLE MT-BIG VARIABLE MT-FILL-COUNT VARIABLE MT-FILL-FAILED
CREATE MT-FILL-POINTERS 128 CELLS ALLOT
: MT-OOM
 MT-GOOD MT-PATTERN 1 MT-WRITE-BUFFER GS-MEDIA-WRITE 0 MT=
 GS-MEDIA-BASE @ MT-OLD-BASE !
 ['] MT-LARGE CATCH GS-MEDIA-NO-MEMORY MT= MT-PRESERVED
 33546240 ALLOCATE 0 MT= MT-BIG !
 0 MT-FILL-COUNT ! FALSE MT-FILL-FAILED !
 128 0 DO 512 ALLOCATE DUP IF 2DROP TRUE MT-FILL-FAILED ! LEAVE THEN DROP
  MT-FILL-POINTERS MT-FILL-COUNT @ CELLS + ! 1 MT-FILL-COUNT +! LOOP
 MT-FILL-FAILED @ TRUE MT=
 2 MT-WRITE-BUFFER GS-MEDIA-WRITE 4 MT= GS-MEDIA-DIRTY @ 1 MT=
 1 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-PATTERN
 MT-FILL-COUNT @ 0 DO MT-FILL-POINTERS I CELLS + @ FREE 0 MT= LOOP
 MT-BIG @ FREE 0 MT= GS-MEDIA-UNMOUNT
 DEPTH 0 MT= ." MEDIA-OOM-CHECKS " MT-CHECKS @ . CR ." MEDIA-OOM-PASS" CR ;
MT-OOM BYE
'''

    def after(output):
        folder.unchanged()
        folder.same('export.2mg', put(version0, 128 + 512, bytes((i * 11 + 85) & 255 for i in range(512))), 'The export is wrong.')
        for name in ('large.2mg', 'over-limit.2mg'):
            os.remove(join(ROOT, work, name))
    return [Program('MEDIA-PASS', text=text + run, memory='128M'),
            Program('MEDIA-OOM-PASS', text=text + memory, part='memory', memory='32M')], after


# The 65C816 against the cases of SingleStepTests/65816 (MIT). They are kept in build/ and are not part of the repository.
CASES = 'https://raw.githubusercontent.com/SingleStepTests/65816/307c63f5673c8c6b861c52f71ddb89212a227480/v1'
REGISTERS = 'a x y s d dbr pbr pc p e'.split()


def fetch(name, length=0):
    request = urllib.request.Request(f'{CASES}/{name}.json', headers={'Accept-Encoding': 'identity'})
    if length:
        request.add_header('Range', f'bytes=0-{length - 1}')
    try:
        with urllib.request.urlopen(request, timeout=60) as answer:
            return answer.read()
    except OSError as why:
        raise Failure(f'Could not fetch {CASES}/{name}.json: {why}')


def keep(path, data):
    write(path + '.part', data)
    os.replace(path + '.part', path)


def fetch_first(path, name):
    """The first 20 cases, one in each line. MVN and MVP run up to 65536 bytes a case, so more of their files is read."""
    lines = fetch(name, 1 << 22 if name[:2] in ('44', '54') else 1 << 16).decode('utf-8').split('\n')[:-1][:20]
    if len(lines) != 20:
        raise Failure(f'Too few cases: {name}')
    keep(path, '\n'.join(line.strip().lstrip('[').rstrip(',') for line in lines))


@test('cpu-vectors')
def cpu_vectors(work, options):
    """Every opcode in both modes, the first cases of all 512 files: registers, memory and each transfer on the bus."""
    names = [f'{op:02x}.{mode}' for op in range(256) for mode in 'en']
    paths = {name: join(ROOT, 'build', 'cpu-vectors', 'data', name + '.txt') for name in names}
    with concurrent.futures.ThreadPoolExecutor(12) as pool:
        list(pool.map(lambda n: os.path.isfile(paths[n]) or fetch_first(paths[n], n), names))
    data = {name: read(path) for name, path in paths.items()}
    if hashlib.sha256(b''.join(data.values())).hexdigest() != '26916392284d4ee160ec60ff6ce1ce27dad08dc05fa9a3b4f4752b5b355c8c3f':
        raise Failure('The cases differ from the recorded ones. Remove build/cpu-vectors/data and run again.')
    jobs = 6
    programs = [Program('CPU-VECTORS cases', part=f'part{job}', text=vectors(names[job::jobs], data, job * 100000)) for job in range(jobs)]

    def after(output):
        found = [[int(v) for v in m] for m in re.findall(r'^CPU-VECTORS \S+ (\d+) (\d+) (\d+) (\d+)', output, re.M)]
        cases, transfers, failed, wrong = (sum(column) for column in zip(*found)) if found else (0, 0, 0, 0)
        if len(found) != jobs or cases != 10240 or failed or wrong:
            lines = [line for line in output.split('\n') if 'VECTOR-MISMATCH' in line][:20]
            raise Failure('\n'.join([f'{cases} cases, {failed} failed', *lines]))
        return f'{cases} cases, {transfers} transfers'
    return programs, after


def vectors(names, data, number):
    lines = ['INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL', 'INCLUDE tests/cpu/cycle-vectors/all.fs', 'GS-BUS-TEST-RAM CPU-POWER-ON']
    registers = lambda state: ' '.join(str(state[r]) for r in REGISTERS)
    for name in names:
        op = name[:2]
        for case in map(json.loads, data[name].decode('utf-8').split('\n')):
            cycles, steps = case['cycles'], 1
            count = len(cycles)
            if op in ('44', '54'):
                if count % 7:
                    continue  # a case cut off inside a byte has no whole step
                steps = count // 7
            # Stated differences. WDM: this core reads the reserved second byte, the vectors call that cycle invalid.
            # WAI and STP: the vectors add one cycle of the stopped state to the three of the instruction.
            if op in ('cb', 'db'):
                count = 3
            number += 1
            lines += [f"{number} AV-START \\ {case['name']}", registers(case['initial']) + ' AV-REGS']
            lines += [f'{value} {at} GS-BUS-POKE' for at, value in case['initial']['ram']]
            if op == '42':
                lines.append(f'{cycles[1][0]} DUP GS-BUS-PEEK 0 2 {cycles[0][0]} {cycles[0][1]} 0 1 E+ E+')
            else:
                for i, (at, value, pins) in enumerate(cycles, 1):
                    if pins.startswith('---'):
                        continue
                    if value is None:
                        raise Failure(f"A valid cycle without data: {case['name']}")
                    lines.append(f"{at} {value} {-1 if pins[3] == 'w' else 0} {i} E+")
            lines += [f': AV-RUN{number} {count} {steps} AV-GO ; AV-RUN{number}', registers(case['final']) + ' AV-FINAL']
            lines += [f'{value} {at} M=' for at, value in case['final']['ram']] + ['AV-END']
    return '\n'.join(lines + ['AV-REPORT BYE', ''])


DECIMAL = {'69.e': 'e5ce5587f641bb5d162ae5a009b494e51ed01f4cd8c85ef915e25def4e81065a',
           '69.n': 'aeed02ea054a91e3a3668620943cabde6b4f99281c0a4d5e4f092d7d556a3990',
           'e9.e': '8acd107baf2acc923ecc26e934fe7871c717bd599c14c49051586889584c3b03',
           'e9.n': '55eb92acc42395d54c9e6ecefa1aa3d7b1e12994a85e6aace47eb4d41e13d62f'}


@test('cpu-decimal')
def cpu_decimal(work, options):
    """ADC and SBC with an immediate operand, all 40,000 cases: 8 and 16 bits, binary and decimal, invalid digits too."""
    def program(name):
        path = join(ROOT, 'build', 'cpu-vectors', 'full', name + '.json')
        if not os.path.isfile(path):
            keep(path, fetch(name))
        data = read(path)
        if hashlib.sha256(data).hexdigest() != DECIMAL[name]:
            raise Failure(f'The cases differ from the recorded ones. Remove {path} and run again.')
        lines = ['INCLUDE tests/cpu/cycle-vectors/decimal.fs']
        for case in json.loads(data):
            first, last = case['initial'], case['final']
            memory = {at: value for at, value in first['ram']}
            low, high = (memory.get(first['pbr'] << 16 | (first['pc'] + i) & 65535) for i in (1, 2))
            if low is None:
                raise Failure(f"No operand: {case['name']}")
            values = [first[r] for r in ('a', 'p', 'e', 'pc', 'pbr')] + [int(name[:2], 16), low, high or 0] + [last[r] for r in ('a', 'p', 'pc')]
            lines.append(' '.join(map(str, values)) + ' T')
        return Program('CPU-DECIMAL cases', part=name, text='\n'.join(lines + ['T-REPORT BYE', '']))

    def after(output):
        found = [[int(v) for v in m] for m in re.findall(r'^CPU-DECIMAL \S+ (\d+) (\d+) (\d+) (\d+) (\d+) 0 ', output, re.M)]
        if len(found) != 4 or any(f[0] != 10000 or f[1] for f in found):
            raise Failure(output)
        cases, _, decimal, wide, invalid = (sum(column) for column in zip(*found))
        return f'{cases} cases, decimal {decimal}, of them 16-bit {wide}, with an invalid digit {invalid}'
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        return list(pool.map(program, DECIMAL)), after


FETCH = ('cpu-vectors', 'cpu-decimal')

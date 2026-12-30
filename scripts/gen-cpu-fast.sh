#!/usr/bin/env bash
# gen-cpu-fast.sh
# Generate the opcode words in src/cpu/fast.fs, between the BEGIN and END
# lines. The rest of that file is written by hand. Requires Perl.
#
# There is one Forth word for each opcode and register width. HOT lists
# table * 256 + opcode of the forms that made up 90% of the opcodes run from
# power-on to the Finder; the others share more code, to save space.
#
# Usage:
#   ./scripts/gen-cpu-fast.sh [options]
#
# Options:
#   --check      Change nothing; fail when the file differs from the result
#   -h, --help   Show this help

set -euo pipefail
# Run from the repository root regardless of where the script lives
cd "$(dirname "$0")/.."

CHECK=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --check)   CHECK=1; shift ;;
        -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
        *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
done

perl - "$CHECK" <<'PERL'
use strict; use warnings;
my $check = shift;
my @CF = map { my %c; @c{qw(m8 x8 e)} = @$_; \%c } [0,0,0], [0,1,0], [1,0,0], [1,1,0], [1,1,1];
my %HOT = map { $_ => 1 } (10, 16, 24, 32, 34, 38, 41, 48, 56, 58, 68, 72, 74, 84, 90, 96, 101, 104, 105, 107, 122, 128, 133, 134, 136,
    138, 141, 143, 144, 151, 156, 160, 163, 165, 168, 169, 170, 171, 173, 175, 176, 183, 189, 196, 197, 198, 200,
    201, 202, 208, 226, 229, 240, 244, 389, 416, 439, 618, 655, 685, 688, 695, 714, 720, 744, 745, 752, 777, 800,
    809, 816, 840, 842, 864, 896, 909, 941, 962, 966, 970, 976, 992, 1001, 1002, 1008, 1032, 1048, 1056, 1064,
    1096, 1100, 1120, 1128, 1129, 1151, 1162, 1171, 1183, 1186, 1194, 1199, 1200, 1210, 1215, 1224, 1232, 1248,
    1256, 1259);
# The shared words, in the order of their first use.
my (%SH, @SH, %NAMES); my $COLD = 0;
sub word { my ($name, $text) = @_; push @SH, $name unless exists $SH{$name}; $SH{$name} = $text; return "$name " }
sub cold {
    my ($kind, $text) = @_;
    my @words = split ' ', $text;
    return $text if !$COLD || @words < 4;
    if (!exists $NAMES{$text}) { my $count = keys %NAMES; $NAMES{$text} = "$kind.$count" }
    word($NAMES{$text}, $text) unless exists $SH{$NAMES{$text}};
    return "$NAMES{$text} ";
}
sub G {
    my ($f, $m) = @_; my $k = $f + $m;
    return '' if $k == 0;
    my $a = $k == 1 ? '' : 5*($k-1) . ' + ';
    return word("G$f$m-", "GS-TICKS @ DUP ${a}N.H @ < IF " . 5*$k . " + GS-TICKS ! ELSE DROP $f $m SLOWG THEN ");
}
sub cyc { return "$_[0] GS-CYCLES +! " }
my $O8 = 'DUP 2 + N.IP ! 1+ C@ '; my $O16 = 'DUP 3 + N.IP ! 1+ @ 65535 AND '; my $O24 = 'DUP 4 + N.IP ! 1+ @ 16777215 AND ';
my $IP1 = '1+ N.IP ! ';
my $IDLE1 = G(0,1) . cyc(1);
sub RB {
    my $last = shift // 1;
    return word('RB-' . ($last ? 'L' : 'P'),
        'DUP 8 RSHIFT CELLS N.RP + @ DUP IF GS-TICKS @ DUP N.H @ < IF 5 + GS-TICKS ! + C@ ELSE 2DROP RBS THEN '
        . 'ELSE DROP ' . ($last ? 'N-OPLAST ' : '') . 'BUS-R THEN ');
}
sub RW {
    my ($mask, $last) = @_; $last //= 1;
    my $s = ($last ? 'N-OPLAST ' : '') . "$mask RWS ";
    return word('RW-' . ($last ? 'L' : 'P') . ($mask == 65535 ? '0' : ''),
        'DUP 255 AND 255 < IF DUP 8 RSHIFT CELLS N.RP + @ DUP IF GS-TICKS @ DUP 5 + N.H @ < IF 10 + GS-TICKS ! + @ 65535 AND '
        . "ELSE 2DROP $mask RWS THEN ELSE DROP ${s}THEN ELSE ${s}THEN ");
}
sub RL {
    return word('RL-0',
        'DUP 255 AND 254 < IF DUP 8 RSHIFT CELLS N.RP + @ DUP IF GS-TICKS @ DUP 10 + N.H @ < IF 15 + GS-TICKS ! + @ 16777215 AND '
        . 'ELSE 2DROP RLS THEN ELSE DROP N-OPLAST RLS THEN ELSE N-OPLAST RLS THEN ');
}
sub WB { # ( b a -- )
    return word('WB-', 'DUP 8 RSHIFT CELLS N.WP + @ DUP IF GS-TICKS @ DUP N.H @ < IF 5 + GS-TICKS ! + C! ELSE 2DROP WBS THEN ELSE DROP BUS-W THEN ');
}
sub WW {
    my ($mask, $slow) = @_; $slow //= 'WWS';
    return word($slow . ($mask == 65535 ? '0' : '') . '-',
        'DUP 255 AND 255 < IF DUP 8 RSHIFT CELLS N.WP + @ DUP IF GS-TICKS @ DUP 5 + N.H @ < IF 10 + GS-TICKS ! + OVER 8 RSHIFT OVER 1+ C! C! '
        . "ELSE 2DROP $mask $slow THEN ELSE DROP $mask $slow THEN ELSE $mask $slow THEN ");
}
sub DPADD { return 'GS-D @ DUP 255 AND IF ' . $IDLE1 . 'THEN + 65535 AND ' }
# address modes: text ( ip -- a ), cycles, mask for the next byte, last-byte-from-operand
sub ea { my ($t, @rest) = ea_(@_); return (cold('EA', $t), @rest) }
sub ea_ {
    my ($mode, $c, $store) = @_;
    my ($M24, $M16) = (16777215, 65535);
    return (G(2,0).$O8.DPADD(), 2, $M16, 1) if $mode eq 'dp';
    if ($mode eq 'dpx' || $mode eq 'dpy') {
        my $r = $mode eq 'dpx' ? 'GS-X @ ' : 'GS-Y @ ';
        return (G(2,1).$O8.$r.'+ GS-D @ 255 AND IF '.DPADD().'ELSE 255 AND GS-D @ + 65535 AND THEN ', 3, $M16, 1) if $c->{e};
        return (G(2,1).$O8.$r.'+ '.DPADD(), 3, $M16, 1);
    }
    return (G(3,0).$O16.'N.DBR @ OR ', 3, $M24, 1) if $mode eq 'abs';
    if ($mode eq 'absx' || $mode eq 'absy') {
        my $r = $mode eq 'absx' ? 'GS-X @ ' : 'GS-Y @ ';
        return (G(3,1).$O16.'N.DBR @ OR '.$r.'+ 16777215 AND ', 4, $M24, 1) if $store || !$c->{x8};
        return (G(3,0).$O16.'N.DBR @ OR DUP '.$r.'+ 16777215 AND SWAP OVER XOR 65280 AND IF '.$IDLE1.'THEN ', 3, $M24, 1);
    }
    return (G(4,0).$O24, 4, $M24, 1) if $mode eq 'long';
    return (G(4,0).$O24.'GS-X @ + 16777215 AND ', 4, $M24, 1) if $mode eq 'longx';
    return (G(2,1).$O8.'GS-S @ + 65535 AND ', 3, $M16, 1) if $mode eq 'sr';
    my $LD = 'DUP 8 RSHIFT GS-BUS-LAST-DATA ! ';
    if ($mode eq 'sriy') {
        my $t = G(2,1).$O8.'GS-S @ + 65535 AND '; $t .= RW(65535); $t .= $LD.'N.DBR @ OR GS-Y @ + 16777215 AND '; $t .= G(0,1);
        return ($t, 6, $M24, 0);
    }
    my $ptr = $c->{e} ? 'GS-D @ 255 AND IF '.RW(65535).'ELSE RWE THEN ' : RW(65535);
    return ((ea('dp',$c))[0].$ptr.$LD.'N.DBR @ OR ', 4, $M24, 0) if $mode eq 'idp';
    return ((ea('dpx',$c))[0].$ptr.$LD.'N.DBR @ OR ', 5, $M24, 0) if $mode eq 'idpx';
    if ($mode eq 'idpy') {
        my $b = (ea('dp',$c))[0].$ptr.$LD.'N.DBR @ OR ';
        return ($b.'GS-Y @ + 16777215 AND '.G(0,1), 5, $M24, 0) if $store || !$c->{x8};
        return ($b.'DUP GS-Y @ + 16777215 AND SWAP OVER XOR 65280 AND IF '.$IDLE1.'THEN ', 4, $M24, 0);
    }
    my $LL = 'DUP 16 RSHIFT GS-BUS-LAST-DATA ! ';
    if ($mode eq 'ildp' || $mode eq 'ildpy') {
        my $t = (ea('dp',$c))[0]; $t .= RL(); $t .= $LL;
        $t .= 'GS-Y @ + 16777215 AND ' if $mode eq 'ildpy';
        return ($t, 5, $M24, 0);
    }
    die "$mode\n";
}
sub rd { my ($b8, $mask, $last) = @_; return $b8 ? (RB($last), 1) : (RW($mask, $last), 2) }
sub operand { my ($t, $n) = operand_(@_); return (cold('OR', $t), $n) }
sub operand_ { # ( ip -- v ), cycles
    my ($mode, $c, $b8) = @_;
    return $b8 ? (G(2,0).$O8, 2) : (G(3,0).$O16, 3) if $mode eq 'imm';
    my ($t, $n, $mask, $last) = ea($mode, $c); my ($r, $k) = rd($b8, $mask, $last);
    return ($t.$r, $n+$k);
}
sub nz { return $_[0] ? '8 LSHIFT N.NZ ! ' : 'N.NZ ! ' }
sub seta { return $_[0] ? 'DUP 8 LSHIFT N.NZ ! GS-A @ 65280 AND OR GS-A ! ' : 'DUP N.NZ ! GS-A ! ' } # ( v -- ) masked value
sub geta { return $_[0] ? 'GS-A @ 255 AND ' : 'GS-A @ ' }
sub adc {
    my $b8 = shift; my $sh = $b8 ? 8 : 16; my $v = $b8 ? '8 LSHIFT ' : '';
    return geta($b8)."2DUP + N.C @ + DUP N.T ! XOR SWAP N.T @ XOR AND ${v}N.V ! N.T @ DUP $sh RSHIFT N.C ! ".((1<<$sh)-1).' AND '.seta($b8);
}
sub alu { return cold('AL', alu_(@_)) }
sub alu_ {
    my ($op, $b8) = @_;
    my %logic = (ORA => 'OR ', AND => 'AND ', EOR => 'XOR ');
    return seta($b8) if $op eq 'LDA';
    return geta($b8).$logic{$op}.seta($b8) if $logic{$op};
    return adc($b8) if $op eq 'ADC';
    return ($b8 ? 255 : 65535).' XOR '.adc($b8) if $op eq 'SBC';
    return geta($b8).cmp_($b8) if $op eq 'CMP';
    die "$op\n";
}
sub cmp_ { my $b8 = shift; return cold('CM', 'SWAP - DUP 0< 1+ N.C ! '.($b8 ? 255 : 65535).' AND '.nz($b8)) }

my @T; # [table][opcode]
sub put { my ($o, $i, $t) = @_; $T[$i][$o] = $t }
sub every {
    my ($o, $f) = @_;
    $COLD = 0; my (%forms, @forms);
    for my $i (0..$#CF) {
        my $t = $f->($CF[$i]);
        if (!defined $t) { put($o, $i, undef); next }
        push @forms, $t unless $forms{$t};
        push @{$forms{$t}}, $i;
    }
    for my $t (@forms) {
        my @L = @{$forms{$t}}; my $text = $t;
        if (!grep { $HOT{$_*256+$o} } @L) { $COLD = 1; $text = $f->($CF[$L[0]]); $COLD = 0 }
        put($o, $_, $text) for @L;
    }
}
my @MODES = ([0x01,'idpx'],[0x03,'sr'],[0x05,'dp'],[0x07,'ildp'],[0x09,'imm'],[0x0D,'abs'],[0x0F,'long'],[0x11,'idpy'],[0x12,'idp'],
    [0x13,'sriy'],[0x15,'dpx'],[0x17,'ildpy'],[0x19,'absy'],[0x1D,'absx'],[0x1F,'longx']);
for ([0,'ORA'],[0x20,'AND'],[0x40,'EOR'],[0x60,'ADC'],[0xA0,'LDA'],[0xC0,'CMP'],[0xE0,'SBC']) {
    my ($base, $op) = @$_;
    for (@MODES) {
        my ($lo, $mode) = @$_;
        every($base+$lo, sub { my $c = shift; my ($t, $n) = operand($mode, $c, $c->{m8}); return cyc($n).$t.alu($op, $c->{m8}) });
    }
}
my $M8 = sub { $_[0]{m8} }; my $X8 = sub { $_[0]{x8} };
sub store {
    my ($mode, $val, $b8of) = @_;
    return sub {
        my $c = shift; my $b8 = $b8of->($c); my ($t, $n, $mask) = ea($mode, $c, 1);
        my $v = $val->($b8) ne '0 ' ? $val->($b8).'SWAP ' : '0 SWAP ';
        return cyc($n+($b8 ? 1 : 2)).$t.$v.($b8 ? WB() : WW($mask));
    };
}
for (@MODES) { my ($lo, $mode) = @$_; every(0x80+$lo, store($mode, \&geta, $M8)) if $mode ne 'imm' }
every($_->[0], store($_->[1], sub { '0 ' }, $M8)) for [0x64,'dp'],[0x74,'dpx'],[0x9C,'abs'],[0x9E,'absx'];
every($_->[0], store($_->[1], sub { 'GS-X @ ' }, $X8)) for [0x86,'dp'],[0x96,'dpy'],[0x8E,'abs'];
every($_->[0], store($_->[1], sub { 'GS-Y @ ' }, $X8)) for [0x84,'dp'],[0x94,'dpx'],[0x8C,'abs'];
sub ldr { my ($mode, $r) = @_; return sub { my $c = shift; my ($t, $n) = operand($mode, $c, $c->{x8}); return cyc($n).$t."DUP $r ! ".nz($c->{x8}) } }
every($_->[0], ldr($_->[1], 'GS-X')) for [0xA2,'imm'],[0xA6,'dp'],[0xB6,'dpy'],[0xAE,'abs'],[0xBE,'absy'];
every($_->[0], ldr($_->[1], 'GS-Y')) for [0xA0,'imm'],[0xA4,'dp'],[0xB4,'dpx'],[0xAC,'abs'],[0xBC,'absx'];
sub cpr { my ($mode, $r) = @_; return sub { my $c = shift; my ($t, $n) = operand($mode, $c, $c->{x8}); return cyc($n).$t."$r @ ".cmp_($c->{x8}) } }
every($_->[0], cpr($_->[1], 'GS-X')) for [0xE0,'imm'],[0xE4,'dp'],[0xEC,'abs'];
every($_->[0], cpr($_->[1], 'GS-Y')) for [0xC0,'imm'],[0xC4,'dp'],[0xCC,'abs'];
sub bit {
    my $mode = shift;
    return sub {
        my $c = shift; my ($t, $n) = operand($mode, $c, $c->{m8});
        my $sh = $c->{m8} ? '8 LSHIFT ' : ''; my $a = $c->{m8} ? 'GS-A @ 8 LSHIFT ' : 'GS-A @ ';
        return cyc($n).$t.geta($c->{m8}).'AND 0= 1 AND 1 XOR N.NZ @ 98304 AND 2* 65536 AND N.NZ @ 65536 AND OR OR N.NZ ! ' if $mode eq 'imm';
        return cyc($n).$t.$sh.'DUP 2* N.V ! DUP 32768 AND 2* SWAP '.$a.'AND 65535 AND OR N.NZ ! ';
    };
}
every($_->[0], bit($_->[1])) for [0x24,'dp'],[0x34,'dpx'],[0x2C,'abs'],[0x3C,'absx'],[0x89,'imm'];
sub rmwop { # ( v -- v' ) sets C; result masked, NZ set
    my ($op, $b8) = @_; my $sh = $b8 ? 8 : 16; my $m = (1<<$sh)-1;
    my %t = (ASL => "2* DUP $sh RSHIFT N.C ! $m AND ", ROL => "2* N.C @ OR DUP $sh RSHIFT N.C ! $m AND ",
        LSR => 'DUP 1 AND N.C ! 1 RSHIFT ', ROR => "N.C @ $sh LSHIFT OR DUP 1 AND N.C ! 1 RSHIFT ",
        INC => "1+ $m AND ", DEC => "1- $m AND ");
    return cold('RM', $t{$op}.'DUP '.nz($b8));
}
sub rmwA {
    my $op = shift;
    return sub {
        my $c = shift; my $s = $c->{m8} ? 'GS-A @ 65280 AND OR GS-A ! ' : 'GS-A ! ';
        return cyc(2).G(1,1).$IP1.geta($c->{m8}).rmwop($op, $c->{m8}).$s;
    };
}
sub rmw {
    my ($op, $mode) = @_;
    return sub {
        my $c = shift; my ($t, $n, $mask, $last) = ea($mode, $c, 1); my ($r, $k) = rd($c->{m8}, $mask, $last);
        my $text = cyc($n+2*$k+1).$t.'DUP '.$r;
        $text .= $op eq 'TSB' || $op eq 'TRB' ? tst($op, $c->{m8}) : rmwop($op, $c->{m8});
        $text .= G(0,1).'SWAP ';
        return $text.($c->{m8} ? WB() : WW($mask, 'WWH'));
    };
}
sub tst { # keeps N
    my ($op, $b8) = @_;
    return cold('TS', 'DUP '.geta($b8).'AND 0= 1+ N.NZ @ 98304 AND IF 65536 OR THEN N.NZ ! '.geta($b8).($op eq 'TSB' ? 'OR ' : 'INVERT AND '));
}
for ([0x00,'ASL',0x0A],[0x20,'ROL',0x2A],[0x40,'LSR',0x4A],[0x60,'ROR',0x6A],[0xC0,'DEC',0x3A],[0xE0,'INC',0x1A]) {
    my ($b, $op, $acc) = @$_;
    every($acc, rmwA($op));
    every($b+$_->[0], rmw($op, $_->[1])) for [6,'dp'],[0x16,'dpx'],[0x0E,'abs'],[0x1E,'absx'];
}
every($_->[0], rmw($_->[1], $_->[2])) for [0x04,'TSB','dp'],[0x0C,'TSB','abs'],[0x14,'TRB','dp'],[0x1C,'TRB','abs'];
sub branch {
    my $cond = shift;
    return sub {
        my $c = shift; my $tk;
        if ($c->{e}) {
            $tk = 'N.IP @ N.BASE @ - OVER N.IP @ + N.BASE @ - XOR 65280 AND IF '.G(0,2).cyc(2);
            $tk .= 'ELSE '.G(0,1).cyc(1).'THEN ';
        } else { $tk = G(0,1).cyc(1) }
        return cyc(2).G(2,0).$O8.$cond.'IF DUP 128 AND 2* - '.$tk.'N.IP @ + N-JUMP ELSE DROP THEN ';
    };
}
every($_->[0], branch($_->[1])) for [0x10,'N.NZ @ 98304 AND 0= '],[0x30,'N.NZ @ 98304 AND '],[0x50,'N.V @ 32768 AND 0= '],[0x70,'N.V @ 32768 AND '],
    [0x90,'N.C @ 0= '],[0xB0,'N.C @ '],[0xD0,'N.NZ @ 65535 AND '],[0xF0,'N.NZ @ 65535 AND 0= '];
for my $i (0..$#CF) { put(0x80, $i, cyc(3).G(2,1).$O8.'DUP 128 AND 2* - N.IP @ + N-JUMP ') unless $CF[$i]{e} }
every(0x82, sub { cyc(4).G(3,1).$O16.'DUP 32768 AND 2* - N.IP @ + N.BASE @ - 65535 AND N.BASE @ + N-JUMP ' });
every(0x4C, sub { cyc(3).G(3,0).$O16.'N.BASE @ + N-JUMP ' });
my $SETB = '16 RSHIFT GS-PBR ! 65535 AND N.IP ! 0 N.BASE ! 0 N.END ! ';
every(0x5C, sub { cyc(4).G(4,0).$O24.'DUP '.$SETB });
sub nat { my $f = shift; return sub { $_[0]{e} ? undef : $f->($_[0]) } }
# stack: S is decremented before the access here; the access uses the old S
sub pushb { return cold('ST', 'GS-S @ DUP 1- 65535 AND GS-S ! '.WB()) }
sub pushw { return cold('ST', 'GS-S @ DUP 2 - 65535 AND GS-S ! 1- 65535 AND '.WW(65535,'WWH')) } # high at S, low at S-1
sub pullb { return cold('ST', 'GS-S @ 1+ 65535 AND DUP GS-S ! '.RB()) }
sub pullw { return cold('ST', 'GS-S @ DUP 2 + 65535 AND GS-S ! 1+ 65535 AND '.RW(65535)) }
sub pushreg {
    my ($o, $val, $b8) = @_;
    every($o, nat(sub { my $c = shift; return cyc($b8->($c) ? 3 : 4).G(1,1).$IP1.$val.($b8->($c) ? pushb() : pushw()) }));
}
my $WORD = sub { 0 }; my $BYTE = sub { 1 };
every(0x48, nat(sub { my $c = shift; return cyc($c->{m8} ? 3 : 4).G(1,1).$IP1.geta($c->{m8}).($c->{m8} ? pushb() : pushw()) }));
pushreg(0xDA,'GS-X @ ',$X8); pushreg(0x5A,'GS-Y @ ',$X8); pushreg(0x0B,'GS-D @ ',$WORD); pushreg(0x8B,'GS-DBR @ ',$BYTE); pushreg(0x4B,'GS-PBR @ ',$BYTE);
pushreg(0x08,'N-P> GS-P @ ',$BYTE);
every(0x68, nat(sub { my $c = shift; return cyc($c->{m8} ? 4 : 5).G(1,2).$IP1.($c->{m8} ? pullb() : pullw()).seta($c->{m8}) }));
for ([0xFA,'GS-X'],[0x7A,'GS-Y']) {
    my ($o, $r) = @$_;
    every($o, nat(sub { my $c = shift; return cyc($c->{x8} ? 4 : 5).G(1,2).$IP1.($c->{x8} ? pullb() : pullw())."DUP $r ! ".nz($c->{x8}) }));
}
every(0x2B, nat(sub { cyc(5).G(1,2).$IP1.pullw().'DUP GS-D ! N.NZ ! ' }));
every(0xAB, nat(sub { cyc(4).G(1,2).$IP1.pullb().'DUP GS-DBR ! DUP 16 LSHIFT N.DBR ! 8 LSHIFT N.NZ ! ' }));
every(0xF4, nat(sub { cyc(5).G(3,0).$O16.pushw() }));
every(0x20, nat(sub { cyc(6).G(3,1).$O16.'N.IP @ N.BASE @ - 1- 65535 AND '.pushw().'N.BASE @ + N-JUMP ' }));
every(0x60, nat(sub { cyc(6).G(1,2).$IP1.pullw().G(0,1).'1+ 65535 AND N.BASE @ + N-JUMP ' }));
# JSL: op lo hi, push PBR, idle, bank, push PC. RTL.
every(0x22, nat(sub { cyc(8).G(3,0).$O24.'GS-PBR @ '.pushb().G(0,1).G(1,0).'N.IP @ N.BASE @ - 1- 65535 AND '.pushw().'DUP '.$SETB }));
every(0x6B, nat(sub { cyc(6).G(1,2).$IP1.'GS-S @ DUP 3 + 65535 AND GS-S ! 1+ 65535 AND '.RL().'DUP 65535 AND 1+ 65535 AND SWAP 16711680 AND OR DUP '.$SETB }));
# emulation mode: the stack stays in page 1, one byte at a time
my $E = 4;
sub pushe { return 'GS-S @ DUP 1- 255 AND 256 OR GS-S ! '.WB() }
sub pulle { return 'GS-S @ 1+ 255 AND 256 OR DUP GS-S ! '.RB() }
sub pushwe { return 'DUP 8 RSHIFT '.pushe().'255 AND '.pushe() }
sub pullwe { return pulle().pulle().'8 LSHIFT OR ' }
put(0x48,$E,cyc(3).G(1,1).$IP1.geta(1).pushe());
put(0xDA,$E,cyc(3).G(1,1).$IP1.'GS-X @ 255 AND '.pushe()); put(0x5A,$E,cyc(3).G(1,1).$IP1.'GS-Y @ 255 AND '.pushe());
put(0x08,$E,cyc(3).G(1,1).$IP1.'N-P> GS-P @ 48 OR '.pushe());
put(0x68,$E,cyc(4).G(1,2).$IP1.pulle().seta(1));
put(0xFA,$E,cyc(4).G(1,2).$IP1.pulle().'DUP GS-X ! '.nz(1)); put(0x7A,$E,cyc(4).G(1,2).$IP1.pulle().'DUP GS-Y ! '.nz(1));
put(0x20,$E,cyc(6).G(3,1).$O16.'N.IP @ N.BASE @ - 1- 65535 AND '.pushwe().'N.BASE @ + N-JUMP ');
put(0x60,$E,cyc(6).G(1,2).$IP1.pullwe().G(0,1).'1+ 65535 AND N.BASE @ + N-JUMP ');
every(0x28, sub { my $c = shift; return cyc(4).G(1,2).$IP1.($c->{e} ? pulle() : pullb()).'N-PLP ' });
every(0x78, sub { cyc(2).G(1,1).$IP1.'4 N-SEP ' }); every(0x58, sub { cyc(2).G(1,1).$IP1.'4 N-REP ' });
# rare in the measured load: leave them to the present core to save code space
every($_, sub { undef }) for 0x13,0x33,0x53,0x73,0xD3,0xF3;
put($_, $E, undef) for 0xDA,0x5A,0xFA,0x7A;
sub one { my ($o, $t, $n) = @_; $n //= 2; every($o, sub { my $c = shift; return cyc($n).G(1,$n-1).$IP1.$t->($c) }) }
one(0xEA, sub { '' }); one(0x18, sub { '0 N.C ! ' }); one(0x38, sub { '1 N.C ! ' }); one(0xB8, sub { '0 N.V ! ' });
sub xm { return $_[0]{x8} ? '255 AND ' : '65535 AND ' }
for ([0xE8,'GS-X','1+ '],[0xCA,'GS-X','1- '],[0xC8,'GS-Y','1+ '],[0x88,'GS-Y','1- ']) {
    my ($o, $r, $d) = @$_;
    one($o, sub { my $c = shift; return "$r @ $d".xm($c)."DUP $r ! ".nz($c->{x8}) });
}
for ([0xAA,'GS-A','GS-X'],[0xA8,'GS-A','GS-Y'],[0x9B,'GS-X','GS-Y'],[0xBB,'GS-Y','GS-X'],[0xBA,'GS-S','GS-X']) {
    my ($o, $s, $d) = @$_;
    one($o, sub { my $c = shift; return "$s @ ".xm($c)."DUP $d ! ".nz($c->{x8}) });
}
for ([0x8A,'GS-X'],[0x98,'GS-Y']) { my ($o, $s) = @$_; one($o, sub { my $c = shift; return "$s @ ".($c->{m8} ? '255 AND ' : '').seta($c->{m8}) }) }
one(0x5B, sub { 'GS-A @ DUP GS-D ! N.NZ ! ' }); one(0x7B, sub { 'GS-D @ DUP GS-A ! N.NZ ! ' }); one(0x3B, sub { 'GS-S @ DUP GS-A ! N.NZ ! ' });
every(0x1B, nat(sub { cyc(2).G(1,1).$IP1.'GS-A @ GS-S ! ' })); every(0x9A, nat(sub { cyc(2).G(1,1).$IP1.'GS-X @ GS-S ! ' }));
one(0xEB, sub { 'GS-A @ DUP 8 RSHIFT SWAP 255 AND 8 LSHIFT OR DUP GS-A ! 255 AND 8 LSHIFT N.NZ ! ' }, 3);
every(0xC2, sub { cyc(3).G(2,1).$O8.'N-REP ' }); every(0xE2, sub { cyc(3).G(2,1).$O8.'N-SEP ' });
sub block {
    my $d = shift;
    return sub {
        my $m = xm($_[0]);
        return cyc(7).G(3,0).$O16.'DUP 255 AND DUP GS-DBR ! 16 LSHIFT N.DBR ! 8 RSHIFT 16 LSHIFT GS-X @ OR '.RB().'N.DBR @ GS-Y @ OR '.WB()
            ."GS-X @ $d ${m}GS-X ! GS-Y @ $d ${m}GS-Y ! GS-A @ 1- 65535 AND DUP GS-A ! 65535 <> IF N.IP @ 3 - N-JUMP THEN ".G(0,2);
    };
}
every(0x54, block('1+')); every(0x44, block('1-'));

my @out = (': N-TABLE! ( xt table opcode -- ) SWAP 256 * + CELLS N.TABS + ! ;', ": N-FILL 1536 0 DO ['] OP-OLD N.TABS I CELLS + ! LOOP ; N-FILL");
push @out, ": $_\n " . ($SH{$_} =~ s/ THEN/ THEN\n/gr) . ';' for @SH;
for my $o (0..255) {
    my %seen;
    for my $i (0..4) {
        my $t = $T[$i][$o];
        next unless defined $t && length $t;
        if (!$seen{$t}) {
            $seen{$t} = sprintf 'N%02X%d', $o, $i;
            my @lines; my $line = '';
            for my $word (split ' ', $t) {
                if (length($line) + length($word) > 110) { push @lines, $line; $line = '' }
                $line .= "$word ";
            }
            push @out, ": $seen{$t} ( ip -- )\n " . join("\n ", @lines, $line) . ';';
        }
        push @out, "' $seen{$t} $i $o N-TABLE!";
    }
}

my ($path, $name) = ('src/cpu/fast.fs', 'gen-cpu-fast.sh');
open my $f, '<:raw', $path or die "$path: $!\n";
my $old = do { local $/; <$f> }; close $f;
my $crlf = $old =~ s/\r\n/\n/g;
my ($begin, $end) = ("\\ BEGIN generated by scripts/$name\n", "\\ END generated\n");
my ($a, $b) = (index($old, $begin), index($old, $end));
die "The BEGIN and END lines were not found in $path.\n" if $a < 0 || $b < $a;
$a += length $begin;
my $new = substr($old, 0, $a) . join("\n", map { s/\s+$//r } split /\n/, join("\n", @out), -1) . "\n" . substr($old, $b);
if ($check) { print $new eq $old ? "same\n" : "DIFFERENT\n"; exit($new ne $old) }
$new =~ s/\n/\r\n/g if $crlf;
open $f, '>:raw', $path or die "$path: $!\n";
print $f $new; close $f or die "$path: $!\n";
PERL

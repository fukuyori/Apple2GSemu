#!/usr/bin/env bash
# gen-mcu-fast.sh
# Generate the fast M740 words in src/mcu/fast.fs, between the BEGIN and END
# lines. The rest of that file is written by hand. Requires Perl.
#
# Usage:
#   ./scripts/gen-mcu-fast.sh [options]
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
my (%W, %SH, @SH, %B, @B);
sub op { my ($o, $t) = @_; die sprintf("%02X is there twice\n", $o) if exists $W{$o}; $W{$o} = $t }
sub fin { my ($n, $c) = @_; return "$n M.IP +! $c M.CY +! " }
sub wr { my ($n, $c, $after) = @_; $after //= ''; return "M-WR IF $after" . fin($n, $c) . 'ELSE M-BAIL THEN ' }
my @CY = (6,3,2,4,6,4,5,5); my @LEN = (2,2,2,3,2,2,3,3);
my $Z = '1+ C@ '; my $AB = '1+ M-W@ ';
my @AD = ($Z.'GS-MCU-X @ + M-ZW ', $Z, undef, $AB, $Z.'M-ZW GS-MCU-Y @ + 8191 AND ', $Z.'GS-MCU-X @ + 255 AND ',
    $AB.'GS-MCU-Y @ + 8191 AND ', $AB.'GS-MCU-X @ + 8191 AND ');
sub sh { my ($name, $t) = @_; push @SH, $name unless exists $SH{$name}; $SH{$name} = $t; return "$name " }
sub ad { my $m = shift; return $m == 1 || $m == 3 ? $AD[$m] : sh("M.EA$m", $AD[$m]) }
sub rd { my $m = shift; return $m == 2 ? $Z : ad($m).'M-RD ' }
my $A = 'GS-MCU-A ';
my $k = 0;
for my $name (qw(OR AND XOR ADC STA LDA CMP SBC)) {
    for my $m (0..7) {
        my $o = $k*32 + $m*4 + 1;
        if ($name eq 'STA') {
            op($o, ad($m).$A.'@ SWAP '.wr($LEN[$m], $CY[$m]+1)) if $m != 2;
            next;
        }
        my $t = rd($m);
        if ($name =~ /^(OR|AND|XOR)$/) { $t .= $A."\@ $name DUP M.NZ ! ".$A.'! ' }
        elsif ($name eq 'LDA') { $t .= 'DUP M.NZ ! '.$A.'! ' }
        elsif ($name eq 'CMP') { $t .= $A.'@ M-CMP ' }
        elsif ($name eq 'ADC') { $t .= 'M-ADC ' }
        else { $t .= '255 XOR M-ADC ' }
        op($o, $t.fin($LEN[$m], $CY[$m]));
    }
    $k++;
}
my %RM = (0 => '2* DUP 8 RSHIFT M.TC ! 255 AND ', 1 => '2* M.C @ OR DUP 8 RSHIFT M.TC ! 255 AND ',
    2 => 'DUP 1 AND M.TC ! 1 RSHIFT ', 3 => 'M.C @ 8 LSHIFT OR DUP 1 AND M.TC ! 1 RSHIFT ',
    6 => 'M.C @ M.TC ! 1- 255 AND ', 7 => 'M.C @ M.TC ! 1+ 255 AND ');
for my $k (sort keys %RM) {
    my $s = sh("M.RM$k", $RM{$k});
    for ([6,1,5], [14,3,6], [22,5,6], [30,7,7]) {
        my ($lo, $m, $c) = @$_;
        op($k*32+$lo, ad($m).'DUP M-RD '.$s.'DUP M.TV ! SWAP '.wr($LEN[$m], $c, 'M.TC @ M.C ! M.TV @ M.NZ ! '));
    }
    op($k*32+10, 'DROP '.$A.'@ '.$s.'M.TC @ M.C ! DUP M.NZ ! '.$A.'! '.fin(1,2)) if $k < 4;
}
my $MASK = 'DUP C@ 5 RSHIFT 1 SWAP LSHIFT ';
sub bits { my ($name, $t) = @_; push @B, $name; $B{$name} = $t }
bits('BA', 'DUP 1+ SWAP '.$MASK.'SWAP C@ 16 AND 0= >R '.$A.'@ AND 0<> R> = 4 M.CY +! M-BR ');
bits('BZ', 'DUP 2 + SWAP DUP 1+ C@ M-RD SWAP '.$MASK.'SWAP C@ 16 AND 0= >R AND 0<> R> = 5 M.CY +! M-BR ');
bits('SA', $MASK.'SWAP C@ 16 AND IF INVERT '.$A.'@ AND ELSE '.$A.'@ OR THEN '.$A.'! '.fin(1,2));
bits('SZ', 'DUP 1+ C@ M-RD SWAP DUP 1+ C@ SWAP '.$MASK.'SWAP C@ 16 AND >R ROT SWAP R> IF INVERT AND ELSE OR THEN SWAP '.wr(2,5));
sub br { my ($o, $cond) = @_; op($o, "1+ ${cond}2 M.CY +! M-BR ") }
my $N = 'M.NZ @ 384 AND '; my $ZZ = 'M.NZ @ 255 AND '; my $V = 'GS-MCU-P @ 64 AND ';
br(16, $N.'0= '); br(48, $N); br(80, $V.'0= '); br(112, $V); br(144, 'M.C @ 0= '); br(176, 'M.C @ ');
br(208, $ZZ); br(240, $ZZ.'0= '); br(128, 'TRUE ');
op(24, 'DROP 0 M.C ! '.fin(1,2)); op(56, 'DROP 1 M.C ! '.fin(1,2));
op(120, 'DROP GS-MCU-P @ 4 OR GS-MCU-P ! '.fin(1,2)); op(184, 'DROP GS-MCU-P @ 191 AND GS-MCU-P ! '.fin(1,2));
op(234, 'DROP '.fin(1,2));
sub reg { my ($o, $s, $d) = @_; op($o, "DROP GS-MCU-$s @ DUP M.NZ ! GS-MCU-$d ! ".fin(1,2)) }
sub inc { my ($o, $r, $x) = @_; op($o, "DROP GS-MCU-$r @ $x 255 AND DUP M.NZ ! GS-MCU-$r ! ".fin(1,2)) }
inc(26,'A','1-'); inc(58,'A','1+'); inc(136,'Y','1-'); inc(200,'Y','1+'); inc(202,'X','1-'); inc(232,'X','1+');
reg(138,'X','A'); reg(152,'Y','A'); reg(168,'A','Y'); reg(170,'A','X'); reg(186,'S','X');
op(154, 'DROP GS-MCU-X @ GS-MCU-S ! '.fin(1,2));
my $ZY = $Z.'GS-MCU-Y @ + 255 AND ';
for (['Y',160,$Z,2,2], ['Y',164,$Z.'M-RD ',2,3], ['Y',172,$AB.'M-RD ',3,4], ['Y',180,rd(5),2,4], ['Y',188,rd(7),3,5],
     ['X',162,$Z,2,2], ['X',166,$Z.'M-RD ',2,3], ['X',174,$AB.'M-RD ',3,4], ['X',182,$ZY.'M-RD ',2,4], ['X',190,rd(6),3,5]) {
    my ($r, $o, $t, $n, $c) = @$_;
    op($o, $t."DUP M.NZ ! GS-MCU-$r ! ".fin($n,$c));
}
for (['Y',192,$Z,2,2], ['Y',196,$Z.'M-RD ',2,3], ['Y',204,$AB.'M-RD ',3,4],
     ['X',224,$Z,2,2], ['X',228,$Z.'M-RD ',2,3], ['X',236,$AB.'M-RD ',3,4]) {
    my ($r, $o, $t, $n, $c) = @$_;
    op($o, $t."GS-MCU-$r @ M-CMP ".fin($n,$c));
}
for ([132,'Y',$Z,2,4], [134,'X',$Z,2,4], [140,'Y',$AB,3,5], [142,'X',$AB,3,5], [148,'Y',ad(5),2,5], [150,'X',$ZY,2,5]) {
    my ($o, $r, $t, $n, $c) = @$_;
    op($o, "GS-MCU-$r @ SWAP ".$t.wr($n,$c));
}
op(36, $Z.'M-RD M-BIT '.fin(2,3)); op(44, $AB.'M-RD M-BIT '.fin(3,4)); op(100, $Z.'M-RD M.NZ ! '.fin(2,3));
op(60, 'DUP 1+ C@ SWAP 2 + C@ '.wr(3,4));
op(68, $Z.'DUP M-RD 255 XOR DUP M.TV ! SWAP '.wr(2,5,'M.TV @ M.NZ ! '));
op(76, $AB.'3 M.CY +! M-JUMP '); op(178, $Z.'M-ZW 4 M.CY +! M-JUMP ');
op(32, 'M-S? IF DUP 2 + M-PUSHPC '.$AB.'6 M.CY +! M-JUMP ELSE DROP 0 M.MAX ! THEN ');
op(34, 'M-S? IF DUP 1+ M-PUSHPC '.$Z.'7936 OR 5 M.CY +! M-JUMP ELSE DROP 0 M.MAX ! THEN ');
op(96, 'DROP GS-MCU-S @ 94 < IF 2 GS-MCU-S +! GS-MCU-S @ GS-MCU-RAM + DUP 1- C@ SWAP C@ 8 LSHIFT OR 1+ 8191 AND 6 M.CY +! M-JUMP ELSE 0 M.MAX ! THEN ');
op(72, 'DROP GS-MCU-S @ 1 96 WITHIN IF '.$A.'@ GS-MCU-S @ M-WR DROP -1 GS-MCU-S +! '.fin(1,3).'ELSE 0 M.MAX ! THEN ');
op(104, 'DROP GS-MCU-S @ 95 < IF 1 GS-MCU-S +! GS-MCU-S @ GS-MCU-RAM + C@ DUP M.NZ ! '.$A.'! '.fin(1,4).'ELSE 0 M.MAX ! THEN ');

my @out;
push @out, ": $_ $SH{$_};" for @SH;
push @out, ": M.$_ ( ip -- ) $B{$_};" for @B;
for (my $o = 3; $o < 256; $o += 4) { push @out, sprintf("' M.%s%s %d M-TABLE!", $o & 8 ? 'S' : 'B', $o & 4 ? 'Z' : 'A', $o) }
push @out, sprintf(": M%02X ( ip -- ) %s;\n' M%02X %d M-TABLE!", $_, $W{$_}, $_, $_) for sort { $a <=> $b } keys %W;

my ($path, $name) = ('src/mcu/fast.fs', 'gen-mcu-fast.sh');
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

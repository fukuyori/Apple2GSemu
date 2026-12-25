# Generates the fast M740 words in src/mcu/fast.fs, between the BEGIN and END lines. The rest of that file
# is written by hand. Usage, from the repository root: python scripts/gen-mcu-fast.py [--check]
import sys
W={}
def op(o,t): assert o not in W,hex(o); W[o]=t
def end(n,c): return f'{n} M.IP +! {c} M.CY +! '
def wr(n,c,after=''): return f'M-WR IF {after}{end(n,c)}ELSE M-BAIL THEN '
CY=[6,3,2,4,6,4,5,5]; LEN=[2,2,2,3,2,2,3,3]
Z='1+ C@ '; AB='1+ M-W@ '
AD=[Z+'GS-MCU-X @ + M-ZW ',Z,None,AB,Z+'M-ZW GS-MCU-Y @ + 8191 AND ',Z+'GS-MCU-X @ + 255 AND ',AB+'GS-MCU-Y @ + 8191 AND ',AB+'GS-MCU-X @ + 8191 AND ']
SH={}
def sh(name,t): SH[name]=t; return name+' '
def ad(m): return AD[m] if m in(1,3) else sh(f'M.EA{m}',AD[m])
def rd(m): return Z if m==2 else ad(m)+'M-RD '
A='GS-MCU-A '
for k,name in enumerate(('OR','AND','XOR','ADC','STA','LDA','CMP','SBC')):
    for m in range(8):
        o=k*32+m*4+1
        if name=='STA':
            if m!=2: op(o,ad(m)+A+'@ SWAP '+wr(LEN[m],CY[m]+1))
            continue
        t=rd(m)
        if name in('OR','AND','XOR'): t+=A+f'@ {name} DUP M.NZ ! '+A+'! '
        elif name=='LDA': t+='DUP M.NZ ! '+A+'! '
        elif name=='CMP': t+=A+'@ M-CMP '
        elif name=='ADC': t+='M-ADC '
        else: t+='255 XOR M-ADC '
        op(o,t+end(LEN[m],CY[m]))
RM={0:'2* DUP 8 RSHIFT M.TC ! 255 AND ',1:'2* M.C @ OR DUP 8 RSHIFT M.TC ! 255 AND ',2:'DUP 1 AND M.TC ! 1 RSHIFT ',3:'M.C @ 8 LSHIFT OR DUP 1 AND M.TC ! 1 RSHIFT ',6:'M.C @ M.TC ! 1- 255 AND ',7:'M.C @ M.TC ! 1+ 255 AND '}
for k,t in RM.items():
    s=sh(f'M.RM{k}',t)
    for lo,m,c in((6,1,5),(14,3,6),(22,5,6),(30,7,7)):
        op(k*32+lo,ad(m)+'DUP M-RD '+s+'DUP M.TV ! SWAP '+wr(LEN[m],c,'M.TC @ M.C ! M.TV @ M.NZ ! '))
    if k<4: op(k*32+10,'DROP '+A+'@ '+s+'M.TC @ M.C ! DUP M.NZ ! '+A+'! '+end(1,2))
MASK='DUP C@ 5 RSHIFT 1 SWAP LSHIFT '
B={}
B['BA']=('DUP 1+ SWAP '+MASK+'SWAP C@ 16 AND 0= >R '+A+'@ AND 0<> R> = 4 M.CY +! M-BR ')
B['BZ']=('DUP 2 + SWAP DUP 1+ C@ M-RD SWAP '+MASK+'SWAP C@ 16 AND 0= >R AND 0<> R> = 5 M.CY +! M-BR ')
B['SA']=(MASK+'SWAP C@ 16 AND IF INVERT '+A+'@ AND ELSE '+A+'@ OR THEN '+A+'! '+end(1,2))
B['SZ']=('DUP 1+ C@ M-RD SWAP DUP 1+ C@ SWAP '+MASK+'SWAP C@ 16 AND >R ROT SWAP R> IF INVERT AND ELSE OR THEN SWAP '+wr(2,5))
BIT={}
for o in range(3,256,4): BIT[o]=('S' if o&8 else 'B')+('Z' if o&4 else 'A')
def br(o,cond): op(o,f'1+ {cond}2 M.CY +! M-BR ')
N='M.NZ @ 384 AND '; ZZ='M.NZ @ 255 AND '; V='GS-MCU-P @ 64 AND '
br(16,N+'0= '); br(48,N); br(80,V+'0= '); br(112,V); br(144,'M.C @ 0= '); br(176,'M.C @ '); br(208,ZZ); br(240,ZZ+'0= '); br(128,'TRUE ')
op(24,'DROP 0 M.C ! '+end(1,2)); op(56,'DROP 1 M.C ! '+end(1,2)); op(120,'DROP GS-MCU-P @ 4 OR GS-MCU-P ! '+end(1,2)); op(184,'DROP GS-MCU-P @ 191 AND GS-MCU-P ! '+end(1,2)); op(234,'DROP '+end(1,2))
def reg(o,s,d): op(o,f'DROP GS-MCU-{s} @ DUP M.NZ ! GS-MCU-{d} ! '+end(1,2))
def inc(o,r,x): op(o,f'DROP GS-MCU-{r} @ {x} 255 AND DUP M.NZ ! GS-MCU-{r} ! '+end(1,2))
inc(26,'A','1-'); inc(58,'A','1+'); inc(136,'Y','1-'); inc(200,'Y','1+'); inc(202,'X','1-'); inc(232,'X','1+')
reg(138,'X','A'); reg(152,'Y','A'); reg(168,'A','Y'); reg(170,'A','X'); reg(186,'S','X'); op(154,'DROP GS-MCU-X @ GS-MCU-S ! '+end(1,2))
def ld(o,r,t,n,c): op(o,t+f'DUP M.NZ ! GS-MCU-{r} ! '+end(n,c))
ZY=Z+'GS-MCU-Y @ + 255 AND '
for r,L in(('Y',((160,Z,2,2),(164,Z+'M-RD ',2,3),(172,AB+'M-RD ',3,4),(180,rd(5),2,4),(188,rd(7),3,5))),('X',((162,Z,2,2),(166,Z+'M-RD ',2,3),(174,AB+'M-RD ',3,4),(182,ZY+'M-RD ',2,4),(190,rd(6),3,5)))):
    for o,t,n,c in L: ld(o,r,t,n,c)
for r,L in(('Y',((192,Z,2,2),(196,Z+'M-RD ',2,3),(204,AB+'M-RD ',3,4))),('X',((224,Z,2,2),(228,Z+'M-RD ',2,3),(236,AB+'M-RD ',3,4)))):
    for o,t,n,c in L: op(o,t+f'GS-MCU-{r} @ M-CMP '+end(n,c))
for o,r,t,n,c in((132,'Y',Z,2,4),(134,'X',Z,2,4),(140,'Y',AB,3,5),(142,'X',AB,3,5),(148,'Y',ad(5),2,5),(150,'X',ZY,2,5)): op(o,f'GS-MCU-{r} @ SWAP '+t+wr(n,c))
op(36,Z+'M-RD M-BIT '+end(2,3)); op(44,AB+'M-RD M-BIT '+end(3,4)); op(100,Z+'M-RD M.NZ ! '+end(2,3))
op(60,'DUP 1+ C@ SWAP 2 + C@ '+wr(3,4))
op(68,Z+'DUP M-RD 255 XOR DUP M.TV ! SWAP '+wr(2,5,'M.TV @ M.NZ ! '))
op(76,AB+'3 M.CY +! M-JUMP '); op(178,Z+'M-ZW 4 M.CY +! M-JUMP ')
op(32,'M-S? IF DUP 2 + M-PUSHPC '+AB+'6 M.CY +! M-JUMP ELSE DROP 0 M.MAX ! THEN ')
op(34,'M-S? IF DUP 1+ M-PUSHPC '+Z+'7936 OR 5 M.CY +! M-JUMP ELSE DROP 0 M.MAX ! THEN ')
op(96,'DROP GS-MCU-S @ 94 < IF 2 GS-MCU-S +! GS-MCU-S @ GS-MCU-RAM + DUP 1- C@ SWAP C@ 8 LSHIFT OR 1+ 8191 AND 6 M.CY +! M-JUMP ELSE 0 M.MAX ! THEN ')
op(72,'DROP GS-MCU-S @ 1 96 WITHIN IF '+A+'@ GS-MCU-S @ M-WR DROP -1 GS-MCU-S +! '+end(1,3)+'ELSE 0 M.MAX ! THEN ')
op(104,'DROP GS-MCU-S @ 95 < IF 1 GS-MCU-S +! GS-MCU-S @ GS-MCU-RAM + C@ DUP M.NZ ! '+A+'! '+end(1,4)+'ELSE 0 M.MAX ! THEN ')
out=[]
for n,t in SH.items(): out.append(f': {n} {t};')
for n,t in B.items(): out.append(f": M.{n} ( ip -- ) {t};")
for o,k in BIT.items(): out.append(f"' M.{k} {o} M-TABLE!")
for o,t in sorted(W.items()): out.append(f': M{o:02X} ( ip -- ) {t};\n\' M{o:02X} {o} M-TABLE!')
path,name='src/mcu/fast.fs','gen-mcu-fast.py'
old=open(path,encoding='utf-8',newline='').read(); crlf='\r\n' in old; old=old.replace('\r\n','\n')
begin,end='\\ BEGIN generated by scripts/'+name+'\n','\\ END generated\n'
a=old.index(begin)+len(begin); b=old.index(end); new=old[:a]+'\n'.join(l.rstrip() for l in '\n'.join(out).split('\n'))+'\n'+old[b:]
if '--check' in sys.argv:
    print('same' if new==old else 'DIFFERENT'); sys.exit(new!=old)
open(path,'w',encoding='utf-8',newline='').write(new.replace('\n','\r\n') if crlf else new)

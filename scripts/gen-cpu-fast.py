# Generates the opcode words in src/cpu/fast.fs, between the BEGIN and END lines. The rest of that file is
# written by hand. Usage, from the repository root: python scripts/gen-cpu-fast.py [--check]
# One Forth word for each opcode and register width. HOT lists table * 256 + opcode of the forms that
# made up 90% of the opcodes run from power-on to the Finder; the others share more code, to save space.
import sys
SH={}
class Cfg:
    def __init__(s,m8,x8,e): s.m8,s.x8,s.e=m8,x8,e
CF=[Cfg(0,0,0),Cfg(0,1,0),Cfg(1,0,0),Cfg(1,1,0),Cfg(1,1,1)]
HOT=[10, 16, 24, 32, 34, 38, 41, 48, 56, 58, 68, 72, 74, 84, 90, 96, 101, 104, 105, 107, 122, 128, 133, 134, 136,
 138, 141, 143, 144, 151, 156, 160, 163, 165, 168, 169, 170, 171, 173, 175, 176, 183, 189, 196, 197, 198, 200,
 201, 202, 208, 226, 229, 240, 244, 389, 416, 439, 618, 655, 685, 688, 695, 714, 720, 744, 745, 752, 777, 800,
 809, 816, 840, 842, 864, 896, 909, 941, 962, 966, 970, 976, 992, 1001, 1002, 1008, 1032, 1048, 1056, 1064,
 1096, 1100, 1120, 1128, 1129, 1151, 1162, 1171, 1183, 1186, 1194, 1199, 1200, 1210, 1215, 1224, 1232, 1248,
 1256, 1259]
SMALL=COMPACT=True; COLD=False; NAMES={}
HOTSET=set((k%256,k//256) for k in HOT)
def cold(kind,text):
    if not COLD or len(text.split())<4: return text
    if text not in NAMES: NAMES[text]=f'{kind}.{len(NAMES)}'
    SH.setdefault(NAMES[text],text); return NAMES[text]+' '
def G(f,m):
    if f+m==0: return ''
    if COMPACT:
        SH[f'G{f}{m}-']=G_(f,m); return f'G{f}{m}- '
    return G_(f,m)
def G_(f,m):
    k=f+m
    a='' if k==1 else f'{5*(k-1)} + '
    return f'GS-TICKS @ DUP {a}N.H @ < IF {5*k} + GS-TICKS ! ELSE DROP {f} {m} SLOWG THEN '
def cyc(n): return f'{n} GS-CYCLES +! '
O8='DUP 2 + N.IP ! 1+ C@ '; O16='DUP 3 + N.IP ! 1+ @ 65535 AND '; O24='DUP 4 + N.IP ! 1+ @ 16777215 AND '
IP1='1+ N.IP ! '
IDLE1=G(0,1)+cyc(1)
INL=False
def shared(name,text):
    if INL: return text
    SH[name]=text; return name+' '
def RB(last=True): return shared('RB-'+('L' if last else 'P'),RB_(last))
def RW(mask,last=True): return shared('RW-'+('L' if last else 'P')+('0' if mask==65535 else ''),RW_(mask,last))
def RL(): return shared('RL-0',RL_())
def WB(): return shared('WB-',WB_())
def WW(mask,slow='WWS'): return shared(slow+('0' if mask==65535 else '')+'-',WW_(mask,slow))
def RB_(last=True):
    return ('DUP 8 RSHIFT CELLS N.RP + @ DUP IF GS-TICKS @ DUP N.H @ < IF 5 + GS-TICKS ! + C@ ELSE 2DROP RBS THEN '
            'ELSE DROP '+('N-OPLAST ' if last else '')+'BUS-R THEN ')
def RW_(mask,last=True):
    s=('N-OPLAST ' if last else '')+f'{mask} RWS '
    return ('DUP 255 AND 255 < IF DUP 8 RSHIFT CELLS N.RP + @ DUP IF GS-TICKS @ DUP 5 + N.H @ < IF 10 + GS-TICKS ! + @ 65535 AND '
            f'ELSE 2DROP {mask} RWS THEN ELSE DROP {s}THEN ELSE {s}THEN ')
def RL_():
    return ('DUP 255 AND 254 < IF DUP 8 RSHIFT CELLS N.RP + @ DUP IF GS-TICKS @ DUP 10 + N.H @ < IF 15 + GS-TICKS ! + @ 16777215 AND '
            'ELSE 2DROP RLS THEN ELSE DROP N-OPLAST RLS THEN ELSE N-OPLAST RLS THEN ')
def WB_(): # ( b a -- )
    return 'DUP 8 RSHIFT CELLS N.WP + @ DUP IF GS-TICKS @ DUP N.H @ < IF 5 + GS-TICKS ! + C! ELSE 2DROP WBS THEN ELSE DROP BUS-W THEN '
def WW_(mask,slow='WWS'):
    return ('DUP 255 AND 255 < IF DUP 8 RSHIFT CELLS N.WP + @ DUP IF GS-TICKS @ DUP 5 + N.H @ < IF 10 + GS-TICKS ! + OVER 8 RSHIFT OVER 1+ C! C! '
            f'ELSE 2DROP {mask} {slow} THEN ELSE DROP {mask} {slow} THEN ELSE {mask} {slow} THEN ')
def DPADD(): return 'GS-D @ DUP 255 AND IF '+IDLE1+'THEN + 65535 AND '
# address modes: text ( ip -- a ), cycles, mask for the next byte, last-byte-from-operand
def ea(mode,c,store=False):
    t,n,m,l=ea_(mode,c,store); return cold('EA',t),n,m,l
def ea_(mode,c,store=False):
    M24,M16=16777215,65535
    if mode=='dp': return G(2,0)+O8+DPADD(),2,M16,True
    if mode in('dpx','dpy'):
        r='GS-X @ ' if mode=='dpx' else 'GS-Y @ '
        if c.e: return G(2,1)+O8+r+'+ GS-D @ 255 AND IF '+DPADD()+'ELSE 255 AND GS-D @ + 65535 AND THEN ',3,M16,True
        return G(2,1)+O8+r+'+ '+DPADD(),3,M16,True
    if mode=='abs': return G(3,0)+O16+'N.DBR @ OR ',3,M24,True
    if mode in('absx','absy'):
        r='GS-X @ ' if mode=='absx' else 'GS-Y @ '
        if store or not c.x8: return G(3,1)+O16+'N.DBR @ OR '+r+'+ 16777215 AND ',4,M24,True
        return G(3,0)+O16+'N.DBR @ OR DUP '+r+'+ 16777215 AND SWAP OVER XOR 65280 AND IF '+IDLE1+'THEN ',3,M24,True
    if mode=='long': return G(4,0)+O24,4,M24,True
    if mode=='longx': return G(4,0)+O24+'GS-X @ + 16777215 AND ',4,M24,True
    if mode=='sr': return G(2,1)+O8+'GS-S @ + 65535 AND ',3,M16,True
    LD='DUP 8 RSHIFT GS-BUS-LAST-DATA ! '
    if mode=='sriy': return G(2,1)+O8+'GS-S @ + 65535 AND '+RW(65535)+LD+'N.DBR @ OR GS-Y @ + 16777215 AND '+G(0,1),6,M24,False
    ptr=RW(65535) if not c.e else 'GS-D @ 255 AND IF '+RW(65535)+'ELSE RWE THEN '
    if mode=='idp': return ea('dp',c)[0]+ptr+LD+'N.DBR @ OR ',4,M24,False
    if mode=='idpx': return ea('dpx',c)[0]+ptr+LD+'N.DBR @ OR ',5,M24,False
    if mode=='idpy':
        b=ea('dp',c)[0]+ptr+LD+'N.DBR @ OR '
        if store or not c.x8: return b+'GS-Y @ + 16777215 AND '+G(0,1),5,M24,False
        return b+'DUP GS-Y @ + 16777215 AND SWAP OVER XOR 65280 AND IF '+IDLE1+'THEN ',4,M24,False
    LL='DUP 16 RSHIFT GS-BUS-LAST-DATA ! '
    if mode=='ildp': return ea('dp',c)[0]+RL()+LL,5,M24,False
    if mode=='ildpy': return ea('dp',c)[0]+RL()+LL+'GS-Y @ + 16777215 AND ',5,M24,False
    raise Exception(mode)
def rd(b8,mask,last): return (RB(last),1) if b8 else (RW(mask,last),2)
def operand(mode,c,b8):
    t,n=operand_(mode,c,b8); return cold('OR',t),n
def operand_(mode,c,b8): # ( ip -- v ), cycles
    if mode=='imm': return (G(2,0)+O8,2) if b8 else (G(3,0)+O16,3)
    t,n,mask,last=ea(mode,c); r,k=rd(b8,mask,last); return t+r,n+k
def nz(b8): return '8 LSHIFT N.NZ ! ' if b8 else 'N.NZ ! '
def seta(b8): # ( v -- ) masked value
    return 'DUP 8 LSHIFT N.NZ ! GS-A @ 65280 AND OR GS-A ! ' if b8 else 'DUP N.NZ ! GS-A ! '
def geta(b8): return 'GS-A @ 255 AND ' if b8 else 'GS-A @ '
def adc(b8):
    sh=8 if b8 else 16
    v='8 LSHIFT ' if b8 else ''
    return (geta(b8)+f'2DUP + N.C @ + DUP N.T ! XOR SWAP N.T @ XOR AND {v}N.V ! N.T @ DUP {sh} RSHIFT N.C ! {(1<<sh)-1} AND '+seta(b8))
def alu(op,b8): return cold('AL',alu_(op,b8))
def alu_(op,b8):
    m=255 if b8 else 65535
    if op=='LDA': return seta(b8)
    if op in('ORA','AND','EOR'): return geta(b8)+{'ORA':'OR ','AND':'AND ','EOR':'XOR '}[op]+seta(b8)
    if op=='ADC': return adc(b8)
    if op=='SBC': return f'{m} XOR '+adc(b8)
    if op=='CMP': return geta(b8)+cmp(b8)
def cmp(b8):
    m=255 if b8 else 65535
    return cold('CM',cmp_(b8,m))
def cmp_(b8,m):
    return f'SWAP - DUP 0< 1+ N.C ! {m} AND '+nz(b8)
T=[[None]*256 for _ in CF]
def put(o,i,t): T[i][o]=t
def every(o,f):
    global COLD
    COLD=False; hot={}
    for i,c in enumerate(CF):
        t=f(c)
        if t is None: put(o,i,None)
        else: hot.setdefault(t,[]).append(i)
    for t,L in hot.items():
        if SMALL and not any((o,i) in HOTSET for i in L):
            COLD=True; SHK=dict(SH)
            t=f(CF[L[0]]); COLD=False
        for i in L: put(o,i,t)
MODES={0x01:'idpx',0x03:'sr',0x05:'dp',0x07:'ildp',0x09:'imm',0x0D:'abs',0x0F:'long',0x11:'idpy',0x12:'idp',0x13:'sriy',0x15:'dpx',0x17:'ildpy',0x19:'absy',0x1D:'absx',0x1F:'longx'}
for base,op in((0,'ORA'),(0x20,'AND'),(0x40,'EOR'),(0x60,'ADC'),(0xA0,'LDA'),(0xC0,'CMP'),(0xE0,'SBC')):
    for lo,mode in MODES.items():
        def f(c):
            t,n=operand(mode,c,c.m8); return cyc(n)+t+alu(op,c.m8)
        every(base+lo,f)
def store(mode,val,b8of):
    def f(c):
        b8=b8of(c); t,n,mask,_=ea(mode,c,True)
        v=val(b8)+'SWAP ' if val(b8)!='0 ' else '0 SWAP '
        return cyc(n+(1 if b8 else 2))+t+v+(WB() if b8 else WW(mask))
    return f
M8=lambda c:c.m8
X8=lambda c:c.x8
for lo,mode in MODES.items():
    if mode!='imm': every(0x80+lo,store(mode,geta,M8))
for o,mode in((0x64,'dp'),(0x74,'dpx'),(0x9C,'abs'),(0x9E,'absx')): every(o,store(mode,lambda b:'0 ',M8))
for o,mode in((0x86,'dp'),(0x96,'dpy'),(0x8E,'abs')): every(o,store(mode,lambda b:'GS-X @ ',X8))
for o,mode in((0x84,'dp'),(0x94,'dpx'),(0x8C,'abs')): every(o,store(mode,lambda b:'GS-Y @ ',X8))
def ldr(mode,r):
    def f(c):
        t,n=operand(mode,c,c.x8); return cyc(n)+t+f'DUP {r} ! '+nz(c.x8)
    return f
for o,m in((0xA2,'imm'),(0xA6,'dp'),(0xB6,'dpy'),(0xAE,'abs'),(0xBE,'absy')): every(o,ldr(m,'GS-X'))
for o,m in((0xA0,'imm'),(0xA4,'dp'),(0xB4,'dpx'),(0xAC,'abs'),(0xBC,'absx')): every(o,ldr(m,'GS-Y'))
def cpr(mode,r):
    def f(c):
        t,n=operand(mode,c,c.x8); return cyc(n)+t+f'{r} @ '+cmp(c.x8)
    return f
for o,m in((0xE0,'imm'),(0xE4,'dp'),(0xEC,'abs')): every(o,cpr(m,'GS-X'))
for o,m in((0xC0,'imm'),(0xC4,'dp'),(0xCC,'abs')): every(o,cpr(m,'GS-Y'))
def bit(mode):
    def f(c):
        t,n=operand(mode,c,c.m8); sh='8 LSHIFT ' if c.m8 else ''; a='GS-A @ 8 LSHIFT ' if c.m8 else 'GS-A @ '
        if mode=='imm': return cyc(n)+t+geta(c.m8)+'AND 0= 1 AND 1 XOR N.NZ @ 98304 AND 2* 65536 AND N.NZ @ 65536 AND OR OR N.NZ ! '
        return cyc(n)+t+sh+'DUP 2* N.V ! DUP 32768 AND 2* SWAP '+a+'AND 65535 AND OR N.NZ ! '
    return f
for o,m in((0x24,'dp'),(0x34,'dpx'),(0x2C,'abs'),(0x3C,'absx'),(0x89,'imm')): every(o,bit(m))
def rmwop(op,b8): return cold('RM',rmwop_(op,b8))
def rmwop_(op,b8): # ( v -- v' ) sets C; result masked, NZ set
    sh=8 if b8 else 16; m=(1<<sh)-1
    t={'ASL':f'2* DUP {sh} RSHIFT N.C ! {m} AND ','ROL':f'2* N.C @ OR DUP {sh} RSHIFT N.C ! {m} AND ',
       'LSR':'DUP 1 AND N.C ! 1 RSHIFT ','ROR':f'N.C @ {sh} LSHIFT OR DUP 1 AND N.C ! 1 RSHIFT ',
       'INC':f'1+ {m} AND ','DEC':f'1- {m} AND '}[op]
    return t+'DUP '+nz(b8)
def rmwA(op):
    def f(c):
        s='GS-A @ 65280 AND OR GS-A ! ' if c.m8 else 'GS-A ! '
        return cyc(2)+G(1,1)+IP1+geta(c.m8)+rmwop(op,c.m8)+s
    return f
def rmw(op,mode):
    def f(c):
        t,n,mask,last=ea(mode,c,True); r,k=rd(c.m8,mask,last)
        return cyc(n+2*k+1)+t+'DUP '+r+(rmwop(op,c.m8) if op not in('TSB','TRB') else tst(op,c.m8))+G(0,1)+'SWAP '+(WB() if c.m8 else WW(mask,'WWH'))
    return f
def tst(op,b8): return cold('TS',tst_(op,b8))
def tst_(op,b8): # keeps N
    z='DUP '+geta(b8)+'AND 0= 1+ N.NZ @ 98304 AND IF 65536 OR THEN N.NZ ! '
    return z+(geta(b8)+'OR ' if op=='TSB' else geta(b8)+'INVERT AND ')
for b,op,a in((0x00,'ASL',0x0A),(0x20,'ROL',0x2A),(0x40,'LSR',0x4A),(0x60,'ROR',0x6A),(0xC0,'DEC',0x3A),(0xE0,'INC',0x1A)):
    every(a,rmwA(op))
    for lo,m in((6,'dp'),(0x16,'dpx'),(0x0E,'abs'),(0x1E,'absx')): every(b+lo,rmw(op,m))
for o,op,m in((0x04,'TSB','dp'),(0x0C,'TSB','abs'),(0x14,'TRB','dp'),(0x1C,'TRB','abs')): every(o,rmw(op,m))
def branch(cond):
    def f(c):
        if c.e: tk='N.IP @ N.BASE @ - OVER N.IP @ + N.BASE @ - XOR 65280 AND IF '+G(0,2)+cyc(2)+'ELSE '+G(0,1)+cyc(1)+'THEN '
        else: tk=G(0,1)+cyc(1)
        return cyc(2)+G(2,0)+O8+cond+'IF DUP 128 AND 2* - '+tk+'N.IP @ + N-JUMP ELSE DROP THEN '
    return f
for o,cd in((0x10,'N.NZ @ 98304 AND 0= '),(0x30,'N.NZ @ 98304 AND '),(0x50,'N.V @ 32768 AND 0= '),(0x70,'N.V @ 32768 AND '),
            (0x90,'N.C @ 0= '),(0xB0,'N.C @ '),(0xD0,'N.NZ @ 65535 AND '),(0xF0,'N.NZ @ 65535 AND 0= ')): every(o,branch(cd))
for i,c in enumerate(CF):
    if not c.e: put(0x80,i,cyc(3)+G(2,1)+O8+'DUP 128 AND 2* - N.IP @ + N-JUMP ')
every(0x82,lambda c:cyc(4)+G(3,1)+O16+'DUP 32768 AND 2* - N.IP @ + N.BASE @ - 65535 AND N.BASE @ + N-JUMP ')
every(0x4C,lambda c:cyc(3)+G(3,0)+O16+'N.BASE @ + N-JUMP ')
SETB='16 RSHIFT GS-PBR ! 65535 AND N.IP ! 0 N.BASE ! 0 N.END ! '
every(0x5C,lambda c:cyc(4)+G(4,0)+O24+'DUP '+SETB)
nat=lambda f:(lambda c:None if c.e else f(c))
# stack: S is decremented before the access here; the access uses the old S
def pushb(): return cold('ST',pushb_())
def pushb_(): return 'GS-S @ DUP 1- 65535 AND GS-S ! '+WB()
def pushw(): return cold('ST',pushw_())
def pushw_(): # high at S, low at S-1
    return 'GS-S @ DUP 2 - 65535 AND GS-S ! 1- 65535 AND '+WW(65535,'WWH')
def pullb(): return cold('ST',pullb_())
def pullb_(): return 'GS-S @ 1+ 65535 AND DUP GS-S ! '+RB()
def pullw(): return cold('ST',pullw_())
def pullw_(): return 'GS-S @ DUP 2 + 65535 AND GS-S ! 1+ 65535 AND '+RW(65535)
def push(o,val,b8):
    every(o,nat(lambda c:cyc(3 if b8(c) else 4)+G(1,1)+IP1+val+(pushb() if b8(c) else pushw())))
W=lambda c:0
B=lambda c:1
every(0x48,nat(lambda c:cyc(3 if c.m8 else 4)+G(1,1)+IP1+geta(c.m8)+(pushb() if c.m8 else pushw())))
push(0xDA,'GS-X @ ',X8); push(0x5A,'GS-Y @ ',X8); push(0x0B,'GS-D @ ',W); push(0x8B,'GS-DBR @ ',B); push(0x4B,'GS-PBR @ ',B)
push(0x08,'N-P> GS-P @ ',B)
every(0x68,nat(lambda c:cyc(4 if c.m8 else 5)+G(1,2)+IP1+(pullb() if c.m8 else pullw())+seta(c.m8)))
for o,r in((0xFA,'GS-X'),(0x7A,'GS-Y')):
    every(o,nat(lambda c:cyc(4 if c.x8 else 5)+G(1,2)+IP1+(pullb() if c.x8 else pullw())+f'DUP {r} ! '+nz(c.x8)))
every(0x2B,nat(lambda c:cyc(5)+G(1,2)+IP1+pullw()+'DUP GS-D ! N.NZ ! '))
every(0xAB,nat(lambda c:cyc(4)+G(1,2)+IP1+pullb()+'DUP GS-DBR ! DUP 16 LSHIFT N.DBR ! 8 LSHIFT N.NZ ! '))
every(0xF4,nat(lambda c:cyc(5)+G(3,0)+O16+pushw()))
every(0x20,nat(lambda c:cyc(6)+G(3,1)+O16+'N.IP @ N.BASE @ - 1- 65535 AND '+pushw()+'N.BASE @ + N-JUMP '))
every(0x60,nat(lambda c:cyc(6)+G(1,2)+IP1+pullw()+G(0,1)+'1+ 65535 AND N.BASE @ + N-JUMP '))
# JSL: op lo hi, push PBR, idle, bank, push PC. RTL.
every(0x22,nat(lambda c:cyc(8)+G(3,0)+O24+'GS-PBR @ '+pushb()+G(0,1)+G(1,0)+'N.IP @ N.BASE @ - 1- 65535 AND '+pushw()+'DUP '+SETB))
every(0x6B,nat(lambda c:cyc(6)+G(1,2)+IP1+'GS-S @ DUP 3 + 65535 AND GS-S ! 1+ 65535 AND '+RL()+'DUP 65535 AND 1+ 65535 AND SWAP 16711680 AND OR DUP '+SETB))
# emulation mode: the stack stays in page 1, one byte at a time
E=CF.index(next(c for c in CF if c.e))
def pushe(): return 'GS-S @ DUP 1- 255 AND 256 OR GS-S ! '+WB()
def pulle(): return 'GS-S @ 1+ 255 AND 256 OR DUP GS-S ! '+RB()
ce=CF[E]
def pushwe(): return 'DUP 8 RSHIFT '+pushe()+'255 AND '+pushe()
def pullwe(): return pulle()+pulle()+'8 LSHIFT OR '
put(0x48,E,cyc(3)+G(1,1)+IP1+geta(True)+pushe())
put(0xDA,E,cyc(3)+G(1,1)+IP1+'GS-X @ 255 AND '+pushe()); put(0x5A,E,cyc(3)+G(1,1)+IP1+'GS-Y @ 255 AND '+pushe())
put(0x08,E,cyc(3)+G(1,1)+IP1+'N-P> GS-P @ 48 OR '+pushe())
put(0x68,E,cyc(4)+G(1,2)+IP1+pulle()+seta(True))
put(0xFA,E,cyc(4)+G(1,2)+IP1+pulle()+'DUP GS-X ! '+nz(True)); put(0x7A,E,cyc(4)+G(1,2)+IP1+pulle()+'DUP GS-Y ! '+nz(True))
put(0x20,E,cyc(6)+G(3,1)+O16+'N.IP @ N.BASE @ - 1- 65535 AND '+pushwe()+'N.BASE @ + N-JUMP ')
put(0x60,E,cyc(6)+G(1,2)+IP1+pullwe()+G(0,1)+'1+ 65535 AND N.BASE @ + N-JUMP ')
every(0x28,lambda c:cyc(4)+G(1,2)+IP1+(pulle() if c.e else pullb())+'N-PLP ')
every(0x78,lambda c:cyc(2)+G(1,1)+IP1+'4 N-SEP '); every(0x58,lambda c:cyc(2)+G(1,1)+IP1+'4 N-REP ')
# rare in the measured load: leave them to the present core to save code space
for o in(0x13,0x33,0x53,0x73,0xD3,0xF3): every(o,lambda c:None)
for o in(0xDA,0x5A,0xFA,0x7A): put(o,E,None)
def one(o,t,n=2): every(o,lambda c:cyc(n)+G(1,n-1)+IP1+t(c))
one(0xEA,lambda c:''); one(0x18,lambda c:'0 N.C ! '); one(0x38,lambda c:'1 N.C ! '); one(0xB8,lambda c:'0 N.V ! ')
xm=lambda c:'255 AND ' if c.x8 else '65535 AND '
for o,r,d in((0xE8,'GS-X','1+ '),(0xCA,'GS-X','1- '),(0xC8,'GS-Y','1+ '),(0x88,'GS-Y','1- ')):
    one(o,lambda c:f'{r} @ {d}'+xm(c)+f'DUP {r} ! '+nz(c.x8))
for o,s,d in((0xAA,'GS-A','GS-X'),(0xA8,'GS-A','GS-Y'),(0x9B,'GS-X','GS-Y'),(0xBB,'GS-Y','GS-X'),(0xBA,'GS-S','GS-X')):
    one(o,lambda c:f'{s} @ '+xm(c)+f'DUP {d} ! '+nz(c.x8))
for o,s in((0x8A,'GS-X'),(0x98,'GS-Y')): one(o,lambda c:f'{s} @ '+('255 AND ' if c.m8 else '')+seta(c.m8))
one(0x5B,lambda c:'GS-A @ DUP GS-D ! N.NZ ! '); one(0x7B,lambda c:'GS-D @ DUP GS-A ! N.NZ ! '); one(0x3B,lambda c:'GS-S @ DUP GS-A ! N.NZ ! ')
every(0x1B,nat(lambda c:cyc(2)+G(1,1)+IP1+'GS-A @ GS-S ! ')); every(0x9A,nat(lambda c:cyc(2)+G(1,1)+IP1+'GS-X @ GS-S ! '))
one(0xEB,lambda c:'GS-A @ DUP 8 RSHIFT SWAP 255 AND 8 LSHIFT OR DUP GS-A ! 255 AND 8 LSHIFT N.NZ ! ',3)
every(0xC2,lambda c:cyc(3)+G(2,1)+O8+'N-REP '); every(0xE2,lambda c:cyc(3)+G(2,1)+O8+'N-SEP ')
def block(d):
    def f(c):
        m=xm(c)
        return (cyc(7)+G(3,0)+O16+'DUP 255 AND DUP GS-DBR ! 16 LSHIFT N.DBR ! 8 RSHIFT 16 LSHIFT GS-X @ OR '+RB()+'N.DBR @ GS-Y @ OR '+WB()
          +f'GS-X @ {d} {m}GS-X ! GS-Y @ {d} {m}GS-Y ! GS-A @ 1- 65535 AND DUP GS-A ! 65535 <> IF N.IP @ 3 - N-JUMP THEN '+G(0,2))
    return f
every(0x54,block('1+')); every(0x44,block('1-'))
out=[': N-TABLE! ( xt table opcode -- ) SWAP 256 * + CELLS N.TABS + ! ;',': N-FILL 1536 0 DO [\'] OP-OLD N.TABS I CELLS + ! LOOP ; N-FILL']
for n,t in SH.items(): out.append(f': {n}\n '+t.replace(' THEN',' THEN\n')+';')
words=0
for o in range(256):
    seen={}
    for i in range(5):
        t=T[i][o]
        if not t: continue
        if t not in seen:
            seen[t]=f'N{o:02X}{i}'; words+=1
            toks=t.split(); lines=[]; ln=''
            for k in toks:
                if len(ln)+len(k)>110: lines.append(ln); ln=''
                ln+=k+' '
            lines.append(ln); out.append(f': {seen[t]} ( ip -- )\n '+'\n '.join(lines)+';')
        out.append(f"' {seen[t]} {i} {o} N-TABLE!")
path,name='src/cpu/fast.fs','gen-cpu-fast.py'
old=open(path,encoding='utf-8',newline='').read(); crlf='\r\n' in old; old=old.replace('\r\n','\n')
begin,end='\\ BEGIN generated by scripts/'+name+'\n','\\ END generated\n'
a=old.index(begin)+len(begin); b=old.index(end); new=old[:a]+'\n'.join(l.rstrip() for l in '\n'.join(out).split('\n'))+'\n'+old[b:]
if '--check' in sys.argv:
    print('same' if new==old else 'DIFFERENT'); sys.exit(new!=old)
open(path,'w',encoding='utf-8',newline='').write(new.replace('\n','\r\n') if crlf else new)

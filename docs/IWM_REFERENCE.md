# 無drive IWMの詳細契約と時刻

2026-12-23、tque3617配下。構成は[IWM_CONFIGURATION.md](IWM_CONFIGURATION.md)、C031は[DISK_CONTROL_REFERENCE.md](DISK_CONTROL_REFERENCE.md)。controller機能と実媒体のread/write成功を分ける。

## 照合資料

Apple IIgs Hardware Reference第2版（1989）、印刷154〜158（PDF178〜182）、表7-3〜8を画像確認。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。画像`disk-hardware178/179.png`、`iwm-hardware180/181/182.png`。

[Apple Technical Note30](https://apple2.gs/technotes/tn-iigs-030/)（September 1990）のdrive-enable表、IWM state表、mode bit2等の訂正を優先する。

[固定MAME revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`iwm.cpp/.h`（BSD-3-Clause、Olivier Galibert）、`applefdintf.cpp/.h`、`apple2gs.cpp`、`apple2gs_cpu.h`を比較した。cacheは`tmp/iwm-*`と`tmp/3164-mame-apple2gs.cpp`。IWM cpp SHA256 `9D5F17546C7502D10E6DD1B99D9A6FC1C23A3D7917B1406DC011874E1F200B89`、CPU header `CFC303DD06AC8467C2F46C052CCCB6DB0B520E2E103FBA69D5014863EAF804DD`。コードをコピーしない。

## controlと転送方向

C0E0/1〜E6/7はphase0〜3のclear/set、E8/9はdrive disable/enable、EA/Bはdrive1/2 select、EC/DはQ6 clear/set、EE/FはQ7 clear/set。まずcontrolのaddress副作用を適用し、その結果のQ7/Q6とenable状態からregisterを選ぶ。同address反復はlevel設定でありtoggleではない。

| Q7/Q6 | 状態 | register |
| --- | --- | --- |
| 00 | enabled | data read |
| 01 | 任意 | status read |
| 10 | 任意 | write handshake read |
| 11 | disabled | mode write |
| 11 | enabled | data write |

一次資料はregister readをeven address、writeをodd addressと説明する。固定MAMEはreadにもpayload0でcontrolを実行するため、Q7/Q6=11かつodd readでmode/dataへ0を書き込む。今回rootはこの副作用を採用せず、**mode/data writeはodd addressへのwriteだけ**にする。readはcontrol更新後に現選択のread値を返す。MAMEとの相違を原本保証と混同しない。

## mode・status・handshake

| mode bit | 0 | 1 |
| --- | --- | --- |
| 4 | 7MHz側clock。IIgsの全disk accessは0を使用 | 8MHz側clock |
| 3 | 4µs bit-cell | 2µs bit-cell |
| 2 | disable後の約1秒timer有効 | timer無効、直ちにdisable |
| 1 | synchronous | asynchronous |
| 0 | read data有効期間約7µs | read data有効期間は1byte分（16/32µs） |

IIgs向け表ではmode7はreserved、6/5は0指定。追加chip仕様で5=TEST/6=MZ-resetと判明し、今回5は保持・再設定/statusのみ支持する。詳細は[IWM_TEST_MODE.md](IWM_TEST_MODE.md)。mode4=1を保持してstatusへ返せてもengine使用時にstrictとするなら、8MHz動作を支持済みとはしない。modeはwrite-only、status low5がmode low5を反映する。

status7は外部sense、6reserved、5はcontrollerのdrive enabled/selected状態。無driveでも内部enableは存在するが、物理motorが存在すると説明しない。handshake7=1はdata ready、0はfull。6=1はunderrunなし、0はunderrunあり。low6は1（表7-8）。常にreadyを返す契約ではない。

## clockと独立期待値

GS tickはmaster/2、通常IWM入力はmaster/4なので**1IWM clock=2GS ticks**。一次資料の2/4µsは概略であり、下表は固定MAMEに対応する整数clock契約。

| clock | mode3 | half-cell | full-cell |
| --- | --- | --- | --- |
| IWM入力、mode4=0 | 0 | 14clocks=28ticks | 28clocks=56ticks |
| IWM入力、mode4=0 | 1 | 7clocks=14ticks | 14clocks=28ticks |
| Q3同期write | 0 | 4Q3 count | 8Q3 count |
| Q3同期write | 1 | 2Q3 count | 4Q3 count |

通常read／async writeと同期writeのclockを区別する。同期writeのQ3を平均2MHzへ置換すると、Mega II long cycle付近のedge位置を失う。

固定参照では65Mega II cyclesで912GS ticks、cycle42だけ16ticks、ほかは14ticks。cycle cの開始は`14*c + (c>42 ? 2 : 0)`。各cycleのstart+4とstart+11でQ3 countが増える。phase4/11は機体位相の互換方針で、原本の全pin位相保証ではない。

| Q3 countの初到達値 | GS tick |
| ---: | ---: |
| 1 / 2 / 3 | 4 / 11 / 18 |
| 84 / 85 / 86 | 585 / 592 / 599 |
| 87 / 88 | 608 / 615 |
| 130 / 131 | 909 / 916 |

86→87はlong cycleで9ticks、ほかの上表の隣接edgeは7ticks。lineごとに130count。rootの独立APIは`GS-IWM-Q3-COUNT`／`GS-IWM-Q3-TIME`。逆関係、境界の前／同tick／後を別々に試験する。

## disable期限の採用結果

一次資料とTN30は約1秒delayを説明する。固定MAMEは8388608clock相当を設定するが、その時点でQ3がactiveなら時刻換算もQ3を選ぶ。このため全ケースへ一律に同じmaster-clock期限を設定することを、固定MAMEの完全再現とは呼ばない。

rootはdisable timerを**2^23 master/4 clocks＝16777216GS ticks**に固定し、Q3 shiftclockから独立させる技術判断を採用した。master28636363Hzに対し約1.172秒であり、厳密な1秒ではない。原本の概略説明、固定MAMEのQ3換算差、今回の機体モデルを分ける。

delay中はselected/devsel・status5を保持する。再enableで古い期限を無効化し、期限到達でidle/rw idle・devsel0・status5clear・handshake6clearへ進める。mode2=1ならdelayなし。host wall clockではなくguest tickを使う。

## 無drive read captureとhold

固定参照のnull driveには磁束transitionがない。read shiftは0bitを受け、shift registerは0を保つ。enabled data latchが0になるのは入力と実行状態の結果であり、全IWM addressへ0を返す代用品ではない。idleのdata readは固定参照でFFとなる。

将来fluxを接続する場合、固定参照はwindow内transitionを1bitとしてcaptureする。syncではshift値80以上でdataへ転送してshiftをclear、04以上では途中値を反映、02以上では遅いdata更新を予約する。asyncでは80以上でbyteをdataへ移す。no-flux試験だけで全capture/holdを検証済みとしない。mode bit0の一次有効期間と固定参照の実装範囲も分ける。

status senseを読む時のread-shift clear、async data読出し後のhold更新期限は固定参照のchip契約として検証する。無drive限定実装で外部flux APIを受け付けて黙って無視する設計は避ける。

## write shift・ready・underrun

固定参照ではwriteへ入る時にhandshake6を立てる。data writeはdata latchへ保存し、latch modeならhandshake7をclearしてfullへ移す。async loaderが次byteを取得した時に7を立ててreadyへ戻す。次期限までにbyteがなければunderrunで6をclearしwrite状態を停止する。無driveでもこの内部遷移を省略しない。

async開始の固定参照loader offsetは7IWM clocks=14GS ticks。mode3=0なら8cellは224clocks=448ticks。最初のbyteだけ供給した場合、次loaderは開始から231clocks=462ticks付近。mode3=1なら119clocks=238ticks付近。clock丸めと状態開始時点を明示する試験値で、任意のCPU命令開始tickから無条件に数える値ではない。

同期writeはQ3 edgeでshiftし、data更新がなければ保持dataを反復する。外部write-flux接続先がなくてもshift位置やhandshakeを固定readyにしない。実媒体のwrite保全・format・GCR・回転は別段階。

## 出力と受入境界

phase0〜3は低4bit state、drive-enable/selectはdevsel0/1/2。C031bit6が5.25/3.5経路、bit7が3.5head。無driveではこれらをhookへ保持し、物理driveを生成しない。引数・同値通知・reset通知はhost API方針として明記する。

一次のmode/status、固定MAMEの詳細phase、今回の無drive簡略範囲を試験と文書で分ける。C0E0 probe通過、controller全state/timing、物理drive操作、媒体からのOS起動は別々の受入結果とする。


## 初load時刻の資料差

追加取得したRev19のasync初load説明は内部CLKの7countで、slow時CLK dividerを含めると14FCLKになる。一方、固定MAMEはslow/fastとも最初のloadを7FCLKとする。本書と実装・試験の14GS ticksという初load値は固定MAME互換profileであり、Rev19のslow CLK位相を保証する値とは説明しない。bitcell周期、初load位相、出力pulse時刻を分けて記録する。

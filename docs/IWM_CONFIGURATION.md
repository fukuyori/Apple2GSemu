# IWMとドライブ構成の進め方

2026-12-23、tque3617。ROMが642820命令後、E1:C0E0 readで停止した時点の構成整理。IWM controllerの実装と、接続するfloppy drive／媒体の選定を分ける。

## 既に決まっている範囲

[SPECIFICATION.md](SPECIFICATION.md)はOS用block機器を先行し、その後に3.5-inch媒体を対応する順序を採用している。System 6.0.1とSynth Labが目標である。floppyの台数・機種・常時接続状態は、この指定だけでは決まらない。

一方、IIgsにはIWM controller自体が内蔵され、driveを未接続にしてもchip registerやphase latchが消えるわけではない。今回のC0E0 phase accessを処理するために、利用者がfloppy構成を新たに選ぶ必要はない。

## 一次資料で確認したcontroller契約

Apple IIgs Hardware Reference第2版（1989）、印刷152〜157（PDF176〜181）、表7-2〜7-7を画像照合した。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。画像`tmp/pdfs/disk-hardware176.png`〜`disk-hardware179.png`、`iwm-hardware180.png`／`iwm-hardware181.png`。

IWMは内蔵slot6のC0E0..EF。C0E0..E7はphase0〜3のlow/high、E8/E9はdrive disable/enable、EA/EBはdrive select、EC/EDはQ6 low/high、EE/EFはQ7 low/high。アクセスはまず該当control出力を更新し、その結果のQ6/Q7等からread/write registerを選ぶ。

[Apple Technical Note30](https://apple2.gs/technotes/tn-iigs-030/)のIWM訂正を併読する。Q7/Q6=00は有効drive時data read、01はstatus read、10はhandshake read、11はdisabled時mode write／enabled時data write。modeはwrite-only。mode bit2=0でone-second disable timerを有効にし、1で無効にする。第2版表7-6のbit2本文末尾にはset/clearの食い違いがあり、TN30の訂正文を優先する。

status bit7はdisk deviceのsense入力で、機種によりwrite-protect等に使用される。bit5はcontrollerのdrive selected/enabled状態、low5はmode low5に対応する。従ってstatusを一律readyという定数にするのではなく、controller状態と外部sense入力を分ける。

## 固定MAMEの無drive入力

[MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`src/devices/machine/iwm.cpp/.h`、`applefdintf.cpp/.h`、`src/mame/apple/apple2gs.cpp`を読み取り照合。IWMはBSD-3-Clause／Olivier Galibert、interfaceはNathan Woods／Raphael Nabet／R. Belmont。私有cache `tmp/iwm-*`と`tmp/3164-mame-apple2gs.cpp`。コードのコピーはしない。

| 対象 | 無driveの固定参照契約 |
| --- | --- |
| drive接続 | `set_floppy(nullptr)`。実drive objectなし |
| phase | controller内latchは更新。外部seek出力の接続先がない |
| read status sense | driveなしならbit7=1。実driveありならそのwrite-protect/senseを参照 |
| flux read | 次の磁束transitionは存在しない。controllerのread shift／clock状態は進む |
| data read | controller idleではFF、activeではdata latch。無driveを理由に常時FFにはしない |
| write flux／motor | 接続先なしなので媒体・motorへの外部操作は行わない。chipのwrite clock／shift／handshakeは進む |
| drive-enable timeout | modeと経過時間に従ってselected/activeを解除する。物理driveがなくても内部状態は存在する |

無driveのsense=1やidle data=FFは固定MAME互換方針であり、今回の一次表から未接続pinの全電気値が保証されるわけではない。また『driveが存在し、媒体だけ入っていない』構成とは異なる。3.5-inch driveのdisk-present、track0、eject、head、回転特性を無driveモデルへ混ぜない。

MAME resetはcontroller control/mode/status/dataを0、write handshakeをBF、active/rwをidle、devselを0にする。base interfaceのphase出力low4は0。これらの定数は固定参照の初期化方針として扱い、chip内部全latchの実機power-on値を測定したという説明にはしない。

## C031と機体clockの接続

C031 bit6は3.5/5.25経路、bit7はhead選択。IWM devsel1/2と組み合わせて外部driveへrouteするが、未接続ならどのrouteにも実driveを生成しない。phase/head/devselは将来のbackend用hookに保持できる。C031のread/write保持だけでIWMの全転送が実装されたとは扱わない。

IWMのmodeによるbitcell幅、read更新猶予、write underrun、one-second delayにはclockが必要。固定IIgs参照では通常IWM入力にmaster/4を用い、同期writeのQ3にはMega IIの長いcycleを含む専用counter/timeを渡す。平均周波数だけに置換した場合は全phase再現と説明せず、対応範囲を記録する。

既存MMUのslot motor detectionとCPU slow選択も維持する。IWM内部のenable delayと、CPU側のmotor detection latchは別状態として記録し、no-driveを理由にchip accessを無時間no-opへ落とさない。

## 構成案と判断の境界

1. **floppy未接続のIWM chipstate／timing／入力を先行する（推奨）。** phase、mode、Q6/Q7、data/handshake、enable-delayを実装し、sense=1／磁束なしという明示した入力モデルで動かす。drive台数や媒体を追加せず、承認済みblock先行・3.5媒体後続の計画を維持する。
2. **3.5-inch driveと媒体backendを先行する。** 回転、head/track、sense多重化、媒体format・交換・write保全まで構成する。計画の順序と作業量が変わり、接続するdrive／媒体の選択が必要になる。

今回のC0E0だけならphase-lowというcontroller機能であり、構成判断を待たず進められる。さらに選択1の無drive controllerを実装することも、既定計画内の技術的な接続判断として扱える。レモンが既に承認したblock先行方針を、同じ内容の再承認待ちへ戻さない。

利用者しか決められないのは、実際に接続するfloppyの種類・台数・媒体、またはblock先行という順序の変更である。その判断へ達した場合に限り、選択肢と影響を揃えて確認する。無driveの応答を実装することは固定readyでROMを通すことではなく、入力がない状態でIWMの状態・期限・read値を実行することである。

## 検証条件

C0E0..EFのaddress side effectとread/write register選択、phase保持、mode low5 status、sense注入、idle/active data、磁束なしでのshift、write handshake／underrun、enable-delay境界、devsel/head出力、CPU速度との関係を独立に検証する。boot probeが先へ進んだことをfloppy読書き／OS起動成功と扱わない。外部driveが必要な操作へ進んだ時点で、その構成と次の実装範囲を記録する。

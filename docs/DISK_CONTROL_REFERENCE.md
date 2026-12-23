# C031 Disk Interface制御の資料対応

2026-12-23、tque3614。C030の16bit read後半でアクセスされるC031を、実在driveや媒体を架空に追加せず接続するための契約。

## 一次資料

Apple IIgs Hardware Reference第2版（1989）、印刷151〜155（PDF175〜179）、図7-2/3、表7-1〜5を画像照合した。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。画像`tmp/pdfs/disk-hardware175.png`〜`disk-hardware179.png`。

C031はDisk Interface registerであり、IWMそのもののdata/status registerではない。印刷152本文は有効2bitsがresetで両方clearされること、read時にunused bits5..0は0になることを明記する。従って**reset00とread下位6bit0は一次根拠がある**。このreadへfloating busを混ぜない。

| bit | 0 | 1 |
| --- | --- | --- |
| 7 | read/write head0 | head1 |
| 6 | 5.25-inch経路 | 3.5-inch経路 |
| 5..0 | reserved。readは0 | 使用しない |

図7-3と表7-2（印刷153）が極性を確定する。書込はcontrolの保持値を変更し、readは保持値を返す。readでdrive type/headを反転させたり、motorを起動したりしない。Firmware Reference Beta Appendix EのC031説明もこのbit配置と一致する。

## 端子・IWMとの分担

19pin disk portのpin4は3.5DISK、pin16はHDSEL、pin17/9はDR1/DR2、pin11〜14はphase0〜3。pin18/19はRDDATA/WDATA（表7-1）。C031のbit6はdrive種類、bit7はheadの制御であり、それだけでdrive1/2の選択やmotor状態全体が決まるわけではない。

IWMはC0E0..EFへmapされる。C0E0..E7がphase、E8/E9がdrive disable/enable、EA/EBがdrive select、EC..EFがQ6/Q7の選択で、mode/status/handshake/data registerの選択条件は別の契約になる。Technical Note30はこれらの表の訂正を含むため、IWMを実装する際は第2版表と併読する。

今回C031を保持して返せることは、IWM転送、GCR、motor回転、head移動、媒体のread/writeが実装されたという意味ではない。

## 固定MAMEとの照合

[MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`src/mame/apple/apple2gs.cpp`（BSD-3-Clause、R. Belmont）、私有cache `tmp/3164-mame-apple2gs.cpp`を参照した。コードはコピーしない。

- C031readは`diskreg`保持値そのもの。writeはC0 maskを保持し、low6bitを保存しない。resetは0。これらは上の一次仕様と整合する。
- `devsel_w`はIWM選択1/2とC031bit6を組み合わせ、5.25側のdrive0/1または3.5側のdrive2/3へrouteする。devsel0では接続先なし。C031だけでdrive存在を生成しない。
- 選択済み3.5driveがあればbit7をhead select端子へ渡す。C031bit6 clear時には30VBLのmotor-off counterを設定し、期限で3.5driveの`tfsel`を0にする。これは**phase resetではない**。
- この30VBL猶予は今回読んだ一次のC031節に記述がない。固定MAMEのdrive連携方針として区別し、実機の全drive組合せで測った値とは説明しない。無driveのregisterモデルに、存在しないmotor停止イベントを必須として追加する必要はない。

## 今回の接続範囲と提案

無driveでもC031の保持registerは存在するため、read/write/resetと種類/headの出力hookを実装できる。内部値をC0でmaskし、readはC0の保持値を返す。hookが未接続ならpin出力の保持にとどめ、ready・disk present・write protect・data byte・IRQを架空に作らない。

出力hookの引数、同値write時通知の有無、reset通知、last tickはホストAPI方針として明記する。将来drive backendを接続する時は、そのbackendがdevselや端子を実際に解釈する。

既存`GS-MMU-MOTORS`はslot C0x8/C0x9アクセスとC036 speed controlから導く別状態である。C031writeだけでこのmaskを消したりmotor-onへ設定したりしない。実IWM/drive backendが動く段階ではmotor/drive-enableとCPU速度・delayの関係を結合検証する必要がある。

C031だけの実装に、利用者しか選べないdrive構成判断は不要である。現在の媒体計画はOS用block機器を先行するもので、フロッピーの台数・種類・媒体をこのタスクで勝手に増やさない。IWMの応答が必要になった時点で、無driveの電気状態を再現するか、既存の媒体計画に沿ったdrive backendへ進むかを資料と計画から決める。drive/media選択を伴う場合に限り、具体的な構成と影響を揃えて利用者へ確認する。

受入試験はreset/read00、全256writeのC0 mask/readback、bit6/7独立、read副作用なし、他deviceへの委譲、write/hookの時刻、MMU motor mask保持を確認する。ROMがC031を通過しても媒体起動済みとは記録しない。


## 実装と検証

`GS-DISK-CONTROL`はC0 maskの保持値。`GS-DISK-CONTROL-OUTPUT-XT ( value tick -- )`は同値を含む全writeで通知する。readは副作用なし。`WRITES/LAST-TICK`を別に記録し、RESETは値・counter0、epoch現在tick、callbackなしとする。coreは定義だけロードし、機体cold resetがRESET/ATTACHする。IWM/drive/mediaは生成しない。

独立2847検査成功。全write byte、通知・時刻、reset、MMU motor mask保持、実65816の16bit C030/C031連続転送を含む。機体68検査成功。ROMは436581命令で7F:0000 writeへ進み、C031は0を保持、write回数0。これは媒体起動やIWM動作の証拠ではない。未搭載RAMの扱いは別task3615。

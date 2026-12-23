# RTCの時刻注入とbyte通信モデル

2026-12-23、tque 3107／3569／3570。

`src/clock.fs`は明示的に注入した32bit秒値、256byte PRAM、C033/C034転送を扱う。根拠と資料間のbit5の相違は [RTC_REFERENCE.md](RTC_REFERENCE.md)。基本commandはAppleの表、256byte拡張はMAME343-0042-B参照契約から独自に実装した。外部コードは移植していない。

## APIと時刻

| 語 | 契約 |
| --- | --- |
| `GS-RTC-POWER-ON ( seconds -- )` | 1904 epochの秒値を注入し、空PRAM・WP=offから新規生成する。実機の電池切れ初期値の主張ではない |
| `GS-RTC-SECONDS! / GS-RTC-SECONDS@` | 32bit秒値の設定・取得。設定は32bitへ丸める。進行中の秒未満の端数は保持する |
| `GS-RTC-ADVANCE ( elapsed-GS-ticks -- )` | 明示的に経過tickを渡す。GS-TICKS自体を変更しない。負値はGS-BAD-TIME |
| `GS-RTC-SYNC` | GS-TICKSとの差分を反映する。C033/C034アクセス時にも呼ぶ。時刻の巻き戻しはGS-BAD-TIME |
| `GS-RTC-RESET` | 現在tickまで秒を進め、pending転送を破棄する。秒・端数・PRAM・WPを保持し、通信状態だけを初期化する |
| `GS-RTC-ATTACH` | 現在のMMU device hookを下流に保存して接続。非該当アドレスは元のアドレス・値で下流へ渡す |

時間換算は既存互換時計と合わせ、GS tickの2倍を28,636,363 Hzで割る有理数モデル。端数を持ち、32bit秒の桁あふれで0へ戻る。ホスト時刻はこのモジュールでは取得しない。RTCを使用中に共通時計を0へ戻す場合は、機体側でRTCの同期・再初期化順を管理する。

## 通信と保護

C033はdata latch。C034のbit7=1で転送を受理し、**1 GS tick後**にbyteを処理してbusyを解除する。この時間は互換方針であり実機の測定値ではない。遅れてpollしても読出し値はbyte完了時点の時刻から求め、残りの時間をその後に進める。

bit6はread/write方向、bit5は1=CE継続・0=byte完了後終了。bit7=0のwriteはbyteを消費しない。control下位4bitは保持し、bit4指定、busy中write、重複start、不正command・方向、通常動作以外のtest操作は例外で診断する。data転送の代わりに固定値を返して起動を進めない。

基本secondsのbyte読書き、20byte PRAMの基本番地、256byte拡張番地、write protectの35/37 aliasを扱う。WP中は秒・基本PRAM・拡張PRAMへのwriteを無視し、WP自身だけ変更できる。通信resetでPRAMやWPを消さない。32bit秒の全体snapshotは追加せず、byteごとの読出し時刻を反映する。

## 接続と試験

core loaderはRTCをロードするが、自動接続はしない。通常ROM診断はPCローカル日時を一度注入してRTCを接続する。明示的に固定秒を注入する試験例は次のとおり。

```forth
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
GS-MMU-RESET GS-MMU-COMPAT-CLOCK
GS-MACHINE-DEVICES-RESET
0 GS-MACHINE-RTC-POWER-ON
GS-VIDEO-TIMING-RESET GS-VIDEO-ATTACH
```

0はこの例で明示した検証用秒値であり、通常起動の既定値ではない。RTCはvideoより先にattachして下流に置く。videoがC034のborderを更新してからRTCへ委譲する。chain構築後に下流deviceだけを再attachしない。

```powershell
pwsh -NoProfile -File scripts/test-clock.ps1 -Sigma ./build/sigma-release/bin/sigma.exe
```

**2987 checks PASS**。全256PRAM番地の手製transaction、基本alias、WP、秒byte読書き、32bit wrap、有理数の秒境界、完了時点のdata、reset中の時刻保持、busy・方向・command例外、MMU＋videoのborder共有を検証した。Sigma SHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。

2026-12-23、レモンが通常起動の選択1を承認。PCのローカル現在日時を起動時に一度注入し、その後は仮想時刻だけで進める。固定値注入も再現試験用に維持する。時刻注入APIと論理通信はこの選択から独立して検証した。PRAMファイルの永続化は計画どおりP4の保存復元統合で扱い、この段階で媒体や既存設定ファイルへ書き込まない。


## 通常ROM診断への接続（2026-12-23）

`scripts/trace-rom.ps1`は既定でPCのローカル日時を一度取得する。UTCへの変換は行わず、1904-01-01からの暦上の秒差を整数で切り捨てて32bitへ丸め、`GS-MACHINE-RTC-POWER-ON`へ渡す。以後ホスト時刻をRTCへ再注入しない。経過は仮想tickだけで進める。

再現試験は`-RtcSeconds <uint32>`で固定秒を指定できる。`Get-Help ./scripts/trace-rom.ps1 -Parameter RtcSeconds`で説明を確認できる。診断の既定命令上限は100万。reportのrtc欄にsource、初期秒、取得日時とtimezone、終了時秒、転送総数と直近256転送を残す。固定秒指定時はhost取得日時をnullにする。

通常起動と固定秒の反復実行は、いずれもROM43376命令後のADB E1:C026 readまで到達した。固定秒2回はCPU状態とRTC記録が一致。`-RtcSeconds 0`も固定値として受理され、PC日時へ置き換わらないことを確認した。RTC転送は8704件、逆のbit5解釈を使わずcommand/address/data列が成立した。機体結合43、診断器39、日時変換18検査も成功した。

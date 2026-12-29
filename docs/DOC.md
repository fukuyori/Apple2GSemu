# DOCとSound GLUの接続

2026-12-23、tque3604〜3607。資料の版、原本と参照実装の相違、採用理由は[DOC_REFERENCE.md](DOC_REFERENCE.md)。

## 接続と時間

core loaderは`src/doc.fs`を読み込むが、自動接続しない。MMU reset後の`GS-MACHINE-DEVICES-RESET`がDOCをpower-onし、Sound GLUをdevice chainへ登録する。DOC IRQはsource16で機体のIRQへOR集約する。DOCのackでADB・SCC等の要求を解除しない。

独立利用では、`GS-DOC-POWER-ON`、`GS-DOC-IRQ-XT`へのcallback登録、`GS-DOC-ATTACH`の順に呼ぶ。callbackは`( asserted -- )`。`GS-DOC-SYNC`は現在のGS tickまで、`GS-DOC-RUN-TO`は指定した絶対tickまで進める。event callback内でhostのtickを再帰実行しない。

専用RAM64KiB、各oscillatorのregister・accumulator・sample・pending、走査位置とrefresh、GLUのread buffer・転送状態を分けて保持する。slotは16 GS ticks、有効oscillator数のあとrefresh2slot。volume0でも時計とIRQは進む。最初のE1 writeまでscanを停止するのは固定参照との互換方針。

## 静かな区間のまとめ処理

2026-12-25。各oscillatorについて、次の0 sample・桁あふれ・halt変化・IRQまでを「静かな区間」とし、その間のvisitは最後の値を直接計算する。それ以外のslotは従来の`GS-DOC-SCAN-SLOT`が処理する。eventは、IRQ lineが変わりうる時刻か、1画面(238944 tick)後の早い方だけに入れる。IRQを変えないRAM転送とregister読取りは、専用のeventを持たず、GLU accessまたはSYNCの時に反映する。

oscillatorの内部値は`GS-DOC-TIME`より遅れていることがある。変数を直接読む診断は、先に`GS-DOC-SYNC`を呼ぶ。`GS-DOC-REG@`と`GS-DOC-REG!`は自分で追いつく。`GS-DOC-RAM`を直接書いた場合は`GS-DOC-FORGET-ALL`で予測を捨てる。

`GS-DOC-STEPWISE`をattach前にTRUEにすると、1 slotごとにeventを入れる従来処理になる。`test-doc-batch.ps1`は両方を同じ乱数操作で動かし、IRQの全edgeの時刻、読取り値、RAM、最終状態を照合する。

## 波形の合成

2026-12-25。`GS-DOC-MIX-ON`(初期値FALSE)をTRUEにすると、声ごとの`(標本-128)×音量の段階`を`GS-DOC-MIX-BUFFER`へ加える。1区画は544 tick(32声の走査周期)、毎秒26,320区画、4,096区画の循環。区画の値は、その先頭時刻に出ている声の合計。読む側が値を取り出して0へ戻す。振幅変調(mode 2の奇数番の声)は、隣の声の音量として反映し、その声自身の音は加えない(2026-12-26に修正。以前は加算していた)。合成は、ゲストから見える状態を変えない。実際のゲームでも、消音の有無で割込みと状態が変わらないことを確かめた([VALIDATION.md](VALIDATION.md)、#3124)。

`test-doc-batch.ps1`は、まとめ処理と1スロットずつの処理で合成結果の全区画を照合し、合成の有無で状態が変わらないことも確かめる。どちらも同じ合成の考え方に基づくため、共通の誤りは見つけられない。

`test-doc-mix.ps1`は、既知のregister列に対する合成結果を、訪問順と時刻から手で導いた期待値と照合する。音量の表は、式から計算した値とも照合する。対象は、1声、2声の合計、少ない声数、one-shot、0による終了、swap、sync、振幅変調(声数2種、隣の声が停止中、声31)。まとめ処理と1スロットずつの処理の両方で、一度に進めた場合と細かく進めた場合を調べる。

音量の段階は、`GS-DOC-MEASURED! ( flag -- )`で切り替える(2026-12-26、tque3885)。

- FALSE: 音量registerの値×256。声の重みはどれも1倍。
- TRUE(初期値): 参照MAME(`es5503.cpp`)の音量曲線。最高有効の声を3倍で加える。音量22付近から音が出始め、255でFALSEと同じになる。作者はApple IIgsの測定によると説明しているが、測定はGeoff Pursellによる(MAMEのコミット`e41e5ab67d`、2026-11-16)。測定の生データは公開されたものが見つからず、確認できない(2026-12-29、#4169)。値の出典とライセンスは`licenses/mame-es5503-BSD-3-Clause.txt`。

2026-12-26にsynthLABの同じ曲で聴き比べ、レモンがTRUEを標準に選んだ。左右の振分け、filter、その他のアナログ出力の特性は再現していない。

## 初期状態と外部入力

power-on時のRAM、register、accumulatorは決定的モデルとして0にする。原本が保証する実機電源投入値とは扱わない。`GS-DOC-RESET`はRAM/registerを保持し、GLU転送・pending・走査をresetする。`GS-MACHINE-DEVICES-RESET`はcold初期化用であり、MCUのhost reset全体の代用にはしない。

ADCは`GS-DOC-ADC-XT ( -- byte )`で入力する。機体側は値を注入せず、E2 readでhookがなければ-4640で停止する。固定参照の80は実機未接続入力の保証ではないため、要求が現れた際に入力方針を決める。

## 対応範囲

C03C〜Fのcontrol、pointer、data latch、RAMとDOC register access、auto increment、RAM readの遅延を実装する。C03Cはbit6 RAM、bit5 auto increment。volume/reservedの読値とpointer wrapは資料対応表に記した互換方針を使う。

engineはfrequency、table alignment/size/resolution、sample-before-add、zero/end、free-run・one-shot・sync/AM・swap、無音timer、IRQ提示とackを扱う。原本ERSの全記述と一致するという意味ではなく、E1 encoding・sample順序・IE/control write・同slot IRQ ackは固定MAME互換契約を選んだ。

busyは常時0ではなく、request、capture、転送、解除のphaseを持つ。転送が終わる前のdata accessは、停止せずに固定参照と同じ扱いにする(2026-12-26、tque3887。以前は-4641と-4640で停止していた)。

| 転送の段階(枠の先頭をSとする) | 読出し | 書込み |
|---|---|---|
| Sまで(開始待ち) | 無視 | 待っている要求に置き換わる。読出しに置き換わった時、読出しlatchにはDOCが最後に読んだbyteが入る |
| SからS+4 tick(転送中) | 無視 | 失われる |
| S+4からS+10 tick(解除待ち) | 無視 | 最後の1件だけ次の枠で実行する |

registerへの書込みの直後の枠では、pointerに関係なく同じregisterへ読み書きする。その読出しの値は、DOCが最後に読んだbyteとのANDになる。無視された読出しは、pointerも進めない。

重なった回数は`GS-DOC-GLU-COUNTS`に数え、診断の`doc.overlaps`へ出力する。根拠はMAMEの記述で、DOCGRADEの測定によると説明されている。CPUの1 cycle内の位相は再現していないため、境界の1〜数tickは実機と違う可能性がある。

swapで奇数番から偶数番へ戻る時の1標本分の無音(Apple Technical Note 11)は再現し、`test-doc-mix.ps1`で確かめている。analog filterと、長時間のregister減衰は再現していない。理由は[DOC_REFERENCE.md](DOC_REFERENCE.md#音源の細部の調査2026-12-26tque3886)。ROM診断はheadlessで、音が出たという検証にはしない。音の出力は[PLAYER.md](PLAYER.md)を参照。

## 検証と診断

```powershell
pwsh -NoProfile -File scripts/test-doc.ps1
pwsh -NoProfile -File scripts/test-doc-batch.ps1
pwsh -NoProfile -File scripts/test-doc-mix.ps1
pwsh -NoProfile -File scripts/test-machine.ps1
pwsh -NoProfile -File scripts/test-rom-diagnostic.ps1
pwsh -NoProfile -File scripts/trace-rom.ps1 -Video -RtcSeconds 3880865506
```

独立試験は異なる波形値でsample順序を区別し、oscillator数・slot周期・IRQ提示/解除の境界、遅延read、RAM wrap、mode、strict境界を観測値で照合する。機体試験は実DOC eventからIRQを発生させ、ack後にも別sourceが残ることを確認する。

ROM診断はDOC専用転送ring256件、総数、control/pointer/read buffer/access state/IRQ/oscillator数/slotと最終処理tickを記録する。記録の直前に`GS-DOC-SYNC`で現在tickまで進める。失敗転送は成功ringへ含めない。

最新結果は[ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)。ROMが制御レジスターだけを通過した結果と、独立engine試験は分けて読む。

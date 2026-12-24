# 合成トラックとIWM磁束経路

2026-12-24、tque3628の先行分3778〜3781。レモンの選択1に従い、生成した磁束とデータだけで読書きの契約を作る。実媒体の受入は3782で、媒体の指定後に形式と必要な機械モデルを決める。

## 接続範囲

`apple2gs.fs`はIWMの追加hookだけを定義する。`floppy-track.fs`、`gcr.fs`、`synthetic-floppy.fs`は自動ロードしない。通常playerにドライブや媒体を追加しない。

合成試験はGS語彙でこの3ファイルを明示INCLUDEする。`GS-FT-NEW ( offsets count period -- handle )`で循環する磁束列を作り、IWM idle時に`GS-SF-BIND ( handle unit -- )`でunit1/2へ割り当て、`GS-SF-ATTACH`する。handle0は未接続。C031 bit6=0の経路だけを接続し、bit7によるhead切替は行わない。devsel0とbit6=1は磁束なし・sense1。phaseは既存の出力観測へ転送するが、head移動には変換しない。トラック選択はidle時のBINDで明示する。

`GS-SF-DETACH`はidle時だけ可能。output hookを元へ戻し、read/write/gate hookは所有権を照合して解除する。他者がhookを置き換えた場合は-4920で停止し、そのhookを上書きしない。trackの寿命とFREEはcallerが管理し、接続中のhandleを解放しない。書込み保護もidle時に設定する。

## 磁束読取りと書込み

`GS-IWM-READ-FLUX-XT ( after -- next | GS-NEVER )`はafterより後の絶対GS tickを返す。後退・同時刻・上限外の期限は-4900。`GS-IWM-FLUX-INVALIDATE`で現在tickを起点にlookaheadを捨てる。callbackからGS-TICKを再入しない。

通常readはGS tickを2で割ったcontroller countで処理する。最初のpulseで読取り窓の中心を合わせ、半窓後に1を取り込む。同じ半窓内の追加pulseは次のbitに持ち越さない。磁束なしの最初のsampleはslow112tick/fast56tick。固定MAMEの初期窓には、早いpulseを一括同期と分割同期で違って扱い得る経路がある。本モデルはpersistent lookaheadで時刻の単調性と分割に依存しない結果を優先する。またsample時刻をafterとして次edgeを問うため、参照の`last_sync+1`を起点とするqueryと、sample直後の半FCLK位置まで同一ではない。floor変換と最小1countのclampは採用する。実機PLLの位相や回転揺れを測定・再現したという契約ではない。

`GS-IWM-WRITE-GATE-XT ( enabled tick -- )`は書込み開始/終了区間を通知する。pulseだけでなく、0を書いた範囲も消去できる。read切替、underrun、disable、idle、resetでgateを閉じる。disable猶予中の再enableは、write状態に応じて再開する。gateが閉じている間、外部pulseを送らない。既存のcontroller内部counterは進む。

合成adapterはroute変更で旧trackのgateを閉じ、新trackが書込み可能な場合に再開する。write-protectをsenseへ反映し、保護中は磁束を書き換えない。resetはgateを閉じ、devsel0の出力でadapterの選択も解除する。callback例外時は時刻を進めず原因を解消して再試行する。BEGIN失敗は同じtickの出力で再試行でき、再開できない状態のpulseを黙って捨てない。gateとpulse counterはcallback成功後に確定する。

## 循環トラックと別保存

トラックは周期と、周期内の昇順・重複なしoffset列で表す。回転の起点はtick0、速度は一定。入力列はcopyし、原本を変更しない。NEXTは常に指定時刻より後のtransitionを返す。空トラックはGS-NEVER。

BEGIN/PULSE/ENDは、旧transitionの区間`[start,end)`を消して新pulseを重ねる。end時刻の新pulseは含む。1周以上なら旧列を全消去し、最新1周の新pulseだけを採用する。0bitだけの書込みも消去となる。gate中のread/exportを拒否し、END成功時だけoverlayを確定する。失敗時はABORTでpendingを破棄できる。3.5インチの全surfaceと最大密度に対応するため、上限を192handle、1track131072transition・pending131072pulseへ拡張した。容量超過は停止する。旧16/65536時点の試験結果は下記の履歴として保持する。

EXPORT/IMPORTはcallerのfile handleを使う独自の合成形式であり、WOZ/NIB/2MG互換ファイルではない。試験runnerはbuild下の新規ファイルへ保存する。元の媒体pathを開かない。

## 検証

既存Sigmaを使用し、再buildしない。GUI・実ROM・OS・実媒体は使わない。

```powershell
pwsh -NoProfile -File scripts/test-iwm-flux.ps1
pwsh -NoProfile -File scripts/test-floppy-track.ps1
pwsh -NoProfile -File scripts/test-gcr.ps1
pwsh -NoProfile -File scripts/test-synthetic-floppy.ps1
```

4試験、合計464063検査が成功。各runnerで入力hash一致・stderr空・専用Sigma終了を確認した。SigmaのSHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。GCR形式の根拠・独立vectorは[GCR_REFERENCE.md](GCR_REFERENCE.md)。

| 試験 | 検査数 | 証跡 |
| --- | ---: | --- |
| IWM磁束・gate・例外再試行 | 127 | `build/iwm-flux-82e5feb453d64fcd849712c6ade8b3b0/result.json` |
| 循環トラック・COW・保存復元 | 133 | `build/floppy-track-54891b0692224e4b8a1f62578170fe37/result.json` |
| GCR独立codec | 463018 | `build/gcr-9e7a1c0134a34bd2a2bd48882c3adacc/result.json` |
| IWMと合成trackの結合 | 785 | `build/synthetic-floppy-7dc9499311d744fca22b5d3cbf80b2ad/result.json` |

結合試験は生成した256byteをGCR符号化し、343byteをcontrollerの通常write/handshake経路から書き、resetした読取り経路で全byteを照合した。A5の読取り、書込み後読戻し、0による消去、write-protect、C031の切替、unit1/2、head bitの無視、hook所有権、開始再試行、resetも検査した。

保存試験は、新規予約した`roundtrip.gsft`へ書き、再読込と独立したLE64バイト列`period20/offsets[0,4,11,18]`を照合した。出力hashは`32114811A61A33B171A5EE2B268B9B11CCFB84BE89ABCB9AD48BFDE33C4E376C`。70000pulseの周回、容量超過時の旧overlay保持、破損12種類の拒否も含む。

既存回帰もIWM375、Q3 clock20873、machine82、disk-control2849、host-reset136866、player1195検査に成功した。host-resetの証跡は`build/host-reset-030afb9ce726448f80ae06d2fcfe292d/result.json`、playerは`build/player-d26ac2fcf04c44378743a535afbd3e35/result.json`。

最初のIWM fixture実行は、磁束0件のループが`DO`で一周する試験側の誤りにより-4900で停止した。`?DO`へ訂正して成功した。失敗ログは`build/iwm-flux-ae384a296f68415a9989ddf9796533ae/`。成功結果と区別して保持する。

実際の5.25インチ媒体については、媒体形式の取込み、sector/address field配置、物理head/stepper・motorの時間特性、書込み後の実形式への別保存を、指定媒体に合わせて実装・検証する必要がある。合成codecとIWMの成功を、OSによる実ディスク読書きや起動の成功へ読み替えない。

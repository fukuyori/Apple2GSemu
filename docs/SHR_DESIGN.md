# SHR 表示・時刻モデル設計案

2026-12-23、タスク3647。実装開始時の設計。640のgroup8/12/0/4、HBL palette latch、VBL192、palette E1、fill先頭0の公開MAME seedモデルを採用する。根拠と資料差は [SHR_REFERENCE.md](SHR_REFERENCE.md) にまとめた。既存Sigmaの再buildや第三者rendererの移植を前提にしない。

既存P3の操作確認依存は3110/3111→3109(Monitor/BASIC操作確認)。今回は承認済みblock先行による実loaderがSHRへ到達したため、計画第6節の起動依存先行方針に従い、device実装の依存を一次設計/CPU/MMUへ整理した。既存のP2/GUI操作確認の受入は別に保持し、成功済みに変更しない。

## 既存接続と出力

現在は560×192のindex buffer、40slot/line、1slot14pixel、legacy cacheがある。`GS-VIDEO-TO(tick)`、slow RAM write前hook、shadow write、C029/C034等の変更前catch-upが接続済み。SHR時にstrict -4520となるのはrendererとfloating scannerの両方なので、描画だけを追加してfloatingをlegacyへ流さない。

SHR用active出力は640×200、各pixel4byteのRGB32とする。320の各pixelは横に2回出し、640は一度出す。同一frame内に200line palette変更や3200colorがあるため、最後に一つの256色paletteを渡すindex表示では不十分。RGB確定値をfetch時に書き、既描画部分を後のpalette writeで再着色しない。

Sigma既存`GFX-RGB`は `(addr w h stride x y key --)`、pixel4byteの$RRGGBB（L!形式、4byte目不使用）、stride0ならw*4。640×200は512000byte。Forth cell幅に依存する `,` / `!` だけで32bit pixelを並べず、L!等の明示4byte書込を使う。SHOWは非同期なのでhostへの提出bufferと次の走査更新bufferの寿命を分ける。

legacy index APIと試験は維持し、RGBへの拡張入口を追加する。SHR/legacyがframe途中で切り替わる場合は、確定済みRGB区間を残して後続区間だけ新modeで処理する。host側が最後のC029だけでframe全体の形式を選ぶ設計にはしない。初期host合成はlegacy560を640面のx40へcenter配置し、line0〜191を同じyへ置き、下8lineはborderとする。これは既存MAMEと同種のhost geometry方針で、同sourceにもstretch未対応の注記がある。実機の厳密なaspect保証とはしない。

borderはC034の16色選択で、SHR palette0とは別。active640×200と、時刻付きborder区間の記録を分ける。初期host cropは左右32pixel/上下16lineを加えた704×232 RGB32（653312byte）とし、activeは(32,16)に置く。border区間は当該走査時刻のC034色で確定する。これは固定MAME表示cropに揃えるhost選択で、full HBL/VBL領域ではない。hostの固定marginをframe末尾のborder色一色で埋める方式では途中border変更を再現できない。912tickの時計をcrop寸法から逆算しない。

## 推奨する走査状態

SHR側にcurrent raw frame/line、次event tick、latched SCB200byte、current line palette16 RGB444 words、fill last index、last video bus byte、RGB確定区間を保持する。`to(now)`は時刻を単調に進め、eventを処理してからRAM/switch変更を許す。video自身のRAM読出しでCPU bus cycleやGS-TICKを増やさない。

resetのhost側決定的初期値はSCB latch0、palette latch0、fill stateなし、既描画RGB0とする。これをVGC全内部latchの実機power-on値とは説明しない。SHRをline途中でenableしても過ぎたHBLを遡って現在RAMからsampleし直さず、次の所定SCB/palette eventから更新する。mode off時も走査時刻は止めず、SHR scan IRQだけを生成しない。

video側raw readはGS-SLOWのphysical E1面を直接読む。MMU CPU readを呼ぶとbank latch、I/O、trace、時計、video再入が混ざるため使わない。SCB/linepalette/pixelすべてに同じfixed interleave helperを使い、guest logical番地とhost物理番地をAPI名・試験で区別する。

## event位相の候補

既存raw原点・912/262/top16を維持する。cycle startは既存helperを使用し、42の伸長後に単純な14倍を使わない。

| event | 互換モデルの位置 |
|---|---|
| line yのSCB latch/IRQ | framebase + 912*(15+y) + cycleStart(49) = +688 |
| line yのpalette pair k、k=0..7 | 同じ前行のcycleStart(50+k)。順にcolor2k/2k+1を捕捉 |
| line yのpixel群 c、c=0..39 | framebase + 912*(16+y) + 14*(c+1)、4byteを捕捉し16 RGBpixelを出す |
| VBL | 既存189358tickを維持。SHRでもline192 |

具体例: SCB0=14368、palette0 pair0=14382、pair7=14480、pixel群0=14606。SCB192=189472で、VBLから114ticks後（8slow cycles、途中の伸長を含む）。この数値はMAME比較phaseでありApple一次表の絶対tick値ではない。

SCBはIRQ bitを含めHBLで捕捉し、その後の同じSCB RAM writeは次回の該当lineへ反映する。SCB bit6でpendingを立てる処理とglobal IEによるIRQ gateを分離する。C02E/F/C032 ack後、次の有効SCB eventまでpendingを再生成しない。

paletteもHBLで捕捉する方針を採用する。Custom ICs p39のloaded colorsという順序に合い、描画中のpalette RAM writeは既に捕捉したlineを変えず、まだ来ていないpair fetchへは反映できる。16colorを一度にline開始へsampleする簡略化だと、HBL途中の複数byte更新を落とす。4byteを一つのeventでatomicに捕捉する粒度は本実装のモデルで、subtickの内部回路順まで保証しない。

固定MAMEはpalette RAM writeでRGB cacheを更新し、partial renderingで旧区間を確定する方式も使う。採用案のHBL palette latchとは、表示中palette writeへの応答が異なり得る。frame末尾のpalette一括適用を避ける点だけを同じと見なし、両者を無説明に混在させない。

同じtickのvideo eventとCPU writeは、旧値のfetch/eventを先に完了→CPU writeの順に固定する。例えばSCB0 tick14368の直前writeは当line、同tick writeは次回line0向け。palette pair fetchも同じ順。pixel群の4byteには当該境界までの旧RAMを使う。この順序は既存legacyのcatch-up契約と揃える。

2026-12-27の変更(#3877): 上の「同tick」は、writeが終わる`GS-TICKS`の1 tick前で比べる。境界ちょうどに終わるpalette・pixelへのwriteは、その境界のfetchに間に合う。SCBの行eventが同じ`GS-TICKS`に予約されている時だけ、従来どおりeventが先になる。

## 画素とfill

320はMSnibble→LSnibble、palette indexを読み、各RGBを横2pixelへ出す。640は2bit値へgroup8/12/0/4を加え、16色を一意にした独立fixtureで順序を検証する。SCBの320/640/fill/paletteは同じlineのlatched値を使う。

fillは320だけ。nonzero indexならlastを更新し、zeroならlastを出す。lastをRGB値で持つとpalette差替えとの意味が混ざるためindexで保持する。partial updateがsplitされても過去のpixel RAMを読み直してlastを再計算しない。lineをまたいでlastを継承しない。

先頭0については公開MAME seedモデルを互換方針として採用する。primary保証ではないことをAPI説明・試験名へ残し、通常fillと独立に試験する。比較した単純index0 seedは採用しない。

RAMに保存された予約bitは破壊しない。color word上位4bitはRGB解釈から除き、SCB bit4は通常のmode/IRQ/palette意味へ加えない。先頭0のMAME seedだけはraw bit4を含む公開32entry契約を対象にするため、その追加挙動を有効入力のApple保証とは分ける。予約bitがRAMに立っただけでCPUや表示を常時strict停止する仕様は加えない。

## floating bus とイベント時計

pixel fetch時は4byte最後、palette pair fetch時は後半colorのodd R byte、SCB fetch時はpair中odd SCBがPH0に見える互換モデル。h0..4/line200以降は直前CPU bus値を使う。浮いたread自身でbus latchを更新する前に返却値を決める。

SCB/paletteの状態を浮いたI/O read時に初めて追いつかせるだけだと、CPUが長い間I/Oを読まないとscanline IRQが遅れる。次SCB eventを既存GS-EVENTへ登録するか、clock advanceに同期する入口を作り、renderer/host window/SHOWの有無と独立に進める。IRQ callback内でvideo catch-up→さらに同eventへ再入する循環を避け、event更新責務を一箇所にする。

headlessではRGB描画を省略してもSCB/palette/bus/IRQのclock stateは進める。大きな時間skipでも次の状態を計算する際に、途中のIRQを取り落とさない。cacheが全validだからという理由でSCB/IRQ eventまで飛ばさない。

## 受入試験と実装分割

1. 独立画素fixture: 320 nibbles/横2倍、640全4group、row0/199、SCBの320/640混在、16paletteとRGB444各nibble、予約bitのmask。
2. 状態fixture: fillのbyte境界/partial split/line reset、先頭0互換モデル、SCB直前/同tick/直後write、palette pair途中更新と次line反映。
3. clock/bus/IRQ: 上表のtick、長cycle、frame wrap、palette/SCB/pixelのfloating read、even/odd SCB差、IEoff pending/enable/ack、SHR off、VBL192と表示199の両立。
4. integration: slow E1直接write、fast shadow write、C029 linearization/banklatch切替、borderの途中write、legacy回帰、headless大skip。
5. ROM/媒体: 固定入力でboot停止位置を再追跡し、RGB frameを保存して実表示を確認する。単に-4520が消えたことを描画成功にしない。

画素codec、走査/event、host RGB表示を子タスクへ分けると担当境界が明確になる。まず同期実装を正本にし、worker転送やcache最適化は同じfetch履歴から画素一致を確認できてから検討する。既存のSIGMA binaryをそのまま利用し、性能不足を測定する前に再buildやhost API変更を前提にしない。

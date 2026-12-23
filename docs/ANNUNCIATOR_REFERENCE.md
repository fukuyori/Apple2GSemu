# Annunciator出力の資料対応

2026-12-23、tque3612。ROM01のC058読出し停止に対し、AN0〜AN2の状態と出力通知を接続する根拠。外部周辺機器の動作を架空に生成しない。

## 一次資料

Apple IIgs Hardware Reference第2版（1989）、印刷165〜168（PDF189〜192）、図7-10、表7-13〜15を画像で照合した。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。既存画像`tmp/pdfs/gameport-189.png`〜`gameport-192.png`。本文がないtext cacheを仕様の根拠に使わない。

Annunciatorは4本の1bit出力。IIgsではSlotmaker ICが駆動し、基板J21の16pin DIP game connectorだけへ出る。背面9pin J9にAN0〜3は出ていない。以前のApple IIにあるSTROBE出力はIIgsのgame portにはない。

| 出力 | J21 pin | off access | on access |
| --- | ---: | --- | --- |
| AN0 | 15 | C058 | C059 |
| AN1 | 14 | C05A | C05B |
| AN2 | 13 | C05C | C05D |
| AN3 | 12 | C05E | C05F |

印刷166本文はaddress pairへの任意の参照で、低いaddressがoff、高いaddressがonと説明する。read/writeのどちらでも作用し、write data byteによってlevelを決めない。表7-15も同じclear/set関係。これはtoggle命令ではなく出力levelの設定であり、同じaddressへの繰返し参照はlevelを反転させない。

AN0〜2の状態をソフトウェアからreadbackできるとの規定はない。本文は状態を読めるannunciatorはAN3だけと説明する。従ってC058等の返却値をAN出力bitやreadyとして作らない。原本のこの節はC058..D read byte全体の確定値やpower/reset latch初期値を列挙していない。

## AN3と表示の共用

C05EはAN3=offかつDHIRES on、C05FはAN3=onかつDHIRES offという共用契約。既存`GS-MMU-DHIRES-SWITCH`はC05E/Fを処理しているため、AN0〜2用device wrapperでC05E/Fを横取りしない。

AN3状態はC046 bit5と対応する。Hardware印刷166の本文はRDDHIRESをC064と呼ぶが、C064は同じ資料の表7-15ではPDL0であり、記載が整合しない。Firmware Beta Appendix E（E-10〜11）のC046 AN3図と固定MAMEのINTFLAG読出しはC046 bit5で一致する。既存`src/interrupts.fs`はDHIRESの反転からAN3を合成しており、この状態を別の独立latchで二重管理しない。

## 参照実装との差・モデル方針

[MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`src/mame/apple/apple2gs.cpp`（BSD-3-Clause、R. Belmont）、私有cache `tmp/3164-mame-apple2gs.cpp`を照合した。

- `do_io`はC058..Dの偶数でfalse、奇数でtrueを保存し、game I/Oへ同levelを出力する。read経路・write経路の両方から呼ぶ。
- acceleratorを搭載しない通常readは副作用を適用したあとfloating bus byteを返す。これは原本の確定read値ではなく、機体互換方針として採用する。
- MAME machine resetはAN0〜3をfalseにして各出力へ0を通知する。今回のAN0〜2初期値0はこの互換方針に基づく。全実機のpower-on電気状態を測定したとは説明しない。既存AN3/DHIRESの初期方針を、この作業で暗黙に変更しない。
- ZipGSがunlockされた場合にはこのaddress帯に独自registerや副作用抑制がある。今回の機体はaccelerator非搭載なので、その特例値FF/00やunlock sequenceを導入しない。

既存Apple IIe repositoryの`src/memory.fs`も読み取りで比較した。同実装はVIDEO-SWITCHにC05EのDHIRESを持つが、AN0〜2の外部出力モデルは持たない。従ってそのまま使ってIIgs対応済みとしない。コードのコピーはしていない。

Firmware Reference Beta 10/24/1986 Appendix EのSETAN/CLRANというsymbol名は、C058等でコメントのclear/setと逆になっている。原本第2版のaddress表とlevelの説明を優先し、古いsymbol名から極性を推定しない。

## 実装・受入の提案

AN0〜2の3bit状態と、levelを外部へ通知できる出力hookを持つ。read/writeで対象bitだけを変更し、他の2出力を保持する。hookなしの環境でもstateとread副作用を省略しない。read値は既存floating bus providerから得る。write data値を無視してaddressだけからlevelを決める。

hookの引数、同level設定の通知回数、reset時の通知順はホストAPI方針として明記する。外部電気波形の実測と同一とはしない。未接続の出力先に対して架空の入力応答やIRQは作らない。機体接続でreset/attachを実行し、他deviceへ委譲するchainを保つ。試験は6address×read/write、同level反復、他bit保持、floating byte、hook、reset、C05E/F既存DHIRES保持を個別に確認する。


## 実装APIと検証

`src/annunciator.fs`はAN0〜2を別々のbyteで保持し、`GS-ANN-OUTPUT-XT ( high index -- )`へlevel変更時に通知する。同level設定の反復では通知せず、RESETは0/1/2の順に3本lowを通知する。外部電気波形そのものの保証ではない。coreは定義だけロードし、機体のcold resetでRESET/ATTACHする。

readはlevel更新・callbackのあとfloating providerを呼ぶ。providerがない場合はstrictとなるが、それまでの副作用を巻き戻さない。C05E/Fはこのwrapperで処理せず既存MMUへ渡す。専用独立試験138検査で全6addresses、read/write/data非依存、bit隔離、hook/時刻に依存しない通知順、chain、floating例外、AN3経路保持を検証した。ROMは300043命令で次のE1:C030 readへ到達した。

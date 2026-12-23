# C030 one-bit speaker資料対応

2026-12-23、tque3613。C030の状態と出力edgeを接続する根拠。状態の機能検証、PCM出力、実機アナログ音量は分ける。

## 一次資料と参照

Apple IIgs Hardware Reference第2版（1989）、印刷102〜105（PDF126〜129）と印刷168（PDF192）を画像照合した。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。画像は`tmp/pdfs/speaker-hardware126.png`／`speaker-hardware127.png`、`doc-hardware129.png`、`gameport-192.png`。印刷102図5-1は通常Apple II音とDOCが同じ内蔵speaker／audio amplifierを利用する構成を示す。

[MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`src/mame/apple/apple2gs.cpp`（BSD-3-Clause、R. Belmont）、私有cache `tmp/3164-mame-apple2gs.cpp`を照合した。既存Apple IIe repository `src/memory.fs`／`src/audio.fs`も読み取りで比較した。コードはコピーしない。

## 確定する作用と資料の相違

印刷103のone-bit sound節は、C030の**read／writeのどちらでもspeaker bitを反転する**と説明する。同じaddressの繰返しaccessでも毎回反転し、write dataの0/1によるlevel設定ではない。indexed addressingによる2回のswitchにも注意を促している。従って実際のbus accessごとに副作用を適用し、命令単位で一回へまとめない。

一方、印刷168表7-15のSPKR行はread-onlyと記す。詳述の印刷103およびMAMEのread/write両方から`do_io`へ入る実装と食い違うため、今回の機体では詳述側を優先する。この相違を隠して『全資料が一致』とは扱わない。

C030 readの返却byteをspeaker状態として使う根拠は、この一次記述にはない。固定MAMEの非accelerator経路はtoggle副作用後、通常のfloating bus byteを返す。これを既存floating bus providerへ委譲する互換方針とし、ready値やspeaker levelの固定byteで置き換えない。

Apple IIe実装はC030〜C03Fをspeaker aliasとして扱うが、IIgsではC03C..FはSound GLU、C038..BはSCCである。IIeのalias範囲をIIgsへ持ち込まず、今回のspeaker handlerはC030だけを処理する。

## C03C volumeとの結合

印刷105はC03C low4bitをvolume、0をlow、Fをhighとする。C030 bitがhighの間にC03C volumeを書き換えた際、どのclockでspeaker出力が変わるかまでは、この節に記述がない。

固定MAMEはC030 access時にbitを反転し、反転後highならその時点のC03C low4bitを出力levelへ、lowなら0へ設定する。C03C writeでは保持controlを更新するだけでspeaker levelを再計算しない。このためhighの間のvolume変更は次のC030 edgeまでspeaker出力へ反映されない。これは**固定MAME互換の出力方針**であり、実機アナログ回路を測定した結果として説明しない。

volume0でもC030 bit自体は反転する。出力levelが0のままであっても、論理状態の遷移とaccess時刻を保存すれば後続PCM処理へ渡せる。DOCのvolume・timer・IRQとC030 speaker bitを一つの状態に混ぜない。

## 初期状態と出力hook

MAMEは`machine_start`でspeaker stateとspeaker levelを0へ初期化する。`machine_reset`側に同じspeaker再初期化は見つからない。したがって0を機体のpower-on初期方針として採用できるが、あらゆるhost resetで実機speaker bitが0になるという一次保証にはしない。今回のcold機体resetではstate／level／access countを0、last tickを現在epochにし、callbackを呼ばない。これは初期化API方針である。warm host resetへの適用はtque3600に保持し、cold初期化を暗黙に再実行しない。

出力hookへlogical level、speaker state、GS tickを渡す設計なら、同levelのvolume0 toggleも時刻付きで観測できる。引数順、reset通知、access count、同tickで複数edgeがある場合の順序はホストAPI契約として記録する。GS tickはこのエミュレータのbus時刻であり、実機pinのサブcycle位相まで一致したとの意味ではない。

## 検証範囲

C030 read/writeの両経路、任意write byte、複数edge、floating読値、C03C volume0/F、high中volume変更のMAME互換動作、DOC/SCCへの委譲、source chain、power-on初期化を試験する。ROM起動の通過だけをspeakerの音質検証としない。今回hookが記録するedgeをPCMへ変換していなければ、可聴音を出したとの説明はしない。


rootはC030edge時volume sample保持の固定MAME互換を採用した。C03Cwrite単独でspeaker LEVELを変更しない。即時音量変化を行う一次保証が得られたという判断ではない。


## 接続と独立検証

coreは定義だけロードする。機体のcold device resetが`GS-SPEAKER-RESET GS-SPEAKER-ATTACH`を実行する。`GS-SPEAKER-OUTPUT-XT ( level tick -- )`はvolume0でも全C030edgeで通知する。`LEVEL`は音量DACの4bit codeであり、校正した振幅値ではない。`STATE/LEVEL/EDGES/LAST-TICK`を別々に保持する。readはtoggleと通知後にfloating providerを呼び、その例外までの副作用は巻き戻さない。

独立1659検査成功。read/write/data非依存、volume0、音量の次edge反映、時刻、reset、chain、SCC/RTC/DOC/IRQ保持を含む。機体試験68検査成功。ROMの16bit LDAはC030の最初のedgeを成功させ、続くC031で例外になった。edge1、volume code5、tick8282208を記録し、失敗命令を完了命令へ加算しない。可聴PCMはP5の後続であり、この検証で音が出たとは説明しない。

# Super Hi-Res表示

根拠・資料差は[SHR_REFERENCE.md](SHR_REFERENCE.md)、採用した位相は[SHR_DESIGN.md](SHR_DESIGN.md)。320/640の行混在、RGB444、fill、HBLのSCB/palette捕捉、floating bus、SCB IRQを実装する。NTSCの既存912tick/262lineを使い、SHR200lineに合わせてVBLを200へ移動しない。

## 出力とメモリ

`GS-VIDEO-RGB`は640×200、1pixel4byteのlittle-endian $00RRGGBB。`GS-RGB32@/!`を使い、64bit Forth cellをpixel幅にしない。320は各pixelを横2回、640は一度出す。RGB444の各nibbleは17倍して8bitへ展開する。

`GS-SHR-LOGICAL@ ( logicalE1offset -- byte )`は2000..9FFFを、内部のeven面2000/odd面6000へ変換してphysical slow E1 RAMを読む。CPUのC029 linearizationやbank latchをvideo DMAへ再適用しない。video読出しはguest bus/GS-TICKを呼ばず、CPUのlast-dataやcycleを変更しない。

pixelは上位nibble/上位2bitから先に出す。640のpalette groupは後年のApple二資料に合わせ8/12/0/4。固定MAME rendererの0/4/8/12へ合わせて期待画像を作らない。

320 fillは最後のnonzero indexを保持し、byteや部分更新をまたいで継続する。lineごとにseedを更新し、前lineの最後の色を持ち越さない。原本が不定とする先頭0にはMAMEの公開seedモデルを使う。これは実測由来とsourceが記す互換モデルで、測定条件やROM01全VGCの保証は公開されていない。reserved SCB bit4を使う場合も同モデルとして扱う。

## 時刻とIRQ

各lineは60fetch event。対象visible行の前raw行cycle46..48でodd SCB、49で実SCBとodd byte、50..57でpalette8組、58..64でodd SCB、現在raw行cycle0でodd SCB、1..40でpixel4byte群を捕捉する。SCB0=14368、palette0=14382、pixel群0=14606。cycle42の伸長を含む既存位相との対応であり、Apple一次表の絶対tick値とは区別する。

`GS-SHR-TO ( tick -- )`が単調に状態を進める。CPU write前のcatch-upは、writeが終わるtickの1つ前までの旧値を先に取り込む(#3877)。捕捉済みのSCB/palette/pixelを後のRAM変更で読み直さず、描画済みRGBを再着色しない。floating busもこのcapture値を使い、blankでは直前CPU bus値を返す。過去時刻の履歴読出しは提供しない。

rendererを呼ばなくてもSCB IRQが進むよう、次にIRQを要求するSCBの期限だけをGS-EVENTの1slotに登録する。SCB bit6で`GS-SHR-IRQ-XT ( -- )`を呼び、機体接続ではVGC pending bit5をsetする。IEは別にgateし、C02E/F/C032によるack後は次SCB eventまで再生成しない。callback再入はtargetを合流し、direct TOで先行した後の古いscheduled callbackは同じIRQを重複生成しない。

`GS-SHR-MODE! ( newC029 tick -- )`は旧modeをcatch-upしてからbit7を更新する。同じbit7の再writeやlinearization変更でpaletteをresetしない。無効化するとSCB eventをcancelし、既存VGC pendingはIRQ側のackまで保持する。

## 行単位の処理

2026-12-25。`GS-SHR-TO`は、期限の来たstageを行ごとにまとめて進める。取得時刻は`GS-SHR-PROCESS`のstageと同じで、行の途中まで進んだ場合はstage単位に戻る。guestのvideo memory書込みは先に`GS-SHR-TO`を呼ぶため、まとめた区間の中で入力は変わらない。例外は高速コアの`N-SHR-W`で、まとめた区間に含まれない行の画素だけを、呼ばずに書く([PERFORMANCE.md](PERFORMANCE.md))。前回の描画と画素・palette・SCBが同じ行は、画面へ書き直さない。

eventは、IRQを要求するSCBの時刻(なければその画面の最終行)にだけ入れる。それ以外の行の状態は遅れるため、変数を直接読む診断は先に`GS-SHR-CATCH-UP`を呼ぶ。`GS-SHR-SCB-FETCHES`と`GS-SHR-PIXEL-GROUPS`は読む前に自分で追いつく。

`GS-SHR-STAGED`をTRUEにすると、1行ごとにeventを入れる従来処理になる。`test-shr-batch.ps1`は両方を同じ乱数操作で動かし、IRQの時刻・読取り値・画面・内部状態を照合する。画面へ書くプログラムを高速コアで動かし、CPUの状態と時刻も照合する。

## MMU・legacyとの接続

従来どおり`GS-VIDEO-TIMING-RESET GS-VIDEO-ATTACH`で明示接続する。coreをloadしただけでbusやSCB eventを開始しない。C029の変更後hook、slow E1/fast shadowの変更前hook、floating bus、VGC callbackを接続する。繰返しATTACHは接続済み状態をresetしない。

legacyの560×192 index出力は維持する。共通RGB面ではx40/y0へ配置し、SHRと同じraw top16の行番号を使う。mode切替後はlegacy cursorを現在tickの後へ進め、過去のSHR期間を新しいlegacy状態で描き直さない。最後のC029だけを見てframe全体を再変換する方式は採らない。

この640×200面はactive表示の合成面。legacyの左右余白と下8行は表示上のgeometryで、物理border全区間の波形ではない。C034の固定16色・出力slotごとの色/mode captureと704×232可視cropを別moduleに実装した。[borderの契約と制限](BORDER_REFERENCE.md)を参照。native windowのcrop/aspectとmouse/GUIの実操作はP3統合3113で行う。

C02Aは16bit NEWVIDEO accessの上位byteとして、固定MAMEの`do_io`に合わせread=floating/write=副作用なし。C029値やslotを高byteで更新しない。実loaderのnative16bit LDAがC029→C02Aを読む停止ログと、独立のCPU実行で確認する。

## 検証

```powershell
pwsh -NoProfile -File scripts/test-shr.ps1
pwsh -NoProfile -File scripts/test-shr-batch.ps1
pwsh -NoProfile -File scripts/test-shr-independent.ps1
pwsh -NoProfile -File scripts/test-shr-integration.ps1
```

作者1192、独立34814、MMU/shadow/IRQ/mode/legacy/C02A接続48検査が成功。legacy表示順181、時刻50958(#3877の後は接続58、独立34815、表示順197、時刻50961)、cache7311592、renderer323076、shadow395149も成功した。独立fixtureは一次仕様の固定値と採用モデルを区別し、全32768byteのphysical配置、同tick前後、partial fill、palette捕捉、IRQ/ack、表示199とVBL192、大skipを検査する。

最初の実媒体診断は「Welcome to the IIgs / System 6.0.1」の640mode起動画面を取得した。3267420命令で0074F7のLDA C029後半C02A readがstrict停止した段階であり、デスクトップの起動成功ではない。C02A接続後の停止位置はROM診断へ別途記録する。

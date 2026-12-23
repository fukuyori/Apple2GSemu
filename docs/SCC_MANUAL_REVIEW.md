# SCCマニュアル照合記録

2026-12-23、tque 3559／3181。資料と変更前の`src/scc.fs`を照合した記録。実装の試験結果は [SCC.md](SCC.md) を参照する。

## 取得元と版

- Zilog公式URL `https://www.zilog.com/docs/serial/scc_escc_um.pdf` は、2026-12-23のWeb閲覧と直接取得で取得できなかった。直接取得はHTTP 403。公式配布ファイルとのバイト一致を判定できるデータは得られていない。
- 代わりに [WinSystems公開のZilogマニュアル複製](https://resources.winsystems.com/software/scc_escc_um.pdf) を取得した。表紙と本文の版は **UM010901-0601**、317 PDFページ。表紙、表2-7は画像でも読んだ。1986年の原版や後年のUM010902以降とは区別する。
- 保存先 `tmp/pdfs/winsystems-scc_escc_um.pdf`、SHA256 `70A4102BB562472510E0AE2B7FC8A126FF330ACA67B2ED282055FE4B40434A78`。著作権表示を保持し、PDFをGit登録しない。コードの移植は行っていない。

この資料はZilogが著した仕様書の公開複製として使用する。公式サーバーから取得したファイルとは説明しない。公式ファイルの取得成功を今回の照合の成立条件にはしない。

## リセット表

印刷2-15、表2-7（PDF34ページ）。bit順はD7からD0。`X`を0や保持保証と読み替えない。

| 対象 | Hardware RESET | Channel RESET |
| --- | --- | --- |
| WR0 | `00000000` | `00000000` |
| WR1 | `00X00X00` | `00X00X00` |
| WR2 | `XXXXXXXX` | `XXXXXXXX` |
| WR3 | `XXXXXXX0` | `XXXXXXX0` |
| WR4 | `XXXXX1XX` | `XXXXX1XX` |
| WR5 | `0XX0000X` | `0XX0000X` |
| WR6/7 | `XXXXXXXX` | `XXXXXXXX` |
| WR7' | `00100000` | `00100000` |
| WR9 | `110000XX` | `XX0XXXXX` |
| WR10 | `00000000` | `0XX00000` |
| WR11 | `00001000` | `XXXXXXXX` |
| WR12/13 | `XXXXXXXX` | `XXXXXXXX` |
| WR14 | `XX110000` | `XX1000XX` |
| WR15 | `11111000` | `11111000` |
| RR0 | `X1XXX100` | `X1XXX100` |
| RR1 | `0000011X` | `0000011X` |
| RR3 | `00000000` | `00000000` |
| RR10 | `0X000000` | `0X000000` |

WR7'は85C30/ESCCだけに存在する。初期の基本SCCモデルへこの拡張を自動追加する根拠にはしない。RR0の入力状態とRR1 bit0は、定義済みbitのリセットと別の環境・状態方針で扱う。

表中のXについて、実装が既存値の保持や初回0を選ぶなら、それは決定的に試験するためのモデル方針であり、実機のリセット保証ではない。特にWR2/12/13のXは「必ず設定値を保持する」の証明にならない。ソフトウェア設定前のWR12/13 readbackをstrict errorにする既存境界は維持できる。

変更前の一括消去には、WR4 bit2、hardware resetのWR11、hardware/channel resetのWR14の定義済みbitの不一致がある。WR10はhardware/channelの相違も区別して扱う。

印刷5-14、§5.2.12（PDF121ページ）は、WR9のForce Hardware Resetが通常のhardware resetと異なり、MIE・Status High/Low・DLCに同時指定値を反映すると明記する。表のWR9値だけでソフトウェアC0 resetを全0制御へ置換しない。channel resetではWR9のinterrupt controlも同時に設定する。NMOSのD5はreservedで常に0を書き、CMOS/ESCCのsoftware-IACKと混ぜない。

## ポインタ、読み出し、IRQ

- 印刷2-12、§2.3.4（PDF31ページ）：ポインタはchipに1組。次のcontrol accessで消費し0に戻る。data直接アクセスはポインタに影響しない。実装の共有方針と一致。
- 印刷2-13、表2-5（PDF32ページ）：基本SCCでは4→RR0、5→RR1、6→RR2、7→RR3、9→RR13、11→RR15、14→RR10。85C30/ESCCではWR15とWR7'により意味が変わる。既存の拡張strict境界と整合する。
- 印刷2-16、表2-8（PDF35ページ）：優先順はA RX、A TX、A external、B RX、B TX、B external。実装と一致。
- 印刷2-18、§2.4.4（PDF37ページ）：IE、IP、IUSは別。MIEで全要求出力を許可し、IUSはackで設定、Reset Highest IUSで解除する。通常のRR3読み出しはackではない。
- 印刷2-21、§2.4.6.1–3（PDF40ページ）：RR2Bの通常readはVISに関係なく最高優先のpending statusを含む。hardware ack後も割り込み原因を解除する必要がある。CMOS/ESCCのsoftware ackはD5=1時のRR2 readで起き、A readなら未修飾vector、B readならstatus付きvectorを返す。
- 印刷5-24、§5.3.3（PDF131ページ）：pendingなしのRR2Bはlow=`06`、high=`60`をvectorに合成する。これらのcodeとstatusのbit順は現在のvector表と一致。
- 印刷6-36、SCC Interrupt Operation（PDF171ページ）には、ackではIPを解除せず、原因の解消または専用commandで解除すると明記されている。

変更前の`GS-SCC-ACK`はPENDINGを残す一方でREQUESTSを消す。これにより、原因が残ったままIUSを解除しても同じsourceから再要求せず、RR2Bもそのsourceを飛ばす。ackでREQUESTSを消さず、原因解除時に消す必要がある。手製試験で「ack→RR2B」「原因を残してReset Highest IUS」「原因を消してReset Highest IUS」を別々に検査する。

software-IACKをstrict errorで留保する場合、BだけでなくRR2Aのreadにも境界を適用する。NMOS基本モデルではD5をreservedとして扱う方針と、CMOS拡張を将来実装する方針を区別する。

## 外部statusと実機の境界

印刷2-31～33、§2.4.9（PDF50～52ページ）は、WR15で選んだstatusのlatchが同時に閉じること、WR1 external IEが0でもlatch自体は働くこと、CTS/DCDの持続変化に対して二つのReset External/Status commandでlatchを開く手順を説明する。既存モデルの二段階解除を裏付ける。BREAKはlatch中でも両遷移を捕捉する特例があり、一般の端子snapshot処理だけで完全再現したことにはならない。

初期の端子注入は互換環境の方針である。資料だけでは実際のROM01搭載chip revision、実機の無接続端子level、電気的なreset期間の一致を断定できない。今回の作業はROM起動用の論理モデルを対象とし、実機の波形や通信を再現したものとは扱わない。これらを製品の受入条件にする必要が生じた時点で、対象実機・測定方法・担当をレモンと決める。


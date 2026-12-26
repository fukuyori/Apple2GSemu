# 機体とVGCの割り込み状態

2026-12-23、tque 3585／3586／3587。一次資料と互換方針の区別は [IRQ_REFERENCE.md](IRQ_REFERENCE.md)。

`src/interrupts.fs`はVBL/quarterとVGC second/scanを別のpending・IE・IRQとして持つ。core loaderへの登録だけでは接続せず、機体resetが明示接続する。source bitはSCC=1、ADB=2、board=4、VGC=8で、各deviceは自分の要求だけを変更する。

## レジスターと解除

| 対象 | 動作 |
| --- | --- |
| C041 | VBL IE08、quarter IE10を保持。変更時に既存pendingを再評価する互換方針。Mega II mouseの有効化と上位reserved bitは変更前にstrict診断 |
| C046 | VBL/quarter pending、AN3（既存DHIRESの反転）、Mega II mouse状態と機体全体のIRQ bit0を合成。readではclearしない |
| C047 | read/writeともVBL/quarter pendingと当該要求だけをclear。read返値はMAME互換のfloating busで、statusのechoにはしない |
| C023 | second pending40、scan pending20とIE04/02を保持。対応statusとIEのANDからIRQ80を生成。writeはIEのみ更新 |
| C032 write | bit6=0でsecond、bit5=0でscanをclear。1で保持するのは原書本文とMAMEに沿う互換方針。原書表のundefined表記との相違は参照記録に残す |
| C032 read | 浮動バスの値(`GS-MMU-FLOAT`)を返し、pendingを解除しない(3909)。資料に読出しの値の記載はなく、MAMEの固定revisionに合わせた互換方針。KEGSは0を返す。Super Mario Bros.が読む |
| C02E/C02F read | 既存のvideo callbackからscan pendingだけを解除 |

CPUのI flagは要求線の表示に影響しない。IE offでもpendingは立ち、enable/disableでpendingを捨てない。C047はVGC/SCC/ADBを、C032はVBL/quarter/SCC/ADBを解除しない。Mega II mouseは初期非接続の入力状態とし、ADB mouseへaliasしない。

## 時計とAPI

| API | 契約 |
| --- | --- |
| `GS-INT-RESET` | 自分の予約eventを解除し、IE/pendingを0へ。現在tick以降の周期を登録。他deviceの要求は変更しない |
| `GS-INT-ATTACH` | MMU chainとscanline ack callbackへ接続 |
| `GS-INT-SYNC` | 診断で直接tickを変更した場合にもcatch upし、古い予約を取り消して再登録。時刻逆行はGS-BAD-TIME |
| `GS-INT-IRQ-XT` | VBL/quarterの要求通知 `( asserted -- )` |
| `GS-VGC-IRQ-XT` | second/scanの要求通知 `( asserted -- )` |
| `GS-VGC-SCAN-EVENT` | scanの論理入力。現在のlegacy rendererからSHRのscan IRQを偽造しない |
| `GS-VGC-ACK-SCAN` | scan pendingのみ解除 |

周期は単一の所有event slotで管理し、画面送信やI/Oのpollに依存せず共通時計で発生する。reset時はslotのcallbackを照合し、別deviceが再利用したslotを消さない。

- VBLは既存videoのrising境界**189358 mod 238944 ticks**に合わせる。
- quarterは**16 frames＝3823104 ticks**、global frame phase0へ合わせる。
- secondはreset tickを基点に**ceil(n × 28636363 / 2) ticks**。RTC secondsを書き換えてもphaseを変えない。

これらは既存のMAME比較時計に沿う互換位相であり、実機の全電気位相を測定した数値ではない。大量tickの直接catch upでも経過したpendingを保持し、次回dueを未来へ進める。SHR画面のSCBによる実scan event生成は、SHR rendererの実装範囲へ残す。

## 試験とROM

```powershell
pwsh -NoProfile -File scripts/test-interrupts.ps1
```

**98 checks PASS**。VBL前後、IE offのpending、再enable、C047両clear、quarter境界、1Hzの有理数境界、VGC片側clear、全gate組合せ、SCC同時要求保持、AN3、counter scan ack、catch up、時刻逆行、予約slot保護を独立に検証した。IRQ出力とpendingの違いを別々に照合した。

ROMの最初のC046 read時点ではVBLを13frame分経過しており、IE0でもpending08が残る。ここを0で置換せず再現した。SRQ mask追加後は109909命令まで進み、次はADB command09によるMCU RAM $0051の状態要求で停止する。詳細は [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)。

# P1バス・時刻基盤

2026-12-18、tque 3100。

`src/apple2gs.fs` をリポジトリルートからロードし、`ALSO GS` で語を参照する。24bitアドレスは65536個の256byteページへ分解する。read/write表を分け、RAM・読取専用ROM・明示的alias・I/Oフックを設定できる。既存IIeコードはコピーしていない。

| 操作 | 契約 |
| --- | --- |
| `GS-BUS-C@ ( addr24 -- u8 )` / `GS-BUS-C! ( u8 addr24 -- )` | 論理CPUサイクルを1進め、分類された時刻費用を加算してからメモリ/I/O転送する |
| `GS-BUS-PEEK` / `GS-BUS-POKE` | 診断・試験用。時刻・I/O副作用なし。POKEはROMバッファにも書けるためゲスト命令から使用しない |
| `GS-MAP-RAM/ROM ( host address length class -- )` | guest address/lengthは256byte境界、classは0=fast/internal/ROM、1=slow、2=I/O slow、3=fast RAM |
| `GS-MAP-IO ( address length -- )` | I/Oフックへ委譲。PEEK/POKEではthrow |
| `GS-BUS-RESET` | 高速4 MiB、低速E0/E1、ROM FE/FFの基礎領域を設定。ROM内容はFF初期化 |
| `GS-BUS-TEST-RAM` | CPU試験専用。heapに16 MiBを一度確保し、全24bit空間をRAMへ写像する |

未写像領域は `GS-UNMAPPED` をthrowする。これは未実装アクセスを検出するP1の診断動作であり、実機のopen-busを再現した仕様ではない。ROMファイルの読込み、00/01バンクのROM出現、Language Card、shadow、soft switch、各I/OレジスターはP2以降で実装する。E0/E1と高速00/01は独立バッファであり、shadowはまだ行わない。

P2追記：上記はP1基礎マップの契約。`GS-MMU-RESET` で別途 [MMU.md](MMU.md) のMMU、LC、shadow、速度区分を有効にできる。バスにはread/write別分類、成功RAM書込み後の複写、vector pull専用の任意hookを追加した。基礎マップとMMUは自動的には切り替えない。初期ROMの読込み・停止記録は [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md) を参照。

`GS-CYCLES` は論理CPUサイクル数、`GS-TICKS` は整数の時刻。`GS-COST! ( ticks class -- )` で分類ごとの費用を設定する。既定の各1 tickは**単体試験の抽象時間**であり、IIgsの周期ではない。別途追加した [COMPAT_CLOCK.md](COMPAT_CLOCK.md) の互換時計ではrefresh要求・slow同期・周期延長を扱う。これは参照観測に基づくモデルであり、実機の全位相と一致したとの検証ではない。

`GS-EVENT-AT ( at xt -- slot )` で最大64件のイベントを登録し、`GS-EVENT-CANCEL ( slot -- )` で取り消す。過去時刻は拒否し、同時刻はスロット順で処理する。イベントを台帳から除去してから呼ぶため再登録できる。イベント内からGS-TICKを再帰実行することは禁止する。イベントの観測時刻はGS-TICKSを使う（複数サイクルをまとめたGS-TICKではGS-CYCLESは要求分を先に加算する）。デバイス固有のIRQ優先順は別途実装する。

## 自動検証

```powershell
pwsh -NoProfile -File scripts/test-bus.ps1
```

35 checks：ページ/バンク境界、24bit wrap、untimedアクセス、RAM alias、ROM保護、I/O副作用回数、分類別の注入費用、未写像・不正設定・負時間の拒否、同時刻イベント・取消しを確認する。CPU命令試験・ROM起動・実機時刻の照合ではない。

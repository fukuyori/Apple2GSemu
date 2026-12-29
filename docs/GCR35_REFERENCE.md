# 800K・3.5インチ GCR codecとtrack layout

2026-12-24、3784。対象は80cylinder・両面・GCRの800K profile。400K片面、1.44M MFM、コピー保護形式や実driveの回転揺れはこのcodecの対象に含めない。

## 照合した固定参照

GitHubのMAME revision `8d21d5fd131a4382efb0144ca76be77fc57e3c14`を取得し、file先頭のBSD-3-Clauseと著作権者を確認した。GitHub以外の新規外部アクセスは行っていない。

- [ap_dsk35.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/lib/formats/ap_dsk35.cpp)：zone数、logical sector順、physical interleave、tag/dataの区分。O. Galibert / R. Belmont。cache `tmp/gcr35-mame-ap_dsk35.cpp`、SHA256 `A4A1FDAA01629144945C717E062605F4DB877FC892304BFD07A764BB1EF46BA2`。
- [flopimg.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/lib/formats/flopimg.cpp)：`gcr6_encode/decode`（約519行）、`build_mac_track_gcr`（2117行）、`extract_sectors_from_track_mac_gcr6`（2305行）。Olivier Galibert。SHA256 `EAA0245696628FCBBF3074FBDFAE1A3A04F4C9AC2F71ACF9F97B87F5F9748C23`。前段3780で取得した`tmp/gcr-mame-flopimg.cpp`を再利用した。

64値のGCR alphabetは既存`src/gcr.fs`と共有し、[BSD attribution](../licenses/mame-gcr-BSD-3-Clause.txt)を保持する。Forthと合成fixtureは独自に作成した。以下のlayoutは固定参照の互換profileであり、一次資料や実機測定から全diskの形式を保証したものではない。

## 524byteから703byteへの変換

入力は先頭12byteのtagと、その直後の512byteのdata。5.25インチのaux86や342値のXOR連鎖は使用しない。

checksum状態`ca/cb/cc`を0で始め、入力を3byteずつ174組、その後2byteの最終組として扱う。各組でccを8bit左rotateし、次を計算する。加算のcarryは、8bitへ切り詰める前の値から取る。

1. `sumA = ca + a + (rotatedCC & 1)`、新caはsumAの下位8bit。符号化用aは入力a XOR rotatedCC。
2. `sumB = cb + b + (sumA >> 8)`、新cbはsumBの下位8bit。符号化用bは入力b XOR 新ca。
3. 最終組以外は`cc = rotatedCC + c + (sumB >> 8)`の下位8bit。符号化用cは入力c XOR 新cb。

3byteの上位2bitを1つの6bit値にまとめ、その後a/b/cの下位6bitを並べ、各値をalphabetへ写す。最終組では入力c=0として上位bit用の計算を行うが、cの下位6bit symbolを出力しない。最終組のccはrotateのみで、入力cとcarryを加えない。

174×4 + 3 = 699symbols。末尾に最終ca/cb/ccを同じ4symbolへ写したchecksumを付け、計703byteとなる。decoderは最終組のcの下位symbolが省かれているものとして扱い、cは復元結果へ含めない。最終組のcにだけ関係するpadding bitは、参照と同様にdataの判定へ使わない。

逆引きでは不正symbolを独立sentinelで識別する。全symbolと3byte checksumを検査してから、524byteをdestinationへ移す。失敗時はdestinationを変更しない。source/destinationの重複にも対応する。

## geometryと並び

| cylinder | sectors/head | BUILD cells |
| --- | --- | --- |
| 0〜15 | 12 | 76950 |
| 16〜31 | 11 | 70672 |
| 32〜47 | 10 | 64233 |
| 48〜63 | 9 | 57749 |
| 64〜79 | 8 | 51387 |

BUILD cellsはMAMEの整数式`30318342 / rpm`に対応し、rpm表は394/429/472/525/590。GS tickへの時刻換算はcodecで行わない。raw bit列は1cellを1byteの0/1で表す。

logical sector順はcylinder→head0/1→sector0..ns-1で、両面合計1600×512byte。physical slot順は次のとおり。

| ns | slot順のlogical sector番号 |
| --- | --- |
| 12 | 0,6,1,7,2,8,3,9,4,10,5,11 |
| 11 | 0,6,1,7,2,8,3,9,4,10,5 |
| 10 | 0,5,1,6,2,7,3,8,4,9 |
| 9 | 0,5,1,6,2,7,3,8,4 |
| 8 | 0,4,1,5,2,6,3,7 |

headerはGCR symbol5個で、track下位6bit、sector、side、info、XOR checksumを表す。side bit0はtrack bit6、bit5はhead。800K BUILDのinfoは22(hex)。header decoderはこのnormal形以外のside bitを拒否し、sectorがそのtrackの範囲内であることも検査する。

## BUILDと循環DECODE

trackのpregapは`cells - 6208*ns`。1sectorの6208cellは次の並び。

1. 384cellのsync（FF3FCF/F3FCFFの48cell組を8回）。
2. D5AA96、header5symbols、DEAAFF：88cell。
3. 同じ48cell syncを1組。
4. D5AAADとGCR sector spare：32cell。
5. 703symbolsのpayload：5624cell。
6. DEAAFFFF：32cell。

pregapの48cell未満の端数も固定参照のlow-bit順に一致させる。DATA-BITは703byte payloadの先頭、HEADER-BITはaddress prologueの先頭。data prologueはDATA-BITの32cell前となる。

DECODEは24〜100000の実cell数を受け、BUILDの既定cell数との完全一致を要求しない。indexをまたぐ24bit prologueも探索し、header後から次address prologueまでの間でdata prologueを探す。受け入れるfieldは1周内に収まり、指定track/head、info22、sector spare、header/data checksum、DEAA epilogueを満たす必要がある。有効な同sectorの重複を拒否し、全nsが揃った場合だけlogical順の524×ns byteをdestinationへ移す。失敗時はdestinationを変更しない。

## API

`INCLUDE src/gcr35.fs`を明示する。既存のalphabetが無ければ`gcr.fs`も明示ロードする。core loaderへは追加せず、BASEとsearch orderを戻す。scratchを持つ主VMの同期用であり、再入・同時呼出しには使わない。

| API | stack |
| --- | --- |
| GS-GCR35-ENCODE | `( src524 dst703 -- )` |
| GS-GCR35-DECODE | `( src703 dst524 -- valid? )` |
| GS-GCR35-SECTORS | `( track -- ns )` |
| GS-GCR35-BLOCK | `( track head sector -- lba )` |
| GS-GCR35-PHYSICAL-SECTOR | `( slot track -- sector )` |
| GS-GCR35-CELLS | `( track -- defaultCells )` |
| GS-GCR35-DATA-BIT / HEADER-BIT | `( slot track -- bitOffset )` |
| GS-GCR35-ENCODE-HEADER | `( track head sector info dst5 -- )` |
| GS-GCR35-DECODE-HEADER | `( src5 -- track head sector info valid? )`。失敗は`0 0 0 0 false` |
| GS-GCR35-BUILD-TRACK | `( srcSectors524 track head dstBits -- cells )` |
| GS-GCR35-DECODE-TRACK | `( srcBits cells track head dstSectors524 -- valid? )` |

geometry/BUILD/header encodeの引数不正は-4940。decoderは不正入力をfalseで返す。callerはsector数とCELL数から必要なbuffer容量を用意する。`GS-GCR35-MAX-CELLS`は100000で、BUILD最大値は76950。tagを保持しない媒体への書戻しでtagを捨ててよいかは、このcodecでは決めない。

## 合成試験

手計算のzero/FF/末尾bit vector、tag→data境界をまたぐramp先頭20symbol、256種類のuniform、703箇所の不正symbolによるdestination不変、全1600LBA、zoneの固定物理順、固定headerを検査する。trackは全zone両head、prologueのindex跨ぎ、1cell長の変化、metadata/sector spare/checksum/epilogue/重複の拒否を含む。

```powershell
pwsh -NoProfile -File scripts/test-gcr35.ps1
```

mainがsource固定後に直列実行し、642306検査が成功した。入力指紋一致、stderr空、専用process終了を確認。証跡は`build/gcr35-f540919ab4294448881d92fc8d3bfbd9/result.json`。実媒体とIWMとの結合は別の受入で扱う。

## 3:1の並び(2026-12-28)

標準は固定MAMEと同じ2:1。`GS-GCR35-3TO1`を真にすると、新しく作るtrackを3:1で並べる。実行ファイルでは`--interleave3`(スクリプトは`INTERLEAVE3`)。参照実装にない並びで、headerのsector番号はどちらも正しいため、ゲストは区別なく読める。2IMGの内容は変わらない。

理由: SilpheedのローダーはProDOS 16で1KBごとに約10msの処理を行う。ROMの復号約8.8msと合わせて約21msかかり、2:1の次のsector(13.4ms後)に約8ms間に合わず、毎回1回転(約140ms)待つ。読込み時間の約64%がこの待ちだった。

同じ操作での比較(ゲスト時間、窓なし。Thexderは同じ画面が出るまで、約0.8秒刻み):

| | 2:1 | 3:1 | 4:1 |
|---|---:|---:|---:|
| Silpheed、最後の交換が終わるまで | 230秒 | 157秒 | 178秒 |
| Thexder | 80秒 | 59秒 | 69秒 |

書込みと保存は2026-12-29に確かめた(#4153、窓なし)。空のProDOSディスクに、BASICから4,096 byteと32,768 byteのファイル、プログラムを書いて保存した。保存した2IMGを別の道具で読むと、3:1と2:1でファイルの中身が一致し、書いた4,096 byteの並びも正しく、ブロックの重複や割当ての誤りはなかった。起動し直して読んでも、4,096 byteすべてが一致し、プログラムも動いた。
| Arkanoid II | 68秒 | 71秒 | 73秒 |

続けて読むソフトは遅くなるため、標準にはしない。保存した状態から続ける時は、保存した時の並びを使う。

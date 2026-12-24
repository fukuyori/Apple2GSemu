# 5.25インチ16-sector GCR codecの根拠

2026-12-24、3780。256byte sectorの4-and-4 / 6-and-2を明示ロードする独立codec。ROMやdisk imageの内容を含まない。track化、DOS/ProDOS sector順、prologue/epilogue、同期gap、flux/IWMへの接続は別の担当範囲。

## 固定参照とライセンス

GitHubのMAME revision `8d21d5fd131a4382efb0144ca76be77fc57e3c14`を読み、各fileのBSD-3-Clause表示と`docs/legal/BSD-3-Clause`を確認した。GitHub以外への新規アクセスは行っていない。

- [ap2_dsk.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/lib/formats/ap2_dsk.cpp)：16-sector encodeの627〜645行、decode_sector_dataの674〜698行。Olivier Galibert / R. Belmont。cache `tmp/gcr-mame-ap2_dsk.cpp`、SHA256 `506EECD8032A9D9163B0EC60011BBDA1A1FEF2B9F029EDD065F1B768824352B6`。
- [flopimg.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/lib/formats/flopimg.cpp)：4-and-4の540〜548行、6-bit alphabetの976行以降。Olivier Galibert。cache `tmp/gcr-mame-flopimg.cpp`、SHA256 `EAA0245696628FCBBF3074FBDFAE1A3A04F4C9AC2F71ACF9F97B87F5F9748C23`。

64byte alphabetだけを転記し、著作権者と[BSDライセンス](../licenses/mame-gcr-BSD-3-Clause.txt)を保持した。Forthの実装・試験は独自に作成した。参照実装との対応であり、一次資料や実driveの電気動作を検証したという意味ではない。

## sectorの並びとchecksum

`swap2`を下位2bitの交換（0→0、1→2、2→1、3→3）とする。最初の86個は、同じindexから86byteずつ離れた3byteの下位bitをまとめる。

`aux[i] = swap2(src[i]) | swap2(src[i+86]) << 2 | swap2(src[i+172]) << 4`

最後の項は`i<84`のときだけ使う。encoderのaux84/85の上位2bitは0。decoderは、参照と同様に実データへ対応しないこの2組を捨てる。alphabetとchecksumが成立する別のpaddingを、独自の不正条件にはしない。

packed列はauxのindex0〜85、その後srcのindex0〜255を2bit右shiftした値で、合計342個。前値の初期値を0とし、各packed値と前値をXORしてalphabetへ写す。末尾は最後のpacked値をalphabetへ写す。符号化されたsectorデータは342+1=343byte。checksumは全packed列を経由した値と照合する。

固定参照の逆引き表は不正codeにも0を返すため、codecでは不正codeを別sentinelで区別する。全symbolとchecksumを照合してから256byteを書き戻し、失敗時はdestinationを変更しない。

4-and-4は`hi=(byte>>1)|AA`、`lo=byte|AA`。decoderは両byteの固定AA bitが成立することとbyteの範囲を検査する。

## API

coreをロードした後、`INCLUDE src/gcr.fs`を明示する。core loaderへ自動追加しない。ロード前のBASEとsearch orderへ戻す。

| API | 契約 |
| --- | --- |
| GS-GCR-44-ENCODE | `( byte -- hi lo )`。入力の下位8bitを符号化 |
| GS-GCR-44-DECODE | `( hi lo -- byte valid? )`。byte範囲外・固定bit違反は`0 false` |
| GS-GCR-ENCODE-62 | `( src256 dst343 -- )`。必要なbuffer容量は呼出側が用意 |
| GS-GCR-DECODE-62 | `( src343 dst256 -- valid? )`。不正symbol/checksumはfalse、dst256を保持 |

両bufferの重なりも、全packed列を内部342byte scratchへ置くことで扱う。主VMでの同期呼出し用であり、scratchを共有する再入・同時呼出しは行わない。

## 独立期待値

試験はroundtripに加え、codecのalphabetや内部packing関数を参照しない期待列を持つ。

- zero：343byteすべて96。
- FF：先頭FF、index84と86がED、末尾FF、ほか96。
- ramp 00〜FF：先頭9D、auxの通常区間はE6/FF交互、index85=AC、86=B2。上位6bitは4byte単位で増えるため、境界に97/9B/A6/B3/D3/FF、境界以外は96。末尾FF。
- isolated low bit：src0/85/86/171/172/255を使い、auxの所属と2bitの向きを検査。isolated high bitでも境界86/341を検査。
- 4-and-4は全byteの符号化と全65536組の固定bit/復号値、6-and-2は不正codeの位置・checksum・dst不変を検査する。

rootがsource固定後に直列実行し、463018検査が成功した。入力指紋一致、stderr空、専用Sigma終了を確認。証跡は`build/gcr-9e7a1c0134a34bd2a2bd48882c3adacc/result.json`。IWMとの結合と対応範囲は[SYNTHETIC_FLOPPY.md](SYNTHETIC_FLOPPY.md)を参照する。

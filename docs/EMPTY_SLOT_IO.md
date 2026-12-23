# 空きスロットのI/O

3663。実System 6.0.1 loaderが04:239Dから00:C0B0を読み、処理のないI/Oとして停止したため、選定機体の空きスロット応答を接続する。

根拠は固定[MAME apple2gs.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp)の`c080_r`/`c080_w`。slot3のC0nX I/OはC02Dにかかわらず外部へ向かい、カードがなければreadはfloating bus、writeは無処理となる。他slotもカードがなければ同じで、内蔵I/Oのslot6だけIWMへ向かう。コードの移植はしていない。

`src/empty-slot-io.fs`はC090..C0DFとC0F0..C0FFのfallbackだけを扱う。C0E0..C0EFのIWM、C080..C08Fのlanguage card、C100以降のslot ROMは対象外。機体では既存device chainの上、IWMとopt-in仮想storageの下へ明示attachする。仮想slot7を接続すればそのmailboxが優先される。将来のカードhandlerもこのfallbackより上へ接続する。

read値は`GS-MMU-FLOAT`を毎回呼び、固定のready値は返さない。writeは保持せず、MMUのC0C8/C0C9〜C0F8/C0F9 motor速度制御は従来どおり先に作用する。I/OをRAMへ切り替えたaddressにはbus mappingが先に適用され、fallbackは呼ばれない。他の未対応I/Oはstrictのまま維持する。

検証コマンドは`pwsh -NoProfile -File scripts/test-empty-slot-io.ps1`。実ROMの起動結果は[ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)へ記録する。

独立263696検査、機体82検査に成功した。4bankの全offset判定、全write値、動的な浮動read、C02D、chain委譲、motor、IWM、storage、SHADOW40のRAM切替、範囲外strictを確認した。実ROMは20000000命令上限までreason0/error0、READ1533/WRITE3、COW2blocks。C0B0の停止を通過し、原本と入力指紋は前後一致した。

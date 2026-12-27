# Sigmaからの入力取込み

`src/input-host.fs`は`src/input-host-state.fs`の後で明示ロードする。SigmaのMOUSE/MOUSE-EVENTと物理modifierの保持状態を読み、host状態へ渡す。guest memory、GLU、MCUへの直接書込みは行わない。

`GS-INPUT-HOST-POLL ( active-height -- finished? )`へ192または200を渡す。各反復でMOUSEのsnapshotを得てから最古のmouse eventを読む。eventがあれば左buttonのpress/releaseを順に渡し、空ならその直前のsnapshotを確定する。wheel/右/中buttonは消費するだけでguestへ割り当てない。既にimage座標へ変換されたMOUSE値を再びwindow寸法で拡大縮小しない。

一回のpollは最大64native events。上限に達したfalseは部分進行を表し、呼出側は次のpollで続きを処理する。host FIFOに65件の空きがない場合はnative APIを一つも呼ばずfalseを返す。呼出側はADB側への配送を進め、空きを作って再試行する。入力取得やpaint待機の無期限ループは作らない。

focus/geometry/active-heightの境界では、座標とbuttonの古いeventが混ざらないよう、native queueが空になるまでeventを破棄し、現在のsnapshotから再開する。この境界中の短いclickは保持を保証しない。通常のfocusとgeometryが安定した期間のclickは順番に保持する。focusがない場合は先にpointerのbuttonとmodifierを解放する。ポインターがimage外にあるだけではmodifierを解放しない。

defaultのCHANGES-XTは`GS-INPUT-HOST-NATIVE-LAYOUT ( -- token )`を使う。WINDOW-CHANGESに加えWINDOW-IMAGE-RECTのx/y/w/hを比較し、どれか一つでも変わった時だけ単調なlayout tokenを増やす。WINDOW-FIT単独変更はWINDOW-CHANGESを増やさないため、raw counterだけをlayout-idに使わない。同じ矩形へ戻った場合も前回から値が変わっていれば新tokenになり、以前のbaselineと誤共有しない。

比較部分はwindowを開かない純粋API `GS-INPUT-HOST-LAYOUT-SAMPLE ( raw x y w h -- token )`。初回sampleでtokenを一度増やし、以後同一の5値なら保持する。rectが0/0/0/0の未表示状態もそのまま識別値として保持する。rectの有効性判定や座標変換はこのhelperの責務ではない。active-heightは従来どおり別のgeometry境界として比較する。

modifierはSCAN-INPUT?と224〜231全usageのSCAN-SUPPORTED?を調べ、対応していれば左右のSCAN-HELD?を取得する。対応しない場合は`GS-INPUT-HOST-SCANS-READY=false`とし、古いmodifierを残さない。これは物理modifierのavailabilityであり、文字入力や全keyboard protocolの受入ではない。KEY-EVENTとINKEYのqueueは消費しない。keyboard transportは後続で物理transitionを処理する。

`GS-INPUT-HOST-NATIVE`は8つのcallback XTをSigma APIへ設定する。headless試験ではこれらをfixtureへ置換できる。`GS-INPUT-HOST-RESET`はpollerの観測値だけを初期化し、host FIFOやmodifierを破棄しない。新規起動では`GS-INPUT-RESET`も別に呼ぶ。観測値はSEEN/FOCUSED/LAYOUT/HEIGHT/DISCARD/SCANS-READY/POLLS/EVENTS。不正heightは-4771となり、native APIも内部状態も変更しない。

HOST-RESETはlayout cacheとtokenを初期化しない。純粋pointer stateが保持する既存baselineに対し、同じtokenを別矩形へ使い回すことを避けるためである。安定geometryならreset前後で同じtokenを返し、実際のgeometry変更だけが新しいtokenになる。既存のmock CHANGES-XTは任意のlayout-idを返す従来契約のままで、callback呼出数や順序を増やさない。

Sigma側mouse queueは64件で超過時に古いeventを破棄する。取得済みstateは最後のsnapshotで回復するが、その前にSigma側で失われた短いclickを復元することはできない。pollerを短いCPU区間ごとに呼ぶ条件はplayer接続時に測定する。

`pwsh -NoProfile -File scripts/test-input-host-poll.ps1`はnative APIをmockに置き換える独立試験。native windowとguest操作の受入は別に行う。

1276検査が成功し(2026-12-27、マウスの取り込みを含む)、入力指紋は前後一致した。API呼出順、短click、境界の破棄と復帰、64件ずつの継続、空き64/65の境界、左右modifier、非対応scan、focus解放、resetの非破壊性を確認した。

3717の旧source反例は、同じclient1000×800の同じpointer400/300に対し、FIT-ASPECT矩形0/70/1000/659→整数fit矩形148/168/704/464となるvector。raw counter7のままimage座標281/161→252/132へ変わり、旧pollerはdx=-29/dy=-14という偽移動を生成した。私有`tmp/input-host-old-layout-repro.fs/.log`と旧source copyへ保存した。補正後の`tests/input-host-layout.fs`は各rect成分/raw counter/安定sample、FIT変化後のbaseline、続く実移動、HOST-RESETでのcacheとFIFO保持をwindow無しで検証する。native FIT変更の実操作は3713で別に確認する。

`pwsh -NoProfile -File scripts/test-input-host-layout.ps1`は38検査PASS。pure sampleだけでなくpoll全経路で偽移動が消え、直後の実移動を配送できることを確認した。既存poll試験1188件も再実行してPASSし、両方の入力指紋が前後一致した。native wrapperのheadless問合せはwindowを開かずに呼べることも確認した。

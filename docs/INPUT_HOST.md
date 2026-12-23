# Sigmaからの入力取込み

`src/input-host.fs`は`src/input-host-state.fs`の後で明示ロードする。SigmaのMOUSE/MOUSE-EVENTと物理modifierの保持状態を読み、host状態へ渡す。guest memory、GLU、MCUへの直接書込みは行わない。

`GS-INPUT-HOST-POLL ( active-height -- finished? )`へ192または200を渡す。各反復でMOUSEのsnapshotを得てから最古のmouse eventを読む。eventがあれば左buttonのpress/releaseを順に渡し、空ならその直前のsnapshotを確定する。wheel/右/中buttonは消費するだけでguestへ割り当てない。既にimage座標へ変換されたMOUSE値を再びwindow寸法で拡大縮小しない。

一回のpollは最大64native events。上限に達したfalseは部分進行を表し、呼出側は次のpollで続きを処理する。host FIFOに65件の空きがない場合はnative APIを一つも呼ばずfalseを返す。呼出側はADB側への配送を進め、空きを作って再試行する。入力取得やpaint待機の無期限ループは作らない。

focus/geometry/active-heightの境界では、座標とbuttonの古いeventが混ざらないよう、native queueが空になるまでeventを破棄し、現在のsnapshotから再開する。この境界中の短いclickは保持を保証しない。通常のfocusとgeometryが安定した期間のclickは順番に保持する。focusがない場合は先にpointerのbuttonとmodifierを解放する。ポインターがimage外にあるだけではmodifierを解放しない。

modifierはSCAN-INPUT?と224〜231全usageのSCAN-SUPPORTED?を調べ、対応していれば左右のSCAN-HELD?を取得する。対応しない場合は`GS-INPUT-HOST-SCANS-READY=false`とし、古いmodifierを残さない。これは物理modifierのavailabilityであり、文字入力や全keyboard protocolの受入ではない。KEY-EVENTとINKEYのqueueは消費しない。keyboard transportは後続で物理transitionを処理する。

`GS-INPUT-HOST-NATIVE`は8つのcallback XTをSigma APIへ設定する。headless試験ではこれらをfixtureへ置換できる。`GS-INPUT-HOST-RESET`はpollerの観測値だけを初期化し、host FIFOやmodifierを破棄しない。新規起動では`GS-INPUT-RESET`も別に呼ぶ。観測値はSEEN/FOCUSED/LAYOUT/HEIGHT/DISCARD/SCANS-READY/POLLS/EVENTS。不正heightは-4771となり、native APIも内部状態も変更しない。

Sigma側mouse queueは64件で超過時に古いeventを破棄する。取得済みstateは最後のsnapshotで回復するが、その前にSigma側で失われた短いclickを復元することはできない。pollerを短いCPU区間ごとに呼ぶ条件はplayer接続時に測定する。

`pwsh -NoProfile -File scripts/test-input-host-poll.ps1`はnative APIをmockに置き換える独立試験。native windowとguest操作の受入は別に行う。

独立1188検査が成功し、入力指紋は前後一致した。API呼出順、短click、境界の破棄と復帰、64件ずつの継続、空き64/65の境界、左右modifier、非対応scan、focus解放、resetの非破壊性を確認した。

# IWM TEST modeの限定対応

2026-12-23。ROM01が746318命令後、FF:6DF2からE1:C0EFへ2Bを書込み、IWMのreserved-mode検査で停止した時点の資料照合。TEST機能を通常modeと同じno-opとして受理しない。

## 一次資料の追加取得

[Apple Computer, Integrated Woz Machine Specification、Rev.19、September 24 1982](https://mirrors.apple2.org.za/ftp.apple.asimov.net/documentation/hardware/storage/disks/Apple%202%20IWM%20Spec%201982.pdf)を取得し、印刷8/9（PDF14/15）を画像で確認した。DigiBarn Computer Museumの保存版。私有cache `tmp/pdfs/iwm-spec-rev19.pdf`、SHA256 `891286532A38DF9CE8CE6EAF2E91504E4B7B02B5D8569B17CA8F9438A2B219A2`。画像`iwm-spec-mode14.png`／`iwm-spec-status15.png`。保存版のproperty statementはDigiBarn／Appleへのcreditと利用条件を記す。本文・図を転載せず技術上の事実を要約する。

Rev19はmode bit5をTEST、bit6をMZ-resetと区別し、RESETでmode全8bitが0になると説明する。一方、後年のIIgs Hardware Reference第2版はmode5/6をreservedとして0を書くよう指定する。前者はIWM chipの設計仕様、後者はIIgs application向け使用範囲であり、同じ表現ではない。

**TEST=1の間、device動作はunspecified。ただしstatus bit5の読出しとmode registerの再設定は可能**という例外をRev19印刷8が明記する。したがってTEST値を書いただけで即座に例外にするより、保持・再設定とstatus経路を限定して支持する根拠がある。TESTのdata／shift／handshakeを通常modeへ無説明に流す根拠はない。

status5はdrive-enableの状態であり、modeのTEST bitをreadbackする場所ではない。status low5は通常modeでmode low5を反映するが、TEST中の全low5について上の例外が保証しているとは説明しない。

## 固定MAMEの支持範囲

[固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`src/devices/machine/iwm.cpp`（BSD-3-Clause、Olivier Galibert）、私有cache `tmp/iwm-iwm.cpp`を照合した。`mode_w`はraw mode値を保存し、status low5へ反映する。bit5はdebug logでTESTと表示するが、今回読んだengine／期限計算にTESTによる分岐はない。

従ってMAMEが2Bを受理することは、TEST内部機能をすべて再現する証拠ではない。通常のclock・motor delay・shiftをそのまま実行した場合、固定MAMEと同じ簡略化を採ったと記録する必要がある。

## 外部測定報告の位置付け

[IWM reverse engineeringの実機調査投稿](https://www.applefritter.com/content/iwm-reverse-engineering)は、TESTでmotor timeoutが約65570FCLKへ短縮すること、通常timeoutも先行read/write等の履歴で変動することを報告する。これは実機調査を行った投稿者の二次資料であり、今回同じfixtureで現物を測定した結果ではない。TESTに他の作用があり得ることも投稿が留保している。

この値だけからTEST timeoutを厳密65536や65570へ決めたり、全IWM revisionで同一と断定したりしない。Rev19のTEST動作未規定を、この投稿だけで完全な機能仕様に置き換えない。

## ROM01が2Bを書いた意味

2BはTEST・fast cell・async・latchを含む。今回直接確認した事実は、その値のmode writeへROMが到達したことまでである。この停止記録だけでは、ROM内でのTEST採用目的や、後続に短縮timeoutが必要かまでは確定しない。

timeout短縮は外部測定が報告する作用の一つだが、ROM01がその目的で書いたという判断には、後続のcontrol／status accessと分岐の記録が必要である。目的を推測してcontroller結果を固定しない。mode変更とstatus5の許可された経路を通したあと、TEST中のdata/handshake/clock/期限への依存をtraceして判定する。

## 限定実装案

1. mode5はraw保持とし、modeの再設定を許す。TEST値を勝手に0へ戻さない。通常のmode低bitも保持する。
2. statusのdrive-enabled bit5を実状態から返す。TEST中もlow5を通常modeと同じく返す場合は、固定MAMEに沿う互換方針として明記する。
3. TESTが付いたままread/write engineの実行へ進む場合はstrict境界にする。TEST shift・data・timeout機能を通常modeとして暗黙に実行しない。
4. bit6のMZ-resetはTESTと別機能。bit5の許可を理由に6/7まで一括許可しない。

この案はTEST機能全体の実装ではなく、原本が例外として記すmode/status経路を先行するもの。後続traceがTEST中engineや短縮期限を必要とする場合は、その動作を別taskで仕様化してから進む。終了条件を満たすための固定readyや、TEST bitを消すROM/RAM改変は行わない。

## timerに関する資料追記

Rev19印刷8は通常disable timerを2^23±100FCLK程度とし、latch modeでさらに保証を留保する。既に採用した16777216GS ticks固定の期限は、この範囲の中央を決定的モデルに採る方針として位置付ける。すべてのmode／操作履歴で実機timeoutと一致したとの説明にはしない。TEST timeoutの支持はこの通常timer方針とは別である。

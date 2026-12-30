# The gamepad window of the standalone player, opened from the disk window. Part of the executable; sent to Tk
# after app-disk-window.tcl. The keys are 40 codes: for each part of the gamepad the USB usage of a key, 0 for none. Forth keeps them.
# Events: "p1" the window opens, "p0" it closes, "s1" and the codes in hexadecimal: keep them for the disk ("s0": for all
# disks); without codes take them out. Forth answers with saved. While it is open Forth calls sample all the time.
namespace eval ::gspad {
    variable targets {}
    variable parts {}
    for {set i 1} {$i <= 32} {incr i} {lappend parts "ボタン $i"}
    lappend parts 十字キー↑ 十字キー→ 十字キー↓ 十字キー← スティック← スティック→ スティック↑ スティック↓
    # Command and Option are on other keys of a PC keyboard: name those too.
    if {[tk windowingsystem] eq "aqua"} {variable command Command option Option} else {variable command Command（左Alt） option Option（右Alt）}
    variable keys [dict create なし 0 ↑ 82 ↓ 81 ← 80 → 79 スペース 44 Return 40 $command 231 $option 230 Control 224 Shift 225 Esc 41 Tab 43 Delete 42 \
        ジョイスティック↑ 240 ジョイスティック→ 241 ジョイスティック↓ 242 ジョイスティック← 243]
    set code 4
    foreach key {A B C D E F G H I J K L M N O P Q R S T U V W X Y Z 1 2 3 4 5 6 7 8 9 0} {dict set keys $key $code; incr code}
    foreach {key code} {- 45 = 46 [ 47 ] 48 \\ 49 ; 51 ' 52 ` 53 , 54 . 55 / 56} {dict set keys $key $code}
    foreach {key code} {/ 84 * 85 - 86 + 87 Enter 88 1 89 2 90 3 91 4 92 5 93 6 94 7 95 8 96 9 97 0 98 . 99 = 103} {
        dict set keys "テンキー $key" $code
    }
    variable names {}
    dict for {key code} $keys {dict set names $code $key}
    variable hardware {}
    variable held 0
}
proc ::gspad::target {own codes label} {
    variable targets
    variable names
    binary scan [binary decode hex [string range $codes 1 end]] cu* codes
    if {[llength $codes] == 40} {set codes [lmap code $codes {expr {[dict exists $names $code] ? $code : 0}}]} else {set codes {}}
    lappend targets [list $own $codes [expr {$own ? "起動ディスク: [file tail [::gsdisk::text $label]]" : "すべてのディスク"}]]
}
# The keys of the disk are in use when there are any, then those for all disks.
proc ::gspad::using {} {
    variable targets
    for {set i 0} {$i < [llength $targets]} {incr i} {if {[lindex $targets $i 1] ne {}} {return $i}}
    return -1
}
proc ::gspad::offer {} {
    variable targets
    set i -1
    .pad.target configure -values [lmap target $targets {expr {[incr i] == [using] ? "[lindex $target 2]（使用中）" : [lindex $target 2]}}]
}
proc ::gspad::redraw {} {
    variable codes
    variable names
    variable parts
    for {set i 0} {$i < 40} {incr i} {
        .pad.list item $i -values [list [lindex $parts $i] [dict get $names [lindex $codes $i]]]
    }
    select
}
proc ::gspad::select {} {
    variable codes
    variable names
    set i [.pad.list selection]
    if {$i ne {}} {.pad.e.key set [dict get $names [lindex $codes $i]]}
}
proc ::gspad::assign {} {
    variable codes
    variable keys
    set i [.pad.list selection]
    if {$i ne {}} {lset codes $i [dict get $keys [.pad.e.key get]]}
    redraw
}
proc ::gspad::fill {values} {
    variable codes
    foreach {part code} $values {lset codes $part $code}
    redraw
}
proc ::gspad::pattern {up right down left} {
    # The hat and the stick move; buttons 1 to 4 are Command, Option, Space and Return.
    fill [list 32 $up 33 $right 34 $down 35 $left 36 $left 37 $right 38 $up 39 $down 0 231 1 230 2 44 3 40]
}
proc ::gspad::choose {} {
    variable targets
    variable codes
    set found [lindex $targets [.pad.target current] 1]
    if {$found ne {}} {set codes $found}
    .pad.b.remove state [expr {$found ne {} ? "!disabled" : "disabled"}]
    say [expr {$found ne {} ? "" : "この対象には、まだ設定がありません。"}]
    redraw
}
proc ::gspad::say {line} {.pad.note configure -text $line}
proc ::gspad::send {codes} {
    variable targets
    variable sent $codes
    sigma_event s[lindex $targets [.pad.target current] 0][binary encode hex [binary format c* $codes]]
}
proc ::gspad::save {} {variable codes; send $codes}
proc ::gspad::remove {} {send {}}
proc ::gspad::saved {done} {
    variable targets
    variable sent
    if {!$done} {say "設定ファイルに書き込めませんでした。"; return}
    lset targets [.pad.target current] 1 $sent
    leave
}
# On macOS -topmost has no effect on this window (Tk 9.1), so the disk window, which is topmost, would hide it: that one is ordinary while this is open.
proc ::gspad::front {open} {
    if {[tk windowingsystem] ne "aqua"} {return}
    wm attributes .disks -topmost [expr {!$open}]
    if {!$open} {raise .disks; return}
    update idletasks
    raise .pad
    after 100 {if {[winfo exists .pad]} {raise .pad; focus -force .pad.list}}
}
proc ::gspad::leave {} {
    grab release .pad
    destroy .pad
    front 0
    sigma_event p0
}
proc ::gspad::sample {mask buttons axes hats mapped name} {
    variable hardware
    variable held
    variable parts
    if {![winfo exists .pad]} {return}
    if {$hardware ne [list $buttons $axes $hats $mapped $name]} {
        set hardware [list $buttons $axes $hats $mapped $name]
        set name [::gsdisk::text $name]
        set none [expr {$buttons + $axes + $hats == 0}]
        .pad.name configure -text [expr {$none ? "ゲームパッドが見つかりません" : $name eq {} ? "名前のない機器" : $name}]
        set rows {}
        if {$hats || $none} {lappend rows 32 33 34 35}
        if {$axes > 0 || $none} {lappend rows 36 37}
        if {$axes > 1 || $none} {lappend rows 38 39}
        for {set i 0} {$i < ($none ? 32 : min(32, $buttons))} {incr i} {
            if {!($mapped && $i > 10 && $i < 15)} {lappend rows $i}
        }
        .pad.list children {} $rows
        .pad.list selection set [lindex $rows 0]
    }
    if {$mask == $held} {return}
    set new [expr {$mask & ~$held}]
    set held $mask
    set line {}
    for {set i 0} {$i < 40} {incr i} {
        if {$mask >> $i & 1} {lappend line [lindex $parts $i]}
        if {$new >> $i & 1 && [.pad.list exists $i] && $i in [.pad.list children {}]} {
            .pad.list selection set $i
            .pad.list see $i
        }
    }
    .pad.e.now configure -text [join $line " + "]
}
proc ::gspad::start {} {
    variable targets
    variable parts
    variable keys
    variable codes [lrepeat 40 0]
    variable hardware {}
    variable held 0
    if {[winfo exists .pad]} {return}
    toplevel .pad
    wm title .pad "ゲームパッドの割当て"
    wm transient .pad .disks
    wm resizable .pad 0 0
    wm attributes .pad -topmost 1
    wm protocol .pad WM_DELETE_WINDOW ::gspad::leave
    bind .pad <Escape> ::gspad::leave
    ttk::combobox .pad.target -state readonly -width 62
    bind .pad.target <<ComboboxSelected>> ::gspad::choose
    ttk::label .pad.name -text "ゲームパッドを探しています"
    ttk::treeview .pad.list -columns {part key} -show headings -height 14 -selectmode browse -yscrollcommand {.pad.bar set}
    .pad.list heading part -text "ゲームパッド"
    .pad.list heading key -text "キー"
    .pad.list column part -width 130
    .pad.list column key -width 130
    for {set i 0} {$i < 40} {incr i} {.pad.list insert {} end -id $i}
    bind .pad.list <<TreeviewSelect>> ::gspad::select
    ttk::scrollbar .pad.bar -command {.pad.list yview}
    ttk::frame .pad.e
    ttk::label .pad.e.help -text "ボタンを押すか一覧から選び、\n割り当てるキーを選びます。"
    ttk::label .pad.e.now -width 24 -foreground #005a9e
    ttk::combobox .pad.e.key -state readonly -height 20 -values [dict keys $keys]
    bind .pad.e.key <<ComboboxSelected>> ::gspad::assign
    ttk::button .pad.e.joystick -text "ジョイスティックとして使う" -command {::gspad::pattern 240 241 242 243}
    ttk::button .pad.e.arrows -text "矢印キーで動かす" -command {::gspad::pattern 82 79 81 80}
    ttk::button .pad.e.jkli -text "JKLIで動かす" -command {::gspad::pattern 12 15 14 13}
    ttk::button .pad.e.keypad -text "テンキーで動かす" -command {::gspad::pattern 96 94 90 92}
    ttk::button .pad.e.clear -text "すべて「なし」にする" -command {set ::gspad::codes [lrepeat 40 0]; ::gspad::redraw}
    pack .pad.e.help .pad.e.now .pad.e.key .pad.e.joystick .pad.e.arrows .pad.e.jkli .pad.e.keypad .pad.e.clear -fill x -pady 4
    ttk::label .pad.note -foreground #b00020
    ttk::frame .pad.b
    ttk::button .pad.b.remove -text "この対象の設定を消す" -command ::gspad::remove
    ttk::button .pad.b.cancel -text "キャンセル" -command ::gspad::leave
    ttk::button .pad.b.save -text "保存して使う" -command ::gspad::save
    pack .pad.b.remove .pad.b.cancel .pad.b.save -side left -padx {8 0}
    grid .pad.target -columnspan 3 -sticky ew -padx 12 -pady {12 4}
    grid .pad.name -columnspan 3 -sticky w -padx 12
    grid .pad.list .pad.bar .pad.e -sticky ns -pady 6
    grid configure .pad.list -padx {12 0}
    grid configure .pad.e -padx 12
    grid .pad.note -columnspan 3 -sticky w -padx 12
    grid .pad.b -columnspan 3 -sticky e -padx 12 -pady 12
    .pad.list selection set 32
    offer
    .pad.target current [expr {max(0, [using])}]
    choose
    front 1
    catch {grab .pad}
    focus .pad.list
    sigma_event p1
}

# The disk window of the standalone player. It is part of the executable; GS-DISK-DIALOG sends it to Tk.
# Events: "c" close, "e2" put out, "i2<path in hexadecimal>" put in. 2 is the 3.5-inch drive, 3 the 5.25-inch.
wm withdraw .
namespace eval ::gsdisk {
    variable ask tk_getOpenFile
    variable folder {}
    variable types
    set types(2) {{{3.5インチ 800 KB} {.2mg .zip}}}
    set types(3) {{{5.25インチ 140 KB} {.dsk .do}}}
}
proc ::gsdisk::text {argument} {encoding convertfrom utf-8 [binary decode hex [string range $argument 1 end]]}
proc ::gsdisk::drive {role now next note empty} {
    set f .disks.d$role
    foreach name {now next note} {set $name [text [set $name]]}
    foreach name {now next} {set $name [file tail [set $name]]}
    $f.now configure -text [expr {$now eq {} ? "ディスクなし" : $now}]
    if {$next ne {}} {
        set line "この画面を閉じると交換します: $next"
    } elseif {$empty} {
        set line "この画面を閉じると取り出します"
    } else {set line {}}
    if {$note ne {}} {set line $note}
    $f.next configure -text $line -foreground [expr {$note ne {} ? "#b00020" : "#005a9e"}]
    $f.b.choose configure -text [expr {$now eq {} ? "ディスクを選んで挿入…" : "別のディスクに交換…"}]
    $f.b.eject state [expr {$now eq {} && $next eq {} ? "disabled" : "!disabled"}]
}
proc ::gsdisk::choose {role} {
    variable ask
    variable folder
    variable types
    set options [list -parent .disks -title "ディスクを選ぶ" -filetypes $types($role)]
    if {$folder ne {}} {lappend options -initialdir $folder}
    set path [{*}$ask {*}$options]
    if {$path eq {}} {return}
    set folder [file dirname $path]
    sigma_event i$role[binary encode hex [encoding convertto utf-8 $path]]
}
proc ::gsdisk::show {} {
    wm deiconify .disks
    wm attributes .disks -topmost 1
    raise .disks
    focus -force .disks.d2.b.choose
}
toplevel .disks
wm withdraw .disks
wm title .disks "ディスクの入替え"
wm resizable .disks 0 0
wm protocol .disks WM_DELETE_WINDOW {sigma_event c}
bind .disks <Escape> {sigma_event c}
foreach {role title} {2 "3.5インチ" 3 "5.25インチ"} {
    set f .disks.d$role
    ttk::labelframe $f -text $title -padding 10
    ttk::label $f.now -width 64
    ttk::label $f.next -width 64
    ttk::frame $f.b
    ttk::button $f.b.choose -command [list ::gsdisk::choose $role]
    ttk::button $f.b.eject -text "取り出す" -command [list sigma_event e$role]
    pack $f.b.choose $f.b.eject -side left -padx {0 8}
    pack $f.now $f.next $f.b -anchor w -pady 3
    pack $f -fill x -padx 12 -pady {12 0}
}
ttk::button .disks.pad -text "ゲームパッド…" -command ::gspad::start
pack .disks.pad -side left -padx 12 -pady 12
ttk::button .disks.close -text "閉じる" -command {sigma_event c}
pack .disks.close -anchor e -padx 12 -pady 12

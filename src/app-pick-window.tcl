# The first window of the standalone player: the start scripts of one folder. GS-PICK-DIALOG sends it to Tk.
# Events: "c" close, "f<path>" a folder was chosen, "r0<path>" run the script, "r1<path>" run it with --resume.
# Paths go in hexadecimal. The scripts are only read.
wm withdraw .
namespace eval ::gspick {
    variable ask tk_chooseDirectory
    variable folder {}
    variable resume 0
    variable keep
}
proc ::gspick::hex {path} {binary encode hex [encoding convertto utf-8 $path]}
# Title of a script, and what the mark for --resume can do: free, always (RESUME is in it) or never.
proc ::gspick::look {path} {
    set file [open $path rb]
    set text [read $file 16384]
    close $file
    set text [string trimleft [encoding convertfrom utf-8 $text] \uFEFF]
    set title {}
    set keep free
    set first 1
    foreach line [split $text \n] {
        set line [string trim $line]
        if {$line eq {}} {continue}
        if {$first && [string index $line 0] eq "#"} {set title [string trim $line "# \t"]}
        set first 0
        switch -- [lindex [split $line " \t"] 0] {
            RESUME {if {$keep eq "free"} {set keep always}}
            NO-SAVE - WAIT - TYPE - KEY - SLEEP - TIMEOUT - RESET - INSERT - EJECT {set keep never}
        }
    }
    list $title $keep
}
proc ::gspick::fill {select} {
    variable folder
    variable keep
    .pick.list delete [.pick.list children {}]
    array unset keep
    .pick.top.folder configure -text [file nativename $folder]
    set found {}
    foreach path [lsort -dictionary [glob -nocomplain -types f -directory $folder *.boot]] {
        if {[catch {look $path} seen]} {set seen {{} free}}
        lassign $seen title keep($path)
        set name [file tail $path]
        .pick.list insert {} end -id $path -values [list [expr {$title eq {} ? [file rootname $name] : $title}] $name]
        if {$found eq {} || $path eq $select} {set found $path}
    }
    if {$found ne {}} {
        .pick.list selection set [list $found]
        .pick.list focus $found
        .pick.list see $found
    } else {.pick.note configure -foreground #005a9e -text "このフォルダーに起動スクリプト(.boot)がありません。「変更…」で選んでください。"}
    chosen
}
proc ::gspick::chosen {} {
    variable resume
    variable keep
    set path [lindex [.pick.list selection] 0]
    set state [expr {$path eq {} ? "never" : $keep($path)}]
    set resume [expr {$state eq "always"}]
    .pick.resume state [expr {$state eq "free" ? "!disabled" : "disabled"}]
    .pick.b.run state [expr {$path eq {} ? "disabled" : "!disabled"}]
}
# What Forth kept from the last time: the script, or only a folder.
proc ::gspick::start {saved} {
    variable folder [pwd]
    if {[catch {encoding convertfrom utf-8 [binary decode hex [binary decode hex [string range $saved 1 end]]]} path] || $path eq {}} {
        set path $folder
    } elseif {[file isdirectory $path]} {
        set folder $path
    } elseif {[file isdirectory [file dirname $path]]} {
        set folder [file dirname $path]
    }
    fill [file join $folder [file tail $path]]
}
proc ::gspick::say {text} {
    set text [binary decode hex [string range $text 1 end]]
    if {[catch {encoding convertfrom utf-8 $text} text]} {set text "起動できませんでした"} ;# cut inside a character
    set text [string trim $text]
    if {$text ne {}} {.pick.note configure -foreground #b00020 -text [string map {"apple2gs: " {}} $text]}
}
proc ::gspick::change {} {
    variable ask
    variable folder
    set path [{*}$ask -parent .pick -title "起動スクリプトのフォルダーを選ぶ" -initialdir $folder -mustexist 1]
    if {$path eq {}} {return}
    set folder $path
    .pick.note configure -text {}
    fill {}
    sigma_event f[hex $path]
}
proc ::gspick::run {} {
    variable resume
    variable keep
    set path [lindex [.pick.list selection] 0]
    if {$path eq {}} {return}
    .pick.b.run state disabled
    sigma_event r[expr {$resume && $keep($path) eq "free"}][hex $path]
}
proc ::gspick::show {} {
    wm deiconify .pick
    wm attributes .pick -topmost 1
    raise .pick
    after 300 {wm attributes .pick -topmost 0}
    focus -force .pick.list
}
toplevel .pick
wm withdraw .pick
wm title .pick "Apple IIgs Emulator"
wm protocol .pick WM_DELETE_WINDOW {sigma_event c}
ttk::frame .pick.top
ttk::label .pick.top.name -text "フォルダー:"
ttk::label .pick.top.folder
ttk::button .pick.top.change -text "変更…" -command ::gspick::change
pack .pick.top.name -side left
pack .pick.top.change -side right
pack .pick.top.folder -side left -fill x -expand 1 -padx 8
ttk::treeview .pick.list -columns {title file} -show headings -selectmode browse -height 12 -yscrollcommand {.pick.bar set}
.pick.list heading title -text "起動するもの" -anchor w
.pick.list heading file -text "ファイル" -anchor w
.pick.list column title -width 460
.pick.list column file -width 180 -stretch 0
ttk::scrollbar .pick.bar -command {.pick.list yview}
ttk::label .pick.note -wraplength 640
ttk::checkbutton .pick.resume -text "前回の続きから始める" -variable ::gspick::resume
ttk::frame .pick.b
ttk::button .pick.b.run -text "起動" -command ::gspick::run
ttk::button .pick.b.close -text "閉じる" -command {sigma_event c}
pack .pick.b.close .pick.b.run -side right -padx {8 0}
grid .pick.top - -sticky ew -padx 12 -pady {12 6}
grid .pick.list .pick.bar -sticky nsew
grid configure .pick.list -padx {12 0}
grid configure .pick.bar -padx {0 12}
grid .pick.note - -sticky w -padx 12 -pady 6
grid .pick.resume - -sticky w -padx 12
grid .pick.b - -sticky ew -padx 12 -pady 12
grid columnconfigure .pick 0 -weight 1
grid rowconfigure .pick 1 -weight 1
bind .pick.list <<TreeviewSelect>> ::gspick::chosen
bind .pick.list <Double-1> {if {[.pick.list identify row %x %y] ne {}} {::gspick::run}}
bind .pick <Return> ::gspick::run
bind .pick <Escape> {sigma_event c}

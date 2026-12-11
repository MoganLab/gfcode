#!/usr/bin/env bash
# Run from the gfcode checkout. Requires expect and a POSIX pseudo-terminal.
set -eu
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
for mode in on off unset typo; do
  mkdir "$home/$mode"
  HOME="$home/$mode" PI_STARTUP_PROFILE=$mode TERM=xterm-256color expect <<'TCL'
set timeout 20
log_user 0
set stty_init "rows 32 columns 120"
set args {}
foreach d {app code agent ai highlight bash gfsh guard review web-search} {lappend args -I [file join [pwd] $d]}
set enabled [expr {$env(PI_STARTUP_PROFILE) eq "on"}]
if {$env(PI_STARTUP_PROFILE) eq "unset"} {unset env(PI_STARTUP_PROFILE)}
spawn -noecho gf {*}$args eval {(begin (import (liii pi app cli impl)) (run-pi (list "gf" "pi" "--no-session")))}
expect {
  -exact "gfcode" {}
  timeout {error "no first screen"}
  eof {error "TUI exited before first screen: $expect_out(buffer)"}
}
# Drain through synchronized-output end so a full PTY cannot stall render.
expect {
  -exact "\033\[?2026l" {}
  timeout {error "first frame did not finish"}
  eof {error "TUI exited during first frame"}
}
proc logs {} {
  set text ""
  foreach file [glob -nocomplain $::env(HOME)/.gf/agent/logs/pi-startup-*.log] {
    set f [open $file]; append text [read $f]; close $f
  }
  return $text
}
if {$enabled} {
  for {set i 0} {$i < 100 && ![regexp {phase=time-to-first-frame ms=} [logs]]} {incr i} {after 20}
  set snapshot [logs]
  foreach phase {footer-info load-extensions} {
    foreach token [list "phase=$phase begin" "phase=$phase ms="] {
      if {[regexp -all -- $token $snapshot] != 1} {error "expected exactly one $token: $snapshot"}
    }
  }
  if {[regexp -all {phase=time-to-first-frame ms=([0-9]+)} $snapshot match elapsed] != 1} {error "missing live first frame: $snapshot"}
  puts "live first frame: $elapsed ms"
}
after 1200
send -- "\004"
expect {
  eof {}
  timeout {error "Ctrl-D did not exit"}
}
if {[lrange [wait] 2 3] ne {0 0}} {error "TUI failed"}
if {$enabled} {
  if {[regexp -all -inline {phase=time-to-first-frame ms=[0-9]+} [logs]] ne [list $match]} {error "first frame changed at exit"}
} elseif {[llength [glob -nocomplain $env(HOME)/.gf/agent/logs/pi-startup-*.log]]} {error "unexpected profile log"}
TCL
done

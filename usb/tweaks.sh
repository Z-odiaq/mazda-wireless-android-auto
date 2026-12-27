#!/bin/sh
# Started by the car when the USB stick is plugged in.
# Installs Android Auto, or removes it if a file named UNINSTALL is on the stick.
HERE=$(dirname "$(readlink -f "$0")")
D=/jci/tools/jci-dialog
N="Android Auto"
info() { killall -q jci-dialog; $D --info --title="$N" --text="$1" --no-cancel & sleep ${2:-4}; }
hwclock --hctosys 2>/dev/null
mount -o rw,remount "$HERE" 2>/dev/null
V=$(grep "^JCI_SW_VER=" /jci/version.ini | sed 's/^.*_\([^_]*\)"$/\1/')
JOB=install; ls "$HERE" | grep -qi "^UNINSTALL\(.txt\)*$" && JOB=uninstall
W=; case "$V" in 56.00.*) ;; *) W="\nNOT TESTED ON THIS VERSION. Tested on 56.00.240 only.";; esac
killall -q jci-dialog
$D --confirm --title="$N" --text="Car software: $V$W\n\nRun $JOB now? Only while parked." --ok-label="YES" --cancel-label="NO"
[ $? = 1 ] && { info "Nothing was changed. Remove the USB stick." 8; killall -q jci-dialog; exit 0; }
echo 1 > "/sys/class/gpio/Watchdog Disable/value"
info "Running $JOB. Do not switch the car off."
if sh "$HERE/$JOB.sh" > /tmp/aa-install.out 2>&1; then
  sync; info "Done. REMOVE THE USB STICK NOW.\nThe screen restarts in 15 seconds." 15
  reboot
else
  info "Stopped: $(grep STOPPED /tmp/aa-install.out | tail -1 | cut -d: -f2-)\nDetails are in install-log.txt on the stick." 20
  killall -q jci-dialog
fi

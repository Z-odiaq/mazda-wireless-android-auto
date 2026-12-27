# Shared by install.sh and uninstall.sh.
B=/tmp/mnt/data_persist/dev/bin
A=$B/aa
K=$A/orig
S=/jci/scripts
SM=/jci/sm/sm.conf
G=/jci/gui/apps
R=/tmp/mnt/resources/aio/apps
T=$G/_androidauto/templates/AndroidAuto
P=$G/_speedometer/js

LOG=$HERE/install-log.txt
[ -w "$HERE" ] || LOG=/tmp/aa-install.log
say() { echo "$*"; echo "$*" >> $LOG; }
die() { say "STOPPED: $*"; sync; mount -o remount,ro / 2>/dev/null; exit 1; }
# Keep the first original only.
keep() { [ -e $K/$(basename $1) ] || cp -pR $1 $K/ || die "cannot back up $1"; }
# put new-file target: replaces the target in one step and keeps its permissions.
put() {
  [ -s "$1" ] || die "nothing to write to $2"
  cmp -s "$1" "$2" && return 0
  cp -p "$2" "$2.new" && cat "$1" > "$2.new" && cmp -s "$1" "$2.new" && mv "$2.new" "$2" \
    && say "updated $2" || { rm -f "$2.new"; die "cannot write $2"; }
}
# copy new-file target: the same for a file that may not be there yet.
copy() {
  cp "$1" "$2.new" && cmp -s "$1" "$2.new" && chmod 755 "$2.new" && mv "$2.new" "$2" \
    || { rm -f "$2.new"; die "cannot write $2 (is the disk full?)"; }
  say "installed $2"
}

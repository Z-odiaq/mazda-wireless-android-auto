#!/bin/sh
# Removes Android Auto. If an older version of the app was there before, it comes back.
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib.sh"
. "$HERE/applist.sh"
say "--- uninstall $(date) ---"
[ -f $K/before ] || die "this Android Auto is not installed; nothing was changed"
BEFORE=$(cat $K/before)
mount -o remount,rw / || die "cannot open the system for writing"

# Start lines: take ours out, put the older app's lines back.
{
  echo "#!/bin/sh"
  [ $BEFORE = app ] && grep -e headunit -e check-usb -e "Android Auto start" $K/stage_wifi.sh | grep -v "$A/"
  awk 'NR > 1 || !/^#!/' $S/stage_wifi.sh | sed -e '/headunit/d' -e '/check-usb/d' -e '/Android Auto start/d' -e '/aa-wifi.sh/d' -e '/aa-screen.sh/d' \
      -e 's|^nice -n 10 watch /jci/scripts/mirroring.sh|watch /jci/scripts/mirroring.sh|' \
      -e 's|^nice -n 10 sh /tmp/mnt/resources/aio/autorun/mzd-casdk.start|sh /tmp/mnt/resources/aio/autorun/mzd-casdk.start|'
} > /tmp/sw
sh -n /tmp/sw || die "stage_wifi.sh looks wrong"
put /tmp/sw $S/stage_wifi.sh
[ -f $K/start_network.sh ] && put $K/start_network.sh $S/start_network.sh
for f in speedometer.js speedometer-startup.js; do
  [ -f $K/$f ] && [ -f $P/$f ] && put $K/$f $P/$f
done

rm -f $B/headunit $B/headunit-wrapper $B/headunit.json $B/check-usb.sh $B/usb-allow.list
rm -rf $B/headunit_libs
W=$G/_androidauto
[ -L $W ] && { mount -o remount,rw /tmp/mnt/resources 2>/dev/null; W=$R/_androidauto; }
rm -rf $W
if [ $BEFORE = app ]; then
  for f in headunit headunit-wrapper headunit.json check-usb.sh usb-allow.list headunit_libs; do
    [ -e $K/$f ] && { cp -pR $K/$f $B/ || die "cannot restore $B/$f"; }
  done
  [ -d $K/_androidauto ] && { cp -pR $K/_androidauto $W || die "cannot restore $W"; }
  say "restored the older Android Auto app"
else
  rm -f $G/_androidauto
  app_remove _androidauto
fi
loader_remove _androidauto
rm -rf $A
sync; mount -o remount,ro / 2>/dev/null
say "DONE. Restart the car's screen."

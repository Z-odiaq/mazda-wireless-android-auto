#!/bin/sh
# Installs Android Auto (cable and Wi-Fi) on Mazda Connect. No other tweak is needed.
# Run on the car as root, from the folder that holds it. Safe to run again.
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib.sh"
. "$HERE/applist.sh"
F=$HERE/files
V=$(sed -n 's/^JCI_SW_VER=.*_\([^_"]*\)".*/\1/p' /jci/version.ini)
say "--- install $(date), car software $V ---"

# ---- checks, before anything is changed ----
for f in aa/headunit aa/websocketd aa/aabuf.so bin/headunit bin/headunit-wrapper app/_androidauto/js/_androidautoApp.js additionalApps.js; do
  [ -s $F/$f ] || die "file missing on the USB stick: $f"
done
case "$V" in
  55.*|56.*|58.*|59.*) ;;
  70.00.*) [ "$(echo $V | cut -d. -f3 | sed 's/[^0-9].*//;s/^0*//')" -le 335 ] || die "car software $V is too new";;
  *) die "car software ${V:-unknown} is not supported";;
esac
loader_check
[ -f $S/stage_wifi.sh ] || grep -q stage_wifi.sh $SM || die "the car has no stage_wifi.sh"
[ "$(df -k /tmp/mnt/data_persist | awk 'END {print $(NF - 2)}')" -gt 30000 ] || die "less than 30 MB free for the app"
mkdir -p $K || die "cannot create $K"

# What was there before: an older Android Auto app, or none.
if [ ! -f $K/before ]; then
  if [ -f $B/headunit ] || [ -f $K/headunit ]; then
    for f in headunit headunit-wrapper headunit.json check-usb.sh usb-allow.list headunit_libs; do
      [ -e $B/$f ] && keep $B/$f
    done
    if [ -d $G/_androidauto ]; then
      # Follows the link if the app is on the other partition.
      mkdir -p $K/_androidauto && cp -pR $G/_androidauto/. $K/_androidauto/ || die "cannot back up the old app page"
      # Originals saved by the earlier version of this project.
      [ -f $K/AndroidAutoTmplt.js ] && cp -p $K/AndroidAutoTmplt.js $K/_androidauto/templates/AndroidAuto/js/
      [ -f $K/AndroidAutoTmplt.css ] && cp -p $K/AndroidAutoTmplt.css $K/_androidauto/templates/AndroidAuto/css/
    fi
    echo app > $K/before
  else
    echo none > $K/before
  fi
fi

# ---- the app ----
mkdir -p $B/headunit_libs
for f in headunit websocketd aabuf.so aa-status.sh aa-control.sh aa-wifi.sh aa-screen.sh; do copy $F/aa/$f $A/$f; done
for f in headunit headunit-wrapper headunit.json check-usb.sh usb-allow.list; do copy $F/bin/$f $B/$f; done
for f in libgsth264parse.so libmfw_gst_isink.so libunwind.so.8.0.1; do copy $F/bin/headunit_libs/$f $B/headunit_libs/$f; done
for f in libunwind.so libunwind.so.8; do ln -sf libunwind.so.8.0.1 $B/headunit_libs/$f || die "cannot write $B/headunit_libs/$f"; done
tr -d "\r" < "$HERE/settings.txt" > $A/settings.txt   # Windows editors add \r

# ---- system files ----
mount -o remount,rw / || die "cannot open the system for writing"

# The app page. If the system partition is nearly full, it goes to the large one.
if [ "$(df -k $G | awk 'END {print $(NF - 1) + 0}')" -gt 94 ] || [ -L $G/_androidauto ]; then
  mount -o remount,rw /tmp/mnt/resources 2>/dev/null
  mkdir -p $R && rm -rf $R/_androidauto && cp -R $F/app/_androidauto $R/ || die "cannot copy the app page"
  chmod -R 755 $R/_androidauto
  rm -rf $G/_androidauto && ln -s $R/_androidauto $G/_androidauto || die "cannot link the app page"
else
  rm -rf $G/_androidauto && cp -R $F/app/_androidauto $G/ && chmod -R 755 $G/_androidauto || die "cannot copy the app page"
fi
say "installed $G/_androidauto"
loader_install $F _androidauto "$V"
app_add _androidauto "Android Auto" preload.js

# Very old versions of the app replaced the car's sound settings.
if [ -e /etc/asound.conf.org ] && [ ! -L /etc/asound.conf ] && [ -f /data/asound.conf ]; then
  keep /etc/asound.conf
  rm -f /etc/asound.conf && ln -s /data/asound.conf /etc/asound.conf && say "restored the car's own sound settings"
fi
if grep -q input_filter $SM; then
  keep $SM; sed '/input_filter/d' $SM > /tmp/sm.conf; put /tmp/sm.conf $SM
fi

# Wi-Fi: the firewall step ran at the lowest priority and held Wi-Fi back for minutes.
if grep -q "nice -n 20 /jci/scripts/jci-fw.sh start" $S/start_network.sh 2>/dev/null; then
  keep $S/start_network.sh
  sed 's|nice -n 20 /jci/scripts/jci-fw.sh start|nice -n -10 /jci/scripts/jci-fw.sh start|' $S/start_network.sh > /tmp/sn
  sh -n /tmp/sn && put /tmp/sn $S/start_network.sh
fi

# Start everything with the car. Other add-ons get a lower priority.
[ -f $S/stage_wifi.sh ] || { echo "#!/bin/sh" > $S/stage_wifi.sh && chmod 755 $S/stage_wifi.sh; }
keep $S/stage_wifi.sh
{
  echo "#!/bin/sh"
  echo "#### Android Auto start"
  echo "$B/headunit-wrapper &"
  echo "$B/check-usb.sh &"
  echo "nice -n 5 $A/aa-wifi.sh &"
  echo "$A/websocketd --address=127.0.0.1 --port=9996 --loglevel=fatal sh $A/aa-screen.sh &"
  awk 'NR > 1 || !/^#!/' $S/stage_wifi.sh | sed -e '/9999/d' -e '/headunit/d' -e '/check-usb/d' -e '/Android Auto/d' \
      -e '/aa-wifi.sh/d' -e '/aa-screen.sh/d' -e '/^### Wi-Fi on at start, join/d' -e '/^[ \r]*$/d' \
      -e 's|^watch /jci/scripts/mirroring.sh|nice -n 10 watch /jci/scripts/mirroring.sh|' \
      -e 's|^sh /tmp/mnt/resources/aio/autorun/mzd-casdk.start|nice -n 10 sh /tmp/mnt/resources/aio/autorun/mzd-casdk.start|'
} > /tmp/sw
sh -n /tmp/sw || die "stage_wifi.sh looks wrong"
put /tmp/sw $S/stage_wifi.sh
chmod 755 $S/stage_wifi.sh

# AIO speedometer on demand. This edits the car's own copy, so other tweaks in it stay.
if grep -q "^SPEEDOMETER_ON_DEMAND=yes" $A/settings.txt && [ -f $P/speedometer.js ] && ! grep -qi speedoSocket $P/speedometer.js; then
  if grep -q "new WebSocket(.*:9969" $P/speedometer.js; then
    keep $P/speedometer.js
    { cat $F/speedometer-ondemand.js
      sed -e 's/new WebSocket(\(.*:9969\)/new SpeedoSocket(\1/' -e 's/if (speedCurrent === 0) {/if (speedoIsOpen() \&\& speedCurrent === 0) {/' $P/speedometer.js
    } > /tmp/sp
    put /tmp/sp $P/speedometer.js
    if [ -f $P/speedometer-startup.js ]; then
      keep $P/speedometer-startup.js
      sed 's|^var enableSmallSbSpeedo = true;|var enableSmallSbSpeedo = false;|' $P/speedometer-startup.js > /tmp/ss
      put /tmp/ss $P/speedometer-startup.js
    fi
  else
    say "note: this speedometer reads its data in another way, left alone"
  fi
fi
sync; mount -o remount,ro / 2>/dev/null
say "DONE. Restart the car's screen."

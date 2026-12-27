# Adds and removes apps in the car's Applications list. Needs put, die and say.
# A car without AIO has no loader for extra apps, so this can set one up.
# Its originals are in $L, shared by every package that uses this file.
U=/jci/opera/opera_dir/userjs
OI=/jci/opera/opera_home/opera.ini
SM=/jci/sm/sm.conf
SY=/jci/gui/apps/system/js/systemApp.js
L=/tmp/mnt/data_persist/dev/bin/applist-orig

app_entries() { tr -d '\r\n' < $1 | sed 's/}/}\n/g' | sed -n 's/^[^{]*\({.*}\)$/\1/p'; }
app_count() { if [ -f $U/additionalApps.json ]; then app_entries $U/additionalApps.json | wc -l; else echo 0; fi; }
app_write() { # entries-file
  { echo "["; sed -e 's/^/  /' -e '$!s/$/,/' $1; echo "]"; } > /tmp/apps.json
  [ -f $U/additionalApps.json ] || { echo > $U/additionalApps.json && chmod 755 $U/additionalApps.json; } || die "cannot write the app list"
  put /tmp/apps.json $U/additionalApps.json
  # The CASDK loader reads this copy.
  if [ -f $U/nativeApps.js ] || [ -f $U/CustomApplicationsProxy.js ]; then
    [ -f $U/nativeApps.js ] || { echo > $U/nativeApps.js && chmod 755 $U/nativeApps.js; }
    { printf 'additionalApps = '; cat /tmp/apps.json; } > /tmp/apps.js
    put /tmp/apps.js $U/nativeApps.js
  fi
}
app_add() { # name label preload
  : > /tmp/apps.lst
  [ -f $U/additionalApps.json ] && { app_entries $U/additionalApps.json | grep -v "\"$1\"" > /tmp/apps.lst; }
  echo "{ \"name\": \"$1\", \"label\": \"$2\", \"preload\": \"$3\" }" >> /tmp/apps.lst
  app_write /tmp/apps.lst
}
app_remove() { # name
  [ -f $U/additionalApps.json ] || return 0
  app_entries $U/additionalApps.json | grep -v "\"$1\"" > /tmp/apps.lst
  app_write /tmp/apps.lst
}

# Stops before any change if the car does not look as expected.
loader_check() {
  [ -d $U ] && [ -f $OI ] && [ -f $SM ] && grep -q "User JavaScript=" $OI || die "this car's screen software is not laid out as expected"
}
loader_install() { # folder with additionalApps.js and aio.js, app name, car software version
  mkdir -p $L || die "cannot create $L"
  # Without this a wrong edit could make the screen restart forever.
  if grep -q 'watchdog_enable="true"' $SM || grep -q 'args="-u /jci/gui/index.html"' $SM; then
    [ -f $L/sm.conf ] || cp -p $SM $L/ || die "cannot back up $SM"
    sed -e 's/watchdog_enable="true"/watchdog_enable="false"/' \
        -e 's|args="-u /jci/gui/index.html"|args="-u /jci/gui/index.html --noWatchdogs"|' $SM > /tmp/sm.conf
    put /tmp/sm.conf $SM
  fi
  # Let the screen load extra scripts and read the app list.
  sed 's/User JavaScript=0/User JavaScript=1/' $OI > /tmp/opera.ini
  if grep -q "Allow File XMLHttpRequest=" $OI; then
    sed -i 's/Allow File XMLHttpRequest=.*/Allow File XMLHttpRequest=1/' /tmp/opera.ini
  else
    sed -i '/User JavaScript=/a Allow File XMLHttpRequest=1' /tmp/opera.ini
  fi
  if ! cmp -s /tmp/opera.ini $OI; then
    [ -f $L/opera.ini ] || cp -p $OI $L/ || die "cannot back up $OI"
    put /tmp/opera.ini $OI
  fi
  if [ ! -f $U/additionalApps.js ] && [ ! -f $U/CustomApplicationsProxy.js ]; then
    [ -f $U/fps.js ] && { cp -p $U/fps.js $L/ && rm $U/fps.js || die "cannot move fps.js"; }
    copy $1/additionalApps.js $U/additionalApps.js
    [ -f $U/aio.js ] || copy $1/aio.js $U/aio.js
    touch $L/added-loader
  fi
  # From version 59 on, the car keeps a fixed list of names for Applications.
  case "$3" in 59.*|70.*)
    if [ -f $SY ] && ! grep -q "\"$2\"" $SY; then
      sed "s/\"Applications\": *\[/&\"$2\", /" $SY > /tmp/systemApp.js
      if ! cmp -s /tmp/systemApp.js $SY; then
        [ -f $L/systemApp.js ] || cp -p $SY $L/ || die "cannot back up $SY"
        put /tmp/systemApp.js $SY
      fi
    fi;;
  esac
}
# Takes the loader out again, but only if this set it up and no app needs it.
loader_remove() { # app name
  if [ -f $L/systemApp.js ] && grep -q "\"$1\", " $SY; then
    sed "s/\"$1\", //" $SY > /tmp/systemApp.js; put /tmp/systemApp.js $SY
  fi
  rmdir $L 2>/dev/null   # empty: nothing had to be set up
  [ -f $L/added-loader ] && [ "$(app_count)" -eq 0 ] || return 0
  rm -f $U/additionalApps.js $U/aio.js $U/additionalApps.json
  [ -f $L/fps.js ] && { cp -p $L/fps.js $U/ || die "cannot restore fps.js"; }
  [ -f $L/opera.ini ] && put $L/opera.ini $OI
  [ -f $L/sm.conf ] && put $L/sm.conf $SM
  rm -rf $L
  say "removed the app loader"
}

#!/bin/sh
# aa-control.sh start|stop, used by the Android Auto screen.
W=/tmp/mnt/data_persist/dev/bin/headunit-wrapper
stop_app() {
  P=$(pidof headunit); [ -z "$P" ] && return
  kill $P; sleep 1; kill -9 $P 2>/dev/null
}
case "$1" in
  start)
    # Already connected: leave it alone.
    netstat -tn 2>/dev/null | grep ":5277 .*ESTABLISHED" >/dev/null && pidof headunit >/dev/null && exit 0
    stop_app
    # The wrapper starts the app again by itself within 5 seconds.
    pidof headunit-wrapper >/dev/null || nohup $W >/dev/null 2>&1 </dev/null &
    ;;
  stop)
    for p in $(pidof headunit-wrapper); do kill $p; done
    stop_app
    ;;
esac

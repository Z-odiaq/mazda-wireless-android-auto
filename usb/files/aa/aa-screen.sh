#!/bin/sh
# Answers the Android Auto screen in the car. It accepts these three words only.
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/local/sbin:/usr/sbin:/sbin:$PATH
A=/tmp/mnt/data_persist/dev/bin/aa
while read -r c; do
  case "$c" in
    status) sh $A/aa-status.sh;;
    start|stop) sh $A/aa-control.sh $c;;
  esac
done

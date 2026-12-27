#!/bin/sh
# Tells headunit-wrapper when an Android phone is on the USB cable.
LIST=/tmp/mnt/data_persist/dev/bin/usb-allow.list
PAT=/tmp/usb-allow.pat
sed -n 's/^\([0-9A-Fa-f][0-9A-Fa-f:]*\).*/ID \1/p' $LIST > $PAT
mkdir -p /tmp/root
while true; do
  if lsusb | grep -qi -f $PAT; then
    [ -e /tmp/root/usb_connect ] || touch /tmp/root/usb_connect
  elif [ -e /tmp/root/usb_connect ]; then
    rm -f /tmp/root/usb_connect
  fi
  sleep 2
done

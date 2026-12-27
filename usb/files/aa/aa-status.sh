#!/bin/sh
# Prints one line of JSON for the Android Auto screen.
A=/tmp/mnt/data_persist/dev/bin/aa
W=$(wpa_cli -p /var/run/wpa_supplicant-wlan0 -i wlan0 status 2>/dev/null | sed -n 's/^ssid=//p' | tr -d '"\\')
IP=$(ifconfig wlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p')
[ -d /sys/class/net/wlan0 ] && R=true || R=false
pidof headunit >/dev/null && P=true || P=false
netstat -tn 2>/dev/null | grep ":5277 .*ESTABLISHED" >/dev/null && L=true || L=false
[ -e /tmp/root/usb_connect ] && U=true || U=false
S=$(tr -d '"\\' < /tmp/aa-audio.stat 2>/dev/null)
echo "AASTATUS {\"radio\":$R,\"wifi\":\"$W\",\"ip\":\"$IP\",\"app\":$P,\"phone\":$L,\"usb\":$U,\"stat\":\"$S\"}"

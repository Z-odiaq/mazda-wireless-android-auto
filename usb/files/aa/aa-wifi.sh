#!/bin/sh
# Turns Wi-Fi on once after the car starts, and joins the phone hotspot by name.
# The phone changes its hotspot address (BSSID) at every start; the car saves
# the address with the password and so does not recognise it. This script
# updates the saved address, then asks the car's own network service to connect.
# Without a name in settings.txt, it does this for the strongest saved network
# in range, and only while the car is not connected to any network.
PHONE=$(sed -n "s/^HOTSPOT_NAME=//p" /tmp/mnt/data_persist/dev/bin/aa/settings.txt | tr -d "\r" | sed "s/^\"//; s/\" *$//")
IFC=100
LOG=/tmp/mnt/data_persist/dev/bin/aa/wifi.log
W="wpa_cli -p /var/run/wpa_supplicant-wlan0 -i wlan0"
nms() {
  M=$1; shift
  dbus-send --print-reply --reply-timeout=20000 --address=unix:path=/tmp/dbus_service_socket \
    --type=method_call --dest=com.jci.blm_nms /com/jci/blm_nms com.jci.blm_nms.$M "$@" 2>&1
}
log() { echo "$(cut -d. -f1 /proc/uptime)s $*" >> $LOG; }
mode() { nms WIFI_GetMode int32:$IFC | awk '/int32/{v=$2} END{print v}'; }

[ "$(pidof aa-wifi.sh | wc -w)" -gt 2 ] && exit 0
echo "--- $(date) ---" > $LOG
until nms GetWiFiAutoconnect | grep -q boolean; do sleep 3; done
log "network service ready"
sleep 3
if [ "$(mode)" != 1 ]; then
  log "turning Wi-Fi on: $(nms WIFI_SetMode int32:$IFC int32:1 | awk '/int32|Error/{printf "%s ", $0}')"
fi

N=0; LAST=
while true; do
  N=$((N + 1)); [ $N -lt 20 ] && sleep 8 || sleep 25
  S=$($W status 2>/dev/null | sed -n 's/^wpa_state=//p')
  [ "$S" = "$LAST" ] || { log "state ${S:-off}"; LAST=$S; }
  case "$S" in
    COMPLETED)
      # Just after the start, the hotspot wins over another saved network.
      [ -n "$PHONE" ] && [ $N -le 6 ] || continue
      [ "$($W status | sed -n 's/^ssid=//p')" = "$PHONE" ] && { N=7; continue; };;
    ''|ASSOCIATING|ASSOCIATED|AUTHENTICATING|4WAY_HANDSHAKE|GROUP_HANDSHAKE) continue;;
  esac
  [ "$(mode)" = 1 ] || continue
  $W scan >/dev/null 2>&1; sleep 10
  $W list_networks 2>/dev/null > /tmp/aa-saved
  $W scan_results 2>/dev/null > /tmp/aa-seen
  NAME=$PHONE
  [ -z "$NAME" ] && NAME=$(awk 'BEGIN {FS = "\t"} NR == FNR {if (FNR > 1 && $2 != "") s[$2] = 1; next}
    $5 in s && (n == "" || $3 + 0 > l) {n = $5; l = $3 + 0} END {print n}' /tmp/aa-saved /tmp/aa-seen)
  [ -z "$NAME" ] && continue
  B=$(awk -v s="$NAME" 'BEGIN {FS = "\t"} $5 == s && (b == "" || $3 + 0 > l) {b = $1; l = $3 + 0} END {print b}' /tmp/aa-seen)
  [ -z "$B" ] && continue
  # A scan can hide the connected state for a moment.
  [ "$($W status | sed -n 's/^bssid=//p')" = "$B" ] && continue
  ID=$(awk -v s="$NAME" 'BEGIN {FS = "\t"} $2 == s {i = $1} END {print i}' /tmp/aa-saved)
  [ -z "$ID" ] && { log "$NAME is not saved yet"; continue; }
  log "$NAME seen at $B, using saved network $ID"
  $W set_network $ID bssid $B >/dev/null
  $W save_config >/dev/null
  [ "$S" = COMPLETED ] && { nms Disconnect int32:$IFC >/dev/null; sleep 3; }
  nms WIFI_SelectNetwork int32:$IFC int32:$ID >/dev/null
  log "connect: $(nms Connect int32:$IFC | awk '/int32|Error/{printf "%s ", $0}')"
  sleep 15
done

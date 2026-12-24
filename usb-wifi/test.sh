#!/bin/sh
# Off-car test on the patch engine (HMGAPI_SDK=<unpacked SDK> usb-wifi/test.sh). For each car:
# the driver goes in over that car's expected stock file only, the service is planned, removing the mod
# gives the stock bytes back, and a unit whose Wi-Fi chip HMG-API has seen is refused.
set -e
cd "$(dirname "$0")/.."
. "${HMGAPI_SDK:?set HMGAPI_SDK to the unpacked HMG-API mod SDK}/test/lib.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sum() { python3 -c 'import hashlib,sys; print(hashlib.md5(open(sys.argv[1],"rb").read()).hexdigest())' "$1"; }

car() {  # car <set> <product> <one-bin folder> <board platform>
  echo "== $1"
  export HMGAPI_PRODUCT=$2 HMGAPI_ONEBIN=$3
  R=$T/$1/root
  mkdir -p $R/data/hmgapi/mods $R/data/hmgapi/settings $R/system/wifi
  printf 'ro.board.platform=%s\n' "$4" > $R/props.txt
  : > $R/settings.txt
  cp -r usb-wifi $R/data/hmgapi/mods/; rm $R/data/hmgapi/mods/usb-wifi/test.sh
  python3 - "$R/data/hmgapi/mods/usb-wifi/mod.json" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); d.pop("requires"); json.dump(d,open(sys.argv[1],"w"))
P
  echo "not the expected stock driver" > $R/system/wifi/bcmdhd.ko
  ORIG=$(sum $R/system/wifi/bcmdhd.ko)
  eng apply; has "unknown stock driver refused" "$ORIG" "$out"
  check "... and left alone" "$ORIG" "$(sum $R/system/wifi/bcmdhd.ko)"
  if [ "$5" = gated ]; then
    # a unit whose chip HMG-API has seen on SDIO is not for this mod, whatever its driver file is
    mkdir -p $R/sys/bus/sdio/devices/mmc1:0001:1
    eng plan; has "refused on a unit with a Wi-Fi chip" "not for units with hmgapi.wifi" "$out"
    rmdir $R/sys/bus/sdio/devices/mmc1:0001:1
  fi
  python3 - "$R/data/hmgapi/settings/hmgapi.json" "$ORIG" <<'P'
import json,sys
json.dump({"overrides":{"accept_baseline":[{"path":"/system/wifi/bcmdhd.ko","md5":sys.argv[2]}]}},open(sys.argv[1],"w"))
P
  eng plan; has "service planned" "usb-wifi/usbguard as root, at boot" "$out"
  eng apply; check "apply" 0 $rc
  check "driver in place" "$(sum usb-wifi/files/$1/bcmdhd-rtl8811au.ko)" "$(sum $R/system/wifi/bcmdhd.ko)"
  eng restore; check "restore" 0 $rc
  check "stock bytes back" "$ORIG" "$(sum $R/system/wifi/bcmdhd.ko)"
}

# "gated": mod.json refuses a unit with a Wi-Fi chip. Not the Niro: its stock hotspot feature makes every
# Niro report hmgapi.wifi, chip or not, so a gate would refuse them all (README).
car sg2ev SG2EV.USA.0000.V015.012.260507 sg2ev_us tcc803x open
car tm23 TM23.USA.0000.V016.010.260903 tm23_us tcc897x gated

guard() {  # guard <block 0|1>: run the usbguard service against a fake sysfs and bus directory
  echo "== usbguard, block=$1"
  G=$T/guard$1; rm -rf $G; mkdir -p $G/devs $G/bus; echo 1 > $G/param; chmod 755 $G/bus
  # toolbox's notify on this computer: returns when the directory (its last argument) gets a new entry
  cat > $G/notify <<'N'
for d; do :; done
old=" $(ls "$d" | tr '\n' ' ')"
while [ -d "$d" ]; do
  for f in $(ls "$d"); do case "$old" in *" $f "*) ;; *) exit 0;; esac; done
  sleep 0.05
done
exit 1
N
  # the unit's ip, for one address: $G/eth says the Ethernet port has it
  cat > $G/ip <<N
case "\$*" in
  "-4 addr show dev eth0") [ -f $G/eth ] && echo "    inet 192.168.0.123/24 brd 192.168.0.255 scope global eth0";;
  "addr del 192.168.0.123/24 dev eth0") rm $G/eth;;
  "addr add 192.168.0.123/24 brd + dev eth0") : > $G/eth;;
  *) echo "ip \$*: not expected" >&2; exit 1;;
esac
N
  : > $G/eth
  USBGUARD_IP="sh $G/ip" \
  USBGUARD_PARAM=$G/param USBGUARD_DEVS=$G/devs USBGUARD_BUSDIR=$G/bus USBGUARD_BLOCK=$1 USBGUARD_NOTIFY="sh $G/notify" \
    sh usb-wifi/svc/usbguard.sh > $G/log 2>&1 & GP=$!
  sleep 0.5
  check "adapter out: the Ethernet address on the hotspot's subnet is left alone" yes "$([ -f $G/eth ] && echo yes)"
  mode() { ls -ld $G/bus | awk '{print (substr($1,1,10)=="drwx------") ? 700 : 755}'; }
  mkdir -p $G/devs/1-1; echo 2357 > $G/devs/1-1/idVendor; echo 011e > $G/devs/1-1/idProduct; : > $G/bus/002
  sleep 1
  check "adapter in: port power control off" 0 "$(cat $G/param)"
  if [ "$1" = 1 ]; then want=700 events=1; else want=755 events=0; fi
  check "adapter in: bus directory mode" $want "$(mode)"
  check "adapter in: closed by the plug-in event (Santa Fe only)" $events "$(grep -c 'at plug-in' $G/log)"
  check "adapter in: the Ethernet address on the hotspot's subnet is taken off" "" "$([ -f $G/eth ] && echo yes)"
  rm -r $G/devs/1-1 $G/bus/002; sleep 1
  check "adapter out: the Ethernet address is back" yes "$([ -f $G/eth ] && echo yes)"
  check "adapter out: port power control on" 1 "$(cat $G/param)"
  check "adapter out: bus directory 755" 755 "$(mode)"
  mkdir -p $G/devs/1-2; echo 05ac > $G/devs/1-2/idVendor; echo 12a8 > $G/devs/1-2/idProduct; : > $G/bus/003
  sleep 1
  check "another device in: bus directory stays 755" 755 "$(mode)"
  check "another device in: no plug-in close" $events "$(grep -c 'at plug-in' $G/log)"
  mkdir -p $G/devs/1-3; echo 0bda > $G/devs/1-3/idVendor; echo a811 > $G/devs/1-3/idProduct
  sleep 1
  check "another adapter the driver takes (0bda:a811) in: port power control off" 0 "$(cat $G/param)"
  rm -r $G/devs/1-3; sleep 1
  check "... and out: port power control on" 1 "$(cat $G/param)"
  # an address that wasn't there is not added: adapter in and out again with the port bare
  rm $G/eth; rm -r $G/devs/1-2; mkdir -p $G/devs/1-1; echo 2357 > $G/devs/1-1/idVendor; echo 011e > $G/devs/1-1/idProduct
  sleep 1; rm -r $G/devs/1-1; sleep 1
  check "no Ethernet address before: none added afterwards" "" "$([ -f $G/eth ] && echo yes)"
  check "nothing the fake ip didn't expect" 0 "$(grep -c 'not expected' $G/log)"
  kill $GP; wait $GP 2>/dev/null || true
}
hotspot() {  # the NEMESIS package's hotspot service against a fake /sys and /proc, with its waits cut short
  echo "== hotspot.sh"
  H=$T/hot; mkdir -p $H/bin $H/sys/bus/usb/devices $H/proc/net
  echo "9999.0 0" > $H/proc/uptime; : > $H/proc/net/arp
  printf 'exec /bin/sleep 0.05\n' > $H/bin/sleep
  printf 'echo 1\n' > $H/bin/getprop
  printf 'echo restart >> %s/calls; mkdir -p %s/proc/200; echo hostapd > %s/proc/200/cmdline\n' $H $H $H > $H/bin/app_process
  printf 'echo reoffer >> %s/calls\n' $H > $H/bin/am
  chmod +x $H/bin/*; : > $H/calls
  PATH=$H/bin:$PATH HOTSPOT_ROOT=$H sh nemesis/svc/hotspot.sh > $H/log 2>&1 & HP=$!
  plug() { mkdir -p $H/sys/bus/usb/devices/1-1; echo 2357 > $H/sys/bus/usb/devices/1-1/idVendor; echo 011e > $H/sys/bus/usb/devices/1-1/idProduct; }
  plug; sleep 1.5
  check "adapter in, no hostapd: hotspot restarted once, then one re-offer" "restart reoffer" "$(tr '\n' ' ' < $H/calls | sed 's/ $//')"
  sleep 1
  check "same hostapd: nothing more" 2 "$(wc -l < $H/calls | tr -d ' ')"
  # pulled and put back; the framework itself starts a new hostapd before the service's wait is over
  rm -r $H/sys/bus/usb/devices/1-1 $H/proc/200; sleep 0.3
  plug; mkdir $H/proc/300; echo hostapd > $H/proc/300/cmdline; sleep 1.5
  check "framework's own new hostapd: re-offer, no restart" "restart reoffer reoffer" "$(tr '\n' ' ' < $H/calls | sed 's/ $//')"
  rm -r $H/proc/300; mkdir $H/proc/400; echo hostapd > $H/proc/400/cmdline; echo "? (192.168.0.2) at aa wlan0" > $H/proc/net/arp; sleep 1.5
  check "new hostapd with a phone on the hotspot: no re-offer" 3 "$(wc -l < $H/calls | tr -d ' ')"
  kill $HP; wait $HP 2>/dev/null || true
}
echo "== adapter IDs"
# the services look for exactly the USB IDs the driver modules take
ids() { python3 - "$@" <<'P'
import re,sys
for f in sys.argv[1:]:
    b=open(f,'rb').read()
    if f.endswith('.ko'): s={(v+b':'+p).decode().lower() for v,p in re.findall(rb'alias=usb:v([0-9A-F]{4})p([0-9A-F]{4})',b)}
    else: s=set(re.findall(r'[0-9a-f]{4}:[0-9a-f]{4}',re.search(r'IDS=\$\{USBGUARD_IDS:-"([^"]*)"',b.decode()).group(1)))
    print(len(s),' '.join(sorted(s)))
P
}
W=$(ids usb-wifi/files/tm23/bcmdhd-rtl8811au.ko)
check "the Santa Fe driver takes 26 USB IDs" 26 "${W%% *}"
check "the Niro driver takes the same" "$W" "$(ids usb-wifi/files/sg2ev/bcmdhd-rtl8811au.ko)"
check "usbguard.sh looks for the same" "$W" "$(ids usb-wifi/svc/usbguard.sh)"
check "the NEMESIS package's hotspot.sh looks for the same" "$W" "$(ids nemesis/svc/hotspot.sh)"
guard 1   # Santa Fe: locks the bus directory while the adapter is in
guard 0   # anything else: leaves it alone
hotspot
exit $fail

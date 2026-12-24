#!/system/bin/sh
# Keeps the head unit's hotspot on the adapter. Two cases leave the adapter without one:
# - This car has no stock wireless projection, so nothing starts the hotspot at boot: the driver is never
#   loaded and wlan0 never appears.
# - The hotspot was started with no adapter in. hostapd then fails on a wlan0 that is not there, the
#   framework stays in "enabling", and nothing starts it again at plug-in: wlan0 exists but stays down.
# - The adapter is pulled and put back. wlan0 comes back up, the framework still says "enabled", and the
#   hostapd it holds is dead. So wlan0 and the framework's state do not tell whether a hotspot runs.
# So: while the adapter is on the bus and no hostapd is alive for 5 s, start the hotspot again.
# shortcut: retries every ~27 s for as long as that holds, with no limit; add one if a broken adapter makes this loop a problem.
D=${0%/*}/..
# the driver module's USB IDs: the same list as usb-wifi/svc/usbguard.sh (usb-wifi/test.sh checks both)
IDS=${USBGUARD_IDS:-"0411:0242 0411:029b 04bb:0953 056e:4007 056e:400e 056e:400f 0846:9052 0bda:0811 0bda:0820 \
0bda:0821 0bda:0823 0bda:8822 0bda:a811 0e66:0023 2001:3314 2001:3318 2019:ab32 20f4:804b \
2357:011e 2357:011f 2357:0120 3823:6249 7392:a811 7392:a812 7392:a813 7392:b611"}

# test.sh points HOTSPOT_ROOT at a fake /sys and /proc
R=${HOTSPOT_ROOT:-}
adapter() {
  for d in $R/sys/bus/usb/devices/*; do
    v=; p=; { read -r v < $d/idVendor; read -r p < $d/idProduct; } 2>/dev/null
    case " $IDS " in *" $v:$p "*) return 0;; esac
  done
  return 1
}
# a dead (zombie) hostapd has an empty cmdline, so it does not count. H: the live one's process ID
hostapd() {
  for f in $R/proc/[0-9]*/cmdline; do
    c=; { read -r c < $f; } 2>/dev/null
    case $c in *hostapd*) H=${f%/cmdline}; H=${H##*/}; return 0;; esac
  done
  return 1
}
needed() { adapter && ! hostapd; }

while :; do
  if needed && sleep 5 && needed && [ "$(getprop sys.boot_completed)" = 1 ]; then
    echo "$(date) adapter is in and no hostapd runs: $(CLASSPATH=$D/bin/aprestart.jar app_process /system/bin ApRestart 2>&1)"
    sleep 10 # the framework needs about 8 s to stop the hotspot, reload the driver and start it
  fi
  # A hostapd not seen before runs on the adapter: started above, or by the framework itself. An adapter pulled
  # and put back within a few seconds is the second case (2026-12-24: the framework had a new hostapd up 3 s
  # after plug-in, inside the 5 s wait above, so nothing here ran and the phone was never asked).
  # projection.carplay-aa offers CarPlay only shortly after the car comes on, so a hotspot that starts later
  # gets no phone. Ask it to offer again, unless the car just came on or a phone is on the hotspot already.
  # shortcut: REOFFER is that package's own internal action (seen in 1.0.16), not a documented interface; if an
  # update drops it this does nothing, and the iPhone's Bluetooth off and on is the way again. That package also
  # takes it only twice per Bluetooth link to the phone (1.0.25, Wlcp.reoffer), its own offers after a session
  # ends included: past that it logs "already offered again twice on this link" and Bluetooth off and on is the way.
  if adapter && hostapd && [ "$H" != "$seen" ]; then
    h=$H; sleep 5 # same hostapd 5 s later: the hotspot is up, not one that is just going away
    if adapter && hostapd && [ "$H" = "$h" ]; then
      seen=$h
      read -r u _ < $R/proc/uptime
      case "$(cat $R/proc/net/arp)" in *wlan0*) ;; *)
        [ "${u%.*}" -gt 120 ] && am broadcast -a com.nemesis.carplay.REOFFER >/dev/null 2>&1 &&
          echo "$(date) asked projection.carplay-aa to offer CarPlay again" ;;
      esac
      sleep 10
    fi
  fi
  sleep 2
done

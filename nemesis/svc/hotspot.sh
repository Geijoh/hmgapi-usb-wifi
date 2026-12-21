#!/system/bin/sh
# Keeps the head unit's hotspot on the adapter. Two cases leave the adapter without one:
# - This car has no stock wireless projection, so nothing starts the hotspot at boot: the driver is never
#   loaded and wlan0 never appears.
# - The hotspot was started with no adapter in. hostapd then fails on a wlan0 that is not there, the
#   framework stays in "enabling", and nothing starts it again at plug-in: wlan0 exists but stays down.
# So: while the adapter is on the bus and wlan0 is missing or down for 5 s, start the hotspot again.
# shortcut: retries every ~27 s for as long as that holds, with no limit; add one if a broken adapter makes this loop a problem.
D=${0%/*}/..
N=/sys/class/net/wlan0
ID=${USBGUARD_VID:-2357}${USBGUARD_PID:-011e}

adapter() {
  for d in /sys/bus/usb/devices/*; do
    [ "$(cat $d/idVendor 2>/dev/null)$(cat $d/idProduct 2>/dev/null)" = "$ID" ] && return 0
  done
  return 1
}
# bit 0 of flags is IFF_UP: hostapd brings the interface up when it gets it
up() { f=$(cat $N/flags 2>/dev/null); [ -n "$f" ] && [ $((f & 1)) -eq 1 ]; }
needed() { adapter && ! up; }

while :; do
  if needed && sleep 5 && needed && [ "$(getprop sys.boot_completed)" = 1 ]; then
    echo "$(date) adapter is in and wlan0 is not up: $(CLASSPATH=$D/bin/aprestart.jar app_process /system/bin ApRestart 2>&1)"
    sleep 20 # the framework needs about 8 s to stop the hotspot, reload the driver and start it
  fi
  sleep 2
done

#!/system/bin/sh
# The stock CarPlay app power-cycles the USB port when a wired session doesn't start
# (resetUSB), which would drop the Wi-Fi adapter and the hotspot. While the adapter is
# on the port, keep the kernel's port power control off. Init also turns it on during
# boot, so check the actual value every 0.2 s rather than only setting it once.
#
# Santa Fe (TM23) only: the car's wired Android Auto stack probes every new USB device with
# Android Open Accessory vendor requests (52, 53) about 1.5 s after it attaches. The adapter's
# control endpoint then stops answering, and the driver can't start or reload. While the
# adapter is present, make the bus directory root-only so that probe can't open it (usbfs
# open fails); put it back to 755 when the adapter is gone, so USB drives and wired CarPlay
# work again. The Niro is left alone: it hasn't been seen to need this.
#
# The probe has also come 0.27 s after the adapter got its address (plugged in again just after
# a port power cycle), before the 0.2 s loop had looked. So a second loop waits for a new device
# node in the bus directory (inotify, toolbox's notify) and closes the directory at once if the
# adapter is on the bus: about 0.02 s on the car. The 0.2 s loop opens it again, and still
# closes it should the wait ever miss a plug-in.
#
# Every car: ADB over TCP (persist.service.adb.tcp.enable=1; a NEMESIS package sets it at each
# boot) makes init give the unit's Ethernet port 192.168.0.123/24. That is the hotspot's own
# subnet (192.168.0.1/24), and the Ethernet route comes first: answers to the phone leave on
# Ethernet, so the phone joins the hotspot, gets no DHCP answer, and no session starts. While
# the adapter is in, that address is taken off (looked for every 5 s, as it can be set at any
# time); it is put back when the adapter is gone or the service stops.
P=${USBGUARD_PARAM:-/sys/module/tcc_dwc_otg/parameters/vbus_control_enable}
# Every USB ID the driver module takes (RTL8811AU and RTL8821AU adapters), as sysfs prints them. Only
# 2357:011e (TP-Link Archer T2U Nano) has run on a car. usb-wifi/test.sh holds this list to the module's.
IDS=${USBGUARD_IDS:-"0411:0242 0411:029b 04bb:0953 056e:4007 056e:400e 056e:400f 0846:9052 0bda:0811 0bda:0820 \
0bda:0821 0bda:0823 0bda:8822 0bda:a811 0e66:0023 2001:3314 2001:3318 2019:ab32 20f4:804b \
2357:011e 2357:011f 2357:0120 3823:6249 7392:a811 7392:a812 7392:a813 7392:b611"}
DEVS=${USBGUARD_DEVS:-/sys/bus/usb/devices}
B=${USBGUARD_BUSDIR:-/dev/bus/usb/001}
NOTIFY="notify -c 1 -m 256"   # returns at the first new entry (IN_CREATE)
[ -n "$USBGUARD_NOTIFY" ] && NOTIFY=$USBGUARD_NOTIFY
E=${USBGUARD_ETH:-eth0}
A=${USBGUARD_ADDR:-192.168.0.123/24}
IP=${USBGUARD_IP:-ip}
took=
n=0
BLOCK=
case "${USBGUARD_BLOCK-$(getprop ro.product.name 2>/dev/null)}" in 1|*tm23*) BLOCK=1;; esac

there() {  # the adapter is on the bus (no forks: this also runs between a plug-in and the car's probe)
  for d in $DEVS/*; do
    [ -f $d/idVendor ] || continue
    read v < $d/idVendor; read p < $d/idProduct
    case " $IDS " in *" $v:$p "*) return 0;; esac
  done
  return 1
}

if [ -n "$BLOCK" ]; then
  # ends if notify can't watch the directory: the loop below is then the only guard, as before
  ( while $NOTIFY $B > /dev/null 2>&1; do
      if there; then
        chmod 700 $B
        echo "$(date) adapter guard: $B mode=700 (at plug-in)"
      fi
    done
    echo "$(date) adapter guard: the wait for a plug-in ended (notify failed), only the 0.2 s loop guards now" ) &
  W=$!
fi
trap 'kill $W 2>/dev/null; [ -n "$BLOCK" ] && chmod 755 "$B"; [ -n "$took" ] && $IP addr add $A brd + dev $E; exit' TERM INT
while true; do
  if there; then want=0; else want=1; fi
  if [ "$(cat $P)" != "$want" ]; then
    echo $want > $P
    echo "$(date) adapter guard: vbus_control_enable=$want"
  fi
  if [ -n "$BLOCK" ]; then
    if [ $want = 0 ]; then mode=700; else mode=755; fi
    case "$(ls -ld $B)" in drwx------*) cur=700;; *) cur=755;; esac
    if [ $cur != $mode ]; then
      chmod $mode $B
      echo "$(date) adapter guard: $B mode=$mode"
    fi
  fi
  if [ $want = 0 ]; then
    if [ $n = 0 ]; then
      case "$($IP -4 addr show dev $E 2>/dev/null)" in *"inet $A "*)
        $IP addr del $A dev $E && took=1
        echo "$(date) adapter guard: $E $A taken off (the hotspot's subnet), back when the adapter is out";;
      esac
    fi
    n=$(( (n + 1) % 25 ))
  else
    n=0
    if [ -n "$took" ]; then
      $IP addr add $A brd + dev $E
      took=
      echo "$(date) adapter guard: $E $A back"
    fi
  fi
  sleep 0.2
done

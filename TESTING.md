# Test bundle: wireless CarPlay on a head unit with no Wi-Fi chip

For owners who want to try this before it is in the official mods. This bundle has run on **one
car**: a Hyundai Santa Fe, US, `TM23.USA.0000.V016.010.260903`. Read "What can go wrong" first.

The mod, its driver patch and the `usbguard` service are by dibble9012 (Kyle Dibble-Dabney),
from [HMG-API PR #104](https://github.com/Open-HMG/HMG-API/pull/104), who built it for and ran
it on a Kia Niro EV. The adapter's driver is Realtek's, from
[morrownr/8821au-20210708](https://github.com/morrownr/8821au-20210708). Santa Fe support and
this bundle are by Geijoh.

## What you need

- A head unit this mod has a driver for, on exactly this software:
  - Hyundai Santa Fe (TM23), US, 260903: this bundle was tested on it.
  - Kia Niro EV (SG2EV), US, 260507: dibble9012 ran the mod on one (hotspot and CarPlay sessions
    of up to 7.5 minutes, HMG-API PR #104). **This bundle has not been run on a Niro**, and
    nobody else has reported one.
- HMG-API 1.1.0.
- A TP-Link Archer T2U Nano or Nano AC600 (USB ID `2357:011e`). The driver and the services also take the other 25 USB IDs of RTL8811AU and RTL8821AU adapters (the list is in `usb-wifi/svc/usbguard.sh`), but none of those has been tried on a car.
- An iPhone already paired with the car over Bluetooth.
- A computer with adb, for the install below and to get out of trouble.

## The two packages

| Package | From | What it is |
|---|---|---|
| `usb-wifi-1.0.0-rc.4.zip` | this repo's releases | the adapter's driver and the `usbguard` service |
| `wireless-carplay-aa-2.2.1-alpha.1-usbwifi-test.zip` | [Geijoh/hmgapi-wireless-cp-aa releases](https://github.com/Geijoh/hmgapi-wireless-cp-aa/releases) | Wireless CarPlay + Android Auto 2.2.0 with two changes, below |

The Wireless package is **not** the official mod and is not signed by its authors. It is 2.2.0
plus:

1. the hotspot changes of [hmgapi-wireless-cp-aa#123](https://github.com/Open-HMG/hmgapi-wireless-cp-aa/pull/123):
   it attaches again when the adapter's network interface comes late, and restarts a hotspot
   that the car says is on while nothing is broadcasting;
2. `"hotspot": true` in `mod.json`, without which 2.2.0 refuses to install on a car whose Wi-Fi
   is unpowered ([#116](https://github.com/Open-HMG/hmgapi-wireless-cp-aa/issues/116)).

Its source is the branch `test/tm23-usb-wifi-2.2.0` of Geijoh/hmgapi-wireless-cp-aa. HMG-API
will warn that its author key is not on the trusted list. That is expected for this build.

## Install

Over adb, with both zips pushed to `/data/local/tmp`:

```
adb shell hmgapid engine remove wireless-carplay-aa     # only if the official Wireless mod is installed
adb shell hmgapid engine install /data/local/tmp/wireless-carplay-aa-2.2.1-alpha.1-usbwifi-test.zip
adb shell hmgapid engine install /data/local/tmp/usb-wifi-1.0.0-rc.4.zip
adb shell hmgapid engine plan                            # read it: no "problem" lines
adb shell hmgapid engine apply
adb shell hmgapid reboot
```

The official Wireless mod has to be removed first because a mod can only be updated by the key
that signed it. Its settings stay.

## Use

1. Turn ADB over USB off: the port only powers the adapter in host mode.
2. Plug in the adapter. Nothing else can use the port while it is in.
3. Wait. On the test car CarPlay started 15 to 18 s after the plug-in. "Phone is not responding"
   can show once before it does.
4. Pull the adapter before you turn ADB back on.

## What can go wrong

- **The car's USB reset.** About 6 s after a CarPlay attempt that didn't start, the car's CarPlay
  app can power-cycle the USB port, which drops the adapter. The mod then waits for the adapter
  and tries again, up to three times. The change that stops the reset
  ([#122](https://github.com/Open-HMG/hmgapi-wireless-cp-aa/pull/122)) needs a hook point
  HMG-API doesn't have yet ([HMG-API#392](https://github.com/Open-HMG/HMG-API/pull/392)), so it
  is **not** in this bundle.
- **ADB over TCP.** If the car's ADB TCP switch was on (Engineering Mode, or NEMESIS's "Enable
  ADB accessibility"), the unit's Ethernet port sits on the hotspot's subnet and phones get no
  address. `usbguard` takes that address off while the adapter is in. If CarPlay never starts
  with the phone on the hotspot, look at `adb shell netcfg`: `eth0` must not have
  `192.168.0.123`.
- **Android Auto** over the adapter has not been tried.
- **A car with a working Wi-Fi chip** must not use this: on the Santa Fe the mod refuses to
  install there.

## Going back

```
adb shell hmgapid engine remove usb-wifi
adb shell hmgapid engine remove wireless-carplay-aa
adb shell hmgapid engine apply        # puts the stock files back, the stock bcmdhd.ko included
adb shell hmgapid reboot
```

Then install the official Wireless mod again if you want it.

## Reporting

Open an issue in this repo with your car (model, region, software version), what you did, and
the output of `adb shell hmgapid service-log usb-wifi usbguard`. Don't post VINs, serial numbers
or Bluetooth addresses.

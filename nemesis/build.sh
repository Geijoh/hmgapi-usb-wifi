#!/bin/sh
# The NEMESIS package (id usbwifi.rtl8811au) for the Santa Fe (TM23), and a USB stick folder that installs it:
#   NEMESIS_SRC=<clone of xwtk/hmg_nemesis> nemesis/build.sh [out dir, default out/nemesis]
# The driver and the service are the HMG-API mod's own files (usb-wifi/files/tm23, usb-wifi/svc); only
# NEMESIS.data, svc/hotspot.sh and native/ApRestart.java are kept here. Needs a JDK and d8 (D8=<path>, or on PATH). hmg_nemesis's make_nemesis_package.py checks the descriptor and makes the zip.
set -e
TOOL="${NEMESIS_SRC:?set NEMESIS_SRC to a clone of xwtk/hmg_nemesis}/NEMESIS Source/tools/make_nemesis_package.py"
cd "$(dirname "$0")/.."
OUT=${1:-out/nemesis}
P=$OUT/pkg
rm -rf "$OUT"; mkdir -p "$P/files" "$P/svc" "$P/bin" "$OUT/usb/packages" "$OUT/classes"
cp nemesis/NEMESIS.data LICENSE "$P/"
cp usb-wifi/files/tm23/bcmdhd-rtl8811au.ko "$P/files/"
cp usb-wifi/svc/usbguard.sh nemesis/svc/hotspot.sh "$P/svc/"
javac --release 8 -nowarn -Xlint:-options -d "$OUT/classes" nemesis/native/ApRestart.java
"${D8:-d8}" --release --min-api 19 --output "$P/bin/aprestart.jar" "$OUT"/classes/*.class
rm -rf "$OUT/classes"
python3 "$TOOL" "$P" -o "$OUT/usb/packages/usbwifi.rtl8811au.zip"
printf '[nemesis]\nversion=1.0\ntype=install\npath=packages/usbwifi.rtl8811au.zip\n' > "$OUT/usb/NEMESIS.data"
ls -l "$OUT/usb" "$OUT/usb/packages"

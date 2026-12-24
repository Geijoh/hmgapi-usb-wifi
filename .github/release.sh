#!/bin/sh
# The release files for one tag: the mod signed with the author key, its NEMESIS
# packages, the native NEMESIS package (nemesis/) and SHA256SUMS, in out/assets. Run by .github/workflows/release.yml; runs
# the same on a computer:
#   HMGAPI_SDK=<unpacked SDK> NEMESIS_SRC=<clone of xwtk/hmg_nemesis> .github/release.sh <tag> <author key>
# The tag must be v<mod.json version>. The key must be the private half of
# .github/mod-key.pub: an update signed with another key doesn't install over the old
# one (docs/mod-repos.md in HMG-API, section 5).
set -e
MOD=usb-wifi
REPO=https://github.com/Geijoh/hmgapi-usb-wifi
TAG=${1:?usage: release.sh <tag> <author key>}; KEY=${2:?usage: release.sh <tag> <author key>}
SDK=$(cd "${HMGAPI_SDK:?set HMGAPI_SDK to the unpacked HMG-API mod SDK}" && pwd)
cd "$(dirname "$0")/.."
case $KEY in /*) ;; *) KEY=$PWD/$KEY ;; esac
V=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$MOD/mod.json")
[ "$TAG" = "v$V" ] || { echo "tag $TAG, but $MOD/mod.json's version is $V: tag v$V"; exit 1; }
[ -f .github/mod-key.pub ] || { echo ".github/mod-key.pub is missing: commit the author key's public half (java -cp \$HMGAPI_SDK/lib/hmgapi-engine.jar hmgapi.engine.Signing keygen <file> writes <file> and <file>.pub)"; exit 1; }
# signing reads <key>.pub beside the key: the committed one (a .pub already there must be it)
ENG="java -cp $SDK/lib/hmgapi-engine.jar hmgapi.engine.Signing"
UUID=$($ENG uuid .github/mod-key.pub)
if [ -f "$KEY.pub" ]; then cmp -s "$KEY.pub" .github/mod-key.pub || { echo "$KEY.pub isn't .github/mod-key.pub: wrong key?"; exit 1; }
else cp .github/mod-key.pub "$KEY.pub"; fi
rm -rf out/build out/work out/packages out/dist out/assets
sh "$SDK/bin/build-mod.sh" "$MOD" "out/build/$MOD" "out/work/$MOD"
Z=$(HMGAPI_MOD_BUILD="$PWD/out/build/$MOD" sh "$SDK/bin/mkmodpkg.sh" "$MOD" "$KEY" | tail -1)
[ "$(basename "$Z")" = "$MOD-$V.zip" ] || { echo "$Z"; echo "signing failed: is the key (MOD_KEY) the private half of .github/mod-key.pub, author $UUID?"; exit 1; }
# the signature must check out with the author's UUID, as the engine checks it on the car
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
unzip -q "$Z" -d "$W"
$ENG verify "$W" "$UUID"
sh "$SDK/bin/mknemesismod.sh" "$Z" out/dist
mkdir -p out/assets
cp "$Z" out/dist/"$MOD-$V"-nemesis.zip out/dist/"$MOD-$V"-nemesis-package.zip out/assets/
# the native NEMESIS package, for a car with no HMG-API: the package and a zip to unpack onto a USB stick.
# NEMESIS packages carry no signature. d8 is the Android SDK's, found as the SDK's build-mod.sh finds it.
NV=$(sed -n 's/^package-version=//p' nemesis/NEMESIS.data)
D8=${D8:-$(ls -d "${ANDROID_HOME:-$HOME/Android}"/build-tools/*/d8 | tail -1)} sh nemesis/build.sh out/nemesis
cp out/nemesis/usb/packages/usbwifi.rtl8811au.zip "out/assets/usbwifi.rtl8811au-$NV.zip"
(cd out/nemesis/usb && zip -qr "../../assets/usbwifi.rtl8811au-$NV-usb.zip" .)
(cd out/assets && sha256sum *.zip > SHA256SUMS && cat SHA256SUMS)
# for the catalogue PR in HMG-API, once the release is published (a maintainer's); the
# catalogue lists finals only, so for a pre-release the line a HMG-API pre-release pins it
# with (tools/release-mods.txt)
D=$REPO/releases/download/$TAG/$MOD-$V.zip
case $V in
    *-*) echo "$MOD $V $D $(sha256sum < "$Z" | cut -d' ' -f1)" > out/catalog-command.txt
         echo "Pre-release: not for the catalogue. tools/release-mods.txt line, for a HMG-API pre-release:" ;;
    *) printf '%s\n' "curl -fLO $D" "tools/catalog.py add $MOD-$V.zip --download $D --repo $REPO" > out/catalog-command.txt
       echo "Catalogue (in HMG-API, after publishing):" ;;
esac
cat out/catalog-command.txt

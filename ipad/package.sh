#!/bin/bash
set -eu
app=Payload/GloveLink.app
for item in ../glovebox/klepton/build/ipad/libklalyx.a ../glovebox/klepton/build/ipad/libklepton.a ../glovebox/src/LuaJIT/src/libluajit.a "$app"/{sysroot,alyx-demo,alyx.foz} "$app"/Frameworks/{hlvr,MoltenVK,SDL2,SDL3}.framework; do
  test -e "$item" || { echo "Missing $item. See docs/build.md"; exit 1; }
done
mkdir -p ../local-only
cp Info.plist Icon*.png scene.txt eyes.txt "$app/"
python3 ../tools/notices.py > "$app/ThirdPartyNotices.txt"
bash vr.sh
bash build.sh
archive=../local-only/GloveLink-iPad-0.10.1-unsigned.ipa
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R "$app" "$tmp/GloveLink.app"
codesign --force --deep -s - "$tmp/GloveLink.app"
codesign --verify --deep --strict "$tmp/GloveLink.app"
zip -1qr "$tmp/app.ipa" "$app"
unzip -tq "$tmp/app.ipa"
mv "$tmp/app.ipa" "$archive"

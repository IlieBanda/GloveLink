#!/bin/bash
set -eu
cd "$(dirname "$0")"
case "${1:-}" in
  source) exec python3 tools/source.py ;;
  quest) cd quest; exec bash apk.sh ;;
  ipad) cd ipad; exec bash package.sh ;;
  test) tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; cc quest/rateTest.c -o "$tmp/rates"; "$tmp/rates"; echo "Refresh tests passed"; exit ;;
esac
case "${1:-}" in usb|wifi|diagnostics) ;; *) echo "Usage: bash build.sh source, ipad, quest, test or usb, wifi, diagnostics [quest]"; exit 1;; esac
mkdir -p dist
cd "$1"
if [[ "${2:-host}" == quest ]]; then
  test "$1" != diagnostics
  mkdir -p classes lib/arm64-v8a
  cp xr/jni/arm64-v8a/libopenxr_loader.so lib/arm64-v8a/
  bash apk.sh
else
  mkdir -p Payload/GloveLink.app
  python3 pack.py
  if [[ "$1" == diagnostics ]]; then
    cp MoltenVK/LICENSE Payload/GloveLink.app/MoltenVK-LICENSE.txt
    bash compile.sh
  else
    cp scene.metal Payload/GloveLink.app/scene.txt
    bash build.sh
  fi
  zip -qr "../dist/GloveLink-$1-unsigned.ipa" Payload
fi

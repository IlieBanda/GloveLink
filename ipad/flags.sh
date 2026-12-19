sdk=$(xcrun --sdk iphoneos --show-sdk-path)
M=../glovebox/launcher/.build
flags=(-sdk "$sdk" -target arm64-apple-ios18.0 -parse-as-library -import-objc-header Bridge.h -I "$M/out/Products/Release-iphoneos" -Xcc "-fmodule-map-file=$PWD/$M/out/Intermediates.noindex/GeneratedModuleMaps-iphoneos/CSteamSupport.modulemap")

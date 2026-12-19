set -e
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun clang -isysroot "$sdk" -target arm64-apple-ios18.0 -fobjc-arc -O2 -IMoltenVK/MoltenVK/include -c Link.m -o Probe.o
xcrun --sdk iphoneos swiftc -sdk "$sdk" -target arm64-apple-ios18.0 -parse-as-library -O -import-objc-header Link.h App.swift Probe.o -lc++ -framework IOSurface -framework Metal -framework QuartzCore -framework UIKit -framework CoreGraphics -framework VideoToolbox -framework CoreMedia -framework CoreVideo -Xlinker -no_adhoc_codesign -o Payload/GloveLink.app/GloveLink

set -e
source flags.sh
K=../glovebox/klepton
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -target arm64-apple-ios18.0 -fobjc-arc -I$K/runtime -c Bridge.m -o Bridge.o
xcrun --sdk iphoneos clang -target arm64-apple-ios18.0 -fobjc-arc -I$K/runtime/gfx -I$K/runtime/openvr/src -I$K/runtime -O2 -c Link.m -o HostLink.o
xcrun --sdk iphoneos swiftc "${flags[@]}" -O *.swift Bridge.o HostLink.o "$M"/out/Products/Release-iphoneos/{CSteamSupport,SteamLauncherKit}.o -framework Security -framework CoreImage libklalyx.a $K/build/ipad/libklepton.a ../glovebox/src/LuaJIT/src/libluajit.a -Xlinker -rpath -Xlinker @executable_path/Frameworks -lc++ -liconv -lz -framework Metal -framework UIKit -framework Foundation -framework QuartzCore -framework IOSurface -framework CoreGraphics -framework AVFoundation -framework AudioToolbox -framework CoreAudio -framework VideoToolbox -framework CoreMedia -framework CoreVideo -Xlinker -no_adhoc_codesign -o Payload/GloveLink.app/GloveLink

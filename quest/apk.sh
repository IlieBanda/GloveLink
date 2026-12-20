set -e
mkdir -p ../dist classes lib/arm64-v8a
cp xr/jni/arm64-v8a/libopenxr_loader.so lib/arm64-v8a/
tool=android-ndk-r27c/toolchains/llvm/prebuilt/darwin-x86_64/bin
"$tool/aarch64-linux-android29-clang" -shared -fPIC -O2 -Ixr/prefab/modules/headers/include link.c -Wl,-z,max-page-size=16384 -Wl,--no-undefined -Llib/arm64-v8a -lopenxr_loader -landroid -llog -lEGL -lGLESv3 -lm -o lib/arm64-v8a/liblink.so
javac --release 11 -classpath android-35/android.jar -d classes Main.java
android-15/d8 --min-api 29 --lib android-35/android.jar --output . classes/dev/glovelink/quest/*.class
android-15/aapt2 link -I android-35/android.jar --manifest AndroidManifest.xml -o base.apk
noticeDir=$(mktemp -d)
trap 'rm -rf "$noticeDir"' EXIT
mkdir -p "$noticeDir/assets"
cp ../LICENSE "$noticeDir/assets/GloveLink-LICENSE.txt"
cp ../licenses/OpenXR-Loader.txt "$noticeDir/assets/OpenXR-Loader.txt"
archive=$PWD/base.apk
(cd "$noticeDir" && zip -q "$archive" assets/*.txt)
zip -q base.apk classes.dex lib/arm64-v8a/liblink.so lib/arm64-v8a/libopenxr_loader.so
android-15/zipalign -f 4 base.apk aligned.apk
if [ ! -f debug.jks ]; then keytool -genkeypair -keystore debug.jks -storepass android -keypass android -alias debug -dname "CN=GloveLink Local Debug" -keyalg RSA -keysize 2048 -validity 3650; fi
out=../dist/GloveLink-Quest-USB-0.10.2.apk
android-15/apksigner sign --ks debug.jks --ks-pass pass:android --v4-signing-enabled false --out "$out" aligned.apk
android-15/apksigner verify --verbose "$out"
android-15/aapt2 dump badging "$out" |head -16

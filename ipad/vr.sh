set -e
K=../glovebox/klepton
R=$K/runtime/openvr
mkdir -p obj
for f in $R/src/klvr_*.cpp;do
xcrun --sdk iphoneos clang++ -target arm64-apple-ios18.0 -std=c++17 -O1 -fvisibility=hidden -DVR_API_EXPORT -I$R/src -iquote $R/third_party/openvr -I../MoltenVK/MoltenVK/include -c "$f" -o obj/$(basename "$f").o
done
ld -r -arch arm64 -platform_version ios 18.0 27.3 -o klvr_all.o obj/*.o
cp $K/build/ipad/libklalyx.a .
ar rcs libklalyx.a klvr_all.o

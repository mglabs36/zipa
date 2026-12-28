#!/usr/bin/env bash
# Swift derleyicisini (Clang ve LLD ile birlikte) iPhone için tek statik kütüphane hâline getirir. macOS + Xcode gerekir. Sonuç: motor/
# İlk aşama: derleyicinin yalnızca C++ bölümü. Swift ile yazılmış bölümler (makrolar, ek iyileştirmeler) kapalı.
set -euo pipefail
S="$1"; KOK="$PWD"; T="$PWD/insa"; mkdir -p "$T" "$KOK/motor/lib" "$KOK/motor/include"
# al <depo> <klasör> <desenler…>: yalnızca gereken klasörleri indirir, kesilirse yeniden dener
al() {
  local D="$T/$2" N; [ -f "$D/.tamam" ] && return 0
  for N in 1 2 3 4 5; do
    if [ ! -d "$D/.git" ]; then git clone -q --depth 1 --filter=blob:none --no-checkout -b "swift-$S-RELEASE" "https://github.com/swiftlang/$1" "$D" || { sleep 20; continue; }; fi
    if git -C "$D" sparse-checkout set --no-cone "${@:3}" && git -C "$D" checkout -q; then touch "$D/.tamam"; return 0; fi
    sleep 20
  done
  echo "error: $1 indirilemedi"; return 1
}
al llvm-project llvm-project /llvm/ '!/llvm/test/' '!/llvm/unittests/' /clang/ '!/clang/test/' '!/clang/unittests/' /lld/ '!/lld/test/' /cmake/ /third-party/ /libunwind/include/ /libc/ '!/libc/test/'
# Swift'in LLVM kopyası, bağlayıcının Mach-O için kullanılmasını engelleyen satırlar ekliyor; asıl LLVM'de yoklar
python3 - "$T/llvm-project/lld/MachO/InputFiles.cpp" <<'P'
import re,sys
y=sys.argv[1]; k=open(y).read()
yeni=re.sub(r'  // Swift LLVM fork downstream change start\n  error\("This version of lld does not support.*?// Swift LLVM fork downstream change end\n','',k,flags=re.S)
assert yeni!=k or 'does not support linking for platform' not in k, 'lld satırı bulunamadı'
if yeni!=k: open(y,'w').write(yeni)
P
al swift swift '/*' '!/test/' '!/validation-test/' '!/benchmark/' '!/unittests/'
al swift-cmark cmark '/*'
ORTAK=(-G Ninja -DCMAKE_BUILD_TYPE=MinSizeRel "-DLLVM_ENABLE_PROJECTS=clang;lld" -DLLVM_TARGETS_TO_BUILD=AArch64
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_DOCS=OFF
  -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_LIBEDIT=OFF
  -DLLVM_ENABLE_FFI=OFF -DLLVM_ENABLE_ASSERTIONS=OFF -DLLVM_ENABLE_PLUGINS=OFF -DCLANG_PLUGIN_SUPPORT=OFF
  -DCLANG_ENABLE_STATIC_ANALYZER=OFF -DLLVM_CCACHE_BUILD=ON)
cmake -S "$T/llvm-project/llvm" -B "$T/mac" "${ORTAK[@]}"
ninja -C "$T/mac" llvm-min-tblgen llvm-tblgen clang-tblgen
IOS=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 -DCMAKE_MACOSX_BUNDLE=OFF)
cmake -S "$T/cmark" -B "$T/cmark-ios" -G Ninja -DCMAKE_BUILD_TYPE=MinSizeRel "${IOS[@]}" -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF -DCMARK_TESTS=OFF -DCMAKE_INSTALL_PREFIX="$T/cmark-kur"
ninja -C "$T/cmark-ios" install
cmake -S "$T/llvm-project/llvm" -B "$T/ios" "${ORTAK[@]}" "${IOS[@]}" \
  -DLLVM_HOST_TRIPLE=arm64-apple-ios16.0 -DLLVM_DEFAULT_TARGET_TRIPLE=arm64-apple-ios16.0 \
  -DLLVM_NATIVE_TOOL_DIR="$T/mac/bin" -DLLVM_TABLEGEN="$T/mac/bin/llvm-tblgen" -DCLANG_TABLEGEN="$T/mac/bin/clang-tblgen" \
  -DLLVM_BUILD_TOOLS=OFF -DLLVM_BUILD_UTILS=OFF -DCLANG_BUILD_TOOLS=OFF -DLLD_BUILD_TOOLS=OFF \
  -DLLVM_EXTERNAL_PROJECTS=swift -DLLVM_EXTERNAL_SWIFT_SOURCE_DIR="$T/swift" -Dcmark-gfm_DIR="$T/cmark-kur/lib/cmake" \
  -DSWIFT_ENABLE_SWIFT_IN_SWIFT=OFF -DSWIFT_BUILD_SWIFT_SYNTAX=OFF -DSWIFT_BUILD_REGEX_PARSER_IN_COMPILER=OFF \
  -DSWIFT_HOST_VARIANT=iphoneos -DSWIFT_HOST_VARIANT_SDK=IOS -DSWIFT_HOST_VARIANT_ARCH=arm64 -DSWIFT_SDKS=IOS -DSWIFT_DARWIN_SUPPORTED_ARCHS=arm64 \
  -DSWIFT_DARWIN_DEPLOYMENT_VERSION_IOS=16.0 -DCMAKE_Swift_COMPILER_TARGET=arm64-apple-ios16.0 -DUUID_LIBRARY=-lSystem \
  -DSWIFT_BUILD_DYNAMIC_STDLIB=OFF -DSWIFT_BUILD_STATIC_STDLIB=OFF -DSWIFT_BUILD_DYNAMIC_SDK_OVERLAY=OFF -DSWIFT_BUILD_STATIC_SDK_OVERLAY=OFF \
  -DSWIFT_BUILD_REMOTE_MIRROR=OFF -DSWIFT_BUILD_SOURCEKIT=OFF -DSWIFT_INCLUDE_TESTS=OFF -DSWIFT_INCLUDE_DOCS=OFF -DSWIFT_INCLUDE_BENCHMARKS=OFF \
  -DSWIFT_STDLIB_SUPPORT_BACK_DEPLOYMENT=OFF -DSWIFT_ENABLE_DISPATCH=OFF -DSWIFT_ENABLE_EXPERIMENTAL_CXX_INTEROP=OFF \
  -DSWIFT_BUILD_STDLIB_CXX_MODULE=OFF -DSWIFT_BUILD_STDLIB_EXTRA_TOOLCHAIN_CONTENT=OFF -DSWIFT_BUILD_LIBEXEC=OFF
[ "${2:-}" = ayar ] && exit 0
ninja -C "$T/ios" -k 40 swiftFrontendTool clangCodeGen clangFrontend lldCommon lldMachO LLVMAArch64CodeGen LLVMAArch64AsmParser clang-resource-headers
libtool -static -no_warning_for_no_symbols -o "$KOK/motor/lib/libZipaMotor.a" "$T"/ios/lib/*.a "$T"/cmark-kur/lib/*.a
for D in "$T"/llvm-project/{llvm,clang,lld}/include "$T"/ios/include "$T"/ios/tools/clang/include "$T/swift/include" "$T/ios/tools/swift/include"; do
  rsync -a --prune-empty-dirs --include='*/' --include='*.h' --include='*.def' --include='*.inc' --exclude='*' "$D/" "$KOK/motor/include/"
done
cp -R "$T"/ios/lib/clang/*/include "$KOK/motor/clang-include"
cp "$T/llvm-project/llvm/LICENSE.TXT" "$KOK/motor/LLVM-LISANS.txt"; cp "$T/swift/LICENSE.txt" "$KOK/motor/SWIFT-LISANS.txt"
ls -lh "$KOK/motor/lib"

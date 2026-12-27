#!/usr/bin/env bash
# Clang ve LLD'yi iPhone için tek bir statik kütüphane hâline getirir (macOS + Xcode gerekir). Sonuç: motor/
set -euo pipefail
S="$1"; KOK="$PWD"; T="$PWD/insa"; mkdir -p "$T/kaynak" "$KOK/motor/lib" "$KOK/motor/include"
curl -fsSL --retry 3 "https://github.com/llvm/llvm-project/releases/download/llvmorg-$S/llvm-project-$S.src.tar.xz" | tar -xJ -C "$T/kaynak" --strip-components 1
ORTAK=(-G Ninja -DCMAKE_BUILD_TYPE=MinSizeRel "-DLLVM_ENABLE_PROJECTS=clang;lld" -DLLVM_TARGETS_TO_BUILD=AArch64
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_DOCS=OFF
  -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_LIBEDIT=OFF
  -DLLVM_ENABLE_FFI=OFF -DLLVM_ENABLE_ASSERTIONS=OFF -DLLVM_ENABLE_PLUGINS=OFF -DCLANG_PLUGIN_SUPPORT=OFF
  -DCLANG_ENABLE_ARCMT=OFF -DCLANG_ENABLE_STATIC_ANALYZER=OFF)
# 1) Mac'te çalışan üretici araçlar
cmake -S "$T/kaynak/llvm" -B "$T/mac" "${ORTAK[@]}"
ninja -C "$T/mac" llvm-tblgen clang-tblgen
# 2) iPhone kütüphaneleri
cmake -S "$T/kaynak/llvm" -B "$T/ios" "${ORTAK[@]}" -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 -DCMAKE_MACOSX_BUNDLE=OFF \
  -DLLVM_HOST_TRIPLE=arm64-apple-ios16.0 -DLLVM_DEFAULT_TARGET_TRIPLE=arm64-apple-ios16.0 \
  -DLLVM_NATIVE_TOOL_DIR="$T/mac/bin" -DLLVM_TABLEGEN="$T/mac/bin/llvm-tblgen" -DCLANG_TABLEGEN="$T/mac/bin/clang-tblgen" \
  -DLLVM_BUILD_TOOLS=OFF -DLLVM_BUILD_UTILS=OFF -DCLANG_BUILD_TOOLS=OFF -DLLD_BUILD_TOOLS=OFF
ninja -C "$T/ios" clangCodeGen clangFrontend lldCommon lldMachO LLVMAArch64CodeGen LLVMAArch64AsmParser
libtool -static -no_warning_for_no_symbols -o "$KOK/motor/lib/libZipaMotor.a" "$T"/ios/lib/*.a
for D in "$T"/kaynak/{llvm,clang,lld}/include "$T"/ios/include "$T"/ios/tools/clang/include; do
  rsync -a --prune-empty-dirs --include='*/' --include='*.h' --include='*.def' --include='*.inc' --exclude='*' "$D/" "$KOK/motor/include/"
done
cp "$T/kaynak/llvm/LICENSE.TXT" "$KOK/motor/LLVM-LISANS.txt"
ls -lh "$KOK/motor/lib"

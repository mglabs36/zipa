#!/usr/bin/env bash
# Telefondaki motorun ayarlarını bilgisayardaki clang ve ld64.lld ile dener.
set -euo pipefail
cd "$(dirname "$0")/.."; T=$(mktemp -d); LLD=$(ls -d /usr/lib/llvm-*/bin/ld64.lld 2>/dev/null | tail -1 || command -v ld64.lld)
c++ -std=c++17 deneme/ayarlar.cpp -o $T/a
mapfile -t D < <($T/a d MiniSDK/ornek.m $T/o.o MiniSDK); clang -cc1 "${D[@]}"
mapfile -t B < <($T/a b $T/o.o $T/uyg MiniSDK); $LLD "${B[@]}"
file $T/uyg; ls -l $T/uyg; echo $T

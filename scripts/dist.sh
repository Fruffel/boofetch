#!/usr/bin/env bash
# Build every release target on this machine into dist/:
#   linux-x86_64    native gcc, static glibc
#   linux-aarch64   zig cc, static musl
#   macos-aarch64   zig cc, libSystem only (frameworks load at runtime)
#   windows-x86_64  zig cc, static mingw
# Then smoke-test what this machine can run (x86_64 natively, aarch64 via qemu if present).
set -euo pipefail
cd "$(dirname "$0")/.."

nim_c() { nim c --hints:off --warnings:off "$@" src/boofetch.nim; }
zig_c() {   # zig_c <zig-target> <nim os> <nim cpu> <out>
  ZIG_TARGET="$1" nim_c -d:zig --os:"$2" --cpu:"$3" --cc:clang \
    --clang.exe="$PWD/scripts/zigcc" --clang.linkerexe="$PWD/scripts/zigcc" \
    --nimcache:"$PWD/.nimcache/$1" -o:"$4"
}

rm -rf dist && mkdir -p dist
echo "† linux-x86_64";   nim_c --nimcache:"$PWD/.nimcache/native" -o:dist/linux-x86_64/boofetch
echo "† linux-aarch64";  zig_c aarch64-linux-musl  linux   arm64 dist/linux-aarch64/boofetch
echo "† macos-aarch64";  zig_c aarch64-macos.12.0  macosx  arm64 dist/macos-aarch64/boofetch
echo "† windows-x86_64"; zig_c x86_64-windows-gnu  windows amd64 dist/windows-x86_64/boofetch.exe

echo "† smoke tests"
for t in blood slime ectoplasm vhs eldritch inferno; do dist/linux-x86_64/boofetch -s -t "$t" >/dev/null; done
dist/linux-x86_64/boofetch --version
if command -v qemu-aarch64-static >/dev/null || command -v qemu-aarch64 >/dev/null; then
  q=$(command -v qemu-aarch64-static || command -v qemu-aarch64)
  "$q" dist/linux-aarch64/boofetch -s >/dev/null && "$q" dist/linux-aarch64/boofetch --version
else
  echo "  (no qemu-aarch64: linux-aarch64 not run)"
fi
file dist/*/boofetch* | sed 's/, BuildID[^,]*//'

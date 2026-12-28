#!/bin/bash
# Build GE-Proton11-19-16K from pinned sources: build.sh NEW_DIR
# Explained in docs/building-proton-16k.md. Never touches Steam.
set -euo pipefail
P=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1/downloads"; cd "$1"; W=$PWD
[ ! -e src ] || { echo "$W/src exists, use a new directory" >&2; exit 1; }
for c in cmake ninja clang flex bison autoreconf perl python3 git curl; do
  command -v $c >/dev/null || { echo "missing: $c" >&2; exit 1; }
done

NAME=GE-Proton11-19-16K
GE=GE-Proton11-19
FEX=7d3090f78237267b2adf2d32116f0105b8d665cb
LLVM=llvm-mingw-20261215-ucrt-ubuntu-22.04-aarch64
J=$(($(nproc) - 2))
exec 3>&1

download() { # URL CHECKSUM_TOOL CHECKSUM
  local f=downloads/${1##*/}
  [ -f "$f" ] || { curl -fsSL -o "$f.part" "$1"; mv "$f.part" "$f"; }
  echo "$3  $f" | $2 -c --quiet
}

fetch() { # DIR URL COMMIT: only that commit; plain submodule updates pull every branch
  git init -q "$1"
  git -C "$1" fetch -q --depth 1 "$2" "$3"
  git -C "$1" -c advice.detachedHead=false checkout -q FETCH_HEAD
}

submodules() { # PATH...
  local m u c pids=()
  for m; do
    u=$(git config -f .gitmodules --get-regexp 'path$' | sed -n "s|\.path $m\$||p")
    u=$(git config -f .gitmodules "$u.url"); c=$(git rev-parse "HEAD:$m")
    fetch "$m" "$u" "$c" & pids+=($!)
  done
  for m in "${pids[@]}"; do wait "$m"; done
}

build_fex() { # MINGW_TRIPLE TARGET
  cmake -S src/fex -B "$2" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DCMAKE_TOOLCHAIN_FILE="$W/src/fex/Data/CMake/toolchain_mingw.cmake" -DMINGW_TRIPLE="$1" \
    -DBUILD_TESTING=False -DENABLE_JEMALLOC_GLIBC_ALLOC=False -DENABLE_LTO=False \
    -DTUNE_CPU=cortex-a57 -DTUNE_ARCH=generic
  nice ninja -C "$2" -j "$J" "$2"
}

fex() {
  fetch src/fex https://github.com/FEX-Emu/FEX $FEX; cd src/fex
  submodules External/{vixl,fmt,xxhash,tracy,range-v3,unordered_dense,rpmalloc,zydis,jemalloc_glibc,Vulkan-Headers,drm-headers} Source/Common/cpp-optparse
  git apply "$P"/fex-volpage6/*.patch
  git apply "$P/fex-16k/volpage6-16k.patch"
  cd "$W"
  build_fex arm64ec-w64-mingw32 arm64ecfex
  build_fex aarch64-w64-mingw32 wow64fex
  echo "FEX built" >&3
}

wine() {
  git clone -q --depth 1 -b $GE https://github.com/GloriousEggroll/proton-ge-custom src/ge; cd src/ge
  submodules wine wine-staging
  # GE reverts this old commit, so it must be present
  git -C wine fetch -q --depth 2 https://github.com/ValveSoftware/wine e813ca5771658b00875924ab88d525322e50d39f
  # Only the Wine half of GE's script; line numbers are valid for this GE version alone
  local s=patches/protonprep-valve-staging.sh
  sed -n '3,15p;80,85p;131,1182p' $s > "$W/ge-prep.sh"
  bash "$W/ge-prep.sh" > "$W/ge-prep.log" 2>&1
  if grep -E 'FAILED|malformed' "$W/ge-prep.log"; then exit 1; fi
  cd wine
  patch -p1 < "$P/wine-16k/ge-11-19-ntdll-16k.patch"
  for p in slim-syscall-dispatcher alert-futex alert-adaptive-spin; do
    patch -p1 < "$P/wine-aurora/wine-arm64-$p.patch"
  done
  autoreconf -f
  XDG_CACHE_HOME=$W/cache dlls/winevulkan/make_vulkan -x vk.xml -X video.xml
  tools/make_specfiles
  mkdir "$W/wine-build"; cd "$W/wine-build"
  ../src/ge/wine/configure CC=/usr/bin/clang --enable-win64 --enable-archs=arm64ec,aarch64 --without-x --without-freetype --disable-tests -q
  nice make -j "$J" dlls/ntdll/ntdll.so
  echo "Wine built" >&3
}

download https://github.com/mstorsjo/llvm-mingw/releases/download/20261215/$LLVM.tar.xz sha256sum \
  8285046ceb5fb848bcdb8db2bdaef075725453b128ab339f8d4498140dd62eb5 & a=$!
download https://github.com/GloriousEggroll/proton-ge-custom/releases/download/$GE/$GE-aarch64.tar.gz sha512sum \
  694e99ec883d267c88fdc01c3eb6b2eb1e0ea3d6ce4dd14411778150f3b6aa532a850ee13374dd6a5f4bd47cb176e69be8f12ea1bc647c576b86810ccf6be131 & b=$!
wait $a; wait $b
tar xf downloads/$LLVM.tar.xz
echo "downloads ready"
export PATH=$W/$LLVM/bin:$PATH
(fex) > fex.log 2>&1 & a=$!
(wine) > wine.log 2>&1 & b=$!
wait $a || { tail -5 fex.log; exit 1; }
wait $b || { tail -5 wine.log; exit 1; }

mkdir files
llvm-strip -o files/ntdll.so wine-build/dlls/ntdll/ntdll.so
for t in arm64ec wow64; do llvm-strip -o files/lib${t}fex.dll ${t}fex/Bin/lib${t}fex.dll; done
(cd files && sha256sum * > SHA256SUMS)
GE_ARCHIVE=$W/downloads/$GE-aarch64.tar.gz "$P/../install.sh" "$W/files" "$W"

"$P/../tests/16k/run.sh" $NAME "$W/$LLVM/bin"
echo "ready: $W/$NAME"

#!/bin/bash
# Memory checks for a Proton on 16K pages: run.sh PROTON_DIR LLVM_MINGW_BIN
set -euo pipefail
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
S=$(cd "$(dirname "$0")" && pwd); B=$(realpath "$1")/files/bin; fail=0
"$2/x86_64-w64-mingw32-clang" -w -O1 -o "$T/pages64.exe" "$S/pages.c"
"$2/i686-w64-mingw32-clang" -w -O1 -o "$T/pages32.exe" "$S/pages.c"
"$2/x86_64-w64-mingw32-clang" -w -O2 -o "$T/tso64.exe" "$S/tso.c"
export WINEPREFIX=$T/pfx WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe,mscoree,mshtml='
echo "host page size $(getconf PAGESIZE)"
for t in pages64 pages32 tso64; do
  dll=libarm64ecfex.dll; [ $t = pages32 ] && dll=libwow64fex.dll
  echo "== $t"
  HODLL=$dll timeout -k 5 120 "$B/wine" "$T/$t.exe" > "$T/out" 2>&1 || { echo "exit $?"; fail=1; }
  cat "$T/out"
  if [ $t = tso64 ]; then grep -qE 'seen=[1-9][0-9]* bad=0' "$T/out" || fail=1
  else { grep -q '^done' "$T/out" && ! grep -qE '(bad|stale_code)=[1-9]' "$T/out"; } || fail=1; fi
done
timeout -k 5 15 "$B/wineserver" -k || true
[ $fail = 0 ] && echo "checks passed" || { echo "CHECKS FAILED"; exit 1; }

#!/bin/sh
# Fix tcc 0.9.27 libtcc1: __udivmoddi4 is declared static, so it can't be
# exported.
#
# lib/libtcc1.c line 148:
#   static UDWtype __udivmoddi4 (UDWtype n, UDWtype d, UDWtype *rp)
# On a 64-bit divide in code tcc compiles, the linker looks for that symbol in
# libtcc1.a and finds it as lowercase 't' (local) instead of 'T' (global).
# Result: "undefined symbol __udivmoddi4" when linking user programs.
#
# Fix: drop the 'static' so it becomes a global symbol.
#
# Apply before 'make cross-i386'.

set -e
SRC="${1:?usage: $0 <tcc-src-dir>}"
F="$SRC/lib/libtcc1.c"
[ -f "$F" ] || { echo "not found: $F" >&2; exit 1; }

sed -i 's|^static UDWtype __udivmoddi4|UDWtype __udivmoddi4|' "$F"

echo "OK: __udivmoddi4 is now global in $F"

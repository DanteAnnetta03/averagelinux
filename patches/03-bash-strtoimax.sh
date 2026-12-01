#!/bin/sh
# Fix bash 5.2 + static musl cross: multiple definition of strtoimax.
#
# bash's ./configure runs TWO checks:
#   1) AC_CHECK_FUNC: does strtoimax exist?  -> yes, musl provides it.
#   2) AC_RUN_IFELSE: does it work correctly? -> runs a test binary.
# Cross-compiling, AC_RUN_IFELSE cannot run a target binary, so it answers
# "no" by default and bash adds its own lib/sh/strtoimax.o to LIBOBJS. Linking
# -static, that copy and musl's copy land in the same binary ->
# "multiple definition".
#
# Fix: drop strtoimax from LIBOBJS in lib/sh/Makefile, and remove the orphan
# .o to force a relink.
#
# Apply AFTER './configure', BEFORE 'make'.

set -e
SRC="${1:?usage: $0 <bash-src-dir>}"
F="$SRC/lib/sh/Makefile"
[ -f "$F" ] || { echo "not found: $F (run ./configure first)" >&2; exit 1; }

sed -i 's|\${LIBOBJDIR}strtoimax\$U\.o||' "$F"
rm -f "$SRC/lib/sh/strtoimax.o" "$SRC/lib/sh/libsh.a" "$SRC/bash"

echo "OK: strtoimax removed from LIBOBJS in $F"

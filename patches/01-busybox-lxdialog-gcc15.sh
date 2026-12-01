#!/bin/sh
# Fix busybox 1.36.1 menuconfig under GCC 15 + shell quoting.
#
# Problem 1: the script's test program uses K&R "main() {}". GCC 15 defaults to
#   C23, which rejects a function with no explicit return type.
# Problem 2: make passes -DCURSES_LOC="<ncurses.h>" to the script as an
#   argument, but the shell eats the double quotes before the script uses them.
#   At compile time "<" is then read as a redirection and the test fails.
#
# Fix: int main(void){return 0;} + hardcode the include to <ncurses.h>.

set -e
SRC="${1:?usage: $0 <busybox-src-dir>}"
F="$SRC/scripts/kconfig/lxdialog/check-lxdialog.sh"
[ -f "$F" ] || { echo "not found: $F" >&2; exit 1; }

sed -i 's/main() {}/int main(void){return 0;}/' "$F"
sed -i 's|#include CURSES_LOC|#include <ncurses.h>|' "$F"

echo "OK: patched $F"

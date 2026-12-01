#!/bin/sh
# Turn off SHA1/SHA256 hardware acceleration in busybox 1.36.1.
#
# The x86-32 SHA-NI assembly (libbb/hash_md5_sha256_x86-32_shaNI.S) emits
# relocations in a read-only segment. Linking '-static' against musl, ld
# aborts with:
#   read-only segment has dynamic relocations
# Fix: unset CONFIG_SHA1_HWACCEL and CONFIG_SHA256_HWACCEL in .config. The
# portable C implementation takes over; the performance difference does not
# matter here.
#
# Apply AFTER 'make defconfig' / 'make menuconfig', BEFORE 'make'.

set -e
SRC="${1:?usage: $0 <busybox-src-dir>}"
F="$SRC/.config"
[ -f "$F" ] || { echo "not found: $F (run defconfig first)" >&2; exit 1; }

sed -i 's|^CONFIG_SHA256_HWACCEL=y|# CONFIG_SHA256_HWACCEL is not set|' "$F"
sed -i 's|^CONFIG_SHA1_HWACCEL=y|# CONFIG_SHA1_HWACCEL is not set|' "$F"

echo "OK: SHA-NI disabled in $F"

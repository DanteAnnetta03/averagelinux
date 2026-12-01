#!/usr/bin/env bash
# scripts/env.sh — build environment for AverageLinux. SOURCE this, do not execute:
#
#     source scripts/env.sh
#
# Sourcing keeps the exports alive in your current shell. Running it in a
# subshell (`bash scripts/env.sh`) sets the vars and then throws them away.
#
# ALX_ROOT comes from this file's own location, so the tree is relocatable.

# Resolve the repo root from this script's path, whether sourced from bash or zsh.
if [ -n "${BASH_SOURCE:-}" ]; then _alx_self="${BASH_SOURCE[0]}"
elif [ -n "${ZSH_VERSION:-}" ]; then _alx_self="${(%):-%x}"
else _alx_self="$0"; fi
ALX_ROOT="$(cd "$(dirname "$_alx_self")/.." && pwd)"
unset _alx_self

export ALX_ROOT
export ALX_BUILD="$ALX_ROOT/build"
export ALX_SRC="$ALX_BUILD/sources"
export ALX_STAGE="$ALX_BUILD/staging"
export ALX_ROOTFS="$ALX_BUILD/rootfs"
export ALX_ISO="$ALX_BUILD/iso"
export ALX_CROSS="$ALX_ROOT/i486-linux-musl-cross"
export ALX_SYSROOT="$ALX_CROSS/i486-linux-musl"
export NCPREFIX="$ALX_STAGE/ncurses-prefix"     # used by nano and joe

# Put the cross toolchain first on PATH (only once, even if re-sourced).
case ":$PATH:" in
    *":$ALX_CROSS/bin:"*) : ;;                   # already present
    *) export PATH="$ALX_CROSS/bin:$PATH" ;;
esac

export CROSS=i486-linux-musl-
export CC="${CROSS}gcc"
export CXX="${CROSS}g++"
export AR="${CROSS}ar"
export LD="${CROSS}ld"
export STRIP="${CROSS}strip"
export RANLIB="${CROSS}ranlib"
export HOST_TRIPLET=i486-linux-musl

# -Os: size over speed. -static: no shared libs on the target.
export ALX_CFLAGS="-Os -pipe"
export ALX_LDFLAGS="-static"
export MAKEFLAGS="-j$(nproc)"

# List of build subdirectories, so other scripts can create them consistently.
export ALX_DIRS="$ALX_SRC $ALX_STAGE $ALX_ROOTFS $ALX_ISO/isolinux"

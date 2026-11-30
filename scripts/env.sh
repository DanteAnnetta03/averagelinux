#!/usr/bin/env bash
# scripts/env.sh — build environment for MiniLinux. SOURCE this, do not execute:
#
#     source scripts/env.sh
#
# Sourcing keeps the exports alive in your current shell. Running it in a
# subshell (`bash scripts/env.sh`) sets the vars and then throws them away.
#
# Unlike the original build/env.sh, MLX_ROOT is derived from this file's
# location, so the tree is relocatable (no hard-coded /home/<user> path).

# Resolve the repo root from this script's path, whether sourced from bash or zsh.
if [ -n "${BASH_SOURCE:-}" ]; then _mlx_self="${BASH_SOURCE[0]}"
elif [ -n "${ZSH_VERSION:-}" ]; then _mlx_self="${(%):-%x}"
else _mlx_self="$0"; fi
MLX_ROOT="$(cd "$(dirname "$_mlx_self")/.." && pwd)"
unset _mlx_self

export MLX_ROOT
export MLX_BUILD="$MLX_ROOT/build"
export MLX_SRC="$MLX_BUILD/sources"
export MLX_STAGE="$MLX_BUILD/staging"
export MLX_ROOTFS="$MLX_BUILD/rootfs"
export MLX_ISO="$MLX_BUILD/iso"
export MLX_CROSS="$MLX_ROOT/i486-linux-musl-cross"
export MLX_SYSROOT="$MLX_CROSS/i486-linux-musl"
export NCPREFIX="$MLX_STAGE/ncurses-prefix"     # used by nano and joe

# Put the cross toolchain first on PATH (only once, even if re-sourced).
case ":$PATH:" in
    *":$MLX_CROSS/bin:"*) : ;;                   # already present
    *) export PATH="$MLX_CROSS/bin:$PATH" ;;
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
export MLX_CFLAGS="-Os -pipe"
export MLX_LDFLAGS="-static"
export MAKEFLAGS="-j$(nproc)"                    # (was MAKEFLAFS in the old env.sh)

# List of build subdirectories, so other scripts can create them consistently.
export MLX_DIRS="$MLX_SRC $MLX_STAGE $MLX_ROOTFS $MLX_ISO/isolinux"

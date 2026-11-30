#!/usr/bin/env bash
# scripts/lib.sh — shared helpers for the MiniLinux bootstrap tooling.
# Sourced by the other scripts; not meant to be run directly.
#
# Goals: clear messages, loud failure, no magic. Read it — it is short.

# Colors, but only when stdout is a terminal (so logs/pipes stay clean).
if [ -t 1 ]; then
    _C_RESET=$'\033[0m'; _C_RED=$'\033[31m'; _C_GRN=$'\033[32m'
    _C_YEL=$'\033[33m';  _C_BLU=$'\033[34m'; _C_DIM=$'\033[2m'
else
    _C_RESET=; _C_RED=; _C_GRN=; _C_YEL=; _C_BLU=; _C_DIM=
fi

info()  { printf '%s[*]%s %s\n' "$_C_BLU" "$_C_RESET" "$*"; }
ok()    { printf '%s[ok]%s %s\n' "$_C_GRN" "$_C_RESET" "$*"; }
warn()  { printf '%s[!]%s %s\n' "$_C_YEL" "$_C_RESET" "$*" >&2; }
step()  { printf '\n%s== %s ==%s\n' "$_C_BLU" "$*" "$_C_RESET"; }
dim()   { printf '%s    %s%s\n' "$_C_DIM" "$*" "$_C_RESET"; }

# die MESSAGE — print to stderr in red and exit non-zero. Fail loud.
die() {
    printf '%s[FAIL]%s %s\n' "$_C_RED" "$_C_RESET" "$*" >&2
    exit 1
}

# need_cmd NAME [HINT] — require a command on the host, or die with a hint.
need_cmd() {
    command -v "$1" >/dev/null 2>&1 || die "missing required command: '$1'${2:+  ($2)}"
}

# sha256_of FILE — print the sha256 hex of FILE (host tool, portable).
sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        die "need sha256sum or shasum to verify downloads"
    fi
}

#!/usr/bin/env bash
# scripts/00-host-deps.sh — check (and optionally install) the Debian/Ubuntu host
# packages needed to build AverageLinux. Idempotent: it only reports what is missing.
#
#   ./scripts/00-host-deps.sh            # report only, non-zero exit if anything missing
#   ./scripts/00-host-deps.sh --install  # actually run `sudo apt install` for the gaps
#
# Tested on Ubuntu. On another distro, map these package names to your own.
set -euo pipefail
cd "$(dirname "$0")"
. ./lib.sh

# One package per line: easy to read and edit. '#'-comments allowed.
PACKAGES="
build-essential   # cc/make/ld for the host side
bc bison flex     # kernel build
libelf-dev        # kernel build
libssl-dev        # kernel build
libncurses-dev    # menuconfig TUI (host ncurses)
xz-utils cpio     # initramfs packing
xorriso           # ISO mastering
syslinux syslinux-utils isolinux   # ISOLINUX bootloader
git wget curl     # fetching sources
pkg-config
jq                # read sources.json in the fetch script
fakeroot          # package the initramfs without sudo (Part 15)
bdf2psf otf2bdf fontforge-nox      # optional Monocraft console font (Part 12)
whois             # provides mkpasswd for /etc/shadow (Part 14.5)
qemu-system-x86   # test the ISO (Part 17)
"

# Strip comments/blank lines into a flat list.
pkglist=$(printf '%s\n' "$PACKAGES" | sed 's/#.*//' | tr -s ' \t\n' '\n' | grep -v '^$')

step "Checking host packages (dpkg)"
need_cmd dpkg-query "this check targets Debian/Ubuntu; adapt for your distro"

missing=()
for p in $pkglist; do
    if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
        dim "present : $p"
    else
        warn "missing : $p"
        missing+=("$p")
    fi
done

if [ "${#missing[@]}" -eq 0 ]; then
    ok "all host packages present"
else
    cmd="sudo apt update && sudo apt install -y ${missing[*]}"
    if [ "${1:-}" = "--install" ]; then
        info "installing ${#missing[@]} missing package(s)…"
        need_cmd sudo
        sudo apt update
        sudo apt install -y "${missing[@]}"
        ok "installed: ${missing[*]}"
    else
        warn "${#missing[@]} package(s) missing. Install with:"
        printf '\n    %s\n\n' "$cmd"
        die "host is missing build dependencies (re-run with --install to fix)"
    fi
fi

# Verify the files the build actually reaches for (package names vary; paths don't).
step "Verifying key tool paths"
for f in \
    /usr/lib/ISOLINUX/isolinux.bin \
    /usr/lib/syslinux/modules/bios/ldlinux.c32
do
    [ -e "$f" ] && dim "found : $f" || warn "not found: $f  (check your syslinux/isolinux install)"
done
command -v xorriso   >/dev/null && dim "found : $(xorriso --version 2>&1 | head -1)"
command -v fontforge >/dev/null && dim "found : fontforge (optional, for the console font)"
ok "host dependency check done"

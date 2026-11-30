# MiniLinux

A minimal, bootable Linux built from upstream source — a 6.14 kernel, a static-musl
BusyBox userland, and a handful of hand-compiled tools — mastered into a **~14 MB ISO**
(also bootable from USB via `isohybrid`). Built to be read, rebuilt, and modified.

It boots to a shell with editors (`nano`, `joe`), an **on-board C compiler** (`tcc` with
musl headers, so you can compile C inside the running system), Lua and MicroPython, SSH
(`dropbear`), and `rsync` — all statically linked, no shared libc on the target.

MiniLinux is a from-scratch v2 reimagining descended from
**[Floppinux](https://github.com/w3ather/floppinux)** (the original is archived here under
`archive/v1-floppinux/` and still boots). See `docs/MANIFESTO.md` for the design and an
honest split of what is inherited vs. my own work.

## Quick start (build it)

```bash
./scripts/bootstrap.sh --install   # install host packages, fetch + verify all sources
source scripts/env.sh              # load the build environment
# then follow docs/BUILD.md from Part 1
```

Everything the build downloads is pinned by URL + version + **sha256** in `sources.json`;
`scripts/10-fetch-sources.sh` verifies each one. Nothing binary is committed.

## Run it (QEMU)

```bash
qemu-system-i386 -cdrom build/minilinux.iso -m 128 \
    -netdev user,id=n0,hostfwd=tcp::2222-:22,hostfwd=tcp::8080-:80 -device e1000,netdev=n0
```

## Repository layout

| Path | What |
|---|---|
| `docs/MANIFESTO.md` | Architecture, philosophy, Floppinux heritage |
| `docs/BUILD.md` | Step-by-step build (English), with the GCC-15/musl fixes integrated |
| `docs/ARCHITECTURE.md` | Detailed design rationale |
| `docs/PENDING.md` | Known open issues |
| `sources.json` | Pinned, checksummed upstream sources (editable) |
| `scripts/` | Bootstrap tooling: env, host-deps, source fetch/verify |
| `patches/` | Build-issue fixes (BusyBox lxdialog/SHA, bash strtoimax, tcc udivmoddi4) |
| `kernel/`, `busybox/` | Kernel and BusyBox `.config` snapshots |
| `rootfs-overlay/` | Files copied onto the target rootfs (/etc, init scripts, dotfiles) |
| `iso/` | ISOLINUX config |
| `archive/v1-floppinux/` | The original Floppinux-based floppy build (v1) |

## Status — work in progress

The ISO builds and boots to a working shell with editors, tcc, Lua, MicroPython and local
tools. Being honest about what is not finished (details in `docs/PENDING.md`):

- **Networking inside the guest** (eth0 / DHCP / dropbear) is not yet confirmed end-to-end.
  The DHCP client script fix and the NIC driver need verifying before file transfer is
  reliable.
- **tcc ELF interpreter**: tcc currently bakes the ARM musl interpreter into its output; a
  symlink works around it, and `docs/BUILD.md` documents the real build-time fix.
- **Custom console font** (Monocraft) is cosmetic and does not load yet — it needs DRM
  fbdev emulation in the kernel (documented in `docs/BUILD.md`).

## Roadmap

- [ ] Confirm guest networking end-to-end (driver + `udhcpc` default.script), enable the
      httpd file-server workflow.
- [ ] Apply the tcc ELF-interpreter build fix and drop the symlink workaround.
- [ ] Optional: DRM fbdev emulation for the console font.
- [ ] A `build.sh` that drives the per-package builds once each step is understood by hand.
- [ ] `install-to-disk.sh`: persist to an ext4 partition (extlinux, or initramfs-less boot).
- [ ] A tagged `v2.0` release with the ISO and GPL corresponding-source
      (see `docs/RELEASE_CHECKLIST.md`).

## License

MiniLinux's own scripts, configs and docs are authored by Dante Annetta. The ISO bundles
third-party software under GPL-2.0/GPL-3.0/LGPL-2.1/MIT and similar licenses; see
`docs/RELEASE_CHECKLIST.md` for the per-component list and the corresponding-source terms.

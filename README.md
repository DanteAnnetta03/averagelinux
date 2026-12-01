```
╔═╗╦  ╦╔═╗╦═╗╔═╗╔═╗╔═╗╦  ╦╔╗╔╦ ╦╗ ╔
╠═╣╚╗╔╝║╣ ╠╦╝╠═╣║ ╦║╣ ║  ║║║║║ ║ ╬ 
╩ ╩ ╚╝ ╚═╝╩╚═╩ ╩╚═╝╚═╝╩═╝╩╝╚╝╚═╝╝ ╚
```

# AverageLinux

**It's not small; it's average!**

A minimal Linux distro, built by hand from upstream source: kernel 6.14, a BusyBox
userland linked statically against musl, and a handful of tools compiled one at a
time. It comes out as a ~14 MB ISO for 32-bit x86 (i486), bootable in QEMU or from
a USB stick.

## Why it exists

To find out how Linux actually boots — bootloader, kernel, initramfs, PID 1 — by
putting one together instead of reading about it. Also because compiling things is
fun.

## What's broken

- **There is no network interface.** Not "networking is flaky" — the kernel was built
  with `CONFIG_PCI` off, so no emulated NIC can attach and `eth0` never exists. SSH,
  scp, rsync and the httpd file server are therefore unreachable from outside. Fixing it
  means rebuilding the kernel.
- **tcc writes the wrong ELF interpreter.** Binaries compiled inside the system ask
  for `/lib/ld-musl-arm.so.1` — on an i386 system. A symlink papers over it and they
  run. The actual build-time fix is written down but not applied.
- **The console font doesn't load.** `setfont` runs from `rcS`, which has no controlling
  terminal, so it fails on `/dev/tty`. One line to fix, still unfixed. Cosmetic.

Details, symptoms and what's already been ruled out: [docs/PENDING.md](docs/PENDING.md).

## What works

- Boots from the ISO (BIOS/El Torito), and from USB after `isohybrid`, to a login
  shell on tty1–tty4 and on serial. Needs 160 MB of RAM or more; 128 MB panics.
- `nano` and `joe` for editing, `tcc` plus musl headers and static libs for compiling
  C *on the machine itself*, `lua` and `micropython` for scripting. All static — there
  is no shared libc in the rootfs.
- The build is repeatable: every upstream tarball is pinned by URL, version and sha256
  in [`sources.json`](sources.json), and the fetch script verifies each one.

## Build it

```bash
./scripts/bootstrap.sh --install   # host packages, then fetch + verify every source
source scripts/env.sh
```

That gets you ready to build; it doesn't build anything. The build itself is
[docs/BUILD.md](docs/BUILD.md), by hand, part by part. [docs/DESIGN.md](docs/DESIGN.md)
says what each piece is and why it's there.

## Download

[Latest release](https://github.com/DanteAnnetta03/averagelinux/releases/latest) — ISO
plus checksums and the GPL corresponding source.

```bash
qemu-system-i386 -cdrom averagelinux-v0.1-i386.iso -m 256
```

Log in as `alx` or `root`, password `averagelinux`. That is the prebuilt ISO; a build from
source ships no accounts at all — `scripts/20-make-users.sh` asks you for your own.

## Repo layout

| | |
|---|---|
| `scripts/` | bootstrap: host deps, source fetch + checksum, build environment, accounts |
| `sources.json` | every upstream component, pinned with sha256 |
| `patches/` | the four fixes needed to build 2026-era sources (GCC 15, static musl) |
| `kernel/`, `busybox/` | `.config` snapshots |
| `rootfs-overlay/` | what gets copied onto the target: `/etc`, init scripts, dotfiles |
| `rootfs-skeleton/` | the same files, empty, with hints — write them yourself first |
| `iso/` | ISOLINUX config |
| `docs/` | build guide, design notes, open issues |

## Credit

It started as a fork of [Floppinux](https://github.com/w84death/floppinux) by Krzysztof
Krystian Jankowski — a Linux that fits on a 1.44 MB floppy. The idea of assembling a
working system out of a kernel and BusyBox, and following every step, comes from there.
This one dropped the floppy and grew into an ISO.

## License

The scripts, configs, patches and docs here are by Dante Annetta, MIT
([LICENSE](LICENSE)) — copy a build script if it's useful to you.

That covers this repository, not the ISO. The ISO bundles GPL-2.0, GPL-3.0, LGPL-2.1 and
MIT software; per-component licenses, full texts and the corresponding-source offer are in
[THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md) and [`licenses/`](licenses/).

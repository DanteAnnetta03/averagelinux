# MiniLinux — architecture & philosophy

MiniLinux is a small, bootable Linux system built from upstream source: a 6.14
kernel, a static-musl BusyBox userland, and a handful of hand-compiled tools,
mastered into a ~14 MB ISO. It is built to be **read, rebuilt, and modified** —
not just run.

## Where it comes from

MiniLinux started as a fork of **[Floppinux](https://github.com/w3ather/floppinux)**
by Krzysztof Krystian Jankowski — the 1.44 MB "Linux on a single floppy" project.
Floppinux is the direct ancestor and the inspiration: the idea that one person can
assemble a working Linux from a kernel plus BusyBox and understand every byte of it
comes from there. The original floppy build lives in this repo under
`archive/v1-floppinux/` and still boots (`qemu-system-i386 -fda minilinux.img -m 128`).

**What is inherited from Floppinux:**
- The core concept: a minimal, bootable Linux assembled by hand from upstream kernel
  + BusyBox, with a tiny init and a single static binary doing most of userland.
- The pedagogical stance: a build you follow step by step, not a one-click image.
- The v1 floppy lineage itself (archived here, unmodified in spirit).

**What is my own work (the v2 reimagining):**
- Dropping the 1.44 MB floppy constraint and moving to a ~14 MB ISO (ISO 9660 +
  ISOLINUX, `isohybrid` so it also boots from USB), which changes the whole
  packaging and bootloader story.
- A **static-musl cross-toolchain** build (`i486-linux-musl`) with every component
  linked statically, so the target carries no shared libc.
- An expanded userland compiled from source: **bash, nano, joe, tcc, lua,
  micropython, dropbear, rsync**, on top of BusyBox.
- **On-board compilation**: tcc plus musl headers and static libs shipped in the
  rootfs, so you can write and compile C *inside* the running system.
- The fixes that make 2026-era sources actually build under Ubuntu / GCC 15 / musl
  static (see `patches/` and `docs/BUILD.md`): the BusyBox lxdialog and SHA-HWACCEL
  issues, the bash `strtoimax` double-definition, the tcc `__udivmoddi4` link error.
- The architecture and build documentation, and the reproducible bootstrap tooling
  (`sources.json` + `scripts/`) described below.

I try to be exact about this split because the interesting parts of v2 — the musl
static toolchain, the on-board compiler, the GCC-15 build fixes — are mine, and the
foundational idea is Floppinux's. Both deserve to be named plainly.

## Design constraints (the rules that shaped it)

1. **Build from source, understand every step.** The guide gives exact compile
   commands (a wrong flag costs hours) but asks you to write the init scripts and
   configs yourself. The system is a teaching artifact first.
2. **Static everything.** The rootfs has no shared libc. Every binary is statically
   linked against musl. This is why each package is cross-compiled with
   `-static` and why ncurses is a *build-time* dependency only (its code is baked
   into nano/joe; only its terminfo data ships).
3. **Small, but not minimal for its own sake.** The target is "boot to a shell where
   you can edit, compile, script, and move files over SSH," not "smallest possible
   image." tcc + nano is the smallest honest answer to "can I develop on it."
4. **Reproducible and inspectable.** Sources are pinned by URL + version + sha256 in
   a single editable file (`sources.json`); a bash script downloads and verifies
   them. No binaries or source tarballs are committed — they are fetched and checked.
5. **i486 / 32-bit x86 target.** The kernel is `CONFIG_X86_32` / `M486`, no SMP, so
   it boots cleanly on `qemu-system-i386` and on old real hardware.

## How the pieces fit

```
  Host (your Ubuntu)                         Target (MiniLinux)
  ─────────────────────────                  ─────────────────────────
  i486-linux-musl cross gcc  ──compiles──▶   static ELF binaries
  ncurses (staging only)     ──links into─▶  nano, joe   (+ terminfo data in rootfs)
  kernel 6.14 (bzImage)                      ├─ boot: ISOLINUX ▶ bzImage ▶ initramfs
  BusyBox 1.36 (static)      ──installs──▶   ├─ userland: /bin/* ─symlinks─▶ busybox
  bash/tcc/lua/µpy/dropbear/rsync ─────────▶ ├─ /usr/bin: the hand-built tools
  musl headers + libc.a      ──copied──────▶ └─ on-board C: tcc + /usr/include + libc.a

  rootfs ──(cpio -H newc | xz)──▶ initramfs ──(+ kernel + isolinux)──▶ xorriso ──▶ ISO
```

Boot path: ISOLINUX loads `bzImage` and the XZ-compressed initramfs; the kernel
unpacks the initramfs as its rootfs in RAM; `rdinit=/sbin/init` (BusyBox init) reads
`/etc/inittab`, runs `/etc/init.d/rcS` to mount the virtual filesystems and bring up
networking + SSH, and spawns `getty` on the consoles.

For the full rationale behind each package and kernel option, see
`docs/ARCHITECTURE.md` (the original, detailed design document). For the build
itself, see `docs/BUILD.md`. For what still doesn't work, see `docs/PENDING.md`.

## Status

Work in progress. The ISO builds and boots to a working shell with editors, tcc,
Lua, MicroPython and local tools. Known open issues (see `docs/PENDING.md`):
networking inside the guest is not yet confirmed end-to-end, the tcc ELF-interpreter
path needs a real fix (a symlink works around it today), and the custom console font
is cosmetic and not yet loading. These are documented honestly rather than hidden.

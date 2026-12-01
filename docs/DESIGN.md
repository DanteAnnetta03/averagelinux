# Design notes

What each piece is, and why it's in there. The build itself is in `docs/BUILD.md`; exact
versions, URLs and checksums are in `sources.json`. Paths below are relative to the repo
root; the build environment exports them as `$ALX_*` (see `scripts/env.sh`).

## The rules everything follows

- Userland is compiled **statically against musl**. No shared libraries in the rootfs, no
  dynamic linker. ncurses exists only as a build-time `.a`.
- Nothing that drags in glibc, OpenSSL, full CPython or Perl.
- The rootfs is an initramfs and lives in RAM. Nothing persists unless you mount something
  yourself. There is no `switch_root` — the initramfs *is* the rootfs, hence
  `rdinit=/sbin/init` rather than `root=/dev/sdX`.
- 32-bit x86: `CONFIG_X86_32` / `M486`, no SMP, no modules. Everything needed is built in.
- ISOLINUX on ISO 9660 + Rock Ridge, with `isohybrid` so the same file boots from USB.

## Boot flow

```
BIOS → El Torito → isolinux.bin → ISOLINUX reads isolinux.cfg
     → loads bzImage + rootfs.cpio.xz + the kernel cmdline
     → kernel decompresses, brings up built-in drivers (console, serial, iso9660,
       tmpfs, ext4 — note: no PCI, see docs/PENDING.md #1)
     → unpacks rootfs.cpio.xz into tmpfs and mounts it as /
     → runs /sbin/init (BusyBox), which reads /etc/inittab:
         sysinit    → /etc/init.d/rcS   (mount /proc /sys, mdev, network, dropbear)
         respawn    → /sbin/getty tty1..tty4, ttyS0
         ctrlaltdel → /sbin/reboot
         shutdown   → /etc/init.d/rcK
```

## ISO layout

```
averagelinux.iso
 └─ isolinux/
      ├─ isolinux.bin      bootloader
      ├─ ldlinux.c32       required by ISOLINUX 6 (and libutil.c32 — easy to forget)
      ├─ isolinux.cfg      menu + cmdline
      ├─ bzImage           the kernel
      └─ rootfs.cpio.xz    the initramfs
```

## What's in it

### Linux kernel 6.14
One bzImage, everything built in, no `.ko` modules. Config snapshot in `kernel/config`.
Notable options on: `DEVTMPFS(+_MOUNT)`, `TMPFS`, `NET/PACKET/UNIX/INET`,
`ISO9660/JOLIET/ZISOFS`, `EXT4/VFAT` + NLS 437/8859-1/UTF-8, `SERIAL_8250(+_CONSOLE)`,
`EPOLL`, `HW_RANDOM(+_VIRTIO)` (dropbear needs entropy), `FB_SIMPLE` + `SYSFB_SIMPLEFB`,
input and keyboard. Off, to stay small: `MODULES`, `SMP`, `HIGHMEM`, `SOUND`.

Off and shouldn't be: **`PCI`**. `VIRTIO_NET` is on but has no transport without it, and
`E1000` was never selected, so the built system has no network interface at all. That is
open issue #1 in `docs/PENDING.md` and the next kernel rebuild should fix it.

### musl libc
Ships inside the `i486-linux-musl-cross` toolchain; not built separately. Nothing of musl
is installed in the rootfs at runtime, since the `.a` travels inside each binary. Its
headers *are* copied to `/usr/include` so tcc can compile on the target.

glibc would be the alternative, and it officially discourages static linking: a static
hello world costs 5+ MB against glibc versus about 5 KB against musl.

### BusyBox 1.36.1
Most of userland: one static binary that behaves as `sh`, `ls`, `mount`, `init`, `mdev`,
`httpd`, `udhcpc`, `vi`, `tar`, `sed`, `awk` and so on, depending on the name it's called
by. Config in `busybox/config`. Needs patches 01 (menuconfig under GCC 15) and 02 (SHA
hardware acceleration off, or the static-musl link fails). ~450 KB. `make install
CONFIG_PREFIX=<rootfs>` creates the symlink farm.

### ncurses 6.4
Build-time only, for nano and joe. Its static lib ends up inside those binaries; the
rootfs gets a minimal terminfo (linux, xterm, xterm-256color, vt100), about 30 KB, built
with `tic`.

### bash 5.2
Static, for scripting. `/bin/sh` stays BusyBox ash — more predictable for the system
scripts — and bash is invoked explicitly. Needs patch 03. ~1 MB.

### nano 7.2 and joe 4.6
Two TUI editors, both linked against the staged ncurses. nano is built `--enable-tiny`
(~250 KB); joe brings syntax files and changes personality by invocation name
(`jmacs`/`jpico`/`jstar`/`rjoe`), ~400 KB. Both configurable on the target, in
`/etc/nanorc` and `/etc/joe/joerc`.

### tcc 0.9.27
A C compiler with its own assembler and linker in a single ~250 KB binary, so the system
can compile C without a 40–80 MB GCC on board. It can also run C as a script
(`#!/usr/bin/tcc -run`). Needs patch 04, plus the ELF-interpreter fix that is currently
not applied (`docs/PENDING.md`).

For tcc to be useful on the target, the rootfs also carries kernel headers
(`make headers_install`) and musl's headers and static libs (`libc.a`, `libm.a`,
`libpthread.a`, `crt1.o`, `crti.o`, `crtn.o`) from the cross sysroot.

### lua 5.4.6 and MicroPython v1.22.0
Two small scripting languages, ~300 KB and ~400 KB. Lua is built with empty `MYLIBS` to
keep readline and ncurses out; MicroPython is the `unix` port, `VARIANT=minimal`.

### dropbear 2024.86
SSH server and client, plus `scp`, in ~400–500 KB, with zlib, PAM and all the
utmp/wtmp/lastlog machinery disabled. Host keys are generated on first boot. Needs
`/dev/urandom` and real entries in passwd/shadow.

### rsync 3.5.2
~800 KB, static, with openssl/xxhash/zstd/lz4/xattr/acl/iconv/idn and the x86-32 assembly
paths all disabled — they clash with static PIE under musl. The 3.5.x flag names differ
from 3.2.x; `docs/BUILD.md` has the current ones.

### syslinux / isolinux
From Ubuntu's packages. `isolinux.bin` from `/usr/lib/ISOLINUX/`, and `ldlinux.c32`,
`libutil.c32`, `libcom32.c32`, `menu.c32` from `/usr/lib/syslinux/modules/bios/`.

## Rootfs tree

```
rootfs/
  bin -> usr/bin   sbin -> usr/sbin   lib -> usr/lib
  dev/
  etc/  inittab fstab profile hostname hosts resolv.conf motd
        passwd group shadow shells
        init.d/{rcS,rcK,network,dropbear}  dropbear/  joe/{joerc,*.jsf}  nanorc
  home/alx/   mnt/ opt/ proc/ root/ run/ sys/ tmp/
  usr/
    bin/   busybox (+ the sh/ls/… symlinks), bash, nano, joe(+jmacs/jpico/jstar),
           tcc, lua, luac, micropython, dbclient, dropbearkey, scp, rsync
    sbin/  init -> ../bin/busybox, ifconfig/route/udhcpc/mdev/getty, dropbear
    lib/   libc.a libm.a libpthread.a crt1.o crti.o crtn.o  tcc/libtcc1.a
    include/  linux/ asm/ asm-generic/ + musl headers
    share/ terminfo/{l/linux,x/xterm,x/xterm-256color,v/vt100}  lua/
  var/  log/  www/index.html  run/
```

The working versions of everything under `etc/` are in `rootfs-overlay/` in this repo —
except `passwd`, `group` and `shadow`, which aren't shipped (see below). `rootfs-skeleton/`
has the same init scripts and configs as empty files with hints, which is the order
`docs/BUILD.md` suggests doing it in.

## Choices worth knowing

- No accounts in the repo. `/etc/passwd`, `/etc/group` and `/etc/shadow` are generated by
  `scripts/20-make-users.sh` at build time, so the hashes are yours and not a committed
  password every build in the world would share. The published ISO has `root` (uid 0) and
  `alx` (uid 1000), both with the password `averagelinux` — fine for a VM on a laptop,
  not for anything else.
- SSH is password-based. `authorized_keys` and key-only auth is the stricter option if this
  ever faces a network it doesn't own.
- No framebuffer by default. VGA 80×25 renders everything, including nano and joe.
- USB storage and keyboard drivers are in, for booting real hardware off a stick.
- Live-only: no installer, no persistence.
- Compiled `-Os`. For this workload the speed difference against `-O2` is not measurable.

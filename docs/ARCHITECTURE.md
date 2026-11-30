# MiniLinux — architecture (design rationale)

This is the detailed design document: for each decision, *what* it is, *why* it's there,
and *how* it relates to the rest. It is the "why" behind `docs/BUILD.md` (the "how") and a
deeper companion to `docs/MANIFESTO.md`. Paths are written relative to the repo root; the
build environment exports them as `$MLX_*` (see `scripts/env.sh`).

## Index

0. Philosophy and design constraints
1. Linux fundamentals used in this project
2. Overall architecture of MiniLinux
3. Package catalog
4. Final rootfs hierarchy
5. System scripts and configuration (line by line)
6. High-level build flow
7. Host tools required
8. Design decisions

---

## 0. Philosophy and design constraints

Hard rules (break one and you break the scale of the project):

- **R1.** All userland is compiled **statically against musl** → no binary depends on
  external `.so`; there is no dynamic linker.
- **R2.** No shared library in the rootfs (ncurses exists only as a build-time `.a`) → each
  executable is self-contained.
- **R3.** Nothing that drags in glibc, OpenSSL, full CPython, Perl, or dynamic zlib → those
  are the doors to dependency hell.
- **R4.** The rootfs lives in RAM (initramfs). Nothing persists unless explicitly asked
  (`mount /dev/sdX /mnt`) → reproducible boot every time, like a live CD.
- **R5.** The bootloader is ISOLINUX; the ISO filesystem is ISO 9660 + Rock Ridge →
  standard, proven, and `isohybrid` makes it USB-bootable.

Goals: write code (edit + compile) without leaving the system; comfortable scripting
(bash + Lua + MicroPython); working network at boot with DHCP and incoming SSH; two-way file
transfer via scp, rsync, http and nc; a ~14–16 MB ISO bootable in QEMU and on real hardware.

---

## 1. Linux fundamentals used here

### 1.1 What "a Linux" actually is
Three stacked things: **(a) the kernel** — a single executable (bzImage) that, once in
memory, manages CPU, memory, processes, devices, network and filesystems, exposing services
to programs via **syscalls**; **(b) the userland** — everything else (shell, utilities,
services, editors, compilers), ordinary binaries that ask the kernel for things via syscalls;
**(c) init (PID 1)** — the first process the kernel runs, a userland program whose job is to
mount filesystems, start services, and stay alive while the system runs. If it dies, kernel
panic. A distro is a tree of files on disk plus a bootloader that tells the firmware how to
load the kernel with the right parameters.

### 1.2 x86 PC boot (classic BIOS mode)
`POST + BIOS` → loads the El Torito boot record / MBR → **ISOLINUX** reads `isolinux.cfg`,
loads the kernel (bzImage) + initramfs (rootfs.cpio.xz) and passes the kernel command line →
the bzImage (small setup code + compressed vmlinux) enters protected mode, decompresses
vmlinux, detects hardware and initializes built-in drivers (no modules in this build) →
kernel unpacks the cpio.xz into a tmpfs called `rootfs` and mounts it as `/` → runs
`rdinit=/sbin/init` (PID 1) → BusyBox init reads `/etc/inittab`: mounts `/proc /sys /dev
/tmp`, populates `/dev` with `mdev`, brings up networking, starts dropbear, opens consoles
(getty). (MiniLinux uses BusyBox `/sbin/init` + `/etc/inittab`, which scales to multiple
services, rather than the single-script `rdinit` the v1 floppy used.)

### 1.3 Kernel space vs user space
Kernel code/drivers/syscall handlers run in ring 0 with full hardware access; your programs
run in ring 3 and reach hardware only through syscalls (`read`, `write`, `open`, `mmap`,
`fork`, `execve`, …). The bridge is **the libc** (musl here), which turns a C `open()` into
the right syscall, manages `errno`, and so on.

### 1.4 Filesystem Hierarchy Standard (the ones we use)
`/bin` `/sbin` (essential + admin binaries; here symlinks into `/usr` — merged-usr),
`/usr/{bin,sbin,lib,share,include}`, `/etc` (plain-text config), `/dev` (device nodes;
devtmpfs provides the basics, `mdev` fills the rest), `/proc` and `/sys` (virtual, mounted at
boot), `/tmp` (tmpfs), `/var` (`log`, `run`, `www`), `/root`, `/home`, `/mnt`.

### 1.5 initramfs vs initrd vs a real rootfs
- **initrd** (old): a filesystem *image* loaded as a ramdisk, then `pivot_root` to a real
  on-disk root.
- **initramfs** (modern): a compressed cpio the kernel extracts into a tmpfs ("rootfs") — live
  files, not blocks. Much more flexible.
- **real rootfs**: when initramfs does `switch_root` to a disk filesystem. **MiniLinux does
  not do this** — it stays in the initramfs permanently; that *is* the rootfs. Hence
  `rdinit=/sbin/init`, not `root=/dev/sdX`.

### 1.6 Why musl, not glibc
glibc is large and officially discourages static linking (a static "hello world" drags in
5+ MB). **musl** is a lightweight libc built for clean static linking — a static hello world
is ~5 KB, standard C and POSIX compatible. The `i486-linux-musl-cross` toolchain uses musl, so
a static binary is truly portable: copy it to any 32-bit Linux kernel and it runs with no libc
installed.

### 1.7 Static vs dynamic linking
Dynamic: the binary references external `.so`, loaded at runtime by the dynamic linker;
shares memory, saves disk, but every binary needs its library version present (DLL hell).
Static: all library code is copied into the binary; one self-contained file, absolute
portability, simple boot and debugging, at the cost of larger binaries and recompiling
everything when the libc changes. For a minimal system static wins. Typical flags:
`LDFLAGS="-static"`, `--enable-static --disable-shared` (some packages add their own, e.g.
bash `--enable-static-link`).

### 1.8 Cross-compilation
Compiling, on x86_64 Ubuntu, binaries that run on the i486 32-bit target. A cross toolchain
is identified by a *triplet* `arch-system-libc` → `i486-linux-musl`. It ships its own
prefixed tools (`i486-linux-musl-gcc`, `-ld`, `-ar`, `-strip`, …). Typical flags:
`CC=i486-linux-musl-gcc`, `CROSS_COMPILE=i486-linux-musl-` (kernel/BusyBox convention),
`--host=i486-linux-musl` (autotools). The cross compiler generates i486 code, links against
*its* sysroot's musl, and finds headers there (`i486-linux-musl-cross/i486-linux-musl/`).

### 1.9 ISO 9660 and ISOLINUX
ISO 9660 is the read-only CD filesystem; **Rock Ridge** adds long names + Unix perms,
**Joliet** adds long names for Windows. **El Torito** makes an ISO BIOS-bootable by reserving
a boot image. **ISOLINUX** is the syslinux component that boots inside an El Torito ISO.
**xorriso** masters the ISO; **isohybrid** post-processes it so it also boots from USB.

---

## 2. Overall architecture

### 2.1 Boot flow
```
BIOS → ISO (El Torito) → isolinux.bin → ISOLINUX reads isolinux.cfg
     → loads bzImage + rootfs.cpio.xz + cmdline
     → kernel decompresses, initializes drivers (console, PCI, e1000, virtio-net,
       iso9660, tmpfs, ext4…)
     → unpacks rootfs.cpio.xz into tmpfs (rootfs)
     → runs /sbin/init (BusyBox init)
     → init reads /etc/inittab:
         sysinit → /etc/init.d/rcS   (mount /proc /sys, mdev, network, dropbear)
         respawn → /sbin/getty tty1
         ctrlaltdel → /sbin/reboot
         shutdown → /etc/init.d/rcK
     → getty opens tty1 → login → shell, with network up, SSH listening, httpd ready
```

### 2.2 ISO layout
```
minilinux.iso
 └─ isolinux/
      ├─ isolinux.bin      bootloader (syslinux)
      ├─ ldlinux.c32       required by ISOLINUX 6 (plus libutil.c32 — a common trap)
      ├─ isolinux.cfg      menu + cmdline
      ├─ bzImage           the kernel
      └─ rootfs.cpio.xz    the initramfs
```

### 2.3 initramfs layout
`bin/sbin/lib` → symlinks into `usr/`; `dev/` (empty at pack time, devtmpfs fills it);
`etc/` (inittab, fstab, profile, hostname, hosts, resolv.conf, motd, passwd/group/shadow,
shells, `init.d/{rcS,rcK,network,dropbear}`, `dropbear/`, `joe/`, nanorc); `home/ mnt/ opt/
proc/ root/ run/ sys/ tmp/`; `usr/{bin,sbin,lib,include,share}`; `var/{log,www}`. See §4 for
the full tree.

---

## 3. Package catalog

Each entry: what it does, origin, host build-deps, target deps, main flags, expected size,
install into the rootfs. Exact source URLs, versions and checksums are in `sources.json`.

### 3.1 Linux kernel 6.14
The heart of the system — processes, memory, I/O, network, filesystems, drivers — built as a
single bzImage with everything essential built-in (no `.ko` modules). Host build-deps:
`build-essential bc bison flex libelf-dev libssl-dev libncurses-dev`. Config snapshot in
`kernel/config`. Options to enable include: `DEVTMPFS(+_MOUNT)`, `TMPFS`, `NET/PACKET/UNIX/
INET`, `E1000`, `VIRTIO(_PCI/_NET)`, `ISO9660/JOLIET/ZISOFS`, `EXT4/VFAT` + NLS 437/8859-1/
UTF-8, `SERIAL_8250(+_CONSOLE)` (serial debug — the v1 kernel lacked this), `EPOLL`,
`HW_RANDOM(+_VIRTIO)` (entropy for dropbear), input/keyboard. Left off to stay small:
`MODULES`, `SMP`, `HIGHMEM`, `SOUND`. For the console font you additionally need
`DRM_FBDEV_EMULATION` + `DRM_SIMPLEDRM` (see `docs/BUILD.md` Part 1). Size: bzImage
~1.2–1.5 MB. Install: copy `arch/x86/boot/bzImage` into the ISO's `isolinux/`.

### 3.2 musl libc
The libc everything links against. Ships inside `i486-linux-musl-cross/`; not built
separately. Because everything is static, no musl files are installed in the rootfs at
runtime — the `.a` travels inside each binary. We *do* copy musl's headers to `/usr/include`
so tcc can compile inside MiniLinux.

### 3.3 BusyBox 1.36.1
80% of userland: one binary that, by the name it's invoked as (symlinks), acts as sh, ls,
cat, mount, init, mdev, httpd, telnetd, nc, wget, udhcpc, vi, tar, gzip, sed, awk, … Static.
Config in `busybox/config`. Enable: httpd (+ranges +setuid), telnetd/telnet, udhcpc, ifconfig,
route, ping, nc, wget, tftp, init (+inittab), getty, login, su, tar/gzip/xz, vi, ash. Needs
patches 01 (menuconfig under GCC 15) and 02 (SHA-HWACCEL off for static-musl link). Size
~450 KB. Install: `make install CONFIG_PREFIX=<rootfs>` creates the symlinks.

### 3.4 ncurses 6.4
TUI library (cursor, colors, special keys, redraw via terminfo), used by nano and joe.
**Build-time dependency only**: its static lib is baked into nano/joe; the rootfs gets only a
minimal terminfo (linux, xterm, xterm-256color, vt100), ~30 KB, compiled with `tic`. Key flags:
`--without-shared --enable-static --without-progs --enable-widec=no --disable-db-install
--with-default-terminfo-dir=/usr/share/terminfo`.

### 3.5 bash 5.2
The serious scripting shell (arrays, functions, `[[ ]]`, extended globbing). Static. Flags:
`--without-bash-malloc --enable-static-link --disable-nls`. Needs patch 03 (strtoimax
multiple-definition under static-musl cross). Size ~1 MB. `/bin/sh` stays BusyBox ash (more
predictable for system scripts); bash is invoked explicitly.

### 3.6 nano 7.2
Friendly pico-style TUI editor. Links against the staged ncurses. Flags: `--enable-tiny
--disable-nls --disable-utf8`. Size ~250 KB. Runtime config `/etc/nanorc` + `~/.nanorc`,
editable without recompiling.

### 3.7 joe 4.6
TUI editor with personalities by invocation name (`joe`/`jmacs`/`jpico`/`jstar`/`rjoe`).
Macros, undo, syntax highlighting, split windows. Links against staged ncurses. Config in
`/etc/joe/joerc` + `*.jsf`, editable on the target. Size ~400 KB + syntax files.

### 3.8 tcc 0.9.27
Lightweight, fast C compiler with its own assembler and linker in one binary; can also run C
as scripts (`#!/usr/bin/tcc -run`). Built as a native i386 tcc using the cross gcc. Needs
patch 04 (`__udivmoddi4` made global) and the ELF-interpreter fix (force
`/lib/ld-musl-i386.so.1`; see `docs/BUILD.md` Part 7). Ships `libtcc1.a` in `/usr/lib/tcc/`.
Size ~250 KB + ~100 KB runtime lib.

### 3.9 Development headers (so tcc works on the target)
(a) **Kernel headers**: `make headers_install INSTALL_HDR_PATH=<rootfs>/usr ARCH=x86` →
`/usr/include/{linux,asm,asm-generic,…}`. (b) **musl headers + static libs** from the cross
sysroot: `include/*`, `libc.a`, `libm.a`, `libpthread.a`, `crt1.o`, `crti.o`, `crtn.o` into
`/usr/{include,lib}`. With these, `tcc hello.c -o hello -static` works inside MiniLinux.

### 3.10 Lua 5.4.6
Lightweight embeddable scripting language — interpreter (`lua`) + bytecode compiler (`luac`).
`make linux CC=… MYCFLAGS="-Os -static" MYLDFLAGS="-static" MYLIBS=` (empty MYLIBS drops
readline/ncurses). Size ~300 KB.

### 3.11 MicroPython v1.22.0
A Python 3 subset for embedded use (reduced stdlib). Build the `unix` port with
`VARIANT=minimal`, static. `mpy-cross` (the bytecode compiler) is built with the host gcc.
Size ~400 KB.

### 3.12 dropbear 2024.86
SSH server + client (`dropbear`, `dbclient`, `dropbearkey`, `dropbearconvert`, `scp`).
`--disable-zlib --disable-pam --disable-{lastlog,utmp,utmpx,wtmp,wtmpx,loginfunc}`,
`STATIC=1`. Needs working `/dev/urandom` (present) and passwd/shadow. Host keys generated at
first boot. Size ~400–500 KB.

### 3.13 rsync 3.5.2
Incremental file/dir sync. Static, with openssl/xxhash/zstd/lz4/xattr/acl/iconv/idn and the
x86-32 asm paths disabled (they clash with static-PIE under musl). Note: the 3.5.x flag names
differ from 3.2.x (see `docs/BUILD.md` Part 11). Size ~800 KB.

### 3.14 syslinux / isolinux
The bootloader. From Ubuntu's `syslinux`/`syslinux-utils`/`isolinux`. Copied into the ISO:
`isolinux.bin` (`/usr/lib/ISOLINUX/`), and `ldlinux.c32`, `libutil.c32`, `libcom32.c32`,
`menu.c32` (`/usr/lib/syslinux/modules/bios/`).

---

## 4. Final rootfs hierarchy

```
rootfs/
  bin -> usr/bin   sbin -> usr/sbin   lib -> usr/lib
  dev/
  etc/  inittab fstab profile hostname hosts resolv.conf motd
        passwd group shadow shells
        init.d/{rcS,rcK,network,dropbear}   dropbear/   joe/{joerc,*.jsf}   nanorc
  home/user/   mnt/ opt/ proc/ root/{.profile,.bashrc,.nanorc} run/ sys/ tmp/
  usr/
    bin/   busybox (+ ash/sh/ls/… symlinks), bash, nano, joe(+jmacs/jpico/jstar),
           tcc, lua, luac, micropython, dbclient, dropbearkey, dropbearconvert, scp, rsync, ssh
    sbin/  init -> ../bin/busybox, ifconfig/route/udhcpc/mdev/getty (symlinks), dropbear
    lib/   libc.a libm.a libpthread.a crt1.o crti.o crtn.o  tcc/libtcc1.a
    include/  linux/ asm/ asm-generic/ + musl headers
    share/ terminfo/{l/linux,x/xterm,x/xterm-256color,v/vt100}  lua/
  var/  log/  www/index.html  run/
```

---

## 5. System scripts and configuration

Working versions live in `rootfs-overlay/`; this section documents the intent. The key files:

- **`/etc/inittab`** (BusyBox init): `::sysinit:/etc/init.d/rcS`;
  `::respawn:/sbin/getty -L tty1 38400 linux` and `…ttyS0 115200 vt100`;
  `::ctrlaltdel:/sbin/reboot`; `::shutdown:/etc/init.d/rcK`.
- **`/etc/init.d/rcS`**: mount proc, sysfs, devtmpfs (if not auto), devpts, tmpfs on /tmp and
  /run; `echo /sbin/mdev > /proc/sys/kernel/hotplug` + `mdev -s`; `hostname -F /etc/hostname`;
  `ifconfig lo 127.0.0.1 up`; start `network` and `dropbear` in background; `cat /etc/motd`.
- **`/etc/init.d/network`** (`start`/`stop`): `ifconfig eth0 up`; `udhcpc -i eth0 -b -q`.
  (Requires `/usr/share/udhcpc/default.script` — see `docs/BUILD.md` Part 2.)
- **`/etc/init.d/dropbear`**: generate RSA + ed25519 host keys if missing, then run the daemon.
- **`/etc/fstab`**: proc, sysfs, devtmpfs, devpts, tmpfs(/tmp,/run) — for `mount -a` and as
  documentation.
- **`/etc/profile`**: `PATH`, `HOME`, `TERM`, colored `PS1`, `EDITOR=nano`, `ls`/`grep`
  color aliases, `HISTFILE/HISTSIZE`, `TERMINFO=/usr/share/terminfo`.
- **`/etc/passwd,group,shadow`**: root (uid 0, /bin/sh) and user (uid 1000, /bin/bash); set
  real password hashes with `mkpasswd -m sha-512`.
- **`/etc/hosts,hostname,resolv.conf`**: `minilinux`; localhost v4/v6; `nameserver 1.1.1.1`/
  `8.8.8.8` (udhcpc may overwrite resolv.conf from DHCP).

---

## 6. High-level build flow

A) prepare workspace (`build/{sources,staging,rootfs,iso}`) — now done by
`scripts/bootstrap.sh`. B) build-time tools: ncurses cross-static into
`staging/ncurses-prefix/`. C) kernel (defconfig/menuconfig → bzImage → headers_install → copy
to ISO). D) BusyBox (defconfig/menuconfig → make → install CONFIG_PREFIX=rootfs). E) extra
userland (bash, tcc, lua, micropython, dropbear, rsync; nano/joe after ncurses). F) musl
headers + libs for on-board tcc. G) rootfs config (`/etc/*`, chmod init scripts, empty dirs).
H) pack initramfs (`find . | cpio -H newc -o | xz --check=crc32 -9e`). I) master ISO
(xorriso + isohybrid). J) test in QEMU. The exact commands are in `docs/BUILD.md`.

---

## 7. Host tools required

```
sudo apt install build-essential bc bison flex libelf-dev libssl-dev libncurses-dev \
  xz-utils cpio xorriso syslinux syslinux-utils isolinux git wget curl jq fakeroot \
  bdf2psf otf2bdf fontforge-nox whois qemu-system-x86
```

`scripts/00-host-deps.sh` checks these. The `i486-linux-musl-cross` toolchain is fetched and
put on `PATH` by the bootstrap tooling (`scripts/10-fetch-sources.sh` + `scripts/env.sh`).

---

## 8. Design decisions

- **Users**: both `root` (uid 0) and a non-root `user` (uid 1000) exist; default password
  `minilinux` (hashed in `/etc/shadow`).
- **SSH auth**: password-based by default for the lab use case; `authorized_keys` /
  key-only is the stricter option for untrusted networks.
- **Console framebuffer / font**: off by default (classic VGA 80×25 works for everything).
  The Monocraft PSF font is optional and needs DRM fbdev emulation — a known open item
  (`docs/PENDING.md`).
- **USB storage/keyboard**: included for real-hardware USB boot.
- **Persistence**: live-only by design; an optional "install to ext4" path is on the roadmap.
- **Optimization**: `-Os` (size over speed) — negligible runtime difference for this workload.
- **nano syntax files**: included (C/sh/python/… ~50 KB).

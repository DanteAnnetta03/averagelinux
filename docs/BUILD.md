# AverageLinux — step-by-step build guide

From a clean Ubuntu to a bootable ~14–16 MB ISO. The compile commands are given in full,
because one wrong flag costs an afternoon; the init scripts and configs you write yourself
from the skeletons here (working copies are in `rootfs-overlay/`).

`docs/DESIGN.md` says what each package is and why it's in there.

**Conventions**
- `$` host command as a normal user · `#` as root · `target#` inside the booted AverageLinux
- `[checkpoint]` verify before continuing; if it fails, stop and fix.
- **FIX** marks a correction to a real, documented build issue (see `patches/` and
  `docs/PENDING.md`). Skipping a FIX means hitting the bug it prevents.

System name and default password: `averagelinux`.

---

## Part 0 — Workspace and sources (now automated)

The original guide had you hand-write `build/env.sh` and `wget` each tarball. That is
now tooling, so it is reproducible and checksum-verified.

```bash
$ cd <this repo>
$ ./scripts/bootstrap.sh --install     # install host packages + fetch & verify sources
$ source scripts/env.sh                 # load ALX_* vars, put the cross gcc on PATH
```

What this does:
- `scripts/00-host-deps.sh` checks (and with `--install`, installs) the Ubuntu packages.
- `scripts/10-fetch-sources.sh` creates `build/{sources,staging,rootfs,iso/isolinux}`,
  downloads every entry in `sources.json`, and verifies each sha256. It is idempotent:
  re-running it re-verifies and downloads nothing that is already correct.
- `scripts/env.sh` exports the build variables used throughout this guide. Unlike the
  old `build/env.sh`, it derives `ALX_ROOT` from its own location (no hard-coded path).

Key variables (see `scripts/env.sh` for all): `ALX_SRC` (tarballs), `ALX_STAGE` (per-
package build dirs and the fake ncurses prefix), `ALX_ROOTFS` (the target filesystem),
`ALX_ISO` (the ISO tree), `ALX_CROSS`/`ALX_SYSROOT` (toolchain), `CC/AR/STRIP/...`
(cross tools), `HOST_TRIPLET=i486-linux-musl`, `ALX_CFLAGS="-Os -pipe"`, `ALX_LDFLAGS="-static"`.

[checkpoint]
```bash
$ source scripts/env.sh && which i486-linux-musl-gcc   # path under i486-linux-musl-cross/bin
```

> Host packages (if you install them by hand): `build-essential bc bison flex libelf-dev
> libssl-dev libncurses-dev xz-utils cpio xorriso syslinux syslinux-utils isolinux git
> wget curl pkg-config jq fakeroot bdf2psf otf2bdf fontforge-nox whois qemu-system-x86`.
> `whois` provides `mkpasswd` (Part 14.5). `bdf2psf`/`otf2bdf` are in Ubuntu *universe*.

---

## Part 1 — The kernel (linux 6.14)

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/linux-6.14.tar.xz && cd linux-6.14
$ make ARCH=x86 i386_defconfig
$ make ARCH=x86 menuconfig       # or: cp $ALX_ROOT/kernel/config .config && make ARCH=x86 olddefconfig
```

This repo ships a known-good `.config` snapshot at `kernel/config`; using it
(`olddefconfig`) is the fast path. If you configure by hand, the options that matter
(see `docs/DESIGN.md`):

- **Generic Driver Options**: devtmpfs + automount at /dev.
- **Bus support**: `PCI` — currently OFF in `kernel/config`, which is why there is no
  network interface (`docs/PENDING.md` #1). Turn it on.
- **Network device support**: Intel E1000 (`CONFIG_E1000`) and/or Virtio net with
  `CONFIG_VIRTIO_PCI`. Both need PCI above.
- **Serial drivers**: 8250/16550 + console on it. (Lets you debug over `-serial`/`-nographic`;
  the v1 kernel lacked this, which made `-nographic` look hung — see `NOTES.md`.)
- **USB**: host-side, EHCI, XHCI, Mass Storage, USB HID.
- **Graphics / Framebuffer + Framebuffer Console.**
- **File systems**: ext4, ISO 9660 + Joliet + ZISOFS, MSDOS/VFAT (+NLS 437/8859-1/UTF-8),
  tmpfs.
- **General setup**: initramfs support + XZ decompression.
- **Networking**: packet socket, Unix sockets, TCP/IP.

> **FIX — console framebuffer / custom font (`PENDING.md` #1).** With the default config,
> `setfont` has no effect because no `/dev/fb0` is created (no DRM fbdev emulation, and
> kernel 6.14 ignores `vga=` without the removed `FB_VESA`). If you want the Monocraft
> console font (Part 12) to load, enable **`CONFIG_DRM_FBDEV_EMULATION=y`** plus a simple
> DRM driver (**`CONFIG_DRM_SIMPLEDRM=y`**, which binds the firmware framebuffer via SYSFB,
> or virtio-gpu). Then any DRM driver creates `/dev/fb0`, fbcon takes over, and `setfont`
> works. This costs a kernel rebuild (~40 min on a modest machine). If you don't care about
> the font, skip it: the classic VGA 8x16 console works for everything else.

```bash
$ make ARCH=x86 CROSS_COMPILE=$CROSS -j$(nproc) bzImage      # -> arch/x86/boot/bzImage (~1.5 MB)
$ make ARCH=x86 headers_install INSTALL_HDR_PATH=$ALX_ROOTFS/usr   # needed by on-board tcc
$ cp arch/x86/boot/bzImage $ALX_ISO/isolinux/
```

[checkpoint] `ls $ALX_ROOTFS/usr/include/linux/ | head` shows many `.h` files.

---

## Part 2 — BusyBox 1.36.1 (most of userland)

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/busybox-1.36.1.tar.bz2 && cd busybox-1.36.1
$ make defconfig
```

> **FIX — menuconfig under GCC 15 (`patches/01`).** BusyBox 1.36's `check-lxdialog.sh`
> uses K&R `main() {}` (a hard error under GCC 15's C23 default) and loses the ncurses
> header through shell quoting, then lies with "ncurses libraries not found". Apply:
> ```bash
> $ $ALX_ROOT/patches/01-busybox-lxdialog-gcc15.sh $PWD
> ```

Run menuconfig with the **host** gcc (BusyBox probes `$CC` for host ncurses; your `$CC`
is the cross compiler, whose sysroot has no ncurses):

```bash
$ (unset CC CXX AR LD STRIP RANLIB; make HOSTCC=gcc CC=gcc menuconfig)
```

Enable (or start from this repo's `busybox/config`): **Build static binary**; cross prefix
`i486-linux-musl-`; **init** (+inittab), **getty** (critical — no login without it),
login/passwd/su; networking (ifconfig, route, ping, nc, wget, telnet(d), tftp, **udhcpc**,
**httpd** with ranges+setuid); **vi**; **ash** (job control, aliases, history).

> **FIX — static link under musl (`patches/02`).** BusyBox's SHA-NI x86-32 asm emits
> relocations in a read-only segment; linking `-static` against musl then fails with
> `read-only segment has dynamic relocations`. Disable both HW-accel options *after*
> configuring:
> ```bash
> $ $ALX_ROOT/patches/02-busybox-sha-hwaccel-off.sh $PWD
> ```

```bash
$ make CROSS_COMPILE=$CROSS -j$(nproc)
$ make CROSS_COMPILE=$CROSS CONFIG_PREFIX=$ALX_ROOTFS install
```

> **FIX — DHCP client script (`PENDING.md` #3d).** BusyBox `udhcpc` cannot apply a lease
> without `/usr/share/udhcpc/default.script`. `make install` does not place it. Install it
> from the BusyBox source and make it executable (do this now so networking has a chance):
> ```bash
> $ mkdir -p $ALX_ROOTFS/usr/share/udhcpc
> $ cp examples/udhcp/simple.script $ALX_ROOTFS/usr/share/udhcpc/default.script
> $ chmod +x $ALX_ROOTFS/usr/share/udhcpc/default.script
> ```

[checkpoint] `file $ALX_ROOTFS/bin/busybox` → `ELF 32-bit ... Intel i386, statically linked`.

---

## Part 3 — ncurses 6.4 (build-time dep for nano & joe)

ncurses is a *build* dependency: its static libs get baked into nano/joe. The rootfs gets
only the terminfo data, not the libraries.

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/ncurses-6.4.tar.gz && cd ncurses-6.4
$ mkdir -p $NCPREFIX
$ CFLAGS="$ALX_CFLAGS" CPPFLAGS="-P" LDFLAGS="$ALX_LDFLAGS" ./configure \
    --host=$HOST_TRIPLET --prefix=$NCPREFIX \
    --without-shared --enable-static --without-ada --without-tests --without-manpages \
    --without-progs --without-cxx --without-cxx-binding --without-pkg-config \
    --with-termlib=tinfo --disable-db-install --enable-widec=no --enable-overwrite \
    --with-default-terminfo-dir=/usr/share/terminfo --with-terminfo-dirs=/usr/share/terminfo
$ make -j$(nproc) && make install
```

`--enable-overwrite` puts headers directly in `$NCPREFIX/include` so nano/joe find
`<curses.h>`. `--with-default-terminfo-dir=/usr/share/terminfo` is baked into the linked
binaries, so they look for terminfo at that path **on the target**.

Build a minimal terminfo for the rootfs using the host's `tic` (from `ncurses-bin`):

```bash
$ mkdir -p $ALX_ROOTFS/usr/share/terminfo
$ for t in linux xterm xterm-256color vt100; do grep -A5 "^$t|" misc/terminfo.src; done > /tmp/mini.ti
$ tic -x -o $ALX_ROOTFS/usr/share/terminfo /tmp/mini.ti
```

[checkpoint] `$ALX_ROOTFS/usr/share/terminfo/l/linux` and `.../x/xterm` exist.

---

## Part 4 — bash 5.2

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/bash-5.2.tar.gz && cd bash-5.2
$ CFLAGS="$ALX_CFLAGS -static" LDFLAGS="-static" ./configure \
    --host=$HOST_TRIPLET --prefix=/usr --without-bash-malloc --enable-static-link \
    --disable-nls --disable-rpath --disable-help-builtin
```

> **FIX — `strtoimax` multiple definition (`patches/03`).** In cross builds bash's
> `AC_RUN_IFELSE` can't run the target test, assumes musl's `strtoimax` is broken, and adds
> its own `lib/sh/strtoimax.o` to `LIBOBJS`; linking `-static` then collides with musl's.
> Apply *after* configure, *before* make:
> ```bash
> $ $ALX_ROOT/patches/03-bash-strtoimax.sh $PWD
> ```

```bash
$ make -j$(nproc) && $STRIP bash && cp bash $ALX_ROOTFS/usr/bin/bash
```

`--without-bash-malloc` makes bash use musl's malloc (its own assumes glibc).
[checkpoint] `file $ALX_ROOTFS/usr/bin/bash` → statically linked, ~1 MB.

---

## Part 5 — nano 7.2

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/nano-7.2.tar.xz && cd nano-7.2
$ CFLAGS="$ALX_CFLAGS -static -I$NCPREFIX/include" LDFLAGS="-static -L$NCPREFIX/lib" \
    CURSES_LIB_NAME="ncurses" CURSES_LIB="-lncurses -ltinfo" ./configure \
    --host=$HOST_TRIPLET --prefix=/usr --sysconfdir=/etc --enable-tiny --disable-nls --disable-utf8
$ make -j$(nproc) && $STRIP src/nano && cp src/nano $ALX_ROOTFS/usr/bin/nano
$ mkdir -p $ALX_ROOTFS/usr/share/nano
$ cp syntax/{c,sh,python,lua,html,css,javascript,makefile,xml,yaml}.nanorc \
     $ALX_ROOTFS/usr/share/nano/ 2>/dev/null   # drop any that 7.2-tiny lacks
```

Write `$ALX_ROOTFS/etc/nanorc` yourself: `include "/usr/share/nano/*.nanorc"`, plus
`set autoindent`, `set linenumbers`, `set tabsize 4`, `set tabstospaces`.

---

## Part 6 — joe 4.6

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/joe-4.6.tar.gz && cd joe-4.6
$ CFLAGS="$ALX_CFLAGS -static -I$NCPREFIX/include" LDFLAGS="-static -L$NCPREFIX/lib" \
    ./configure --host=$HOST_TRIPLET --prefix=/usr --sysconfdir=/etc
$ make -j$(nproc) && make install DESTDIR=$ALX_STAGE/joe-install
$ cp $ALX_STAGE/joe-install/usr/bin/joe $ALX_ROOTFS/usr/bin/ && $STRIP $ALX_ROOTFS/usr/bin/joe
$ cd $ALX_ROOTFS/usr/bin && for n in jmacs jpico jstar rjoe; do ln -sf joe $n; done
$ mkdir -p $ALX_ROOTFS/etc/joe
$ cp $ALX_STAGE/joe-install/etc/joe/*.jsf $ALX_STAGE/joe-install/etc/joe/joerc $ALX_ROOTFS/etc/joe/
```

---

## Part 7 — tcc 0.9.27 (on-board C compiler)

Build a native i386 tcc using the cross gcc.

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/tcc-0.9.27.tar.bz2 && cd tcc-0.9.27
```

> **FIX — `__udivmoddi4` undefined (`patches/04`).** In `lib/libtcc1.c`, `__udivmoddi4` is
> declared `static`, so programs doing 64-bit division fail to link with
> `undefined symbol __udivmoddi4`. Make it global *before* building:
> ```bash
> $ $ALX_ROOT/patches/04-tcc-libtcc1-udivmoddi4.sh $PWD
> ```

> **FIX — wrong ELF interpreter (`PENDING.md` #2).** As configured below, tcc bakes the
> **ARM** musl interpreter (`/lib/ld-musl-arm.so.1`) into the binaries it produces, so they
> fail with "required file not found". The clean fix is to force the correct interpreter at
> build time (do this instead of the `ld-musl-arm.so.1` symlink workaround):
> add `-DCONFIG_TCC_ELFINTERP='"/lib/ld-musl-i386.so.1"'` to `--extra-cflags` below.

```bash
$ ./configure --prefix=/usr --cpu=i386 --cc=$CC --ar=$AR --strip=$STRIP \
    --triplet=i486-linux-musl --config-musl \
    --extra-cflags='-static -DCONFIG_TCC_ELFINTERP="/lib/ld-musl-i386.so.1"' \
    --extra-ldflags='-static'
$ make cross-i386
$ cp i386-tcc $ALX_ROOTFS/usr/bin/tcc && $STRIP $ALX_ROOTFS/usr/bin/tcc
$ mkdir -p $ALX_ROOTFS/usr/lib/tcc
$ cp libtcc1.a $ALX_ROOTFS/usr/lib/tcc/ 2>/dev/null || \
    find . -name libtcc1.a -exec cp {} $ALX_ROOTFS/usr/lib/tcc/ \;
```

Ship musl headers + static libs so `tcc hello.c -o hello` works on the target:

```bash
$ cp -r $ALX_SYSROOT/include/* $ALX_ROOTFS/usr/include/
$ mkdir -p $ALX_ROOTFS/usr/lib
$ cp $ALX_SYSROOT/lib/{libc.a,libm.a,libpthread.a} $ALX_ROOTFS/usr/lib/ 2>/dev/null
$ cp $ALX_SYSROOT/lib/{crt1.o,crti.o,crtn.o,Scrt1.o} $ALX_ROOTFS/usr/lib/ 2>/dev/null
```

> If you used the ELFINTERP FIX above, you do **not** need the
> `ln -s libc.so /lib/ld-musl-arm.so.1` workaround that `PENDING.md` describes.

[checkpoint, after boot] compile and run a hello.c with `target# tcc hello.c -o hello && ./hello`.

---

## Part 8 — Lua 5.4.6

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/lua-5.4.6.tar.gz && cd lua-5.4.6
$ make linux CC=$CC AR="$AR rcu" RANLIB=$RANLIB MYCFLAGS="$ALX_CFLAGS -static" MYLDFLAGS="-static" MYLIBS=""
$ make install INSTALL_TOP=$ALX_ROOTFS/usr INSTALL_BIN=$ALX_ROOTFS/usr/bin \
    INSTALL_LIB=$ALX_ROOTFS/usr/lib INSTALL_INC=$ALX_ROOTFS/usr/include \
    INSTALL_LMOD=$ALX_ROOTFS/usr/share/lua/5.4 INSTALL_CMOD=$ALX_ROOTFS/usr/lib/lua/5.4
$ $STRIP $ALX_ROOTFS/usr/bin/lua $ALX_ROOTFS/usr/bin/luac
```

`MYLIBS=""` drops the readline/ncurses deps (basic REPL, no editable history).

---

## Part 9 — MicroPython v1.22.0

```bash
$ cd $ALX_SRC/micropython                 # already cloned at v1.22.0 by the fetch script
$ make -C mpy-cross CC=gcc                 # bytecode compiler: host gcc, not the cross
$ cd ports/unix
$ make V=1 CC=$CC AR=$AR STRIP=$STRIP CFLAGS_EXTRA="-Os -static" LDFLAGS_EXTRA="-static" VARIANT=minimal
$ cp build-minimal/micropython $ALX_ROOTFS/usr/bin/micropython && $STRIP $ALX_ROOTFS/usr/bin/micropython
```

[checkpoint] `file ... micropython` → statically linked, ~300–400 KB.

---

## Part 10 — dropbear 2024.86 (SSH)

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/dropbear-2024.86.tar.bz2 && cd dropbear-2024.86
$ CFLAGS="$ALX_CFLAGS -static" LDFLAGS="-static" ./configure \
    --host=$HOST_TRIPLET --prefix=/usr --disable-zlib --disable-pam \
    --disable-lastlog --disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx --disable-loginfunc
$ make PROGRAMS="dropbear dbclient dropbearkey dropbearconvert scp" CC=$CC STATIC=1 -j$(nproc)
$ cp dropbear dbclient dropbearkey dropbearconvert scp $ALX_ROOTFS/usr/bin/
$ $STRIP $ALX_ROOTFS/usr/bin/{dropbear,dbclient,dropbearkey,dropbearconvert,scp}
$ mkdir -p $ALX_ROOTFS/usr/sbin && mv $ALX_ROOTFS/usr/bin/dropbear $ALX_ROOTFS/usr/sbin/dropbear
$ ln -sf dbclient $ALX_ROOTFS/usr/bin/ssh
```

---

## Part 11 — rsync 3.5.2

```bash
$ cd $ALX_STAGE && tar -xf $ALX_SRC/rsync-3.5.2.tar.gz && cd rsync-3.5.2
$ CFLAGS="$ALX_CFLAGS -static" LDFLAGS="-static" ./configure \
    --host=$HOST_TRIPLET --prefix=/usr --disable-openssl --disable-xxhash --disable-zstd \
    --disable-lz4 --disable-xattr-support --disable-acl-support --disable-iconv --disable-idn \
    --disable-md2man --disable-openat2 --enable-md5-asm=no --enable-roll-asm=no --enable-roll-simd=no
$ make -j$(nproc) && $STRIP rsync && cp rsync $ALX_ROOTFS/usr/bin/
```

Note: the 3.5.x series renamed `--disable-xattr`→`--disable-xattr-support` (and acl), and
added openat2/md5-asm/roll-asm/roll-simd — all disabled here to avoid x86-32 asm that
clashes with static-PIE under musl.

---

## Part 12 — Custom Monocraft console font (optional)

Rasterize the TTF to PSF2 (`fontforge` TTC→TTF, `otf2bdf` TTF→BDF, `bdf2psf` BDF→PSF2):

```bash
$ cd $ALX_STAGE && mkdir -p font && cd font
# (a) extract the TTF from the TTC
$ fontforge -lang=ff -c 'Open($1); Generate($2); Quit(0);' \
    "$HOME/.local/share/fonts/Monocraft-nerd-fonts-patched.ttc(Monocraft)" monocraft.ttf
# (b) rasterize to BDF 7x16 — use -p 11 -r 72 so AVERAGE_WIDTH is an integer (7 px);
#     -p 16 gives 10.5 px and bdf2psf aborts with "the width is not integer number".
#     otf2bdf exits non-zero on warnings (expected with Nerd Fonts); the BDF is usable if
#     it starts with STARTFONT and ends with ENDFONT.
$ otf2bdf -p 11 -r 72 -o monocraft-7x16.bdf monocraft.ttf
# (c) convert to PSF2 — repeat the /usr/share/bdf2psf/ prefix on each set file (bdf2psf
#     splits the 3rd arg on '+' but opens each path verbatim).
$ bdf2psf --fb monocraft-7x16.bdf /usr/share/bdf2psf/standard.equivalents \
    /usr/share/bdf2psf/ascii.set+/usr/share/bdf2psf/useful.set+/usr/share/bdf2psf/linux.set \
    256 monocraft-7x16.psf
$ mkdir -p $ALX_ROOTFS/usr/share/consolefonts && cp monocraft-7x16.psf $ALX_ROOTFS/usr/share/consolefonts/
```

The `.psf` is already present in `rootfs-overlay/`. See the Part 1 FIX for why it only
*loads* with DRM fbdev emulation.

---

## Part 13 — Merge /bin, /sbin, /lib into /usr

```bash
$ cd $ALX_ROOTFS
$ [ -d bin ]  && cp -an bin/*  usr/bin/  2>/dev/null; [ -d sbin ] && cp -an sbin/* usr/sbin/ 2>/dev/null
$ [ -d lib ]  && cp -an lib/*  usr/lib/  2>/dev/null; rm -rf bin sbin lib
$ ln -s usr/bin bin && ln -s usr/sbin sbin && ln -s usr/lib lib
```

[checkpoint] `ls -la $ALX_ROOTFS/{bin,sbin,lib}` are all symlinks into `usr/*`.

---

## Part 14 — /etc and the init scripts (you write these)

Most of this repo's `rootfs-overlay/` already contains working versions of these files;
copy it over the rootfs at the end (`cp -a rootfs-overlay/* $ALX_ROOTFS/`). Written out so
you understand each one:

- **Skeleton**: `mkdir -p $ALX_ROOTFS/etc/{init.d,dropbear}` and the usual top-level dirs
  (`home root var/log var/www run mnt opt proc sys tmp dev`).
- **/etc/hostname** → `averagelinux`. **/etc/hosts** → localhost (v4 + v6) + `averagelinux`.
  **/etc/resolv.conf** → `nameserver 1.1.1.1` / `8.8.8.8`.
- **/etc/passwd**, **/etc/group**, **/etc/shadow**: root (uid 0, /bin/sh) and alx
  (uid 1000, /bin/bash). Hash with `mkpasswd -m sha-512 averagelinux`. Perms 644/644/600.
- **/etc/shells**, **/etc/profile** (PATH, TERM, EDITOR, colored PS1, `ls`/`grep` aliases),
  **/etc/fstab** (proc, sysfs, devtmpfs, devpts, tmpfs on /tmp and /run).
- **/etc/inittab** (BusyBox): `sysinit`→`/etc/init.d/rcS`; `respawn`→getty on tty1 (and
  ttyS0 for serial); `ctrlaltdel`→reboot; `shutdown`→`/etc/init.d/rcK`.
- **/etc/init.d/rcS**: mount proc/sys/dev/devpts/tmpfs; `mdev -s`; set hostname; `lo` up;
  start `network` and `dropbear` in background; (optional) `setfont`; `cat /etc/motd`.
- **/etc/init.d/rcK**: `killall dropbear udhcpc; sync; umount -a -r`.
- **/etc/init.d/network** (`start`/`stop`): `ifconfig eth0 up; udhcpc -i eth0 -b -q -t 5`.
  (Requires the Part 2 `default.script` FIX, or DHCP silently does nothing.)
- **/etc/init.d/dropbear**: generate RSA + ed25519 host keys if missing, then run the daemon.
- **/var/www/index.html** + `ln -s /home/alx $ALX_ROOTFS/var/www/files` for the httpd file
  server. **/root/.bashrc** and **/home/alx/.bashrc** that `source /etc/profile`.

Make the init scripts executable (`chmod +x $ALX_ROOTFS/etc/init.d/*`).

> **Open issue (`PENDING.md` #1).** There is no `eth0` on the booted system: the kernel
> config has `# CONFIG_PCI is not set`, so neither e1000 nor virtio-pci can attach. The
> network init script and DHCP are therefore untestable as shipped. Enable `CONFIG_PCI=y`
> plus `CONFIG_E1000=y` (or `CONFIG_VIRTIO_PCI=y`) here in Part 1, and install the
> `udhcpc` `default.script` from Part 2, before relying on file transfer.

---

## Part 15 — Pack the initramfs

Files must be owned root:root in the cpio (except /home/alx → 1000:1000). Build as a
normal user with `fakeroot`:

```bash
$ cd $ALX_ROOTFS
$ fakeroot -- sh -c '
    chown -R root:root .
    chown -R 1000:1000 home/alx
    find . | cpio -H newc -o | xz --check=crc32 -9e > '"$ALX_ISO"'/isolinux/rootfs.cpio.xz'
```

`cpio -H newc` is the SVR4 format the kernel reads; `xz --check=crc32` matches what the
kernel's XZ decompressor expects. [checkpoint] `ls -lh $ALX_ISO/isolinux/rootfs.cpio.xz` ≈ 3–10 MB.

---

## Part 16 — ISOLINUX bootloader

```bash
$ cp /usr/lib/ISOLINUX/isolinux.bin $ALX_ISO/isolinux/
$ cp /usr/lib/syslinux/modules/bios/{ldlinux.c32,libutil.c32,libcom32.c32,menu.c32} $ALX_ISO/isolinux/
```

Write `$ALX_ISO/isolinux/isolinux.cfg` (this repo has one in `iso/`): `UI menu.c32`,
`PROMPT 0`, `TIMEOUT 50`, `DEFAULT averagelinux`, and labels whose `APPEND` is
`rdinit=/sbin/init console=tty0 console=ttyS0,115200 quiet` (plus a "Debug" label without
`quiet`, with `loglevel=8 earlyprintk=serial,ttyS0,115200`).

```bash
$ cd $ALX_BUILD
$ xorriso -as mkisofs -o averagelinux.iso -V "AVERAGELINUX_0_1" -J -R \
    -c isolinux/boot.cat -b isolinux/isolinux.bin \
    -no-emul-boot -boot-load-size 4 -boot-info-table iso/
$ isohybrid averagelinux.iso         # also bootable from USB via dd
```

---

## Part 17 — Test in QEMU

```bash
$ qemu-system-i386 -cdrom $ALX_BUILD/averagelinux.iso -m 256 \
    -netdev user,id=n0,hostfwd=tcp::2222-:22,hostfwd=tcp::8080-:80 -device e1000,netdev=n0
```

Then from the host: `ssh -p 2222 user@localhost`, `curl http://localhost:8080`.
For kernel-log debugging: `qemu-system-i386 -cdrom averagelinux.iso -m 256 -nographic` and pick
the "Debug" entry.

> Boot gotchas (from `NOTES.md`): use `qemu-system-i386` (not `-x86_64`); give it `-m 256`
> or more (the 6.14 bzImage needs ~60 MB just to decompress); boot from `-cdrom`/`-fda`, not
> `-hda`.

---

## Part 18 — Install to an ext4 disk (persistence) — later

Once the ISO is alive: put kernel + initramfs on an ext4 partition and point extlinux at
them (shortest path), or drop the initramfs and boot `root=/dev/sdaX rootfstype=ext4` with a
real `/sbin/init` and FHS on disk. Detailed recipe deferred until the ISO is solid.

---

## Appendix — debugging a kernel panic

- `Unable to mount root fs` → use `rdinit=/sbin/init` (pure initramfs), confirm the initrd
  loaded (kernel log).
- `Attempted to kill init` / `No init found` → a binary init tried to exec is missing, or
  `/sbin/init` isn't executable / the busybox symlink wasn't created.
- Black screen → add `console=tty0` and a serial console; devtmpfs provides `/dev/console`.
- See everything: `loglevel=8 earlyprintk=serial,ttyS0,115200 debug`.

When a step breaks, the pattern is always: does the binary exist? is it executable? right
arch (`file`)? statically linked (`ldd` says "not a dynamic executable")? are its data files
where it looks for them?

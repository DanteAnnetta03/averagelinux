# MiniLinux — diagnostic & roadmap notes (v1 → v2, historical)

Original date: 2026-11-25. These are the notes that drove the jump from the Floppinux-based
v1 floppy to the v2 ISO. Kept for context; the v2 design that came out of them is in
`docs/ARCHITECTURE.md`.

## 1. "Kernel panic" diagnosis (v1)

The v1 image `archive/v1-floppinux/minilinux.img` **boots fine** — verified with
`qemu-system-i386 -fda archive/v1-floppinux/minilinux.img`, reaching the BusyBox (ash) prompt
with no panic. So the kernel, the initrd (`rootfs.cpio.xz`) and SYSLINUX are OK; the "panic"
came from the QEMU invocation, not the image. Most likely causes, in order:

- **(a)** Using `qemu-system-x86_64` instead of `qemu-system-i386`. The kernel is built
  `CONFIG_X86_32=y / M486=y`, no SMP, so it boots cleanest on the 32-bit target.
- **(b)** Too little RAM. The 6.14 bzImage `init_size` is ~0x3bb000 (≈60 MB just to
  decompress); `-m 8`/`-m 16` panics during decompression. Use `-m 128` or more.
- **(c)** Booting from the wrong medium (`-hda`/`-cdrom` instead of `-fda`): SeaBIOS then
  fails with "Boot failed: could not read the boot disk".
- **(d)** `-nographic` without changing `console=` on the cmdline. The v1 kernel had no
  `CONFIG_SERIAL_8250`, so there's no serial output and it looks hung. (v2 enables 8250.)

Minor v1 observations: `syslinux.cfg` had two `DEFAULT` directives (SYSLINUX keeps the last;
keep one); `filesystem/etc/init.d/rc` mounted `/dev/fd0` as msdos, which only works when
booting `-fda`. Recommended v1 test: `qemu-system-i386 -fda minilinux.img -m 128`.

## 2. v2.0 feasibility (what became the plan)

Summary: all of it is technically viable, but it gives up "fits on a 1.44 MB floppy" and moves
to CD-ROM/USB/ISO. Order-of-magnitude sizes (compressed): static bash ~1 MB; nano + ncurses
~400 KB; full GCC + binutils 40–80 MB (the elephant — avoided); **tcc ~200 KB** (the realistic
on-board compiler); terminal colors ~0 extra; httpd/telnetd ~0 extra (already in BusyBox);
dropbear (SSH) ~400 KB.

Per-feature notes that shaped v2:
- **[easy] Terminal colors**: `TERM=linux` + copy `/etc/terminfo/l/linux` + `ls`/`grep`
  `--color` aliases. No kernel change.
- **[easy] bash**: recompile static against the musl cross.
- **[easy] httpd/telnetd/nc**: already in BusyBox; just enable + kernel networking
  (`NET/INET/PACKET/UNIX` + E1000/virtio-net).
- **[medium] nano**: needs cross-compiled ncurses + a minimal terminfo.
- **[medium] SSH (dropbear)**: preferred over telnet; static, host keys at first boot.
- **[hard] native GCC**: tens of MB even minimized → use **tcc** instead (the best
  cost/benefit for "edit and compile on the system"), or cproc+QBE.

## 3. Recommendation for 2.0 (phased)

- **Phase 1** (still near floppy size): terminal colors; enable BusyBox httpd/telnetd/nc/
  udhcpc; kernel networking (E1000 or virtio-net); `/etc/init.d/rc.net` to bring up eth0.
- **Phase 2** (leaves the floppy behind; ISO or 10–20 MB image): static bash as `/bin/sh`'s
  companion; nano + minimal ncurses; dropbear instead of telnet; tcc as the on-board compiler.
- **Phase 3** (optional, "a real distro"): GCC + binutils + musl headers; a minimal package
  manager; switch to initramfs + persistent ext4 rootfs.

QEMU networking test (no real network touched):
```
qemu-system-i386 -fda minilinux.img -m 128 \
  -netdev user,id=n0,hostfwd=tcp::2323-:23,hostfwd=tcp::8080-:80 -device e1000,netdev=n0
# host:  telnet localhost 2323   /   curl localhost:8080
```

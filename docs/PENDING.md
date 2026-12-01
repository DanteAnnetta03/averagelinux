# Open issues

What is broken, what was measured rather than guessed, and where the fix is. Anything
already fixed lives in `docs/BUILD.md` instead of here.

Everything below was re-checked on 2026-11-30 against `averagelinux-v0.1-i386.iso`, booted
under `qemu-system-i386`. Several earlier diagnoses in this file were wrong and have been
replaced with what the running system actually does.

---

## 1. No network interface at all

**Symptom.** `/sys/class/net/` contains only `lo` and `sit0`. There is no `eth0`, so
`ifconfig eth0` says "Device not found", `udhcpc` says `SIOCGIFINDEX: No such device`, and
dropbear and httpd are unreachable from the host even though both are running.

**Cause (confirmed).** `kernel/config` line 1344: `# CONFIG_PCI is not set`. With no PCI bus
there is no transport for any emulated NIC, so nothing can appear as `eth0`:

- `CONFIG_E1000` is not in the config at all — the e1000 driver was never selected, despite
  `CONFIG_NET_VENDOR_INTEL=y`, which only opens the submenu.
- `CONFIG_VIRTIO_NET=y` is set, but `CONFIG_VIRTIO_PCI` is absent and
  `# CONFIG_VIRTIO_MMIO is not set`, so virtio-net has no transport either.

**Tested.** Booted with `-device e1000,netdev=n0` and again with `-device virtio-net,netdev=n0`.
Both give the same result: only `lo` and `sit0`. Setting a static address by hand fails the
same way (`SIOCSIFADDR: No such device`), which rules out DHCP and the init script as the
first cause.

**Fix.** Rebuild the kernel with `CONFIG_PCI=y` plus either `CONFIG_E1000=y` or
`CONFIG_VIRTIO_PCI=y`. This needs a kernel rebuild, so it is the one open item that is not
cheap.

**Second, independent bug on the same path.** `/usr/share/udhcpc/` does not exist in the
rootfs, so BusyBox `udhcpc` has no `default.script` and cannot apply a lease even once it can
see an interface. Install it from the BusyBox source (`examples/udhcp/simple.script`) — see
`docs/BUILD.md` Part 2. Fixing the kernel without this one gets a lease and no address.

**Status:** blocker for SSH, scp, rsync and the httpd file server. httpd itself works: it
serves `/var/www/index.html` correctly over `127.0.0.1`.

---

## 2. The console font is not loaded at boot

**Symptom.** The console stays on the VGA 8x16 font. Monocraft never appears.

**The earlier diagnosis in this file was wrong.** It claimed there is no `/dev/fb0` without
`CONFIG_DRM_FBDEV_EMULATION`. There is one: `crw-rw---- 29, 0 /dev/fb0` exists on a booted
system, provided by `CONFIG_FB_SIMPLE=y` + `CONFIG_SYSFB_SIMPLEFB=y`.

**Actual cause.** `rcS` is run by init with no controlling terminal, so a bare `setfont`
fails with `setfont: can't open '/dev/tty'`. The guard in `rcS` (`[ -e /dev/fb0 ] && setfont
...`) passes and the command itself then fails.

**Fix (verified by hand, one line, no rebuild).** Give setfont the tty explicitly:

```sh
[ -e /dev/fb0 ] && setfont -C /dev/tty1 /usr/share/consolefonts/monocraft-7x16.psf
```

Run that on the booted system and it returns 0 and loads the font. No kernel change and no
DRM needed.

**Status:** fix known and tested, not applied.

---

## 3. tcc writes the wrong ELF interpreter

**Symptom.** Binaries compiled by tcc inside the system declare `/lib/ld-musl-arm.so.1` as
their interpreter — on an i386 system. Without a workaround they fail with "cannot execute:
required file not found".

**Cause.** Configuring tcc with `--triplet=i486-linux-musl --cpu=i386 --cross-prefix` left
the interpreter path wrong and it fell back to the ARM default. Our misconfiguration, not an
upstream bug.

**Current workaround (in the shipped rootfs).** `/lib/ld-musl-arm.so.1 -> libc.so`, which
works because musl's loader is arch-agnostic and checks the ELF header when it opens the
file. Verified: `tcc hello.c -o /tmp/h && /tmp/h` prints its output.

**Real fix.** Rebuild tcc with `-DCONFIG_TCC_ELFINTERP='"/lib/ld-musl-i386.so.1"'` passed
through `--extra-cflags` (`docs/BUILD.md` Part 7), then delete the symlink.

**Status:** workaround active, build-time fix documented and not applied.

---

## 4. rcS prints a hotplug error on every boot

**Symptom.** At boot: `/etc/init.d/rcS: line 29: can't create /proc/sys/kernel/hotplug:
nonexistent directory`.

**Cause.** `# CONFIG_UEVENT_HELPER is not set`, and modern kernels only create the
`kernel/hotplug` sysctl when that option is on. `/proc` is mounted correctly and `/proc/sys`
exists — only that one entry is missing.

**Impact.** Cosmetic. `mdev -s` on the next line still populates `/dev` from `/sys`. Only
hotplug *after* boot would be affected, which on a live initramfs with no PCI is moot.

**Fix.** Either drop the line from `rcS`, or set `CONFIG_UEVENT_HELPER=y` on the next kernel
rebuild.

---

## 5. It needs more RAM than the docs used to claim

`-m 128` does **not** boot. The kernel panics with "System is deadlocked on memory" while
unpacking the initramfs, inside `unpack_to_rootfs`. A 4.7 MB xz archive expanding into a
34 MB tmpfs, on top of the kernel image, does not fit.

Measured: `-m 128` panics; `-m 160`, `-m 192` and `-m 256` all boot. The older MiniLinux
v2.0 ISO panics at `-m 128` in exactly the same way, so this is long-standing and was simply
documented wrong. The docs now say `-m 256`.

---

## 6. Undocumented tcc wrapper

`/usr/bin/tcc` in the rootfs is a two-line shell script that `exec`s `/usr/bin/tcc.bin`. It
works, but nothing in `docs/BUILD.md` says it should be there or why. Either document the
reason, or install the real binary as `tcc` and drop the wrapper.

# MiniLinux — pending issues / known limitations

A living list. Update it as items close or appear. Do not document here things already
resolved and reflected in `docs/BUILD.md`.

---

## 1. Monocraft console font does not apply

**Symptom.** After boot the console stays on the classic VGA 8×16 font, not Monocraft.
`setfont /usr/share/consolefonts/monocraft-7x16.psf` has no visible effect (and prints no
error, even when not silenced).

**Likely cause.** The framebuffer is not active on the console when `rcS` runs. The current
stack is kernel 6.14 with `CONFIG_FB=y, FB_CORE=y, FB_SIMPLE=y, SYSFB=y, SYSFB_SIMPLEFB=y,
VT_CONSOLE=y, FRAMEBUFFER_CONSOLE=y`, but **`DRM_FBDEV_EMULATION` is not set** (so DRM drivers
don't create `/dev/fb0`). Kernel 6.14 no longer honors `vga=NNN` on the cmdline unless
`FB_VESA` is built in (it was removed), and SeaBIOS boots in VGA text mode by default, passing
no framebuffer `screen_info` to the kernel.

**Tried, didn't help.** Adding `vga=788` to the ISOLINUX `APPEND` (ignored without built-in
`FB_VESA`); launching QEMU with `-vga virtio` while `CONFIG_DRM_VIRTIO_GPU=y` (no
`/dev/fb0` without `DRM_FBDEV_EMULATION`, so fbcon never starts); a `sleep 1` before `setfont`.

**Fix options.**
- **Option B (most robust; requires a kernel rebuild, ~40 min here):** enable
  `CONFIG_DRM_FBDEV_EMULATION=y`. Then any DRM driver (virtio, bochs, simpledrm) creates
  `/dev/fb0` automatically, fbcon takes over, and `setfont` works.
  ```
  sed -i 's|^# CONFIG_DRM_FBDEV_EMULATION is not set|CONFIG_DRM_FBDEV_EMULATION=y|' .config
  make ARCH=x86 olddefconfig
  make ARCH=x86 CROSS_COMPILE=$CROSS -j$(nproc) bzImage
  ```
  Repack the initramfs + rebuild the ISO, test with `-vga virtio`.
- **Option B2:** enable `DRM_SIMPLEDRM=y` (a simple DRM driver that binds the firmware
  framebuffer via SYSFB); combined with `DRM_FBDEV_EMULATION` it gives `/dev/fb0` without
  virtio-gpu.
- **Option C (hack, no rebuild):** use a fuller bootloader (e.g. GRUB2) that sets a VBE mode
  before handing control to the kernel. ISOLINUX/vesamenu doesn't seem to with this 6.14.
- **Option D (accept):** change nothing. VGA 8×16 works perfectly; every command runs the
  same, the PS1 has colors, nano/joe render. Monocraft was purely cosmetic.

If leaving `setfont` disabled, guard it in `rcS`:
`[ -e /dev/fb0 ] && setfont /usr/share/consolefonts/monocraft-7x16.psf`.

**Status:** DECISION PENDING (Option B recommended when there's time).

---

## 2. tcc bakes the ARM ELF interpreter into its binaries

**Symptom.** Binaries tcc produces inside MiniLinux declare `/lib/ld-musl-arm.so.1` (!) as
their interpreter, not `/lib/ld-musl-i386.so.1`. Without a hack they fail with
"cannot execute: required file not found".

**Cause.** Configuring tcc with `--triplet=i486-linux-musl --cpu=i386 --cross-prefix` left the
interpreter-path logic wrong; tcc picked the ARM default (a build/misconfig bug of ours).

**Current workaround.** Symlink `/lib/ld-musl-arm.so.1 -> libc.so` (ugly but works, because
musl's loader is arch-agnostic — the same loader serves any arch and checks the ELF on open).

**Real fix (done in `docs/BUILD.md` Part 7).** Rebuild tcc passing
`-DCONFIG_TCC_ELFINTERP='"/lib/ld-musl-i386.so.1"'` via `--extra-cflags`. After the fix,
remove the `ld-musl-arm.so.1` symlink.

**Status:** workaround active; the build-time fix is documented and should replace it.

---

## 3. Networking doesn't work (eth0 down, DHCP fails, dropbear refuses connections)

**Symptom.** Inside MiniLinux: `ifconfig eth0` likely doesn't show the interface up with an
IP; `ping 1.1.1.1` fails; from the host, `ssh -p 2222 user@localhost` and
`curl http://localhost:8080` get no response.

**Possible causes (check in order).**
- **(a)** No `e1000`/`virtio-net` driver loaded. Check: `ls /sys/class/net/`,
  `dmesg | grep -iE 'e1000|virtio|eth'`. If `eth0` is absent, the driver isn't built into the
  kernel.
- **(b)** `eth0` exists but `rcS` didn't bring it up. Check `cat /etc/init.d/network`,
  `ps | grep -E 'udhcpc|network'`; a silent error is possible because `rcS` redirects to
  `/dev/null`. Try `/etc/init.d/network start` manually.
- **(c)** `udhcpc` requests a lease but QEMU SLiRP doesn't answer as expected. Test with a
  static IP: `ifconfig eth0 10.0.2.15 netmask 255.255.255.0; route add default gw 10.0.2.2;
  echo 'nameserver 10.0.2.3' > /etc/resolv.conf` (10.0.2.x is SLiRP's default range).
- **(d)** The udhcpc default script is missing. BusyBox `udhcpc` needs
  `/usr/share/udhcpc/default.script` to apply the lease. Check it exists; if not, install it
  from the BusyBox source `examples/udhcp/simple.script` (now covered in `docs/BUILD.md`
  Part 2).
- **(e)** dropbear didn't start because it couldn't generate host keys. Check `/etc/dropbear/`
  and `ps | grep dropbear`.

**Confirmed not the problem.** The kernel has `NET, INET, PACKET, UNIX, E1000, VIRTIO_NET,
E1000E` enabled; BusyBox has udhcpc/ifconfig/route/dropbear; QEMU is launched with
`-netdev user,hostfwd=tcp::2222-:22,hostfwd=tcp::8080-:80 -device e1000,netdev=n0`.

**Next step.** Boot with `-serial mon:stdio` (kernel log over serial), log in and run:
`dmesg | tail -40`, `ifconfig -a`, `cat /proc/net/dev`, `/etc/init.d/network start`,
`ls /usr/share/udhcpc/default.script`; decide from that output whether it's (a), (d), or
something else.

**Status:** BLOCKER for the file-transfer feature. Debug pending.

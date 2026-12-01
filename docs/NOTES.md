# Boot and QEMU notes

Things that look like the system is broken but are the invocation. Collected while
debugging a "kernel panic" on the v1 floppy that turned out to be none of the image's
fault. Original date: 2026-11-25.

- **Use `qemu-system-i386`, not `qemu-system-x86_64`.** The kernel is built
  `CONFIG_X86_32=y / M486=y` with no SMP. It boots cleanest on the 32-bit target.
- **Give it RAM.** Measured: `-m 128` panics with "System is deadlocked on memory" while
  unpacking the initramfs; `-m 160` is the lowest that boots. Use `-m 256`. The initramfs is
  4.7 MB compressed and about 34 MB unpacked into tmpfs, on top of the kernel image.
- **Match the medium to the image.** `-cdrom` for the ISO, `-fda` for a floppy image. Get
  it wrong and SeaBIOS says "Boot failed: could not read the boot disk", which looks like a
  corrupt image.
- **`-nographic` needs a serial console on the cmdline.** Without `console=ttyS0,115200`
  there is no output at all and it looks hung. The kernel here has `CONFIG_SERIAL_8250`
  and the ISO's serial boot entry sets it; the old v1 kernel did not.

Networking test in QEMU (nothing touches the real network — SLiRP user mode):

```
qemu-system-i386 -cdrom averagelinux.iso -m 256 \
  -netdev user,id=n0,hostfwd=tcp::2222-:22,hostfwd=tcp::8080-:80 -device e1000,netdev=n0
# from the host:  ssh -p 2222 alx@localhost   /   curl localhost:8080
```

SLiRP hands out `10.0.2.15` with gateway `10.0.2.2` and DNS `10.0.2.3`, which is useful for
testing a static address when DHCP is the thing under suspicion — see `docs/PENDING.md`.

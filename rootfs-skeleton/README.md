# rootfs-skeleton

Empty files with hints, one for each thing you have to write in Part 14 of
[docs/BUILD.md](../docs/BUILD.md). Copy the tree into your rootfs and fill them in:

    cp -a rootfs-skeleton/etc "$ALX_ROOTFS/"
    chmod +x "$ALX_ROOTFS"/etc/init.d/*

Then boot it and see what breaks. Everything before this part was `./configure && make`
with the right flags; this is the part where you find out whether you understood what
you built.

**Not stubbed**, because there is nothing to learn from them: `hostname`, `hosts`,
`resolv.conf`, `shells`, `nanorc`, `joerc`, `motd`, the dotfiles under `/root` and
`/home`. Take those from [`rootfs-overlay/`](../rootfs-overlay/) and move on.

**Not here at all**: `passwd`, `group`, `shadow`. This repo ships no accounts —
`scripts/20-make-users.sh` generates them, with your own passwords.

If you get stuck, `rootfs-overlay/` has a working version of every file in here. Reading
it is allowed. It is just less fun, and you will not remember any of it.

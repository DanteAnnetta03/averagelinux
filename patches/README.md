# Patches

Each patch fixes one concrete incompatibility between an upstream source and this build
environment (Ubuntu 26.04 / GCC 15 / static musl).

They are applied AFTER extracting a tarball and BEFORE `./configure` or `make`. They are
executable scripts rather than `.patch` files because most of them are a single `sed` on
one line, which survives upstream whitespace churn better than a unified diff.

| # | Script | Applies to | Symptom it fixes |
|---|---|---|---|
| 01 | `01-busybox-lxdialog-gcc15.sh` | busybox 1.36 | `menuconfig` fails with "ncurses not found" — K&R `main()` + shell quoting |
| 02 | `02-busybox-sha-hwaccel-off.sh` | busybox 1.36 `.config` | `read-only segment has dynamic relocations` when linking static-musl |
| 03 | `03-bash-strtoimax.sh` | bash 5.2 | `multiple definition of strtoimax` between `libsh.a` and musl |
| 04 | `04-tcc-libtcc1-udivmoddi4.sh` | tcc 0.9.27 | `undefined symbol __udivmoddi4` when linking compiled programs |

Each script takes the extracted source directory as its ONLY argument:

```bash
./patches/01-busybox-lxdialog-gcc15.sh /tmp/build/busybox-1.36.1
```

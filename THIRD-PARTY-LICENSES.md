# Third-party licenses and corresponding source

The AverageLinux ISO is built from unmodified upstream software, compiled from source and
statically linked. This file lists every bundled component, its license, and where to get its
complete corresponding source. Full license texts are in `licenses/`.

The scripts, configs, docs and patches in this repository are by Dante Annetta and are
licensed MIT (`LICENSE`). Nothing in this file applies to them; it covers the upstream
software the ISO bundles.

## Bundled components

| Component | Version | License (SPDX) | License text | Source |
|---|---|---|---|---|
| Linux kernel | 6.14 | GPL-2.0-only | `licenses/linux-6.14.COPYING` | `sources.json` (url + sha256) |
| BusyBox | 1.36.1 | GPL-2.0-only | `licenses/busybox-1.36.1.LICENSE` | `sources.json` |
| bash | 5.2 | GPL-3.0-or-later | `licenses/bash-5.2.COPYING` | `sources.json` |
| nano | 7.2 | GPL-3.0-or-later | `licenses/nano-7.2.COPYING` | `sources.json` |
| rsync | 3.5.2 | GPL-3.0-or-later | `licenses/rsync-3.5.2.COPYING` | `sources.json` |
| joe | 4.6 | GPL-2.0-or-later | `licenses/joe-4.6.COPYING` | `sources.json` |
| tcc | 0.9.27 | LGPL-2.1-or-later | `licenses/tcc-0.9.27.COPYING` | `sources.json` |
| ncurses | 6.4 | MIT (X11-style) | `licenses/ncurses-6.4.COPYING` | `sources.json` (terminfo data only) |
| Lua | 5.4.6 | MIT | `licenses/lua-5.4.6.LICENSE.html` | `sources.json` |
| MicroPython | v1.22.0 | MIT | `licenses/micropython.LICENSE` | `sources.json` |
| dropbear | 2024.86 | MIT-style (+ BSD) | `licenses/dropbear-2024.86.LICENSE` | `sources.json` |
| musl libc | (toolchain) | MIT | `licenses/musl.COPYRIGHT` | https://musl.libc.org/ |

## Corresponding source (GPL/LGPL)

For the GPL- and LGPL-licensed components above, the **complete corresponding source** is:

1. the exact upstream release, pinned by URL + version + **sha256** in
   [`sources.json`](sources.json) and retrievable with `./scripts/10-fetch-sources.sh`;
2. the patches actually applied, in [`patches/`](patches/);
3. the build configuration (`kernel/config`, `busybox/config`, and the configure/make flags
   in `docs/BUILD.md`);
4. the build scripts (`scripts/`) and step-by-step instructions (`docs/BUILD.md`).

All of the above is in this repository. A tagged release (`v0.1`) fixes it to a retrievable
point. This repository, at that tag, is offered as the corresponding source for
any binary distribution of the ISO, and is kept available for at least three years from the
date of distribution.

Every component is built from the pinned upstream source with only the patches in `patches/`
applied, so reproducing the exact source is: download the pinned tarball, verify its sha256,
apply the listed patch.

## Permissive components

ncurses, Lua, MicroPython, dropbear and musl are under MIT/X11-style licenses (parts of
dropbear are BSD), which require preserving their copyright and permission notices. Those are
reproduced in full under `licenses/`.

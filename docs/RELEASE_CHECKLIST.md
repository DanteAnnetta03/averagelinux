# Release checklist — publishing the ISO (DRAFT, needs owner sign-off)

The ISO (`build/minilinux.iso`, ~14 MB) bundles third-party software, including
**GPL-licensed** components. Distributing those binaries triggers source-availability
obligations. This checklist is the plan for a compliant release; nothing here should be
published until Dante reviews and approves it.

## 1. What's bundled, and under what license

| Component | License | Source of truth |
|---|---|---|
| Linux kernel 6.14 | GPL-2.0 | `sources.json` (url + sha256), config in `kernel/config` |
| BusyBox 1.36.1 | GPL-2.0 | `sources.json`, config in `busybox/config`, patches 01–02 |
| bash 5.2 | GPL-3.0 | `sources.json`, patch 03 |
| nano 7.2 | GPL-3.0 | `sources.json` |
| rsync 3.5.2 | GPL-3.0 | `sources.json` |
| joe 4.6 | GPL-2.0 | `sources.json` |
| tcc 0.9.27 | LGPL-2.1 | `sources.json`, patch 04 |
| ncurses 6.4 | MIT/X11 | `sources.json` (terminfo data only) |
| lua 5.4.6 | MIT | `sources.json` |
| micropython v1.22.0 | MIT | `sources.json` |
| dropbear 2024.86 | MIT-like | `sources.json` |
| musl libc (static) | MIT | shipped via `i486-linux-musl-cross` toolchain |

GPLv2 (§3) and GPLv3 (§6) require that, when you distribute the binaries, you also make the
**corresponding source** available — the exact source used to build them, plus the scripts
and configs that control compilation. The permissive licenses (MIT/X11, LGPL) require
preserving their notices.

## 2. How this repo satisfies "corresponding source"

The corresponding source for every GPL binary in the ISO is:
- the **exact upstream tarball** (pinned by URL + version + **sha256** in `sources.json`),
- the **patches** actually applied (`patches/01…04`),
- the **build configuration** (`kernel/config`, `busybox/config`, the configure/make flags
  in `docs/BUILD.md`),
- and the **build instructions** (`docs/BUILD.md`) + bootstrap scripts (`scripts/`).

All of that lives in this repository. That is the standard "scripts + pinned sources" model
(the same approach Buildroot/Debian use), and it is a complete, reproducible description of
how each binary was produced.

## 3. Pre-release steps (do these before publishing)

- [ ] **Rebuild the ISO from the pinned sources** (or verify the current
      `build/minilinux.iso` was built from exactly the versions/configs now in the repo), so
      the published binary genuinely corresponds to the committed source. Record the ISO's
      sha256.
- [ ] **Tag the repo** at the commit that produced the ISO (e.g. `v2.0`). The release must
      reference that tag, so "corresponding source" is a fixed, retrievable point — not a
      moving `main`.
- [x] **`THIRD-PARTY-LICENSES.md`** added at the repo root, with the component table and the
      corresponding-source offer; the full license texts of every component (kernel/BusyBox/
      bash/nano/rsync/joe/tcc `COPYING`/`LICENSE`, ncurses/Lua/MicroPython/dropbear, and the
      musl `COPYRIGHT`) are committed under `licenses/`.
- [ ] **Write the corresponding-source offer** in the release notes: state that the complete
      corresponding source is this repo at tag `vX`, that `sources.json` pins every upstream
      tarball with checksums, and that `patches/` + configs + `docs/BUILD.md` are the build
      scripts. Keep it available for at least 3 years (GitHub repo + optionally an archived
      copy).
- [ ] **Confirm no embargoed or private material** is in the release or the repo (unrelated to
      this project, but a standing rule).
- [ ] **Decide the release medium**: attach `minilinux.iso` + its `SHA256SUMS` to a GitHub
      Release on the tag.

## 4. Draft release-notes snippet (fill in and review)

```
MiniLinux v2.0 — bootable ~14 MB ISO (kernel 6.14 + BusyBox 1.36 + musl static)

Files:
  minilinux.iso        sha256: <fill in>

This ISO includes GPL/LGPL software. The complete corresponding source is this
repository at tag v2.0: every upstream component is pinned with URL + version +
sha256 in sources.json, the applied patches are in patches/, the build
configuration is in kernel/config and busybox/config, and the exact build steps
are in docs/BUILD.md. Bundled-component licenses and texts: THIRD-PARTY-LICENSES.

Status: work in progress — see docs/PENDING.md for known issues.
```

## 5. Explicit confirmations required from Dante (rule 3)

- Publishing a GitHub **Release** with the ISO attached — yes/no.
- Whether to also commit the English scaffold (`MANIFESTO.md`, `BUILD.md`, `sources.json`,
  `scripts/`, this file, and a chosen README) before tagging.
- Final license wording and whether to ship the license texts inside the ISO as well as in
  the repo.

> I am not a lawyer; this is a practical compliance plan based on the standard interpretation
> of GPLv2/§3 and GPLv3/§6 for binary distributions. Review before publishing.

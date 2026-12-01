#!/usr/bin/env bash
# scripts/bootstrap.sh — one entry point to get from a fresh clone to "ready to
# build": check host packages, set up the build tree, and fetch + verify all
# sources. Idempotent — re-run it any time.
#
#   ./scripts/bootstrap.sh              # check deps (report only) + fetch sources
#   ./scripts/bootstrap.sh --install    # also apt-install missing host packages
#
# It does not compile anything. The build itself is in docs/BUILD.md, by hand.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

install_flag=""
[ "${1:-}" = "--install" ] && install_flag="--install"

step "AverageLinux bootstrap"
info "1/2  host dependencies"
"$HERE/00-host-deps.sh" $install_flag

info "2/2  fetch + verify sources"
"$HERE/10-fetch-sources.sh"

step "Bootstrap complete"
ok  "host is ready and all sources are verified"
cat <<EOF

Next:
  source scripts/env.sh    # load the build environment into your shell
  less docs/BUILD.md       # the build, from Part 0

When you reach Part 14.5, scripts/20-make-users.sh writes /etc/passwd, /etc/group and
/etc/shadow with passwords you choose. This repo ships none of the three on purpose.

Everything the build downloads is listed and checksummed in sources.json. Edit it
to bump a version or swap a mirror, then re-run this script.
EOF

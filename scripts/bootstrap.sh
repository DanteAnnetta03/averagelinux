#!/usr/bin/env bash
# scripts/bootstrap.sh — one entry point to get from a fresh clone to "ready to
# build": check host packages, set up the build tree, and fetch + verify all
# sources. Idempotent — re-run it any time.
#
#   ./scripts/bootstrap.sh              # check deps (report only) + fetch sources
#   ./scripts/bootstrap.sh --install    # also apt-install missing host packages
#
# This does NOT compile anything. Building is a deliberate, read-as-you-go
# process documented step by step in docs/BUILD.md — the point is to understand
# and modify it, not to hide it behind one button.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

install_flag=""
[ "${1:-}" = "--install" ] && install_flag="--install"

step "MiniLinux bootstrap"
info "1/2  host dependencies"
"$HERE/00-host-deps.sh" $install_flag

info "2/2  fetch + verify sources"
"$HERE/10-fetch-sources.sh"

step "Bootstrap complete"
ok  "host is ready and all sources are verified"
cat <<EOF

Next steps:
  source scripts/env.sh          # load the build environment into your shell
  less docs/MANIFESTO.md         # what this is and why it is built this way
  less docs/BUILD.md             # the step-by-step build, Part 0 onward

Everything the build downloads is listed and checksummed in sources.json.
Edit that file to bump a version or swap a mirror; re-run this script to refetch.
EOF

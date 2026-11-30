#!/usr/bin/env bash
# scripts/10-fetch-sources.sh — download and verify every upstream source listed
# in sources.json, into build/sources/. Idempotent and safe to re-run:
#
#   - a file already present with the right sha256 is left alone (no re-download);
#   - a file present with the WRONG sha256 is reported and re-downloaded;
#   - a source with sha256:null is downloaded, its sha256 is printed, and the
#     script stops so you can record the value in sources.json (fail loud, never
#     silently trust an unpinned download);
#   - git sources are cloned at their pinned tag; the toolchain tarball is
#     extracted into the repo root.
#
# Edit sources.json to add, remove, or bump a package. This script is the engine;
# sources.json is the data. Nothing here is hidden.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/env.sh"
. "$HERE/lib.sh"

MANIFEST="$MLX_ROOT/sources.json"
[ -f "$MANIFEST" ] || die "manifest not found: $MANIFEST"
need_cmd jq  "apt install jq"
need_cmd curl
need_cmd git

step "Creating build directories"
for d in $MLX_DIRS; do
    mkdir -p "$d"; dim "$d"
done
ok "build tree ready under $MLX_BUILD"

# download_verify URL DEST EXPECTED_SHA NAME
# Downloads URL to DEST only if needed, then checks the sha256.
download_verify() {
    local url="$1" dest="$2" want="$3" name="$4" have
    if [ -f "$dest" ]; then
        have="$(sha256_of "$dest")"
        if [ "$want" = "null" ]; then
            warn "$name: present but sources.json has no sha256 to check against"
            printf '    computed sha256: %s\n' "$have"
            die "$name is unpinned — paste that sha256 into sources.json, then re-run"
        elif [ "$have" = "$want" ]; then
            ok "$name: already downloaded and verified"
            return 0
        else
            warn "$name: sha256 mismatch on existing file — re-downloading"
            dim "want $want"
            dim "have $have"
            rm -f "$dest"
        fi
    fi

    info "$name: downloading"
    dim "$url"
    # -f fail on HTTP errors, -L follow redirects, -C - resume, write to .part first.
    curl -fL --retry 3 -o "$dest.part" "$url" || die "$name: download failed ($url)"
    mv -f "$dest.part" "$dest"

    have="$(sha256_of "$dest")"
    if [ "$want" = "null" ]; then
        printf '    computed sha256: %s\n' "$have"
        die "$name is unpinned — paste that sha256 into sources.json, then re-run"
    fi
    [ "$have" = "$want" ] || { dim "want $want"; dim "have $have"; die "$name: sha256 verification FAILED"; }
    ok "$name: downloaded and verified"
}

# ---- toolchain -------------------------------------------------------------
step "Cross toolchain"
if [ -x "$MLX_CROSS/bin/${CROSS}gcc" ]; then
    ok "toolchain already present at $MLX_CROSS"
else
    tc_url="$(jq -r '.toolchain.url' "$MANIFEST")"
    tc_arc="$(jq -r '.toolchain.archive' "$MANIFEST")"
    tc_sha="$(jq -r '.toolchain.sha256' "$MANIFEST")"
    tc_dst="$(jq -r '.toolchain.extract_to' "$MANIFEST")"
    download_verify "$tc_url" "$MLX_SRC/$tc_arc" "$tc_sha" "toolchain($tc_arc)"
    info "extracting toolchain into $MLX_ROOT/$tc_dst"
    tar -xf "$MLX_SRC/$tc_arc" -C "$MLX_ROOT/$tc_dst"
    [ -x "$MLX_CROSS/bin/${CROSS}gcc" ] || die "toolchain extracted but ${CROSS}gcc not found — check extract_to"
    ok "toolchain ready"
fi

# ---- sources ---------------------------------------------------------------
# Iterate each entry as a compact JSON object (handles spaces/quotes safely).
jq -c '.sources[]' "$MANIFEST" | while read -r entry; do
    name="$(jq -r '.name'    <<<"$entry")"
    type="$(jq -r '.type'    <<<"$entry")"
    ver="$(jq -r '.version'  <<<"$entry")"
    url="$(jq -r '.url'      <<<"$entry")"
    step "$name $ver"
    case "$type" in
        tarball)
            arc="$(jq -r '.archive' <<<"$entry")"
            sha="$(jq -r '.sha256'  <<<"$entry")"
            download_verify "$url" "$MLX_SRC/$arc" "$sha" "$name"
            ;;
        git)
            ref="$(jq -r '.ref'  <<<"$entry")"
            dst="$(jq -r '.dest' <<<"$entry")"
            if [ -d "$MLX_SRC/$dst/.git" ]; then
                ok "$name: already cloned at $MLX_SRC/$dst"
            else
                info "$name: cloning $ref (shallow)"
                git clone --depth 1 --branch "$ref" "$url" "$MLX_SRC/$dst" \
                    || die "$name: git clone failed"
                ok "$name: cloned at $ref"
            fi
            ;;
        *)
            die "$name: unknown source type '$type' in sources.json"
            ;;
    esac
done

step "Done"
ok "all sources present in $MLX_SRC"
info "next: follow docs/BUILD.md from Part 1, or read docs/MANIFESTO.md for the design"

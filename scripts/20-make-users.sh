#!/usr/bin/env bash
# scripts/20-make-users.sh — build /etc/passwd, /etc/group and /etc/shadow for the
# target, interactively. Starts with root, then asks whether you want more users.
#
#   source scripts/env.sh
#   ./scripts/20-make-users.sh              # write into $ALX_ROOTFS/etc
#   ./scripts/20-make-users.sh --out DIR    # write into DIR instead
#   ./scripts/20-make-users.sh --print      # print to stdout, write nothing
#
# This exists because of one line in Part 14 of the build guide: /etc/shadow wants a
# crypt(3) sha-512 string, and running mkpasswd by hand for every account — then getting
# the uid, the gid, the group file and the 600 on shadow right — is tedious enough that
# people skip it and ship a blank root password. Passwords are read with echo off, never
# written to the shell history, and never printed back.
#
# This repo deliberately ships no passwd/group/shadow. Committing them means committing
# a password hash, and then every machine built from the repo has the same root password,
# published in a public git log. Run this instead. .gitignore keeps the generated files
# out of git if you write them into rootfs-overlay/etc.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/env.sh"
. "$HERE/lib.sh"

OUTDIR="$ALX_ROOTFS/etc"
PRINT_ONLY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --out)   OUTDIR="${2:-}"; [ -n "$OUTDIR" ] || die "--out needs a directory"; shift 2 ;;
        --print) PRINT_ONLY=1; shift ;;
        -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) die "unknown argument: $1  (try --help)" ;;
    esac
done

# ---- hashing ---------------------------------------------------------------
# mkpasswd (Debian/Ubuntu: the 'whois' package) or openssl, whichever is there.
# Both generate their own random salt and print a $6$salt$hash string.
if command -v mkpasswd >/dev/null 2>&1; then
    HASH_TOOL=mkpasswd
elif command -v openssl >/dev/null 2>&1; then
    HASH_TOOL=openssl
else
    die "need mkpasswd (apt install whois) or openssl to hash passwords"
fi

hash_password() {                       # hash_password PLAINTEXT -> $6$... on stdout
    case "$HASH_TOOL" in
        mkpasswd) printf '%s' "$1" | mkpasswd -m sha-512 -s ;;
        openssl)  printf '%s' "$1" | openssl passwd -6 -stdin ;;
    esac
}

# ---- prompts ---------------------------------------------------------------
# ask VARNAME "question" "default" — plain text, Enter keeps the default.
ask() {
    local __var="$1" __q="$2" __def="${3:-}" __in=""
    if [ -n "$__def" ]; then
        printf '    %s [%s]: ' "$__q" "$__def"
    else
        printf '    %s: ' "$__q"
    fi
    IFS= read -r __in || die "input closed — nothing was written"
    [ -n "$__in" ] || __in="$__def"
    eval "$__var=\$__in"
}

# ask_password VARNAME "who" — twice, echo off, must match and be non-empty.
ask_password() {
    local __var="$1" __who="$2" __p1 __p2
    while :; do
        printf '    password for %s: ' "$__who"
        IFS= read -rs __p1 || die "input closed — nothing was written"; printf '\n'
        printf '    again: '
        IFS= read -rs __p2 || die "input closed — nothing was written"; printf '\n'
        if [ -z "$__p1" ]; then
            warn "empty password. A system with no root password is not a feature."
        elif [ "$__p1" != "$__p2" ]; then
            warn "they don't match. Again."
        else
            eval "$__var=\$__p1"
            return 0
        fi
    done
}

yesno() {                               # yesno "question" -> 0 for yes, 1 for no
    local __in=""
    printf '    %s [y/N]: ' "$1"
    IFS= read -r __in || return 1
    case "$__in" in [yY]|[yY][eE][sS]) return 0 ;; *) return 1 ;; esac
}

valid_name() {                          # the portable subset: lowercase, starts with a letter
    printf '%s' "$1" | grep -Eq '^[a-z_][a-z0-9_-]{0,31}$'
}

# ---- collect ---------------------------------------------------------------
# Parallel arrays, one entry per account, root always at index 0.
names=() uids=() gids=() gecos=() homes=() shells=() hashes=()

step "root"
dim "uid 0. This is the password you'll use for 'su' and for the root login."
ask root_shell "login shell" "/bin/bash"
ask_password root_pw "root"
names+=("root"); uids+=(0); gids+=(0); gecos+=("root")
homes+=("/root"); shells+=("$root_shell"); hashes+=("$(hash_password "$root_pw")")
unset root_pw
ok "root hashed"

next_uid=1000
while yesno "Add another user?"; do
    step "new user"
    uname=""
    while :; do
        ask uname "username" ""
        if [ -z "$uname" ]; then
            warn "needs a name"
        elif ! valid_name "$uname"; then
            warn "use lowercase letters, digits, '_' and '-', starting with a letter"
        elif printf '%s\n' "${names[@]}" | grep -Fxq "$uname"; then
            warn "'$uname' is already in the list"
        else
            break
        fi
    done

    uid=""
    while :; do
        ask uid "uid" "$next_uid"
        if ! printf '%s' "$uid" | grep -Eq '^[0-9]+$'; then
            warn "uid must be a number"
        elif printf '%s\n' "${uids[@]}" | grep -Fxq "$uid"; then
            warn "uid $uid is taken"
        else
            break
        fi
    done

    ask ugecos "description (GECOS), optional" "$uname"
    ask uhome  "home directory" "/home/$uname"
    ask ushell "login shell" "/bin/bash"
    ask_password upw "$uname"

    names+=("$uname"); uids+=("$uid"); gids+=("$uid"); gecos+=("$ugecos")
    homes+=("$uhome"); shells+=("$ushell"); hashes+=("$(hash_password "$upw")")
    unset upw
    ok "$uname hashed (uid $uid)"
    next_uid=$((uid + 1))
done

# ---- render ----------------------------------------------------------------
# Field 3 of shadow is "last change", in days since the epoch. Date-of-build is
# honest; 0 would mean 1 Jan 1970 and some tools read that as "must change now".
days="$(( $(date -u +%s) / 86400 ))"

passwd_txt="" group_txt="" shadow_txt=""
for i in "${!names[@]}"; do
    passwd_txt+="${names[$i]}:x:${uids[$i]}:${gids[$i]}:${gecos[$i]}:${homes[$i]}:${shells[$i]}"$'\n'
    group_txt+="${names[$i]}:x:${gids[$i]}:"$'\n'
    shadow_txt+="${names[$i]}:${hashes[$i]}:${days}:0:99999:7:::"$'\n'
done

if [ "$PRINT_ONLY" = 1 ]; then
    step "/etc/passwd"; printf '%s' "$passwd_txt"
    step "/etc/group";  printf '%s' "$group_txt"
    step "/etc/shadow"; printf '%s' "$shadow_txt"
    exit 0
fi

step "Writing to $OUTDIR"
mkdir -p "$OUTDIR"
for f in passwd group shadow; do
    if [ -e "$OUTDIR/$f" ]; then
        yesno "$OUTDIR/$f exists. Overwrite?" || die "stopped. Nothing was written."
    fi
done

printf '%s' "$passwd_txt" > "$OUTDIR/passwd"
printf '%s' "$group_txt"  > "$OUTDIR/group"
# umask first: shadow must never be world-readable, not even for the instant
# between creating it and chmod'ing it.
( umask 077; printf '%s' "$shadow_txt" > "$OUTDIR/shadow" )
chmod 644 "$OUTDIR/passwd" "$OUTDIR/group"
chmod 600 "$OUTDIR/shadow"
ok "passwd, group (644) and shadow (600) written"

# ---- what's left for you ---------------------------------------------------
step "Still yours to do"
info "Home directories don't exist yet. In the rootfs:"
for i in "${!names[@]}"; do
    [ "${homes[$i]}" = "/root" ] && continue
    dim "mkdir -p \$ALX_ROOTFS${homes[$i]}   # owner ${uids[$i]}:${gids[$i]}, see Part 15"
done
dim "Part 15 packs the cpio under fakeroot: chown root:root everything, then chown"
dim "each uid:gid back onto its home, or logins land in a directory they can't write."
info "Check it before you boot:"
dim "awk -F: '{print \$1, \$3, \$6, \$7}' $OUTDIR/passwd"
dim "cut -d: -f1,2 $OUTDIR/shadow | sed 's/\\(\\\$6\\\$[^\$]*\\).*/\\1.../'"

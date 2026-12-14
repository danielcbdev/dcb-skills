#!/bin/sh
# policy-write.sh OUT < answers
#
# Writes the canonical policy file (spec 04) from the interview answers on stdin and never
# leaves a half-written or unvalidated policy behind.
#
# Answers: one "key = value" per line (spaces/TABs around the first "=" are tolerated; blank
# lines and lines starting with "#" are ignored). "generator" and "version" in the input are
# ignored: this script sets them. Unknown keys, CR/NUL/control bytes (TAB excepted) are rejected
# ("answers:<line>: ..."), as is any policy that fails dcb_policy_validate (line numbers then
# refer to the canonical file, printed as "policy.conf:<line>: ...").
#
# Output: header comment, then keys in canonical order. forbid_command = fixed base (plus the
# per-branch push rules of every protected branch) minus allow_missing_base, then the user's
# extras; secret_path likewise. List values keep input order, exact duplicates dropped.
#
# Empty answers ("verify =") for the optional keys verify, production, forbid_rule and
# allow_missing_base are dropped; an empty answer for any other key still fails validation.
# A UTF-8 BOM at the start of the answers is rejected ("answers:1: UTF-8 BOM; remove it").
#
# OUT must be a staging path (for example under dcb_tmpdir), never the repository's
# docs/ai/policy.conf directly: only OUT itself is checked for being a symlink, so a symlinked
# parent directory is followed. The per-component symlink check belongs to the apply step.
#
# Safety: the canonical file is built and validated in a private temp directory created beside
# OUT (same filesystem, so the final mv is a rename), then moved onto OUT. The temp directory is
# removed on every exit path. OUT must not be a symlink or a directory, and its parent directory
# must exist. On any error OUT is left untouched. Success prints nothing.
#
# Exit: 0 written, 1 refused or invalid.
# PATH: the prologue below uses shell builtins only, so no external command runs before
# lib/common.sh sanitizes PATH (dcb_safe_path); never add one before the source line.
set -eu

case $0 in
  */*) _d=${0%/*} ;;
  *) _d=. ;;
esac
# A relative directory gets "./" so cd never consults CDPATH (which would also print the path).
case $_d in
  /*) ;;
  *) _d=./$_d ;;
esac
script_dir=$(cd -- "$_d" && pwd -P)
DCB_LIB="$script_dir/lib"
export DCB_LIB
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"

if [ "$#" -ne 1 ] || [ -z "$1" ]; then
  dcb_log error "usage: policy-write.sh OUT < answers"
  exit 1
fi
out="$1"
# A relative path always gets "./": a leading "-" must never reach mktemp, mv or rm as an
# option, and "name=value" must never be taken for an awk assignment operand.
case "$out" in
  /*) ;;
  *) out="./$out" ;;
esac

if [ -L "$out" ]; then
  dcb_die "refusing to write through a symlink: $out"
fi
if [ -d "$out" ]; then
  dcb_die "refusing to overwrite a directory: $out"
fi
case $out in
  */*) outdir=${out%/*} ;;
  *) outdir=. ;;
esac
if [ -z "$outdir" ]; then outdir=/; fi
if [ ! -d "$outdir" ]; then
  dcb_die "directory does not exist: $outdir"
fi

version_file="$script_dir/../VERSION"
if [ ! -f "$version_file" ]; then
  dcb_die "cannot read VERSION"
fi
version=$(LC_ALL=C tr -d ' \t\r\n' < "$version_file")

tmp=""
cleanup() {
  if [ -n "$tmp" ]; then
    rm -rf -- "$tmp"
  fi
}
# Every failure exits exactly 1 (also unexpected failures under set -e); the temp dir is always
# removed.
on_exit() {
  _rc=$?
  cleanup
  if [ "$_rc" -ne 0 ]; then
    exit 1
  fi
}
trap on_exit EXIT
trap 'exit 1' HUP INT TERM
tmp=$(mktemp -d "$outdir/.dcb-policy.XXXXXX") || dcb_die "cannot create a temporary directory in $outdir"

cat > "$tmp/answers"

# Control bytes: CR and NUL are mapped to \001 first so awk never sees either (it may read in
# text mode or truncate at NUL); then any control byte except TAB is an error.
bad=$(LC_ALL=C tr '\000\015' '\001\001' < "$tmp/answers" | LC_ALL=C awk '
  BEGIN { re_ctrl = "[\001-\010\013-\037\177]"; bom = "\357\273\277" }
  NR == 1 && substr($0, 1, 3) == bom { print "answers:1: UTF-8 BOM; remove it" }
  $0 ~ re_ctrl { print "answers:" NR ": control character" }
')
if [ -n "$bad" ]; then
  printf '%s\n' "$bad" >&2
  exit 1
fi

# Normalize: "E|msg" records for errors, "N|key = value" for kept answers.
LC_ALL=C awk -v scalars="$DCB_POLICY_SCALARS" -v lists="$DCB_POLICY_LISTS" '
  BEGIN {
    q = "\047"
    n = split(scalars, a, " ")
    for (i = 1; i <= n; i++) kind[a[i]] = "s"
    n = split(lists, a, " ")
    for (i = 1; i <= n; i++) kind[a[i]] = "l"
  }
  {
    line = $0
    gsub("\011", " ", line)
    sub(/^ +/, "", line)
    if (line == "" || substr(line, 1, 1) == "#") next
    i = index(line, "=")
    if (i == 0) { print "E|answers:" NR ": expected " q "key = value" q; next }
    k = substr(line, 1, i - 1)
    sub(/ +$/, "", k)
    v = substr(line, i + 1)
    sub(/^ +/, "", v)
    sub(/ +$/, "", v)
    if (k == "generator" || k == "version") next
    if (!(k in kind)) { print "E|answers:" NR ": unknown key " q k q; next }
    if (k == "verify" || k == "forbid_command" || k == "allow_missing_base") gsub(/ +/, " ", v)
    if (v == "" && (k == "verify" || k == "production" || k == "forbid_rule" || k == "allow_missing_base")) next
    if (kind[k] == "l") {
      if ((k SUBSEP v) in seen) next
      seen[k SUBSEP v] = 1
    }
    if (v == "") print "N|" k " ="
    else print "N|" k " = " v
  }
' < "$tmp/answers" > "$tmp/phase1"

sed -n 's/^E|//p' "$tmp/phase1" > "$tmp/errors"
if [ -s "$tmp/errors" ]; then
  cat "$tmp/errors" >&2
  exit 1
fi
sed -n 's/^N|//p' "$tmp/phase1" > "$tmp/norm"

# Fixed base: forbid_command depends on the protected branches (input order).
branches=$(dcb_policy_list "$tmp/norm" protected_branch)
set --
while IFS= read -r b; do
  if [ -n "$b" ]; then
    set -- "$@" "$b"
  fi
done <<EOF
$branches
EOF
dcb_policy_base_commands "$@" > "$tmp/base-cmd"
dcb_policy_base_secrets > "$tmp/base-sec"

printf '%s\n' "# dcb-ai-setup policy · agents' configs are generated from this file" > "$tmp/policy.conf"

DCB_PW_ORDER="language owner team mode verify integration_branch protected_branch production forbid_command forbid_rule secret_path allow_missing_base git_hooks agent" \
  DCB_PW_GEN="dcb-ai-setup@$version" \
  DCB_PW_BASE_CMD="$tmp/base-cmd" \
  DCB_PW_BASE_SEC="$tmp/base-sec" \
  LC_ALL=C awk '
  function emit(k, v) {
    if (v == "") print k " ="
    else print k " = " v
  }
  function load(file, arr,   n, l) {
    n = 0
    while ((getline l < file) > 0) {
      gsub(/ +/, " ", l)
      if (l != "") arr[++n] = l
    }
    close(file)
    return n
  }
  function merge(file, k,   base, nb, i, v, done) {
    nb = load(file, base)
    for (i = 1; i <= nb; i++) {
      v = base[i]
      if ((v in alw) || (v in done)) continue
      done[v] = 1
      emit(k, v)
    }
    for (i = 1; i <= cnt[k]; i++) {
      v = val[k, i]
      if (v in done) continue
      done[v] = 1
      emit(k, v)
    }
  }
  {
    i = index($0, "=")
    k = substr($0, 1, i - 1)
    sub(/ +$/, "", k)
    v = substr($0, i + 1)
    sub(/^ +/, "", v)
    sub(/ +$/, "", v)
    cnt[k]++
    val[k, cnt[k]] = v
  }
  END {
    for (i = 1; i <= cnt["allow_missing_base"]; i++) alw[val["allow_missing_base", i]] = 1
    print "generator = " ENVIRON["DCB_PW_GEN"]
    print "version = 1"
    nk = split(ENVIRON["DCB_PW_ORDER"], ks, " ")
    for (j = 1; j <= nk; j++) {
      k = ks[j]
      if (k == "forbid_command") merge(ENVIRON["DCB_PW_BASE_CMD"], k)
      else if (k == "secret_path") merge(ENVIRON["DCB_PW_BASE_SEC"], k)
      else for (i = 1; i <= cnt[k]; i++) emit(k, val[k, i])
    }
  }
' < "$tmp/norm" >> "$tmp/policy.conf"

if ! dcb_policy_validate "$tmp/policy.conf"; then
  exit 1
fi

# stdin may have blocked for a long time: OUT could have become a symlink or directory since the
# early checks.
if [ -L "$out" ]; then
  dcb_die "refusing to write through a symlink: $out"
fi
if [ -d "$out" ]; then
  dcb_die "refusing to overwrite a directory: $out"
fi
mv -f -- "$tmp/policy.conf" "$out"

#!/bin/sh
# gen-githooks.sh POLICY OUTDIR [--hooks-manager NAME]
#
# Generates the protective git hooks (spec 05, Git hooks) below OUTDIR/.githooks/:
#   pre-commit, pre-push,
#   pre-merge-commit              copies of templates/common/githooks/ (static, no policy value),
#                                 mode 0755
#   dcb-protected-branches        the protected_branch values, one per line, mode 0644
#   dcb-secret-paths              the secret_path values, one per line, mode 0644
#   dcb-secret-exceptions         the default read exceptions (data/secret-read-exceptions.txt),
#                                 one per line, minus every exception an explicit secret_path
#                                 names (equal to it or ending in "/<exception>"), mode 0644
# The hooks read the data files at run time; activation (git config core.hooksPath .githooks) is
# handled by apply.sh after the generated hooks are in place.
#
# Behavior:
#   - the policy is copied once and validated first; an invalid policy exits 1 and writes nothing;
#   - git_hooks = no: prints "skip githooks disabled", writes nothing, exit 0;
#   - --hooks-manager NAME with NAME other than "none" (a hook manager such as husky already runs
#     the project's hooks): prints "skip githooks <NAME>", writes nothing, exit 0. NAME must be
#     made of [a-z0-9-] only, otherwise it is an error (exit 1, nothing written);
#   - OUTDIR must be an existing directory and not a symlink, and no output path may have a
#     symlinked component or be a non-regular file (lib/gen.sh); all six targets are checked
#     before the first one is written;
#   - each file is written by lib/gen.sh dcb_gen_write (temporary file, mv, mode, cleanup), the
#     data files first (a hook never runs without its data), then pre-commit, pre-push and pre-merge-commit;
#   - on success prints "wrote .githooks/<name>" for each file.
# Output: LF only, trailing newline, deterministic.
#
# The script runs only shell builtins before sourcing lib/common.sh, which sanitizes PATH.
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
# shellcheck source=lib/gen.sh
# shellcheck disable=SC1091
. "$DCB_LIB/gen.sh"

LC_ALL=C
export LC_ALL

usage='gen-githooks: usage: gen-githooks.sh POLICY OUTDIR [--hooks-manager NAME]'
manager=""
case $# in
  2) ;;
  4)
    if [ "$3" != "--hooks-manager" ]; then dcb_die "$usage"; fi
    manager=$4
    # NAME is printed in a message and compared; only [a-z0-9-] is accepted, and not empty.
    case $manager in
      "" | *[!a-z0-9-]*) dcb_die "gen-githooks: invalid --hooks-manager name" ;;
    esac
    ;;
  *) dcb_die "$usage" ;;
esac
policy=$1
outdir=$2

tmp=$(dcb_tmpdir) || exit 1
case $tmp in
  /*) ;;
  *) tmp=$PWD/$tmp ;;
esac
trap 'rm -rf "$tmp"; dcb_gen_cleanup' EXIT
trap 'exit 1' HUP INT TERM

# The policy is copied once; the copy is what gets validated and read (no TOCTOU).
{ cat < "$policy" > "$tmp/policy.conf"; } 2> /dev/null || dcb_die "gen-githooks: cannot read policy"
pc="$tmp/policy.conf"
dcb_policy_validate "$pc" || dcb_die "gen-githooks: invalid policy"

if [ "$(dcb_policy_get "$pc" git_hooks)" != yes ]; then
  printf 'skip githooks disabled\n'
  exit 0
fi
if [ -n "$manager" ] && [ "$manager" != none ]; then
  printf 'skip githooks %s\n' "$manager"
  exit 0
fi

tpl="$script_dir/../templates/common/githooks"
for _h in pre-commit pre-push pre-merge-commit; do
  { cat < "$tpl/$_h" > "$tmp/$_h"; } 2> /dev/null || dcb_die "gen-githooks: cannot read templates/common/githooks/$_h"
done

# All targets are checked before anything is written.
for _f in dcb-protected-branches dcb-secret-paths dcb-secret-exceptions pre-commit pre-push pre-merge-commit; do
  dcb_gen_check "$outdir" ".githooks/$_f" || exit 1
done

dcb_policy_list "$pc" protected_branch > "$tmp/branches" || exit 1
dcb_policy_list "$pc" secret_path > "$tmp/secrets" || exit 1
{ dcb_policy_read_exceptions > "$tmp/exceptions"; } 2> /dev/null || dcb_die "gen-githooks: cannot read data/secret-read-exceptions.txt"

# Exceptions, minus those an explicit secret_path names (equal to it or ending in "/<exception>"):
# an explicit secret beats a default exception (same rule as .cursorignore, spec 06).
awk '
  FNR == NR { if (NF) sec[++ns] = $0; next }
  NF && !seen[$0]++ {
    skip = 0
    for (i = 1; i <= ns; i++) {
      s = sec[i]
      if (s == $0) skip = 1
      else {
        sfx = "/" $0
        if (length(s) > length(sfx) && substr(s, length(s) - length(sfx) + 1) == sfx) skip = 1
      }
    }
    if (!skip) print $0
  }' "$tmp/secrets" "$tmp/exceptions" > "$tmp/exceptions.out" || exit 1

dcb_gen_write "$outdir" .githooks/dcb-protected-branches 0644 < "$tmp/branches" || exit 1
printf 'wrote .githooks/dcb-protected-branches\n'
dcb_gen_write "$outdir" .githooks/dcb-secret-paths 0644 < "$tmp/secrets" || exit 1
printf 'wrote .githooks/dcb-secret-paths\n'
dcb_gen_write "$outdir" .githooks/dcb-secret-exceptions 0644 < "$tmp/exceptions.out" || exit 1
printf 'wrote .githooks/dcb-secret-exceptions\n'
dcb_gen_write "$outdir" .githooks/pre-commit 0755 < "$tmp/pre-commit" || exit 1
printf 'wrote .githooks/pre-commit\n'
dcb_gen_write "$outdir" .githooks/pre-push 0755 < "$tmp/pre-push" || exit 1
printf 'wrote .githooks/pre-push\n'
dcb_gen_write "$outdir" .githooks/pre-merge-commit 0755 < "$tmp/pre-merge-commit" || exit 1
printf 'wrote .githooks/pre-merge-commit\n'

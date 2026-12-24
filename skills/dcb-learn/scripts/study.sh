#!/bin/sh
# Create or restart the private study folder .dcb-learn/, which ignores itself in Git.
# Usage: study.sh ROOT init|restart
#   init     create the folder and its .gitignore; "study=ready" when it is already there
#   restart  keep summary.md as summary-previous.md (one generation) and remove progress.md;
#            the diagram stays
# Output: study=created|ready|restarted|refused, then path=, previous= or reason=.
# Exit: 0 done; 1 error; 2 usage; 5 refused, with nothing changed.
set -eu

case $0 in */*) script_dir=${0%/*} ;; *) script_dir=. ;; esac
DCB_LIB=$(CDPATH='' cd -- "$script_dir/lib" && pwd -P) || exit 1
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/git-ops.sh
# shellcheck disable=SC1091
. "$DCB_LIB/git-ops.sh"
# shellcheck source=lib/learn.sh
# shellcheck disable=SC1091
. "$DCB_LIB/learn.sh"

[ "$#" -eq 2 ] || dcb_die 'study: usage: study.sh ROOT init|restart' 2
action=$2
case $action in init | restart) ;; *) dcb_die 'study: usage: study.sh ROOT init|restart' 2 ;; esac
dcb_learn_open "$1" study
dir=$DCB_GIT_ROOT/.dcb-learn

# refuse REASON: report and stop. Nothing has been written before any call.
refuse() {
  dcb_kv study refused
  dcb_kv reason "$1"
  exit 5
}

state=$(dcb_learn_study_state) || dcb_die 'study: cannot read the study folder'
case $state in unusable*) refuse "${state#* }" ;; esac

if [ "$action" = init ]; then
  if [ "$state" = present ]; then
    dcb_kv study ready
  else
    # mkdir does not follow a symlink at the last component and fails if something appeared.
    [ -d "$dir" ] || mkdir -- "$dir" || dcb_die 'study: cannot create .dcb-learn'
    printf '*\n' > "$dir/.gitignore" || dcb_die 'study: cannot write .dcb-learn/.gitignore'
    state=$(dcb_learn_study_state) || dcb_die 'study: cannot read the study folder'
    [ "$state" = present ] || dcb_die "study: the new folder is not usable: $state"
    dcb_kv study created
  fi
  dcb_kv path "$dir"
  exit 0
fi

[ "$state" = present ] || refuse absent
previous=no
if [ -f "$dir/summary.md" ]; then
  mv -f -- "$dir/summary.md" "$dir/summary-previous.md" || dcb_die 'study: cannot keep the previous summary'
  previous=yes
fi
rm -f -- "$dir/progress.md" || dcb_die 'study: cannot remove progress.md'
dcb_kv study restarted
dcb_kv previous "$previous"

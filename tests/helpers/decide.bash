# Helper for the dcb-decide tests. Loaded with: load ../helpers/decide (after load ../helpers/common
# and load ../helpers/resume). Bash only (bats). Avoid bash-4-only features: macOS may run bats
# under bash 3.2.

DECIDE_DIR="$DCB_REPO_ROOT/skills/dcb-decide"
export DECIDE_DIR

# decide_repo [en|pt-BR]: resume_repo plus committed decision and question folders.
decide_repo() {
  local lang="${1:-en}" tdir
  resume_repo "$lang" || return 1
  tdir="$DCB_REPO_ROOT/skills/dcb-ai-setup/templates/$lang"
  mkdir -p "$REPO/docs/ai/decisions" "$REPO/docs/ai/questions" || return 1
  cp "$tdir/decisions-README.md.tmpl" "$REPO/docs/ai/decisions/README.md" || return 1
  cp "$tdir/decisions-template.md.tmpl" "$REPO/docs/ai/decisions/_template.md" || return 1
  cp "$tdir/questions-README.md.tmpl" "$REPO/docs/ai/questions/README.md" || return 1
  cp "$tdir/questions-template.md.tmpl" "$REPO/docs/ai/questions/_template.md" || return 1
  resume_git add -A || return 1
  resume_git commit -q -m "docs: add decision and question folders" || return 1
}

# decide_unit BRANCH [STATE]: create BRANCH with resume_unit and check it out.
decide_unit() {
  resume_unit "$1" "${2:-in-progress}" || return 1
  git -C "$REPO" checkout -q "$1" || return 1
}

# decide_write_decision NNNN TOPIC TITLE STATUS [DATE]: write a decision file in the working tree.
decide_write_decision() {
  local n="$1" topic="$2" title="$3" status="$4" date="${5:-2026-01-10}"
  cat > "$REPO/docs/ai/decisions/${n}-${topic}.md" << EOF
# D-${n}: ${title}
- ID: D-${n}
- Date: ${date}
- Decided by: Example Owner
- Status: ${status}

## Context
context
## Decision
decision
## Consequences
consequences
EOF
}

# decide_write_question NNNN TOPIC TITLE STATUS BLOCKS [DATE]: write a question file.
decide_write_question() {
  local n="$1" topic="$2" title="$3" status="$4" blocks="$5" date="${6:-2026-01-10}"
  cat > "$REPO/docs/ai/questions/${n}-${topic}.md" << EOF
# Q-${n}: ${title}
- ID: Q-${n}
- Date: ${date}
- Status: ${status}
- Blocks: ${blocks}

## Context
context
## Options
options
## Recommendation
recommendation
## Impact
impact
EOF
}

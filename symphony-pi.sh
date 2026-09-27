#!/bin/bash
# Symphony loop for TinySports using GitHub Issues + pi.
# Polls open issues, one workspace per issue, one pi run per issue.
# pi owns the whole implementation: branch, commits, PR.
# ponytail: sequential, one issue at a time; parallelize with xargs -P if throughput matters
set -euo pipefail

REPO="redreceipt/tinysports"
ROOT="${SYMPHONY_WORKSPACE_ROOT:-$HOME/code/symphony-workspaces/tinysports}"
LABELS="${SYMPHONY_LABELS:-}" # e.g. "bug"; empty = all open issues
mkdir -p "$ROOT"

issues() {
  if [ -n "$LABELS" ]; then
    gh issue list --repo "$REPO" --state open --label "$LABELS" --limit 50 --json number --jq '.[].number'
  elif [ $# -gt 0 ]; then
    echo "$1"
  else
    gh issue list --repo "$REPO" --state open --limit 50 --json number --jq '.[].number'
  fi
}

run_issue() {
  local n="$1" dir="$ROOT/GH-$n" title body prompt
  title="$(gh issue view "$n" --repo "$REPO" --json title --jq .title)"
  body="$(gh issue view "$n" --repo "$REPO" --json body --jq .body)"

  if [ ! -d "$dir/.git" ]; then
    git clone --depth 1 "git@github.com:$REPO.git" "$dir"
  fi

  prompt="$(cat "$dir/WORKFLOW.md" 2>/dev/null || cat WORKFLOW.md)"
  (cd "$dir" && pi -p "Issue GH-$n: $title

$body

---
$prompt") || echo "pi failed for GH-$n"
}

for n in $(issues "$@"); do run_issue "$n"; done

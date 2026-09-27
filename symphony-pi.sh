#!/bin/bash
# Symphony loop for TinySports using GitHub Issues + pi.
# The Elixir reference only speaks `codex app-server`, so this replaces
# the orchestrator with the same semantics: poll open issues, one
# workspace per issue, one pi run per issue, PR on success.
# ponytail: sequential, one issue at a time; parallelize with xargs -P if throughput matters
set -euo pipefail

REPO="redreceipt/tinysports"
ROOT="${SYMPHONY_WORKSPACE_ROOT:-$HOME/code/symphony-workspaces/tinysports}"
LABELS="${SYMPHONY_LABELS:-}" # e.g. "symphony,good first issue"; empty = all open issues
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
  local n="$1" dir="$ROOT/GH-$n" branch="symphony/GH-$n"
  local title body prompt
  title="$(gh issue view "$n" --repo "$REPO" --json title --jq .title)"
  body="$(gh issue view "$n" --repo "$REPO" --json body --jq .body)"

  if [ ! -d "$dir/.git" ]; then
    git clone --depth 1 "git@github.com:$REPO.git" "$dir"
  fi
  git -C "$dir" fetch origin main >/dev/null 2>&1 || true
  if git -C "$dir" show-ref --verify --quiet "refs/heads/$branch"; then
    git -C "$dir" checkout "$branch" >/dev/null
  else
    git -C "$dir" checkout -B "$branch" origin/main >/dev/null 2>&1 \
      || git -C "$dir" checkout -B "$branch" main >/dev/null
  fi

  prompt="$(cat "$dir/WORKFLOW.md" 2>/dev/null || cat WORKFLOW.md)"
  (cd "$dir" && pi -p "Issue GH-$n: $title

$body

---
$prompt") || { echo "pi failed for GH-$n"; return 1; }

  if git -C "$dir" diff --quiet && git -C "$dir" diff --cached --quiet; then
    echo "GH-$n: no changes, skipping PR"
    return 0
  fi
  git -C "$dir" add -A
  git -C "$dir" commit -m "GH-$n: $title" >/dev/null
  git -C "$dir" push -u origin "$branch"
  gh pr create --repo "$REPO" --head "$branch" --base main \
    --title "GH-$n: $title" --body "Fixes #$n.

## Proof
(paste runtime output here)" \
    || echo "PR for GH-$n may already exist"
}

for n in $(issues "$@"); do run_issue "$n"; done

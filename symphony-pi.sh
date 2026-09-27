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

triage() {
  # pi owns labeling: marks bugs, (un)blocks issues with a comment. One pass.
  (cd "$ROOT" && pi -p "Triage open issues in $REPO with gh. For each: add label \`bug\` if it reports broken behavior (remove it if clearly a feature request); add \`blocked\` with a comment naming the blocker if the issue states a dependency or wait; remove \`blocked\` with a comment when its reason is resolved. Always pass \`--repo $REPO\` to every gh command (this dir is not a git checkout). Use \`gh issue edit --add-label/--remove-label\` for labels and \`gh issue comment\` for comments. Do not write code, open PRs, or touch anything else.") || echo "triage failed, continuing"
}

cleanup() {
  # Drop workspaces whose issue is closed; keeps disk bounded across runs.
  for n in $(gh issue list --repo "$REPO" --state closed --limit 100 --json number --jq '.[].number'); do
    rm -rf "${ROOT:?}/GH-$n"
  done
}

# Open PRs, fetched once per run so re-runs skip issues already in flight.
prs_json="$(gh pr list --repo "$REPO" --state open --limit 50 --json number,title,body)"

has_open_pr() {
  echo "$prs_json" | jq -e --arg n "$1" '.[] | select((.title + " " + .body) | test("#" + $n + "([^0-9]|$)"))' >/dev/null 2>&1
}

issues() {
  if [ -n "$LABELS" ]; then
    gh issue list --repo "$REPO" --state open --label "$LABELS" --limit 50 --json number --jq '.[].number'
  elif [ $# -gt 0 ]; then
    echo "$1"
  else
    # Oldest first, bugs before the rest, `blocked`-labeled issues skipped.
    gh issue list --repo "$REPO" --state open --limit 50 --json number,labels,createdAt --jq '
      map(select((.labels | map(.name) | map(ascii_downcase) | index("blocked") | not)))
      | sort_by([(if (.labels | map(.name) | map(ascii_downcase) | index("bug")) then 0 else 1 end), .createdAt])
      | .[].number'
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

cleanup
triage

for n in $(issues "$@"); do
  if has_open_pr "$n"; then
    echo "GH-$n: open PR already exists, skipping"
  else
    run_issue "$n"
  fi
done

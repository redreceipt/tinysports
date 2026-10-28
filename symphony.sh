#!/bin/bash
# Symphony loop for TinySports using GitHub Issues + pi.
# Polls open issues, one workspace per issue, one pi run per issue.
# When the queue is empty, one QA pass files de-duplicated issues before sleeping.
# pi owns the whole implementation: branch, commits, PR; then services open PRs (CI + feedback).
# ponytail: sequential, one issue at a time; parallelize with xargs -P if throughput matters
# Usage: ./symphony.sh [--model <pattern>] [issue# ...]
#   --model, -m: pi model pattern (default: pi default; env SYMPHONY_MODEL)
#   -h, --help: print usage and exit
set -euo pipefail

MODEL="${SYMPHONY_MODEL:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    -m|--model) MODEL="$2"; shift 2;;
    --model=*) MODEL="${1#--model=}"; shift;;
    -h|--help) awk '/^#!/ {next} /^set -euo/ {exit} /^#/ {sub(/^# ?/, ""); print}' "$0"; exit 0;;
    --) shift; break;;
    --*) echo "unknown option: $1" >&2; exit 1;;
    *) break;;
  esac
done
run_pi() { if [ -n "$MODEL" ]; then pi --model "$MODEL" -p "$1"; else pi -p "$1"; fi; }

REPO="redreceipt/tinysports"
ROOT="${SYMPHONY_WORKSPACE_ROOT:-$HOME/code/symphony-workspaces/tinysports}"
LABELS="${SYMPHONY_LABELS:-}" # e.g. "bug"; empty = all open issues
mkdir -p "$ROOT"

triage() {
  # pi owns labeling: marks bugs, (un)blocks issues with a comment. One pass.
  (cd "$ROOT" && run_pi "Triage open issues in $REPO with gh. For each: add label \`bug\` if it reports broken behavior (remove it if clearly a feature request); add \`blocked\` with a comment naming the blocker if the issue states a dependency or wait; remove \`blocked\` with a comment when its reason is resolved. Use \`gh issue edit\`. Do not write code, open PRs, or touch anything else.") || echo "triage failed, continuing"
}

cleanup() {
  # Drop workspaces whose issue is closed; keeps disk bounded across runs.
  for n in $(gh issue list --repo "$REPO" --state closed --limit 100 --json number --jq '.[].number'); do
    rm -rf "${ROOT:?}/GH-$n"
  done
}

# Open PRs, refreshed each loop: skips issues already in flight, services symphony branches.
refresh_prs() {
  prs_json="$(gh pr list --repo "$REPO" --state open --limit 50 --json number,title,body,headRefName)"
}
prs_json=""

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
  local n="$1" title body prompt
  local dir="$ROOT/GH-$1"
  title="$(gh issue view "$n" --repo "$REPO" --json title --jq .title)"
  body="$(gh issue view "$n" --repo "$REPO" --json body --jq .body)"

  if [ ! -d "$dir/.git" ]; then
    gh repo clone "$REPO" "$dir" -- --depth 1
  fi

  prompt="$(cat "$dir/WORKFLOW.md" 2>/dev/null || cat WORKFLOW.md)"
  (cd "$dir" && run_pi "Issue GH-$n: $title

$body

---
$prompt") || echo "pi failed for GH-$n"
}

service_pr() {
  local pr="$1" branch="$2" n="$3" prompt
  local dir="$ROOT/GH-$3"
  if [ ! -d "$dir/.git" ]; then
    gh repo clone "$REPO" "$dir" -- --depth 1
  fi
  (cd "$dir" && git fetch origin "$branch" main 2>/dev/null && git checkout "$branch" 2>/dev/null && git pull --ff-only 2>/dev/null) || echo "checkout $branch failed, continuing"
  prompt="$(cat "$dir/WORKFLOW.md" 2>/dev/null || cat WORKFLOW.md)"
  (cd "$dir" && run_pi "Service open PR #$pr (branch $branch, issue GH-$n) in $REPO. Inspect with: gh pr view $pr --json mergeable,mergeStateStatus,checks,comments,reviews + gh pr checks $pr + gh api for unresolved review threads. Sync with main first: merge origin/main into the branch and resolve any conflicts narrowly (keep both intents, prefer main on unrelated hunks); if conflicts need human judgment, push what resolves cleanly and comment on the PR what remains. Then fix failing CI checks and address actionable review/PR feedback narrowly; ignore Vercel preview comments and stale/invalid threads. Validate per repo rules (npm test/lint, xcodebuild when available), refresh proof in ## Proof, push to the same branch. Do not merge the PR into main, do not open a new PR, do not touch other checkouts. If already green, in sync with main, with no actionable feedback, do nothing.
---
$prompt") || echo "pi failed for PR #$pr"
}

service_prs() {
  # Fix CI + feedback on symphony PRs first, so the issue loop below only creates new work.
  # ponytail: services every symphony PR each run; pre-filter on checks/feedback if pi cost matters
  local pr branch n
  for pr in $(echo "$prs_json" | jq -r '.[] | select(.headRefName | startswith("symphony/")) | .number'); do
    branch="$(echo "$prs_json" | jq -r --argjson p "$pr" '.[] | select(.number == $p) | .headRefName')"
    n="$(echo "$branch" | sed -n 's/.*GH-\([0-9][0-9]*\).*/\1/pI' | head -1)"
    if [ -z "$n" ]; then echo "PR #$pr: no issue number in $branch, skipping"; continue; fi
    service_pr "$pr" "$branch" "$n"
  done
}

qa_pass() {
  # Empty queue: QA the working tree and log genuinely new issues (deduped against open ones).
  local dir="$ROOT/QA" prompt
  if [ ! -d "$dir/.git" ]; then
    gh repo clone "$REPO" "$dir" -- --depth 1
  fi
  (cd "$dir" && git pull --ff-only 2>/dev/null) || true
  prompt="$(cat "$dir/WORKFLOW.md" 2>/dev/null || cat WORKFLOW.md)"
  (cd "$dir" && run_pi "QA pass in $REPO: no open actionable issues, so hunt for new ones. Exercise the watch app (TinySportsWatchApp/) and API (api/) end to end; first run \`gh issue list --repo $REPO --state open --limit 50\` and open each candidate to check for duplicates. File only real, reproducible bugs/gaps with \`gh issue create\` (repro steps, expected vs actual); skip anything already reported. Do not write code, branch, or open PRs.
---
$prompt") || echo "qa pass failed"
}

SLEEP="${SYMPHONY_SLEEP:-300}"

while true; do
  cleanup
  triage
  refresh_prs
  service_prs

  next=""
  for n in $(issues "$@"); do
    if has_open_pr "$n"; then
      echo "GH-$n: open PR already exists, skipping"
    else
      next="$n"
      break
    fi
  done

  if [ -n "$next" ]; then
    run_issue "$next"
  else
    echo "no actionable issues, running QA pass"
    qa_pass
    echo "qa pass done, sleeping ${SLEEP}s"
    sleep "$SLEEP"
  fi
done

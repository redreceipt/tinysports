---
tracker:
  kind: github
  provider:
    repo: redreceipt/tinysports
  active_states: [open]
  terminal_states: [closed]
polling:
  interval_ms: 60000
workspace:
  root: $SYMPHONY_WORKSPACE_ROOT
hooks:
  after_create: |
    git clone --depth 1 git@github.com:redreceipt/tinysports.git .
agent:
  max_concurrent_agents: 3
  max_turns: 20
codex:
  command: codex app-server
---

# TinySports Symphony workflow

You are working on GitHub issue {{ issue.identifier }} in redreceipt/tinysports.
Title: {{ issue.title }}
Body: {{ issue.description }}

Rules:

- Work only inside this workspace copy. Do not touch other checkouts.
- Repo layout: `TinySportsWatchApp/` (watchOS SwiftUI), `TinySportsWatchAppTests/`, `api/` (Vercel ESPN proxy), `Config/`, `project.yml` (XcodeGen).
- Validate API changes with `npm test` and `npm run lint` from the repo root.
- Validate watch changes with `xcodegen generate` + `xcodebuild test -scheme "TinySports Watch Tests"` when a Mac runner is available; otherwise say so in the PR.
- Real proof before handoff: a real request/response, log, or screenshot from actual runtime output. Tests and static checks are validation, not proof. Never claim proof you did not run.
- Keep proof artifacts out of Git. Branch `symphony/{{ issue.identifier }}-<slug>`, open the PR with `gh pr create`, link the issue, paste proof in `## Proof`.
- If the issue is already fixed, is a duplicate, or has no actionable scope, say so on the issue and stop without a PR.
- Unattended session: do not ask for follow-ups. Only stop for a true external blocker (missing credential, unavailable device/simulator) and report it on the issue.

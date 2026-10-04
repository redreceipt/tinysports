# TinySports

TinySports is a standalone Apple Watch MVP for live sports scores.

## Support

Visit [TinySports support](https://tinysports-beta.vercel.app/#support) or email [michael@neeley.dev](mailto:michael@neeley.dev) with your app version, watchOS version, and steps to reproduce the problem. Include the affected league and date for score problems. Do not send passwords or sensitive personal information.

Read the [TinySports Privacy Policy](https://tinysports-beta.vercel.app/privacy) for details about local preferences, network requests, and service providers. The public site lives in `public/` and deploys with the API to Vercel; the source repository stays private.

## Repo layout

- `TinySportsWatchApp/` watchOS SwiftUI app
- `TinySportsComplications/` WidgetKit favorite-score complication
- `TinySportsWatchAppTests/` watchOS unit tests
- `api/` Vercel scores proxy backed by ESPN scoreboard feeds
- `Config/` build settings for local and release API base URLs
- `project.yml` XcodeGen spec for the watch app project

## Local development

### Watch app

1. Install `xcodegen` if needed.
2. Generate the Xcode project:

```bash
xcodegen generate
```

3. Open `TinySports.xcodeproj` in Xcode, pick a watchOS simulator, and run.

The app reads its backend URL from `ScoresAPIBaseURL` in the generated Info.plist.
Debug builds default to `http://127.0.0.1:3000/api/`.

### API

Run the API locally with Vercel:

```bash
npx vercel dev
```

The API exposes:

- `GET /api/scores?league=nfl`
- `GET /api/scores?league=nba`

### Sports data provider

The API handlers (`api/scores.js`, `api/teams.js`) never call ESPN directly.
They resolve a provider via `getProvider()` in `api/lib/provider.js`, which
selects the active provider from the `SPORTS_PROVIDER` environment variable
(defaults to `"espn"`). The ESPN implementation (fetch + normalize) lives in
`api/lib/providers/espn.js`; shared ESPN normalization helpers live in
`api/lib/normalize.js`. `api/lib/upstream.js` is a backward-compatible
re-export shim over the ESPN provider.

To swap in a paid feed: add `api/lib/providers/<name>.js` exporting the same
provider shape (`fetchLeagueScoreboard`, `fetchLeagueTeams`,
`normalizeScoreboard`, `normalizeTeams` — see the comment at the top of
`api/lib/provider.js`), register it in the `providers` map there, and set
`SPORTS_PROVIDER=<name>`. No handler changes needed.

Production is currently deployed at `https://tinysports-beta.vercel.app/api/`.

### Tests

API normalization tests:

```bash
npm test
```

watchOS unit tests:

```bash
xcodebuild test -scheme "TinySports Watch Tests" -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)'
```

Replace the simulator name with any available Apple Watch simulator on your machine.

## Refresh strategy (GH-17)

One model drives foreground and complication scheduling: `RefreshPolicy`
(`TinySportsWatchApp/Support/RefreshPolicy.swift`). `ScoresStore` delegates
to it — no separate timers per surface.

| Game state | Interval | Worst case / day | Background behavior |
|---|---|---|---|
| Live | 20s | 4,320 req | Foreground only; background wakes clamp to 15min |
| Starting within 30min | 60s | 1,440 req | 15min clamp |
| Today, no live/soon game (including empty) | 5min | 288 req | 15min clamp |
| Tomorrow | 15min | 96 req | 15min clamp |
| Past / 2+ days out | 1h | 24 req | 1h |

Tradeoff: live 20s polling costs ~180x the quiet tier, so it only runs while
the app is foreground and a game is actually live. WidgetKit reuses the same
tiers via `RefreshPolicy.nextRefreshDate`, requesting reloads no sooner than
15 minutes apart. There is no separate `WKApplication` background-refresh task.

### Favorite-score complication (GH-14)

Open TinySports once after upgrading to migrate existing favorites into the
shared App Group. Choose favorites in the app, then edit a watch face with a
rectangular complication slot (for example, Modular's large middle slot) and
select **TinySports → Favorite Score**. Tapping it opens TinySports.

The complication uses the first favorite by league order (NFL, NBA, MLB, CFB,
CBB, UFC), then alphabetically by team/fighter ID. This MVP uses one favorite
and one request per reload, not a rotating feed or per-slot configuration.
For that favorite's games today (America/New_York), it prefers a live game,
then the next scheduled game, then the latest final. Scheduled scores show
dashes; UFC shows the winner instead of invented numeric scores.

Each timeline contains one entry. With a favorite selected, it fetches today's
scores using the same API client/configuration as the app and requests a reload
through `RefreshPolicy` (currently 15 minutes for today's games, including
final/empty days). WidgetKit controls the actual schedule and may delay reloads
for battery or budget reasons: this is **not** the app's 20-second live polling.
Every displayed game includes an **As of** time. Failed requests retain only a
same-day cached result and label it **Offline**; older cached results are not
shown. No game and no favorite have explicit empty states. With no favorites,
there is no network request or scheduled reload. Favorite changes request a
WidgetKit timeline reload, also subject to system scheduling.

#### Signing prerequisite

Before a signed device/archive build, an authorized maintainer must register
`com.redreceipt.tinysports.watchkitapp.complications` and the App Group
`group.com.redreceipt.tinysports`, enable that group for both the watch app and
complication extension, and provide matching development/distribution profiles.
The watch distribution profile must also be renewed for its new entitlement.
`fastlane/Matchfile` includes the extension, but normal builds remain read-only;
this change does not create Apple signing assets or deploy. Use the existing
explicit signing-initialization process only after those capabilities are set.
Simulator builds do not validate distribution provisioning.

## Symphony (GitHub Issues + pi)

Autonomous issue runner inspired by [openai/symphony](https://github.com/openai/symphony): open issues become isolated `pi` runs, one workspace per issue, PR on success.

```bash
./symphony.sh 72        # run one issue
./symphony.sh            # poll all open issues
SYMPHONY_LABELS="bug" ./symphony.sh  # only `bug`-labeled issues
./symphony.sh --model 'anthropic/*sonnet*'  # non-default pi model (or SYMPHONY_MODEL)
```

How it works: `symphony.sh` runs a pi triage pass first (owns `bug`/`blocked` labels, with comments), then prunes workspaces whose issue is closed, then services open `symphony/` PRs (failing CI + review feedback, pushed to the same branch), then works open issues oldest-first with `bug`s ahead and `blocked` skipped. When the queue is empty, a QA pass logs de-duplicated new issues before sleeping. pi owns the implementation: branch, commits, and PR. Each run first prunes workspaces whose issue is closed, then picks up open issues oldest-first with `bug`s ahead of the rest; re-runs skip issues that already have an open PR. Label an issue `blocked` to keep it out of the queue (dependencies, waiting on design). Auth is via `gh` — no token env vars needed. `WORKFLOW.md` holds the shared prompt and issue-tracker config.

## TestFlight

The app is configured as a standalone watchOS app (`WKWatchOnly = true`), so it can be distributed through App Store Connect and tested in TestFlight without an iPhone companion app.

### Auto-deploy

Pushing to `main` auto-archives Release and uploads to TestFlight via `.github/workflows/testflight.yml`. Signing comes from fastlane match (private certs repo `redreceipt/tinysports-certs`, Release uses manual signing; Debug stays automatic for local development). Normal builds run match **readonly** in a temporary keychain. Repo secrets are `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY_B64` (Admin App Store Connect API key), `MATCH_PASSWORD` (encryption password), and `MATCH_GIT_PRIVATE_KEY` (read-only SSH deploy key for the certs repo). Build numbers increment the latest TestFlight build for the selected version. Runs are serialized with `queue: max` (up to GitHub's 100 pending-run limit); new pushes do not cancel earlier builds. Marketing versions resolve automatically in `fastlane/Fastfile`: the latest store version is reused while its train is open, otherwise it bumps (major on `!:`/`BREAKING CHANGE`, minor on `feat:`, patch otherwise) based on PR titles merged since the last version bump. Each upload is then assigned to the Internal Testers group, so testers are notified with no manual step.

To initialize or renew signing assets, manually run **TestFlight** with `initialize_signing=true`. Only that explicit step uses `MATCH_GIT_WRITE_KEY`, a separate write-enabled deploy key scoped to the certs repo. Ordinary pushes never create certificates. Keep a secure backup of the match password; GitHub secrets cannot be read back. Do not run `match nuke`—revocation can break other apps on the team.

For local Release archives, install the shared assets first with `fastlane match appstore --readonly` using your match password and certs-repo access.

Before uploading:

1. Open the project in Xcode and set your Apple team for the `TinySports` target under `Signing & Capabilities`.
2. If `com.redreceipt.tinysports` is not available in your team, change the bundle identifier to one you control.
3. Replace the temporary `AppIcon` in `TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/` if you want a production icon.
4. Increment `MARKETING_VERSION` in `project.yml` for each new release version. For local/manual TestFlight uploads, also increment `CURRENT_PROJECT_VERSION`.

Upload flow:

1. Regenerate the project if needed:

```bash
xcodegen generate
```

2. In Xcode, select `Any iOS Device` and archive the app. The shared `TinySports` scheme archives the iOS watch container target, which embeds the standalone watch app:

```bash
xcodebuild -scheme TinySports -configuration Release -destination 'generic/platform=iOS' archive
```

3. From Xcode Organizer, distribute the archive to `App Store Connect`.
4. In App Store Connect, create the watchOS app record if it does not exist yet, wait for processing, then add your son as an internal or external TestFlight tester.

### Xcode Cloud

For Xcode Cloud, use the shared `TinySports` scheme and set the archive destination to `Any iOS Device`. Even though the shipped product is a standalone watchOS app, the scheme's archive product is the iOS container target (`application.watchapp2-container`), so `generic/platform=watchOS` will fail destination matching.

This repo includes `ci_scripts/ci_post_clone.sh`, which sets `CURRENT_PROJECT_VERSION` to Xcode Cloud's `CI_BUILD_NUMBER` before the build starts. In the workflow, set `Next Build Number` to a value higher than the last uploaded TestFlight build for this app.

### Promote to production

A manually dispatched workflow (`.github/workflows/promote.yml`) submits the current TestFlight build for App Review via `fastlane ios promote`. Normal promotion never rebuilds or re-uploads — it selects the already-uploaded binary and requests automatic release after approval. Existing metadata and screenshots are preserved; missing en-US release notes default to “Bug fixes and performance improvements.” Apple review still applies; this does not bypass review or publish instantly. Only `workflow_dispatch` can publish: pushes and pull requests never submit, production execution is restricted to `main`, and promotion runs queue without cancelling earlier runs.

Required repo secrets (same App Store Connect API key as TestFlight auto-deploy, Admin role): `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY_B64` (base64 of the `.p8`). The key is decoded to `/tmp/asc_api_key.p8` during the run, never committed or logged, and deleted afterwards.

App Store Connect prerequisites: the app record for the `com.redreceipt.tinysports` container exists on the iOS platform; the intended version has complete metadata, screenshots, export compliance, and review notes (see `APP_STORE_SUBMISSION.md`); the TestFlight build is processed (`VALID`) and not expired; no other version is in review or pending release.

Manual dispatch: Actions → `Promote to production` → `Run workflow` (from `main`). Leave both inputs blank to promote the current build — the latest processed, non-expired TestFlight build for the open editable train, else the newest eligible train. Optionally pin `app_version` (e.g. `0.3.1`) and/or `build_number` (e.g. `9`) to submit a specific existing build; the lane validates it belongs to the app/version and is eligible before changing anything. The selected version/build and submission result are reported in the workflow summary.

To repair store links without submitting, dispatch `Promote to production` with `update_store_links_only=true` and the intended version/build. This updates only the privacy and support URLs to the public Vercel site and verifies them; it does not change release notes or screenshots.

For an authenticated **read-only preflight before merging**, manually dispatch the existing `TestFlight` workflow on the PR branch with `promotion_check=true`. It runs `fastlane ios promote dry_run:true` instead of signing, building, uploading, or distributing. The same local lane accepts pinned version/build inputs with `dry_run:true`.

Equivalent local command (needs the same three credentials as env vars plus the `.p8` at `/tmp/asc_api_key.p8`):

```bash
bundle install
bundle exec fastlane ios promote [app_version:0.3.1] [build_number:9]
```

Runnable selection check (no credentials needed):

```bash
ruby fastlane/promote_selector_test.rb
```

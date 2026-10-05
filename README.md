# TinySports

TinySports is a standalone Apple Watch app for live sports scores, with an iPhone app in development.

## Support

Visit [TinySports support](https://tinysports-beta.vercel.app/#support) or email [michael@neeley.dev](mailto:michael@neeley.dev) with your app version, watchOS version, and steps to reproduce the problem. Include the affected league and date for score problems. Do not send passwords or sensitive personal information.

Read the [TinySports Privacy Policy](https://tinysports-beta.vercel.app/privacy) for details about local preferences, network requests, and service providers. The public site lives in `public/` and deploys with the API to Vercel; the source repository stays private.

## Repo layout

- `TinySportsWatchApp/` watchOS SwiftUI app
- `TinySportsWatchAppTests/` watchOS unit tests
- `TinySportsiOS/` iPhone scores app (foundation for CarPlay widgets and Live Activities)
- `TinySportsiOSTests/` iPhone score-loading and followed-game tests
- `TinySportsWidgets/` followed-game widget and Live Activity
- `api/` Vercel scores proxy backed by ESPN scoreboard feeds
- `Config/` build settings for local and release API base URLs
- `project.yml` XcodeGen spec for the Watch and iPhone targets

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

### iPhone app (in development)

Generate the project with `xcodegen generate`, select the **TinySports iOS** scheme, and run on an iPhone simulator (iOS 17+). Debug uses the same local API as the Watch app. The iPhone app shows today's scores by league, refreshes only while active using `RefreshPolicy`, and keeps the last response with an explicit warning if a refresh fails. The timestamp shows when the API last updated the data. It does not provide background live updates yet.

```bash
xcodebuild test -scheme "TinySports iOS" -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

Replace the simulator name with an available iPhone. For read-only testing against the hosted API without a local server, add these build settings:

```bash
SCORES_API_SCHEME=https SCORES_API_HOST=tinysports-beta.vercel.app SCORES_API_PORT=
```

Choose **Follow game** to follow one game across leagues; choosing another replaces it. **Stop following** clears the selection. Add TinySports' **Followed Game** small widget to the Home Screen. The selection survives app restarts and is shared with the widget through the App Group `group.com.redreceipt.tinysports.ios` (declared in `Config/SharedScores.entitlements`). Both bundles include a privacy manifest for app-local and App Group preferences.

The widget fetches the selected game's original scoreboard day, including after midnight, using the same scores API. Its last successful snapshot is kept separately from the app-owned selection so an in-flight fetch cannot restore an unfollowed game. Failed or missing-game responses keep the cached score with a warning. A timeline entry also marks data stale when its freshness interval expires, even if iOS delays the next fetch. `RefreshPolicy` requests updates no sooner than 15 minutes; **WidgetKit controls scheduling, so this is not a real-time score feed**. The iPhone's foreground polling does not drive the widget.

Apple supports these `.systemSmall` widgets in CarPlay on iOS 26+. Drivers select widgets in Settings → General → CarPlay → their vehicle. There is no custom CarPlay scene, CarPlay home-screen app, or CarPlay category entitlement. CarPlay/device-locked runtime validation is still required; Home Screen widget proof alone does not verify the car surface.

On iOS 18+, follow a game and choose **Start Live Activity**. ActivityKit displays scores on the Lock Screen and Dynamic Island; the extension also declares the small supplemental family for CarPlay on iOS 26+. Stop it separately or unfollow the game to remove it. Changing the followed game replaces an active activity. Finished games end the activity and retain the final score for up to 15 minutes. A dismissed or expired activity does not restart without another explicit start.

**This is a foreground-only development checkpoint, not background score delivery.** The app refreshes the followed game's original scoreboard day independently of the visible league. It cancels polling when inactive, keeps the last score on failure, and supplies ActivityKit a stale date based on `RefreshPolicy`. iOS controls when the stale warning renders; the simulator deferred it to roughly two minutes. The activity always shows the last update time. An already-final game or disabled Live Activities produces a message instead of starting. iOS 17 retains scores and the small widget, without the Live Activity control.

#### Background delivery gate (#81)

The proposed next slice uses [APNs broadcast channels](https://developer.apple.com/documentation/usernotifications/setting-up-broadcast-push-notifications), available on iOS 18+: one channel per game avoids a per-device activity-token registry. It is **not wired or provisioned** in this branch (`pushType: nil`). Before implementing/deploying that path:

- Confirm the app/listing identity, then authorize Push Notifications/broadcast capability, signing profiles, and a server-only APNs key. No key belongs in the app or repository.
- Approve a durable game-to-channel store and recurring worker. The worker must reuse scoreboard dates, broadcast monotonic updates with stale dates, retry transient errors, send final `end` events, and clean up channels. Channel creation must validate real supported games and bound resource use; scheduler calls must be authenticated.
- Select hosting/cost: TinySports currently belongs to a Vercel Hobby team. [Hobby cron runs only daily](https://vercel.com/docs/cron-jobs/usage-and-pricing), which cannot deliver live scores. A frequent scheduler requires an approved plan or another service; no hosting changes were made.
- Prove actual APNs delivery with the app backgrounded/phone locked, including score changes, outage/staleness, and completion; then verify the CarPlay surface. SpringBoard's Notification Center rendering is not that proof.

[#81](https://github.com/redreceipt/tinysports/issues/81) remains open for this background path, physical-device/CarPlay proof, and distribution.

The development target retains the prototype identifier `com.redreceipt.tinysports.ios`; this does not commit to a separate App Store listing. Packaging must be confirmed before provisioning or distribution. The app and widget identifiers must both be assigned to the App Group in the Apple Developer account, with matching profiles, before device builds can share data. Adding the entitlement in code does not register or approve it. Obtain owner authorization before changing Apple account assets. Existing Watch identifiers, signing, and TestFlight automation are unchanged; the pipeline does **not** upload the iPhone app yet.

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

One model drives foreground, complications, and alerts: `RefreshPolicy`
(`TinySportsWatchApp/Support/RefreshPolicy.swift`). `ScoresStore` delegates
to it — no separate timers per surface.

| Game state | Interval | Worst case / day | Background behavior |
|---|---|---|---|
| Live | 20s | 4,320 req | Foreground only; background wakes clamp to 15min |
| Starting within 30min | 60s | 1,440 req | 15min clamp; game-start alert scheduled from state |
| Today, no live/soon game | 5min | 288 req | No wake; timeline shows cached state |
| Tomorrow | 15min | 96 req | No wake |
| Past / 2+ days out / empty | 1h | 24 req | No wake |

Tradeoff: live 20s polling costs ~180x the quiet tier, so it only runs while
the app is foreground and a game is actually live. Background
(`WKApplication` refresh / WidgetKit timeline) reuses the same tiers via
`RefreshPolicy.nextRefreshDate`, clamped to at most one wake per 15 minutes
— complications stay warm around game starts without burning battery on
final/empty days.

## Game start alerts (GH-15)

In **Favorites**, turn on **Game start alerts** to request watchOS alert/sound
permission. No permission prompt appears on launch or when selecting a team.
Denial leaves alerts off and explains how to allow notifications in Settings;
turning the toggle off removes pending game alerts. Foreground notifications
also use the system banner/sound presentation.

Alerts are local, five minutes before confirmed favorite-team games **today and
tomorrow** (scoreboard dates use Eastern time). Opening/foregrounding the app,
changing favorites, or enabling alerts fetches both dates for every favorite
team league, not just the visible league. Both teams favorited still produces
one alert. Reopening reconciles changed start times and removed/canceled games;
unfavoriting cancels even offline. Failed fetches preserve previously scheduled
alerts for remaining favorites and show a retry message. The nearest 64 unique
alerts fit the system's pending-notification limit. Games less than five minutes
away do not produce late/catch-up alerts.

**Open daily, online, to refresh.** Already scheduled notifications can fire with
the app closed, but no background fetch or push server is added. Schedule changes
while closed (or offline) may be missed, and alerts beyond tomorrow require
another open. Delivery remains subject to watchOS notification settings/Focus.
There is no new polling timer; notification times come directly from game state.
UFC is excluded because card times are not reliable individual fight start times.

The API supplies optional `startTimeConfirmed` metadata: ESPN must report
`STATUS_SCHEDULED` and `competition.timeValid === true`. Older API responses still
render scores but do not schedule alerts; deploy the updated API through the
normal release process before expecting alerts in the released watch app.
Unknown/TBD, postponed, canceled, live, and final games do not create alerts.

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

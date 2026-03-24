# TinySports

TinySports is a standalone Apple Watch MVP for kid-friendly live sports scores.

## Repo layout

- `TinySportsWatchApp/` watchOS SwiftUI app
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

Production is currently deployed at `https://tinysports-beta.vercel.app/api/`.

### Tests

API normalization tests:

```bash
npm test
```

watchOS build:

```bash
xcodebuild -scheme TinySports -destination 'generic/platform=watchOS Simulator' build
```

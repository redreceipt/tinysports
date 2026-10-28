## TinySports App Store Submission

Version: `0.3.1`
Build: `9`
Primary platform: `watchOS`
Bundle IDs:
- Container: `com.redreceipt.tinysports`
- Watch app: `com.redreceipt.tinysports.watchkitapp`

### Recommended Store Copy

App name:
`TinySports`

Subtitle:
`Pocket-size live scoreboards`

Promotional text:
`Live NFL, NBA, MLB, college football, and college basketball scores in a sharp scoreboard-style Apple Watch app.`

Description:
`TinySports turns your Apple Watch into a clean mini scoreboard for the games you care about.

Check live scores across NFL, NBA, MLB, college football, and college basketball in a glanceable watch-first layout. Star favorite teams to cut through the noise and get back to the matchups that matter.

Features:
- Live pro and college scoreboards
- Scoreboard-inspired watch interface
- Favorite teams for faster filtering
- Glanceable scores built for Apple Watch
- No account required`

Keywords:
`sports,scores,nfl,nba,mlb,college,watch,scoreboard,live`

Support URL:
`https://tinysports-beta.vercel.app/`

Privacy Policy URL:
`https://tinysports-beta.vercel.app/privacy`

Marketing URL:
Optional. Use only if you have a public landing page.

### Review Notes

App Review notes:
`TinySports is a standalone Apple Watch app. It shows read-only NFL and NBA scoreboard data and lets the user mark favorite teams locally on the watch. There is no sign-in flow, no payments, and no account creation.

The app fetches scoreboard data from a read-only HTTPS API endpoint and stores favorites locally on device.`

Demo account:
`None required`

### Export Compliance

Recommended answer:
`None of the algorithms mentioned above`

Reason:
- The app uses Apple system networking (`URLSession`) only.
- The plist already sets `ITSAppUsesNonExemptEncryption = NO`.
- There is no custom cryptography code in the app codebase.

### Privacy

Recommended privacy position based on the current codebase:
`Data Not Collected`

Why this is defensible from the code:
- No analytics SDKs
- No login or account creation
- No advertising SDKs
- No tracking
- Favorites are stored locally on device
- Network usage is limited to fetching scoreboard data

### Age Rating

Recommended starting point:
`4+`

Why:
- No user-generated content
- No web browsing
- No purchases
- No gambling or betting flows
- No mature or medical content

### Screenshots

Apple Watch screenshots still need to be provided in App Store Connect.

Current local simulator target:
- `Apple Watch Series 11 (46mm)`
- Raw screenshot size: `416 x 496`

Use one watch size consistently across all uploaded screenshots.

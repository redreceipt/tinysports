## TinySports App Store Submission

Version: `0.1.0`
Build: `6`
Primary platform: `watchOS`
Bundle IDs:
- Container: `com.redreceipt.tinysports`
- Watch app: `com.redreceipt.tinysports.watchkitapp`

### Recommended Store Copy

App name:
`TinySports`

Subtitle:
`Live scores on your wrist`

Promotional text:
`Check live NFL and NBA scores from Apple Watch, then star favorite teams for a faster view.`

Description:
`TinySports is a simple Apple Watch app for checking live sports scores without clutter.

Follow NFL and NBA games in a clean watch-friendly layout, then mark favorite teams to keep the scores you care about easy to find.

Features:
- Live NFL and NBA scoreboards
- Favorite teams for faster filtering
- Clean, simple Apple Watch interface
- No account required`

Keywords:
`sports,scores,nfl,nba,watch,apple watch,live,favorites`

Support URL:
Use the project/site URL you want customers to see publicly.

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

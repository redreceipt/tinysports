# CarPlay scoreboard

TinySports uses the system's CarPlay Live Activity surface, not a separate
CarPlay app or an app icon on the CarPlay Home Screen. On iOS 26 and later, an
eligible game Live Activity started on iPhone can appear in CarPlay Dashboard.
Apple controls when it appears and whether a system notification is displayed.
The same supplemental small layout can appear in Smart Stack on a paired Watch;
that is not a substitute for testing an independently set-up Watch.

## Experience

- Choose/pin a game or configure favorite-game tracking on iPhone, before driving.
- Show team abbreviations, the scores, and the current game status. The small
  layout has no buttons, game browser, odds, animated effects, or indicator
  that claims a stale score is fresh.
- Preserve system Live Activity and Focus preferences. Don't add separate
  notifications, timers, background modes, or arbitrary polling for CarPlay.
- Dashboard visibility and score freshness are separate. If score updates are
  only synchronized while TinySports is active, prove the layout with the app
  open, but don't call the activity a locked-phone live feed. Independently
  verify the production push/update path before claiming locked-phone updates.
- Use team abbreviations unless there's permission to ship the corresponding
  artwork. Accessible text must not depend on logos or color.

The WidgetKit ActivityConfiguration opts into the small activity family on
supported iOS versions. On older devices retain the ActivityKit presentations
supported by that OS; CarPlay Live Activities themselves still require iOS 26
or later.

## Verify before release

Use a USB-connected iPhone running iOS 26 or later. In Xcode 27's Device Hub,
select the phone and choose **Device > CarPlay Simulator**. For older Xcode
versions use the standalone CarPlay Simulator from Additional Tools for Xcode.
This test requires a compatible build on an iPhone; a compile-only CI run does
not establish CarPlay behavior.

1. Open Dashboard and start an eligible pinned or favorite game's Live Activity
   on iPhone. Check that both teams, their scores and game status are readable
   without interacting with the card. There should be no TinySports launcher
   app in CarPlay.
2. Repeat on minimum and wider head-unit presets, in light and dark appearance,
   and with Smart Display Zoom. Confirm a long status truncates gracefully and
   scores remain legible. If possible, check system accessibility labels.
3. Confirm a score change, an offline/stale state and the end of a game. Lock the
   phone and verify only the updates explicitly supported by the build. After
   the activity ends or is dismissed, confirm it doesn't keep stale scores on
   the Dashboard indefinitely.
4. Disable Live Activities in Settings and test with Driving Focus. Confirm
   TinySports doesn't bypass Apple's visibility and alert preferences.

## Why no full CarPlay app

Apple does not list a scores-only app category. The driving-task category is
for functions that help with the drive. Apple's sports Now Playing template
requires an app that actually plays the event's audio; displaying scores alone
is not an audio app. Do not add an unsupported category, entitlement, CarPlay
scene, or provisioning change to ship this feature.

Sources: [CarPlay Developer Guide](https://developer.apple.com/download/files/CarPlay-Developer-Guide.pdf),
[CarPlay Live Activities](https://developer.apple.com/videos/play/wwdc2025/216/?time=605),
[Creating custom views for Live Activities](https://developer.apple.com/documentation/ActivityKit/creating-custom-views-for-live-activities),
and [Testing in CarPlay Simulator](https://developer.apple.com/documentation/carplay/testing-your-app-in-carplay-simulator).

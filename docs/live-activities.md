# TinySports Live Activities

Open the game actions for an in-progress game from Live, Favorites, a league, or Pins, then choose **Track Live Activity**. Optional **Auto-track favorites and pins** in the scoreboard menu prioritizes pinned games and tracks one at a time. It is off by default. A completed game ends the activity with its final score when the app next sees it.

The extension supplies the iPhone Lock Screen/Dynamic Island and a compact layout on supported paired Watches (watchOS 11+) and the CarPlay Dashboard (iOS 26+). It is not a CarPlay launcher app and does not declare a CarPlay entitlement. CarPlay is display-only. Independent Family Setup Watches can still pin and track scores inside the watch app, but Apple does not document independent ActivityKit starts there.

## Update and signing limits

- The draft reconciles scores while the phone app is active and marks data stale after the last known refresh ages out. It does not claim to keep updating with the phone app closed. No background polling entitlement is used.
- Before production, wire ActivityKit push tokens to an authorized service with a durable subscription store, expirations, consent, and APNs authentication. Handle update/end and token rotation. Do not use push-to-start without an opt-in experience. For larger audiences, consider a broadcast channel per game on compatible systems. See [Apple's ActivityKit push lifecycle](https://developer.apple.com/documentation/activitykit/starting-and-updating-live-activities-with-activitykit-push-notifications).
- The embedded extension bundle ID needs its own App Store provisioning profile. Add it to Apple Developer and initialize Match signing with approval before merging this draft; CI's unsigned build is not a signing or device test.
- On devices, test manually starting/ending, one pin and one followed team, stale state after backgrounding, a final score, Dynamic Island, paired Watch Smart Stack, and CarPlay Dashboard. No interactive button is shown in CarPlay.

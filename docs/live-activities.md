# TinySports Live Activities

Pin a game or follow a team as usual. TinySports automatically starts score Live Activities when it sees those games in progress, with up to three active at a time and pins taking priority. There is no separate Track button. Unpinning a game stops its activity unless you still follow one of the teams. You can turn off all TinySports Live Activities in iPhone Settings. A completed game ends the activity with its final score when the app next sees it.

The extension supplies the iPhone Lock Screen/Dynamic Island and a compact layout on supported paired Watches (watchOS 11+) and the CarPlay Dashboard (iOS 26+). It is not a CarPlay launcher app and does not declare a CarPlay entitlement. CarPlay is display-only. Independent Family Setup Watches can still pin and track scores inside the watch app, but Apple does not document independent ActivityKit starts there.

## Update and signing limits

- The draft reconciles scores while the phone app is active and marks data stale after the last known refresh ages out. It does not claim to keep updating with the phone app closed. No background polling entitlement is used.
- Before production, wire ActivityKit push tokens to an authorized service with a durable subscription store, expirations, consent, and APNs authentication. Handle update/end and token rotation. Do not use push-to-start without an opt-in experience. For larger audiences, consider a broadcast channel per game on compatible systems. See [Apple's ActivityKit push lifecycle](https://developer.apple.com/documentation/activitykit/starting-and-updating-live-activities-with-activitykit-push-notifications).
- The embedded extension bundle ID needs its own App Store provisioning profile. Add it to Apple Developer and initialize Match signing with approval before merging this draft; CI's unsigned build is not a signing or device test.
- On devices, test automatic start and end for a pin and a followed team, stale state after backgrounding, a final score, Dynamic Island, paired Watch Smart Stack, and CarPlay Dashboard. No interactive button is shown in CarPlay.

# CloudKit settings sync

Both apps keep working without iCloud, offline, or without the other app installed. With the same Apple Account, CloudKit private storage syncs followed teams (including names), pinned games and the preference for last browsed league. The current view, score cache, notification permissions, game alerts, and iPhone-only Live Activity preferences stay device-local. Launch still opens on Live. Family Setup uses the child's separate Apple Account; no automatic parent-to-child sharing is enabled.

A single private record per user uses per-item revisions and deletion markers. First sync merges existing local choices; deletions and edits beat unedited migration data. Conditional saves retry conflicts. Changes remain available locally while cloud access is unavailable. Each account's sync document is isolated; switching accounts does not upload the previous account's local choices to the new account.

## Before merge / signed distribution

1. In Apple Developer, create or verify the shared CloudKit container `iCloud.com.redreceipt.tinysports`. Enable the CloudKit/iCloud capability and attach that container to both the iPhone and the independent Watch App IDs. Do not add it to the Live Activities extension.
2. Refresh the two App Store provisioning profiles in the existing Match store to include the capability, without rotating the distribution certificate unnecessarily. Verify signed builds and confirm the Watch still installs without the iPhone app.
3. On signed development builds, sync once to seed the `ScoreboardSettings` record type and its `payload` Bytes field; deploy the development schema to production in CloudKit Console before releasing a TestFlight/App Store build.
4. Test on iPhone and a Watch using the same Apple Account, editing each direction, offline edits, deleting pins or favorites, changing accounts, and a Family Setup Watch's isolation. Unsigned CI cannot verify these Apple services.

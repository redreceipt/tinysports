# TinySports for Apple TV

Open `AppleTV/TinySportsTV.xcodeproj` and run the TinySportsTV scheme on an Apple TV simulator (tvOS 17 or later).
The standalone project intentionally leaves the iPhone and Watch archive untouched and reads the same public
TinySports scoreboard API. Use `xcodegen --spec AppleTV/project.yml` to regenerate the project after changing its source list.

- **Live** shows scores across leagues, most exciting first.
- **League boards** show an explicit date rather than skipping past quiet days. Browse up to seven days either way.
- **Game Wall** keeps up to four games on a two-column scoreboard. Open a game and add it to the wall, then open the
  wall from the main screen. Games refresh in the foreground; if the network drops, last visible scores stay on screen.
- **Details** shows the feed's latest play, leaders, broadcast and venue when available. Focus and selection use the
  native Siri Remote controls.

The simulator CI uses the launch argument `--preview-scores` for deterministic local scores without network access.
Game Wall selections are local to Apple TV. The display uses team names, text badges and no third-party logo artwork.
Public distribution is not configured here: Apple TV device/remote validation, TV app icon and Top Shelf art, and
App Store Connect tvOS platform registration, screenshots and signing are separate release steps.

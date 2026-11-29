# TinySports design audit: scores, favorites, and viewing surfaces

This is a source and feed audit. A build or smoke test does not substitute for inspecting layouts on a device.

| Area | Finding | Change or verification |
| --- | --- | --- |
| Scoreboard information hierarchy | Scores, status, the broadcast and the excitement indicator competed for the same line. Scheduled-only listings disappeared when games started. | Keep names and scores first; put the game state and excitement together, then one quick sport-specific note and the primary TV/stream listing while it is useful. Name additional networks in detail. |
| Excitement | Cold and hot games both read as red. Percent alone also overstates the precision of the heuristic. | Neutral bars for low, amber for heating up, red and “Thriller” for the top tier. Keep fill as a second cue and announce the tier to VoiceOver. Live clock no longer borrows the red excitement signal. |
| Live game details | A value captured when opening the scorecard could leave the detail on an old play. Long details and line scores buried the game state. | Mobile detail reads the current cached game, with a snapshot fallback. Live context first, then broadcast, box score, team comparisons and event info. Missing stats are omitted, not guessed. |
| Pinned games | A dedicated filter hid the games from the feeds where people already look. | See the separate inline-pins change. Test applicable Live, Favorites and league/date feeds, toggling both ways and checking that no row is repeated. |
| Favorites and settings | Partial catalog fetches could strand missing leagues; unlabeled symbols relied on sight. | See the separate Favorites polish change. Follow/unfollow and winner icons on cards now have spoken labels. |
| Calendar and game status | A missing score period and a skipped inning were not always distinguishable; doubtful start times could look precise. | Missing periods are marked unavailable rather than as a played/skipped inning. Unknown start time is identified in details when the feed expressly says it is unconfirmed. |
| Loading, empty, offline | Cached feeds are valuable, especially on Watch, but stale is not the same as empty. | Preserve existing offline and retry flows; include these states in the device pass and verify accessibility order before/after a cached refresh. |
| Motion and small displays | Watch has less room than iPhone; changing numerals shouldn't animate for people who opt out. | Smaller supporting text with a one-line Watch context limit, labeled tiers on larger displays, and respect Reduce Motion on changed score rows. |
| Apple TV | Game Wall help was unreachable when no game was on the wall; long names shrank too far. | Allow opening the empty wall; give names room to wrap and add the same sport context and box score to the TV reading layout. |
| Live Activities / CarPlay | Compact surfaces are for score and game state, not full stats or listings. | No extra content added. No signing, Store, CloudKit or Watch independence changes. |

## Existing feed coverage

- NFL and college football: possession, down and distance, labeled ball spot, red zone, last play and drive when reported.
- NBA and college basketball: live play or event context in cards; shooting percentages, rebounds and assists in detail where both totals are identifiable as game stats.
- MLB: live count, outs and runners; probable starters or series where reported; final hits and line score.
- UFC: weight class, scheduled rounds, fight result and venue; TV/stream listing when provided for the bout.
- All leagues: national US TV/stream prioritized, then other listed networks. Coverage varies by competition and market. No extra upstream requests on initial load.

## Device checks before release

- Compare two games with different excitement levels on the same screen; enable Differentiate Without Color, VoiceOver and Reduce Motion.
- Check a small Watch at large text size: status vs. context, long fighter names, remote vs. saved scores, and horizontal swipe with a vertically scrolling feed.
- Verify game detail updates during a live game without going back, plus offline display and a scheduled U.S. broadcast that remains listed after kickoff.
- Check TV couch distance, long college names, focus return from the game detail and the empty/nonempty wall.
- Current changes don't modify the Watch companion or sync entitlement. Distribution on a Family Setup Watch remains a separate device check.

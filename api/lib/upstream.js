// Backward-compatible shim: new code should use getProvider() from
// ./provider.js instead. Kept so existing imports keep working.
export {
  FEED_URLS,
  TEAM_URLS,
  fetchLeagueScoreboard,
  fetchLeagueTeams
} from "./providers/espn.js";

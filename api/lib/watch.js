// "Watch on …" links for ESPN broadcast names. Each is a universal link: iOS opens the
// provider's app when it's installed, otherwise its website. Networks and rights change
// every season, so this table lives on the server instead of in the apps.
const ESPN_SPORTS = { nfl: "nfl", nba: "nba", mlb: "mlb", cfb: "college-football", cbb: "mens-college-basketball" };

// The ESPN app opens its page for this game, which has the stream for any ESPN network.
const espnGame = (league, eventId) => ESPN_SPORTS[league] && eventId
  ? { name: "ESPN", url: `https://www.espn.com/${ESPN_SPORTS[league]}/game/_/gameId/${eventId}` }
  : null;
// Other apps open their sports or live TV page.
const hub = (name, url) => () => ({ name, url });

const providers = new Map(Object.entries({
  ...Object.fromEntries(["ESPN", "ESPN2", "ESPNU", "ESPNews", "ABC", "ESPN+", "ESPN Unlmtd", "SEC Network",
    "SECN+", "ACC Network", "ACCNX", "Longhorn Network"].map((name) => [name, espnGame])),
  "Prime Video": hub("Prime Video", "https://www.primevideo.com/storefront/sports"),
  Netflix: hub("Netflix", "https://www.netflix.com/browse"),
  YouTube: hub("YouTube", "https://www.youtube.com/"),
  NBC: hub("Peacock", "https://www.peacocktv.com/watch/sports"),
  Peacock: hub("Peacock", "https://www.peacocktv.com/watch/sports"),
  CBS: hub("Paramount+", "https://www.paramountplus.com/live-tv"),
  "Paramount+": hub("Paramount+", "https://www.paramountplus.com/"),
  ...Object.fromEntries(["TNT", "TBS", "truTV"].map((name) => [name, hub("HBO Max", "https://play.hbomax.com/sports")])),
  ...Object.fromEntries(["Fox", "FS1", "FS2", "BTN"].map((name) => [name, hub("Fox One", "https://www.foxone.com/")])),
  "NBA TV": hub("NBA", "https://www.nba.com/watch/nba-tv")
}).map(([name, link]) => [name.toLowerCase(), link]));

/** One link per app, in broadcast order; null when no broadcast maps to an app. */
export function watchLinks(broadcasts, league, eventId) {
  const links = new Map();
  for (const broadcast of broadcasts) {
    const link = providers.get(broadcast.toLowerCase())?.(league, eventId);
    if (link && !links.has(link.name)) links.set(link.name, link);
  }
  return links.size ? [...links.values()] : null;
}

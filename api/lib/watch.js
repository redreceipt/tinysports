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

// YouTube TV channel links. Cable channels open their live stream, which is the game while it
// airs; codes come from YouTube TV's signed-in guide and rarely change. Local channels differ by
// market, so they open the network's page, where YouTube TV shows the viewer's local station.
const youTubeTVLive = (code) => `https://tv.youtube.com/watch/${code}?vp=0gEEEgIwAQ%3D%3D`;
const youTubeTVPage = (id) => `https://tv.youtube.com/browse/${id}`;
const youTubeTV = new Map(Object.entries({
  ESPN: youTubeTVLive("Ss3IZh2dQ2Y"),
  ESPN2: youTubeTVLive("-4oogRppJZU"),
  ESPNU: youTubeTVLive("p0TOraK6Img"),
  "SEC Network": youTubeTVLive("iuDz6UdSjMo"),
  "ACC Network": youTubeTVLive("VasWEa--oME"),
  FS1: youTubeTVLive("My8M2t67Dqw"),
  BTN: youTubeTVLive("RtbXAh7Ll8E"),
  CBSSN: youTubeTVLive("fGRTFzKDNAc"),
  TNT: youTubeTVLive("kAmuQECdZWY"),
  TBS: youTubeTVLive("fafeZApji0Y"),
  truTV: youTubeTVLive("8jjCh2XIR9k"),
  "USA Net": youTubeTVLive("Ki3e0YUTNyM"),
  "NBA TV": youTubeTVLive("_KC2A5kGvLU"),
  "NFL Network": youTubeTVLive("kxXL6iseurc"),
  ABC: youTubeTVPage("UCR_vKwOOcqnoe7hmGmWydNw"),
  CBS: youTubeTVPage("UC3iq21tjzMRvx75UItgtCSg"),
  NBC: youTubeTVPage("UCSozVV_DLRuU3z4c88Fwa3g"),
  Fox: youTubeTVPage("UCmqqmrOV_gdhq737btJQNdQ"),
  CW: youTubeTVPage("UCbqpFncwfi15vHbgqeK0tFQ")
}).map(([name, url]) => [name.toLowerCase(), url]));

/** Per-service links keyed by the app's LiveTVService raw value; null when none applies. */
export function liveTVLinks(broadcasts) {
  const url = broadcasts.map((name) => youTubeTV.get(name.toLowerCase())).find(Boolean);
  return url ? { youTubeTV: url } : null;
}

/** One link per app, in broadcast order; null when no broadcast maps to an app. */
export function watchLinks(broadcasts, league, eventId) {
  const links = new Map();
  for (const broadcast of broadcasts) {
    const link = providers.get(broadcast.toLowerCase())?.(league, eventId);
    if (link && !links.has(link.name)) links.set(link.name, link);
  }
  return links.size ? [...links.values()] : null;
}

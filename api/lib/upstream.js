export const FEED_URLS = {
  nfl: "https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard",
  nba: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard",
  mlb: "https://site.api.espn.com/apis/site/v2/sports/baseball/mlb/scoreboard"
};

function currentEasternDateString(now = new Date()) {
  const formatter = new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/New_York",
    year: "numeric",
    month: "2-digit",
    day: "2-digit"
  });

  return formatter.format(now).replaceAll("-", "");
}

export async function fetchLeagueScoreboard(league, fetchImpl = fetch) {
  const baseURL = FEED_URLS[league];

  if (!baseURL) {
    throw new Error("Unsupported league");
  }

  const url = new URL(baseURL);
  url.searchParams.set("dates", currentEasternDateString());

  const response = await fetchImpl(url, {
    headers: {
      "user-agent": "tinysports-score-proxy"
    }
  });

  if (!response.ok) {
    throw new Error(`Upstream error: ${response.status}`);
  }

  return response.json();
}

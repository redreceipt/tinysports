export const FEED_URLS = {
  nfl: "https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard",
  nba: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard",
  mlb: "https://site.api.espn.com/apis/site/v2/sports/baseball/mlb/scoreboard"
};

export async function fetchLeagueScoreboard(league, fetchImpl = fetch) {
  const url = FEED_URLS[league];

  if (!url) {
    throw new Error("Unsupported league");
  }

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

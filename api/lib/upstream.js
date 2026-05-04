export const FEED_URLS = {
  nfl: "https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard",
  nba: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard",
  mlb: "https://site.api.espn.com/apis/site/v2/sports/baseball/mlb/scoreboard",
  cfb: "https://site.api.espn.com/apis/site/v2/sports/football/college-football/scoreboard",
  cbb: "https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard"
};

export const TEAM_URLS = {
  nfl: "https://site.api.espn.com/apis/site/v2/sports/football/nfl/teams",
  nba: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/teams",
  mlb: "https://site.api.espn.com/apis/site/v2/sports/baseball/mlb/teams",
  cfb: "https://site.api.espn.com/apis/site/v2/sports/football/college-football/teams",
  cbb: "https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/teams"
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

function isValidDateString(value) {
  return /^\d{8}$/.test(value);
}

export async function fetchLeagueScoreboard(league, options = {}, fetchImpl = fetch) {
  const baseURL = FEED_URLS[league];

  if (!baseURL) {
    throw new Error("Unsupported league");
  }

  const requestedDate = options.date ?? currentEasternDateString();

  if (!isValidDateString(requestedDate)) {
    throw new Error("Invalid date");
  }

  const url = new URL(baseURL);
  url.searchParams.set("dates", requestedDate);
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

export async function fetchLeagueTeams(league, fetchImpl = fetch) {
  const baseURL = TEAM_URLS[league];

  if (!baseURL) {
    throw new Error("Unsupported league");
  }

  const url = new URL(baseURL);
  url.searchParams.set("limit", "500");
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

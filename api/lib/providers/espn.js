import { normalizeScoreboard, normalizeTeams } from "../normalize.js";

const FEED_URLS = {
  nfl: "https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard",
  nba: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard",
  mlb: "https://site.api.espn.com/apis/site/v2/sports/baseball/mlb/scoreboard",
  cfb: "https://site.api.espn.com/apis/site/v2/sports/football/college-football/scoreboard",
  cbb: "https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard",
  ufc: "https://site.api.espn.com/apis/site/v2/sports/mma/ufc/scoreboard"
};

const TEAM_URLS = {
  nfl: "https://site.api.espn.com/apis/site/v2/sports/football/nfl/teams",
  nba: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/teams",
  mlb: "https://site.api.espn.com/apis/site/v2/sports/baseball/mlb/teams",
  cfb: "https://site.api.espn.com/apis/site/v2/sports/football/college-football/teams",
  cbb: "https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/teams",
  ufc: "https://site.api.espn.com/apis/site/v2/sports/mma/ufc/teams"
};

function isValidDateString(value) {
  return /^\d{8}(-\d{8})?$/.test(value);
}

function currentEasternDateParts(now = new Date()) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/New_York",
    year: "numeric",
    month: "2-digit",
    day: "2-digit"
  }).formatToParts(now);

  return Object.fromEntries(parts.map((part) => [part.type, part.value]));
}

function defaultDiscoveryDates(league, now = new Date()) {
  if (league !== "cfb") {
    return [];
  }

  const { year, month } = currentEasternDateParts(now);

  if (Number.parseInt(month, 10) < 2 || Number.parseInt(month, 10) > 8) {
    return [];
  }

  return [`${year}0101-${year}0131`];
}

async function fetchScoreboardURL(baseURL, requestedDate, fetchImpl) {
  const url = new URL(baseURL);

  if (requestedDate != null) {
    url.searchParams.set("dates", requestedDate);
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

function mergeScoreboards(scoreboards) {
  const events = [];
  const seenEventIDs = new Set();

  for (const scoreboard of scoreboards) {
    for (const event of scoreboard?.events ?? []) {
      if (seenEventIDs.has(event?.id)) {
        continue;
      }

      seenEventIDs.add(event?.id);
      events.push(event);
    }
  }

  return {
    ...scoreboards[0],
    events
  };
}

export async function fetchLeagueScoreboard(league, options = {}, fetchImpl = fetch) {
  const baseURL = FEED_URLS[league];

  if (!baseURL) {
    throw new Error("Unsupported league");
  }

  const requestedDate = options.date;

  if (requestedDate != null && !isValidDateString(requestedDate)) {
    throw new Error("Invalid date");
  }

  if (requestedDate != null) {
    return fetchScoreboardURL(baseURL, requestedDate, fetchImpl);
  }

  const primaryScoreboard = await fetchScoreboardURL(baseURL, undefined, fetchImpl);
  const discoveryResults = await Promise.allSettled(
    defaultDiscoveryDates(league, options.now).map((date) => fetchScoreboardURL(baseURL, date, fetchImpl))
  );
  const scoreboards = [
    primaryScoreboard,
    ...discoveryResults
      .filter((result) => result.status === "fulfilled")
      .map((result) => result.value)
  ];

  return mergeScoreboards(scoreboards);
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

export const espnProvider = {
  name: "espn",
  fetchLeagueScoreboard,
  fetchLeagueTeams,
  normalizeScoreboard,
  normalizeTeams
};

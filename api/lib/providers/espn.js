import { normalizeScoreboard, normalizeTeams } from "../normalize.js";

// College feeds default to Top 25 games only; `groups` selects all FBS (80) / Division I (50).
const FEED_URLS = {
  nfl: "https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard",
  nba: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard",
  mlb: "https://site.api.espn.com/apis/site/v2/sports/baseball/mlb/scoreboard",
  cfb: "https://site.api.espn.com/apis/site/v2/sports/football/college-football/scoreboard?groups=80",
  cbb: "https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard?groups=50",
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

const DAY_MS = 86400000;
// Predictors only boost excitement, so a slow one must not hold up scores.
const PREDICTOR_TIMEOUT_MS = 500;
const SCOREBOARD_TIMEOUT_MS = 5000;
const MAX_RANGE_DAYS = 31;

function parseDateString(value) {
  const year = Number.parseInt(value.slice(0, 4), 10);
  const month = Number.parseInt(value.slice(4, 6), 10);
  const day = Number.parseInt(value.slice(6, 8), 10);
  const time = Date.UTC(year, month - 1, day);
  const date = new Date(time);

  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) {
    return null;
  }

  return time;
}

function formatDateString(time) {
  const date = new Date(time);
  return `${date.getUTCFullYear()}${String(date.getUTCMonth() + 1).padStart(2, "0")}${String(date.getUTCDate()).padStart(2, "0")}`;
}

// ESPN rejects `?dates=YYYYMMDD-YYYYMMDD` with HTTP 400, so expand ranges
// into per-day requests (oldest first, reversed ranges normalized).
function expandDateRange(range) {
  const [rawStart, rawEnd] = range.split("-");
  const startTime = parseDateString(rawStart < rawEnd ? rawStart : rawEnd);
  const endTime = parseDateString(rawStart < rawEnd ? rawEnd : rawStart);

  if (startTime == null || endTime == null) {
    throw new Error("Invalid date");
  }

  const days = Math.round((endTime - startTime) / DAY_MS) + 1;

  // ponytail: fixed 31-day cap (covers the internal CFB January discovery
  // window); page through years client-side if longer windows ever matter.
  if (days > MAX_RANGE_DAYS) {
    throw new Error("Invalid date");
  }

  const dates = [];
  for (let time = startTime; time <= endTime; time += DAY_MS) {
    dates.push(formatDateString(time));
  }

  return dates;
}

function isValidDateString(value) {
  if (!/^\d{8}(-\d{8})?$/.test(value)) {
    return false;
  }
  return value.split("-").every((part) => parseDateString(part) != null);
}

async function fetchDateOrRange(baseURL, requestedDate, fetchImpl) {
  if (!requestedDate.includes("-")) {
    return fetchScoreboardURL(baseURL, requestedDate, fetchImpl);
  }

  const results = await Promise.allSettled(
    expandDateRange(requestedDate).map((date) => fetchScoreboardURL(baseURL, date, fetchImpl))
  );
  const scoreboards = results.filter((r) => r.status === "fulfilled").map((r) => r.value);
  if (scoreboards.length === 0) {
    throw results.find((r) => r.status === "rejected")?.reason ?? new Error("Upstream error");
  }

  return mergeScoreboards(scoreboards);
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
    },
    signal: AbortSignal.timeout(SCOREBOARD_TIMEOUT_MS)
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
    return withLivePredictors(league, await fetchDateOrRange(baseURL, requestedDate, fetchImpl), fetchImpl);
  }

  const primaryScoreboard = await fetchScoreboardURL(baseURL, undefined, fetchImpl);
  const discoveryResults = await Promise.allSettled(
    defaultDiscoveryDates(league, options.now).map((date) => fetchDateOrRange(baseURL, date, fetchImpl))
  );
  const scoreboards = [
    primaryScoreboard,
    ...discoveryResults
      .filter((result) => result.status === "fulfilled")
      .map((result) => result.value)
  ];

  return withLivePredictors(league, mergeScoreboards(scoreboards), fetchImpl);
}

// Matchup quality for live games, keyed by event id.
async function withLivePredictors(league, scoreboard, fetchImpl) {
  const liveIDs = (scoreboard?.events ?? [])
    .filter((event) => event?.status?.type?.state === "in")
    .map((event) => event.id);

  if (league === "ufc" || liveIDs.length === 0) {
    return scoreboard;
  }

  const [, sport, leaguePath] = new URL(FEED_URLS[league]).pathname.match(/sports\/([^/]+)\/([^/]+)\//);
  const results = await Promise.allSettled(liveIDs.map(async (id) => {
    const url = new URL(
      `https://sports.core.api.espn.com/v2/sports/${sport}/leagues/${leaguePath}/events/${id}/competitions/${id}/predictor`
    );
    const response = await fetchImpl(url, {
      headers: { "user-agent": "tinysports-score-proxy" },
      signal: AbortSignal.timeout(PREDICTOR_TIMEOUT_MS)
    });
    return response.ok ? [id, await response.json()] : null;
  }));

  return {
    ...scoreboard,
    predictors: Object.fromEntries(results.map((result) => result.value).filter(Boolean))
  };
}

export async function fetchLeagueTeams(league, fetchImpl = fetch) {
  const baseURL = TEAM_URLS[league];

  if (!baseURL) {
    throw new Error("Unsupported league");
  }

  const url = new URL(baseURL);
  url.searchParams.set("limit", "1000");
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

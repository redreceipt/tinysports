import { fetchMarketOdds } from "./lib/markets.js";
import { getProvider } from "./lib/provider.js";

const VALID_LEAGUES = new Set(["nfl", "nba", "mlb", "cfb", "cbb", "ufc"]);
const VALID_DATE = /^\d{8}(-\d{8})?$/;
const LIVE_CACHE_CONTROL = "s-maxage=15, stale-while-revalidate=15";
const TODAY_CACHE_CONTROL = "s-maxage=120, stale-while-revalidate=300";
const FUTURE_CACHE_CONTROL = "s-maxage=1800, stale-while-revalidate=3600";
const HISTORICAL_CACHE_CONTROL = "s-maxage=86400, stale-while-revalidate=604800";

function currentEasternDateString(now = new Date()) {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/New_York",
    year: "numeric",
    month: "2-digit",
    day: "2-digit"
  }).format(now).replaceAll("-", "");
}

function cacheControlForScoreboard(scoreboard, requestedDate) {
  const games = scoreboard?.games ?? [];

  if (games.some((game) => game.status === "live")) {
    return LIVE_CACHE_CONTROL;
  }

  const today = currentEasternDateString();
  const effectiveDate = requestedDate ?? today;
  const [startDate, requestedEndDate] = effectiveDate.split("-");
  const endDate = requestedEndDate ?? startDate;
  const earliestDate = startDate < endDate ? startDate : endDate;
  const latestDate = startDate < endDate ? endDate : startDate;

  if (latestDate < today) {
    return HISTORICAL_CACHE_CONTROL;
  }

  if (earliestDate > today) {
    return FUTURE_CACHE_CONTROL;
  }

  return TODAY_CACHE_CONTROL;
}

function json(res, statusCode, body) {
  res.statusCode = statusCode;
  res.setHeader("Content-Type", "application/json; charset=utf-8");
  res.end(JSON.stringify(body));
}

export default async function handler(req, res) {
  if (req.method && req.method !== "GET") {
    return json(res, 405, { error: "Method not allowed." });
  }

  const league = String(req.query?.league || "").toLowerCase();
  const date = req.query?.date == null ? undefined : String(req.query.date);

  if (!VALID_LEAGUES.has(league)) {
    return json(res, 400, { error: "League must be nfl, nba, mlb, cfb, cbb, or ufc." });
  }

  if (date != null && !VALID_DATE.test(date)) {
    return json(res, 400, { error: "Date must be in YYYYMMDD or YYYYMMDD-YYYYMMDD format." });
  }

  try {
    const provider = getProvider();
    const payload = await provider.fetchLeagueScoreboard(league, { date });
    // The first pass only supplies teams and start times for market matching.
    const odds = await fetchMarketOdds(provider.normalizeScoreboard(payload, league));
    const normalized = provider.normalizeScoreboard({ ...payload, odds }, league);

    res.setHeader("Cache-Control", cacheControlForScoreboard(normalized, date));
    return json(res, 200, normalized);
  } catch (error) {
    if (error instanceof Error && error.message === "Invalid date") {
      return json(res, 400, { error: "Date must be in YYYYMMDD or YYYYMMDD-YYYYMMDD format." });
    }

    if (process.env.TINYSPORTS_DIAGNOSTICS !== "off") {
      console.error(`[tinysports scores] league=${league} failed:`, error instanceof Error ? error.message : error);
    }
    return json(res, 502, {
      error: "Unable to load scores right now."
    });
  }
}

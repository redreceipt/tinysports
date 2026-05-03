import { normalizeScoreboard } from "./lib/normalize.js";
import { fetchLeagueScoreboard } from "./lib/upstream.js";

const VALID_LEAGUES = new Set(["nfl", "nba", "mlb", "cfb", "cbb"]);
const VALID_DATE = /^\d{8}$/;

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
    return json(res, 400, { error: "League must be nfl, nba, mlb, cfb, or cbb." });
  }

  if (date != null && !VALID_DATE.test(date)) {
    return json(res, 400, { error: "Date must be in YYYYMMDD format." });
  }

  try {
    const payload = await fetchLeagueScoreboard(league, { date });
    const normalized = normalizeScoreboard(payload, league);

    res.setHeader("Cache-Control", "s-maxage=30, stale-while-revalidate=30");
    return json(res, 200, normalized);
  } catch (error) {
    return json(res, 502, {
      error: "Unable to load scores right now."
    });
  }
}

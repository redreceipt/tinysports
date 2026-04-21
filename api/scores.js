import { normalizeScoreboard } from "./lib/normalize.js";
import { fetchLeagueScoreboard } from "./lib/upstream.js";

const VALID_LEAGUES = new Set(["nfl", "nba", "mlb"]);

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

  if (!VALID_LEAGUES.has(league)) {
    return json(res, 400, { error: "League must be nfl, nba, or mlb." });
  }

  try {
    const payload = await fetchLeagueScoreboard(league);
    const normalized = normalizeScoreboard(payload, league);

    res.setHeader("Cache-Control", "s-maxage=30, stale-while-revalidate=30");
    return json(res, 200, normalized);
  } catch (error) {
    return json(res, 502, {
      error: "Unable to load scores right now."
    });
  }
}

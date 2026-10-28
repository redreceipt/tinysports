import { getProvider } from "./lib/provider.js";

const VALID_LEAGUES = new Set(["nfl", "nba", "mlb", "cfb", "cbb", "ufc"]);
const CACHE_CONTROL = "s-maxage=86400, stale-while-revalidate=604800";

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
    return json(res, 400, { error: "League must be nfl, nba, mlb, cfb, cbb, or ufc." });
  }

  try {
    const provider = getProvider();
    const payload = await provider.fetchLeagueTeams(league);
    const normalized = provider.normalizeTeams(payload, league);

    res.setHeader("Cache-Control", CACHE_CONTROL);
    return json(res, 200, normalized);
  } catch (error) {
    if (process.env.TINYSPORTS_DIAGNOSTICS !== "off") {
      console.error(`[tinysports teams] league=${league} failed:`, error instanceof Error ? error.message : error);
    }
    return json(res, 502, {
      error: "Unable to load teams right now."
    });
  }
}

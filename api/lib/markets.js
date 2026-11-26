// Kalshi game-winner markets: home win probabilities for scheduled and live games.
const API_URL = "https://api.elections.kalshi.com/trade-api/v2";
const SERIES = {
  nfl: "KXNFLGAME",
  nba: "KXNBAGAME",
  mlb: "KXMLBGAME",
  cfb: "KXNCAAFGAME",
  cbb: "KXNCAAMBGAME",
  ufc: "KXUFCFIGHT"
};
// Odds are extra, so a slow Kalshi must not hold up scores.
const TIMEOUT_MS = 500;
const DAY_MS = 86400000;
const MONTHS = "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC";

// "Iowa St." and "Iowa State Cyclones" -> "iowastate" and "iowastatecyclones".
function simplify(name) {
  return String(name ?? "").normalize("NFD").toLowerCase().replace(/\bst\.?(?=\s|$)/g, "state").replace(/[^a-z0-9&]/g, "");
}

// Kalshi codes often match ESPN abbreviations; its names are ESPN name prefixes ("New York J").
function sameTeam(team, market) {
  const name = simplify(market.yes_sub_title);
  return market.ticker.split("-").at(-1) === team.abbreviation || (name !== "" && simplify(team.name).startsWith(name));
}

function easternDay(time) {
  return Date.parse(new Intl.DateTimeFormat("en-CA", { timeZone: "America/New_York" }).format(new Date(time)));
}

// "KXNFLGAME-26NOV15NEDET" -> Eastern game day.
function tickerDay(eventTicker) {
  const [, year, month, day] = eventTicker.match(/-(\d{2})([A-Z]{3})(\d{2})/) ?? [];
  return Date.UTC(2000 + Number(year), MONTHS.indexOf(month) / 3, Number(day));
}

// Both teams must match, so a shared prefix ("Georgia" vs "Georgia State") can't pair the wrong game.
// The nearest day within one wins: ESPN dates TBD kickoffs past midnight, and MLB series repeat matchups.
function homeMarket(game, events) {
  let best = null;
  for (const [first, second, ...rest] of events) {
    const distance = Math.abs(tickerDay(first.event_ticker) - easternDay(game.startTime));
    if (!second || rest.length || !(distance <= DAY_MS) || (best && best.distance <= distance)) {
      continue;
    }

    const home = sameTeam(game.homeTeam, first) && sameTeam(game.awayTeam, second) ? first
      : sameTeam(game.homeTeam, second) && sameTeam(game.awayTeam, first) ? second : null;
    if (home) {
      best = { distance, home };
    }
  }

  return best?.home;
}

// Midpoint of the order book, or the last trade when the book is thin (Polymarket's display rule).
function price(market) {
  const bid = Number(market.yes_bid_dollars);
  const ask = Number(market.yes_ask_dollars);
  const value = bid > 0 && ask > 0 && ask - bid <= 0.1 ? (bid + ask) / 2 : Number(market.last_price_dollars);
  return value > 0 && value < 1 ? Math.round(value * 1000) / 1000 : null;
}

async function getJSON(path, fetchImpl, signal) {
  const response = await fetchImpl(`${API_URL}${path}`, {
    headers: { "user-agent": "tinysports-score-proxy" },
    signal
  });
  return response.ok ? response.json() : null;
}

// Normalized scoreboard -> { [gameId]: { now, pregame } }. Pregame is the last hourly price
// before the scheduled start, for live games only (it feeds the excitement upset bonus).
export async function fetchMarketOdds(scoreboard, fetchImpl = fetch) {
  const games = scoreboard.games.filter((game) => game.status !== "final");
  const series = SERIES[scoreboard.league];
  const odds = {};

  if (!series || games.length === 0) {
    return odds;
  }

  const signal = AbortSignal.timeout(TIMEOUT_MS);
  try {
    // shortcut: first 1000 open markets (about two weeks of CFB); follow `cursor` if a series outgrows it.
    const markets = (await getJSON(`/markets?series_ticker=${series}&status=open&limit=1000`, fetchImpl, signal))?.markets;
    const events = Object.values(Object.groupBy(Array.isArray(markets) ? markets : [], (market) => market.event_ticker));
    const live = [];

    for (const game of games) {
      const home = homeMarket(game, events);
      if (home) {
        odds[game.id] = { now: price(home), pregame: null };
        if (game.status === "live") {
          live.push({ game, ticker: home.ticker, kickoff: Date.parse(game.startTime) / 1000 });
        }
      }
    }

    if (live.length > 0) {
      const kickoffs = live.map((entry) => entry.kickoff);
      // shortcut: Kalshi caps a batch at 100 markets; split it if more games are ever live at once in one league.
      const history = (await getJSON(
        `/markets/candlesticks?market_tickers=${live.slice(0, 100).map((entry) => entry.ticker).join(",")}`
          + `&start_ts=${Math.floor(Math.min(...kickoffs)) - 3600}&end_ts=${Math.ceil(Math.max(...kickoffs))}&period_interval=60`,
        fetchImpl, signal
      ))?.markets ?? [];

      for (const { game, ticker, kickoff } of live) {
        const candle = history.find((entry) => entry.market_ticker === ticker)?.candlesticks
          ?.findLast((entry) => entry.end_period_ts <= kickoff);
        if (candle) {
          odds[game.id].pregame = price({
            yes_bid_dollars: candle.yes_bid?.close_dollars,
            yes_ask_dollars: candle.yes_ask?.close_dollars,
            last_price_dollars: candle.price?.close_dollars
          });
        }
      }
    }
  } catch {
    // Scores still ship with whatever odds arrived.
  }

  return odds;
}

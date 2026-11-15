import test from "node:test";
import assert from "node:assert/strict";

import { fetchMarketOdds } from "../lib/markets.js";

function market(eventTicker, code, name, bid, ask, last = bid) {
  return {
    event_ticker: eventTicker,
    ticker: `${eventTicker}-${code}`,
    yes_sub_title: name,
    yes_bid_dollars: String(bid),
    yes_ask_dollars: String(ask),
    last_price_dollars: String(last)
  };
}

function game(id, status, startTime, away, home) {
  return {
    id,
    status,
    startTime,
    awayTeam: { abbreviation: away[0], name: away[1] },
    homeTeam: { abbreviation: home[0], name: home[1] },
  };
}

const markets = [
  // Code match (GASO) plus name prefix ("Georgia St." vs "Georgia State Panthers").
  market("KXNCAAFGAME-26NOV14GASOGAST", "GAST", "Georgia St.", 0.6, 0.62),
  market("KXNCAAFGAME-26NOV14GASOGAST", "GASO", "Georgia Southern", 0.38, 0.4),
  // "Georgia" prefixes both teams above but must not pair with them.
  market("KXNCAAFGAME-26NOV14MIZZUGA", "UGA", "Georgia", 0.8, 0.81),
  market("KXNCAAFGAME-26NOV14MIZZUGA", "MIZZ", "Missouri", 0.19, 0.2),
  // Same matchup next day: only the nearest day counts. Thin book falls back to the last trade.
  market("KXNCAAFGAME-26NOV15TENNTXAM", "TXAM", "Texas A&M", 0.3, 0.3),
  market("KXNCAAFGAME-26NOV15TENNTXAM", "TENN", "Tennessee", 0.7, 0.7),
  market("KXNCAAFGAME-26NOV14TENNTXAM", "TXAM", "Texas A&M", 0.1, 0.9, 0.55),
  market("KXNCAAFGAME-26NOV14TENNTXAM", "TENN", "Tennessee", 0.1, 0.9, 0.45)
];

const hour = (time) => Date.parse(time) / 1000;
const candle = (time, bid, ask) => ({
  end_period_ts: hour(time),
  yes_bid: { close_dollars: String(bid) },
  yes_ask: { close_dollars: String(ask) },
  price: { close_dollars: String(ask) }
});

test("fetchMarketOdds prices scheduled and live games, with pregame prices for live ones", async () => {
  const requests = [];
  const scoreboard = {
    league: "cfb",
    games: [
      // Kicked off 12:30pm ET: the 12pm ET candle is pregame, the 1pm ET one is in-game.
      game("1", "live", "2026-11-14T17:30Z", ["GASO", "Georgia Southern Eagles"], ["GAST", "Georgia State Panthers"]),
      // 7:30pm ET Saturday is Sunday in UTC.
      game("2", "scheduled", "2026-11-15T00:30Z", ["TENN", "Tennessee Volunteers"], ["TA&M", "Texas A&M Aggies"]),
      game("3", "scheduled", "2026-11-14T20:30Z", ["MIZ", "Missouri Tigers"], ["ARK", "Arkansas Razorbacks"]),
      game("4", "final", "2026-11-14T17:00Z", ["MIZZ", "Missouri Tigers"], ["UGA", "Georgia Bulldogs"])
    ]
  };

  const odds = await fetchMarketOdds(scoreboard, async (url) => {
    requests.push(String(url));
    const history = [{
      market_ticker: "KXNCAAFGAME-26NOV14GASOGAST-GAST",
      candlesticks: [candle("2026-11-14T17:00Z", 0.7, 0.72), candle("2026-11-14T18:00Z", 0.4, 0.42)]
    }];
    return { ok: true, json: async () => ({ markets: requests.length === 1 ? markets : history }) };
  });

  assert.match(requests[0], /\/markets\?series_ticker=KXNCAAFGAME&status=open/);
  assert.match(requests[1], /\/markets\/candlesticks\?market_tickers=KXNCAAFGAME-26NOV14GASOGAST-GAST&start_ts=\d+&end_ts=\d+&period_interval=60/);
  assert.deepEqual(odds, { 1: { now: 0.61, pregame: 0.71 }, 2: { now: 0.55, pregame: null } });
});

test("fetchMarketOdds keeps what arrived when Kalshi fails, and skips all-final scoreboards", async () => {
  const live = { league: "cfb", games: [game("1", "live", "2026-11-14T17:30Z", ["GASO", "Georgia Southern"], ["GAST", "Georgia State"])] };
  let calls = 0;
  const odds = await fetchMarketOdds(live, async () => {
    calls += 1;
    if (calls > 1) {
      throw new Error("history down");
    }
    return { ok: true, json: async () => ({ markets }) };
  });
  assert.deepEqual(odds, { 1: { now: 0.61, pregame: null } });

  assert.deepEqual(await fetchMarketOdds(live, async () => {
    throw new Error("down");
  }), {});

  let called = false;
  await fetchMarketOdds({ league: "nfl", games: [] }, async () => {
    called = true;
  });
  assert.equal(called, false);
});

import test from "node:test";
import assert from "node:assert/strict";

import { withMarketOdds } from "../lib/markets.js";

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
    details: {}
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

test("withMarketOdds adds Kalshi home win probability to scheduled and live games", async () => {
  const requests = [];
  const scoreboard = {
    league: "cfb",
    games: [
      game("1", "live", "2026-11-14T17:00Z", ["GASO", "Georgia Southern Eagles"], ["GAST", "Georgia State Panthers"]),
      // 7:30pm ET Saturday is Sunday in UTC.
      game("2", "scheduled", "2026-11-15T00:30Z", ["TENN", "Tennessee Volunteers"], ["TA&M", "Texas A&M Aggies"]),
      game("3", "scheduled", "2026-11-14T20:30Z", ["MIZ", "Missouri Tigers"], ["ARK", "Arkansas Razorbacks"]),
      game("4", "final", "2026-11-14T17:00Z", ["MIZZ", "Missouri Tigers"], ["UGA", "Georgia Bulldogs"])
    ]
  };

  await withMarketOdds(scoreboard, async (url) => {
    requests.push(String(url));
    return { ok: true, json: async () => ({ markets }) };
  });

  assert.equal(requests.length, 1);
  assert.match(requests[0], /series_ticker=KXNCAAFGAME&status=open/);
  assert.deepEqual(scoreboard.games.map((entry) => entry.details.marketHomeWinProbability), [0.61, 0.55, undefined, undefined]);
});

test("withMarketOdds keeps scores when Kalshi fails or the league is all final", async () => {
  const scoreboard = {
    league: "nfl",
    games: [game("1", "scheduled", "2026-11-15T18:00Z", ["NE", "New England Patriots"], ["DET", "Detroit Lions"])]
  };

  await withMarketOdds(scoreboard, async () => {
    throw new Error("down");
  });
  assert.deepEqual(scoreboard.games[0].details, {});

  let called = false;
  await withMarketOdds({ league: "nfl", games: [] }, async () => {
    called = true;
  });
  assert.equal(called, false);
});

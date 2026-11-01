import test from "node:test";
import assert from "node:assert/strict";

import { liveExcitement, predictorSummary } from "../lib/excitement.js";
import { normalizeScoreboard } from "../lib/normalize.js";
import { fetchLeagueScoreboard } from "../lib/upstream.js";

const fourthQuarter = (clock) => ({ period: 4, displayClock: clock });

test("close late games beat close early games and late blowouts", () => {
  const closeLate = liveExcitement({ league: "nfl", status: fourthQuarter("2:00"), probability: { homeWinPercentage: 0.5 } });
  const closeEarly = liveExcitement({ league: "nfl", status: { period: 1, displayClock: "12:00" }, probability: { homeWinPercentage: 0.5 } });
  const blowoutLate = liveExcitement({ league: "nfl", status: fourthQuarter("2:00"), probability: { homeWinPercentage: 0.99 } });

  assert.ok(closeLate > closeEarly, `${closeLate} > ${closeEarly}`);
  assert.ok(closeEarly > blowoutLate, `${closeEarly} > ${blowoutLate}`);
});

test("ESPN's secondsLeft: 0 falls back to the game clock", () => {
  // ESPN's lastPlay probability reports secondsLeft: 0 for live NFL games. That 0
  // is not a real clock; it must score exactly like a probability with no clock.
  const withZero = liveExcitement({ league: "nfl", status: fourthQuarter("2:00"), probability: { homeWinPercentage: 0.5, secondsLeft: 0 } });
  const without = liveExcitement({ league: "nfl", status: fourthQuarter("2:00"), probability: { homeWinPercentage: 0.5 } });

  assert.equal(withZero, without);
});

test("a late one-score upset beats a scoreless first quarter (TEN at CIN over LAC at LAR, Nov 1)", () => {
  // Live ESPN payloads from the screenshot: TEN 36 at CIN 29 with 3:46 left in the
  // 4th (CIN was an 86% pregame favorite), LAC at LAR scoreless with 13:52 left in
  // the 1st. Both probabilities arrive with secondsLeft: 0.
  const lateUpset = liveExcitement({
    league: "nfl", status: fourthQuarter("3:46"), homeScore: 29, awayScore: 36,
    probability: { homeWinPercentage: 0.2455, secondsLeft: 0 },
    predictor: { homeWinProbability: 0.8607, matchupQuality: 46.5 }
  });
  const earlyScoreless = liveExcitement({
    league: "nfl", status: { period: 1, displayClock: "13:52" }, homeScore: 0, awayScore: 0,
    probability: { homeWinPercentage: 0.6946, secondsLeft: 0 },
    predictor: { homeWinProbability: 0.7444, matchupQuality: 61.4 }
  });

  assert.ok(lateUpset > 5 * earlyScoreless, `${lateUpset} > 5 * ${earlyScoreless}`);
});

test("overtime starting does not crater a tied game", () => {
  // Same tied game, same win probability: 0:32 left in the 4th vs the start of
  // OT. OT restarts the clock at 10:00, but one score can end it, so the score
  // may dip (a regulation snap can end the game sooner) yet must not collapse.
  const base = {
    league: "nfl", homeScore: 36, awayScore: 36,
    probability: { homeWinPercentage: 0.5, secondsLeft: 0 },
    predictor: { homeWinProbability: 0.8607, matchupQuality: 46.5 }
  };
  const lateFourth = liveExcitement({ ...base, status: fourthQuarter("0:32") });
  const overtimeStart = liveExcitement({ ...base, status: { period: 5, displayClock: "9:53" } });

  assert.ok(overtimeStart > lateFourth / 2, `${overtimeStart} > ${lateFourth} / 2`);
});

test("the bigger overtime upset beats the smaller one (TEN at CIN over ARI at DAL, Nov 1)", () => {
  // Both tied in OT on Nov 1: TEN at CIN (CIN an 86% pregame favorite, just into
  // OT) ranked below ARI at DAL (DAL a 78% favorite, 7:53 into OT, ARI holding
  // the win-probability edge). With the OT clock capped, the bigger underdog's
  // boost decides it.
  const titans = liveExcitement({
    league: "nfl", status: { period: 5, displayClock: "9:30" }, homeScore: 36, awayScore: 36,
    probability: { homeWinPercentage: 0.52, secondsLeft: 0 },
    predictor: { homeWinProbability: 0.8607, matchupQuality: 46.5 }
  });
  const cardinals = liveExcitement({
    league: "nfl", status: { period: 5, displayClock: "7:53" }, homeScore: 30, awayScore: 30,
    probability: { homeWinPercentage: 0.40, secondsLeft: 0 },
    predictor: { homeWinProbability: 0.78381, matchupQuality: 42.44 }
  });

  assert.ok(titans > cardinals, `${titans} > ${cardinals}`);
});

test("underdogs outperforming their pregame odds get a boost", () => {
  const base = { league: "cfb", status: fourthQuarter("7:00"), probability: { homeWinPercentage: 0.4 } };
  const expected = liveExcitement({ ...base, predictor: { homeWinProbability: 0.4, matchupQuality: 50 } });
  const upset = liveExcitement({ ...base, predictor: { homeWinProbability: 0.96, matchupQuality: 50 } });

  assert.ok(upset > expected, `${upset} > ${expected}`);
});

test("a big underdog leading counts as a big upset (USC over #2 OSU, Oct 31)", () => {
  const state = { league: "cfb", status: { period: 2 }, probability: { homeWinPercentage: 0.5392, secondsLeft: 2376 } };
  const upset = liveExcitement({ ...state, predictor: { homeWinProbability: 0.1728, matchupQuality: 94 } });
  const evenMatchup = liveExcitement({ ...state, predictor: { homeWinProbability: 0.5, matchupQuality: 94 } });

  assert.ok(upset >= 2.5 * evenMatchup, `${upset} >= 2.5 * ${evenMatchup}`);
});

test("without ESPN win probability, a favorite leading is not an upset (#1 MIA up 7 at UNC, Oct 31)", () => {
  const favoriteLeading = liveExcitement({
    league: "cfb", status: { period: 2, displayClock: "7:41" }, homeScore: 7, awayScore: 14,
    predictor: { homeWinProbability: 0.1014, matchupQuality: 50 }
  });
  const sameGameNoUpsetTerm = liveExcitement({
    league: "cfb", status: { period: 2, displayClock: "7:41" }, homeScore: 7, awayScore: 14,
    predictor: { homeWinProbability: 0.5, matchupQuality: 50 }
  });

  assert.ok(favoriteLeading < sameGameNoUpsetTerm, `${favoriteLeading} < ${sameGameNoUpsetTerm}`);
});

test("better matchups rank higher at the same game state", () => {
  const base = { league: "nba", status: fourthQuarter("5:00"), probability: { homeWinPercentage: 0.6 } };

  assert.ok(
    liveExcitement({ ...base, predictor: { homeWinProbability: 0.6, matchupQuality: 90 } })
      > liveExcitement({ ...base, predictor: { homeWinProbability: 0.6, matchupQuality: 10 } })
  );
});

test("score margin stands in when ESPN has no win probability", () => {
  const tied = liveExcitement({ league: "mlb", status: { period: 9, type: { shortDetail: "Bot 9th" } }, homeScore: 3, awayScore: 3 });
  const rout = liveExcitement({ league: "mlb", status: { period: 9, type: { shortDetail: "Bot 9th" } }, homeScore: 12, awayScore: 1 });

  assert.ok(tied > rout, `${tied} > ${rout}`);
  assert.equal(liveExcitement({ league: "ufc", status: { period: 2 } }), null);
});

test("predictorSummary reads pregame win probability from either side", () => {
  const stats = (entries) => ({ statistics: Object.entries(entries).map(([name, value]) => ({ name, value })) });

  assert.deepEqual(
    predictorSummary({ homeTeam: stats({ gameProjection: 81.8, matchupQuality: 92.5 }), awayTeam: stats({}) }),
    { homeWinProbability: 0.818, matchupQuality: 92.5 }
  );
  assert.deepEqual(
    predictorSummary({ homeTeam: {}, awayTeam: stats({ gameProjection: 59.4, matchupQuality: 34.6 }) }),
    { homeWinProbability: 0.406, matchupQuality: 34.6 }
  );
  assert.deepEqual(predictorSummary(undefined), { homeWinProbability: null, matchupQuality: null });
});

function event(id, state, homeWinPercentage) {
  return {
    id,
    date: "2026-10-31T19:30:00Z",
    status: { period: 4, displayClock: "6:52", type: { state, shortDetail: "6:52 - 4th" } },
    competitions: [{
      competitors: [
        { homeAway: "home", score: "10", team: { abbreviation: `H${id}` } },
        { homeAway: "away", score: "13", team: { abbreviation: `A${id}` } }
      ],
      situation: homeWinPercentage == null ? undefined : { lastPlay: { probability: { homeWinPercentage } } }
    }]
  };
}

test("normalizeScoreboard scores live games only", () => {
  const { games } = normalizeScoreboard({ events: [event("1", "in", 0.6), event("2", "pre")] }, "cfb");

  assert.equal(typeof games[0].excitement, "number");
  assert.equal(games[1].excitement, null);
});

test("fetchLeagueScoreboard adds predictors for live games and tolerates failures", async () => {
  const requested = [];
  const scoreboard = await fetchLeagueScoreboard("cfb", { date: "20261031" }, async (url) => {
    requested.push(url.pathname);
    if (url.hostname === "site.api.espn.com") {
      return { ok: true, json: async () => ({ events: [event("1", "in", 0.6), event("2", "in", 0.5), event("3", "post")] }) };
    }
    if (url.pathname.includes("/events/2/")) {
      throw new Error("predictor timeout");
    }
    return { ok: true, json: async () => ({ homeTeam: { statistics: [{ name: "gameProjection", value: 90 }] } }) };
  });

  assert.deepEqual(
    requested.filter((path) => path.endsWith("/predictor")),
    [
      "/v2/sports/football/leagues/college-football/events/1/competitions/1/predictor",
      "/v2/sports/football/leagues/college-football/events/2/competitions/2/predictor"
    ]
  );
  assert.deepEqual(Object.keys(scoreboard.predictors), ["1"]);
  assert.equal(normalizeScoreboard(scoreboard, "cfb").games.length, 3);
});

import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs/promises";

import handler from "../scores.js";
import teamsHandler from "../teams.js";
import { normalizeScoreboard, normalizeTeams } from "../lib/normalize.js";
import { fetchLeagueScoreboard, fetchLeagueTeams } from "../lib/upstream.js";

async function loadFixture(name) {
  const raw = await fs.readFile(new URL(`../fixtures/${name}`, import.meta.url), "utf8");
  return JSON.parse(raw);
}

function currentEasternDateString(now = new Date()) {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/New_York",
    year: "numeric",
    month: "2-digit",
    day: "2-digit"
  }).format(now).replaceAll("-", "");
}

function shiftEasternDateString(offsetDays, now = new Date()) {
  return currentEasternDateString(new Date(now.getTime() + offsetDays * 86400000));
}

function eventWithState(state) {
  return {
    id: `event-${state}`,
    date: "2026-04-25T00:00:00Z",
    status: {
      type: {
        state,
        shortDetail: state === "post" ? "Final" : "Preview"
      }
    },
    competitions: [{ competitors: [] }]
  };
}

function createResponseRecorder() {
  return {
    headers: {},
    statusCode: 200,
    body: "",
    setHeader(key, value) {
      this.headers[key] = value;
    },
    end(value) {
      this.body = value;
    }
  };
}

async function runHandlerWithPayload(payload, query) {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () => ({
    ok: true,
    async json() {
      return payload;
    }
  });

  try {
    const response = createResponseRecorder();
    await handler({ method: "GET", query }, response);
    return response;
  } finally {
    globalThis.fetch = originalFetch;
  }
}

async function runTeamsHandlerWithPayload(payload, query) {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () => ({
    ok: true,
    async json() {
      return payload;
    }
  });

  try {
    const response = createResponseRecorder();
    await teamsHandler({ method: "GET", query }, response);
    return response;
  } finally {
    globalThis.fetch = originalFetch;
  }
}

test("normalizeScoreboard maps NFL events to compact response", async () => {
  const payload = await loadFixture("espn-nfl.json");
  const result = normalizeScoreboard(payload, "nfl");

  assert.equal(result.league, "nfl");
  assert.equal(result.games.length, 2);
  assert.equal(result.games[0].status, "live");
  assert.equal(result.games[0].homeTeam.abbreviation, "NE");
  assert.equal(result.games[1].status, "scheduled");
});

test("live football ignores stale quarter ordinals from ESPN", () => {
  const event = eventWithState("in");
  event.status.period = 2;
  event.status.type.shortDetail = "End of 4th";
  const game = () => normalizeScoreboard({ events: [event] }, "cfb").games[0];
  assert.equal(game().status, "live");
  assert.equal(game().displayClock, "End of 2nd");

  event.status.period = 4;
  assert.equal(game().displayClock, "End of 4th");

  event.status.period = undefined;
  assert.equal(game().displayClock, "End of 4th");

  event.status.period = 2;
  event.status.type.shortDetail = "8:21 - 2nd";
  assert.equal(game().displayClock, "8:21 - 2nd");
});

test("game alerts require an explicitly scheduled, confirmed start time", () => {
  const event = eventWithState("pre");
  event.status.type.name = "STATUS_SCHEDULED";
  event.competitions[0].timeValid = true;
  const confirmed = () => normalizeScoreboard({ events: [event] }, "nfl").games[0].startTimeConfirmed;
  assert.equal(confirmed(), true);
  for (const name of ["STATUS_POSTPONED", "STATUS_CANCELED", "STATUS_DELAYED", "STATUS_FINAL", undefined]) {
    event.status.type.name = name;
    assert.equal(confirmed(), false);
  }
  event.status.type.name = "STATUS_SCHEDULED";
  for (const timeValid of [false, undefined]) {
    event.competitions[0].timeValid = timeValid;
    assert.equal(confirmed(), false);
  }
});

test("normalizeScoreboard maps NBA final games", async () => {
  const payload = await loadFixture("espn-nba.json");
  const result = normalizeScoreboard(payload, "nba");

  assert.equal(result.games[0].status, "final");
  assert.equal(result.games[0].awayTeam.abbreviation, "NY");
});

test("normalizeTeams maps ESPN teams to selectable favorites", () => {
  const result = normalizeTeams({
    sports: [{
      leagues: [{
        teams: [
          { team: { abbreviation: "DUKE", displayName: "Duke Blue Devils", isActive: true } },
          { team: { abbreviation: "CLEM", displayName: "Clemson Tigers", isActive: true } }
        ]
      }]
    }]
  }, "cbb");

  assert.equal(result.league, "cbb");
  assert.deepEqual(result.teams.map((team) => team.id), ["CLEM", "DUKE"]);
});

test("normalizeScoreboard maps MLB games", async () => {
  const payload = await loadFixture("espn-mlb.json");
  const result = normalizeScoreboard(payload, "mlb");

  assert.equal(result.league, "mlb");
  assert.equal(result.games.length, 2);
  assert.equal(result.games[0].status, "final");
  assert.equal(result.games[0].homeTeam.abbreviation, "NYY");
  assert.equal(result.games[1].status, "live");
  assert.equal(result.games[1].displayClock, "Bot 7th");
});

test("handler rejects invalid leagues", async () => {
  const response = createResponseRecorder();

  await handler({ method: "GET", query: { league: "hockey" } }, response);

  assert.equal(response.statusCode, 400);
  assert.match(response.body, /nfl, nba, mlb, cfb, cbb, or ufc/i);
});

test("handler rejects invalid dates", async () => {
  const response = createResponseRecorder();

  await handler({ method: "GET", query: { league: "nba", date: "2026-04-25" } }, response);

  assert.equal(response.statusCode, 400);
  assert.match(response.body, /yyyymmdd/i);
});

test("teams handler returns normalized team catalogs", async () => {
  const response = await runTeamsHandlerWithPayload({
    sports: [{
      leagues: [{
        teams: [
          { team: { abbreviation: "CLEM", displayName: "Clemson Tigers", isActive: true } }
        ]
      }]
    }]
  }, { league: "cbb" });

  assert.equal(response.statusCode, 200);
  assert.equal(response.headers["Cache-Control"], "s-maxage=86400, stale-while-revalidate=604800");
  assert.match(response.body, /Clemson Tigers/);
});

test("normalizeScoreboard flattens UFC fight cards to one game per fight", async () => {
  const payload = await loadFixture("espn-ufc.json");
  const result = normalizeScoreboard(payload, "ufc");

  assert.equal(result.league, "ufc");
  assert.equal(result.games.length, 2);
  assert.equal(result.games[0].status, "final");
  assert.equal(result.games[0].homeTeam.name, "Yazmin Jauregui");
  assert.equal(result.games[0].awayTeam.name, "Vanessa Demopoulos");
  assert.equal(result.games[0].homeTeam.winner, true);
  assert.equal(result.games[0].awayTeam.winner, false);
  assert.equal(result.games[0].homeTeam.id, "5063403");
  assert.equal(result.games[0].awayTeam.id, "4683395");
  assert.equal(result.games[1].status, "scheduled");
});

test("normalizeScoreboard adds game detail fields", () => {
  const competitor = (homeAway, abbreviation, extra) => ({
    id: abbreviation, homeAway, team: { abbreviation }, score: "3",
    records: [{ type: "total", summary: "5-2" }], curatedRank: { current: 99 }, ...extra
  });
  const mlb = normalizeScoreboard({
    events: [{
      id: "mlb",
      status: { type: { state: "in", shortDetail: "Bot 7th" } },
      competitions: [{
        venue: { fullName: "Fenway Park", address: { city: "Boston", state: "MA" } },
        broadcasts: [{ names: ["Fox"] }, { names: ["Fox", "MLB.tv"] }],
        situation: { balls: 2, strikes: 1, outs: 1, onFirst: true, onThird: true, lastPlay: { text: "Single to left." } },
        competitors: [
          competitor("home", "BOS", { hits: 8, errors: 0, linescores: [{ displayValue: "1" }], curatedRank: { current: 4 } }),
          competitor("away", "NYY")
        ]
      }]
    }]
  }, "mlb").games[0];

  assert.deepEqual(
    { record: mlb.homeTeam.record, rank: mlb.homeTeam.rank, linescores: mlb.homeTeam.linescores, hits: mlb.homeTeam.hits },
    { record: "5-2", rank: 4, linescores: ["1"], hits: 8 }
  );
  assert.equal(mlb.awayTeam.rank, null);
  assert.equal(mlb.details.venue, "Fenway Park");
  assert.equal(mlb.details.location, "Boston, MA");
  assert.equal(mlb.details.broadcast, "Fox, MLB.tv");
  assert.equal(mlb.details.situation, "2-1, 1 out · On 1st, 3rd");
  assert.equal(mlb.details.lastPlay, "Single to left.");

  const nba = normalizeScoreboard({
    events: [{
      id: "nba",
      status: { type: { state: "in" } },
      competitions: [{
        situation: { lastPlay: { text: "Tyrese Maxey misses shot", team: { id: "20" } } },
        competitors: [
          { id: "30", homeAway: "home", team: { abbreviation: "CHA" } },
          { id: "20", homeAway: "away", team: { abbreviation: "PHI" } }
        ]
      }]
    }]
  }, "nba").games[0];

  assert.equal(nba.details.lastPlay, "PHI · Tyrese Maxey misses shot");
  assert.equal(nba.details.possession, null);

  const nfl = normalizeScoreboard({
    events: [{
      id: "nfl",
      status: { type: { state: "pre" } },
      competitions: [{
        odds: [{ details: "KC -3.5", overUnder: 47.5 }],
        leaders: [{ shortDisplayName: "PASS", leaders: [{ displayValue: "300 YDS", athlete: { shortName: "P. Mahomes" }, team: { id: "KC" } }] }],
        competitors: [competitor("home", "KC"), competitor("away", "BAL")]
      }]
    }]
  }, "nfl").games[0];

  assert.equal(nfl.details.odds, "KC -3.5 · O/U 47.5");

  const chance = (now) => normalizeScoreboard({
    events: [{ id: "nfl", status: { type: { state: "pre" } }, competitions: [{ competitors: [competitor("home", "KC"), competitor("away", "BAL")] }] }],
    odds: { nfl: { now } }
  }, "nfl").games[0].details.homeWinProbability;
  assert.deepEqual([chance(0.995), chance(0.004), chance(0.61), chance(null)], [0.99, 0.01, 0.61, null]);
  assert.deepEqual(nfl.details.leaders, [{ label: "PASS · KC", name: "P. Mahomes", detail: "300 YDS" }]);

  const fight = normalizeScoreboard({
    events: [{
      name: "UFC 333",
      competitions: [{
        type: { abbreviation: "Featherweight" },
        status: { period: 2, displayClock: "4:54", type: { state: "post" } },
        details: [{ type: { text: "Round End" } }, { type: { text: "Unofficial Winner Kotko" } }],
        competitors: [{ id: "1", order: 1, athlete: { displayName: "A" }, records: [{ summary: "29-4-0" }] }]
      }]
    }]
  }, "ufc").games[0];

  assert.equal(fight.details.note, "Featherweight");
  assert.equal(fight.details.event, "UFC 333");
  assert.equal(fight.details.result, "KO/TKO · R2 4:54");
  assert.equal(fight.awayTeam.record, "29-4-0");
});

test("normalizeScoreboard reports possession and drive for live football", () => {
  const game = (lastPlay, situation) => normalizeScoreboard({
    events: [{
      id: "cfb",
      status: { type: { state: "in" } },
      competitions: [{
        situation: { downDistanceText: "4th & 20 at OKST 21", possession: "66", isRedZone: false, lastPlay, ...situation },
        competitors: [
          { id: "66", homeAway: "home", team: { abbreviation: "ISU" }, score: "21" },
          { id: "197", homeAway: "away", team: { abbreviation: "OKST" }, score: "21" }
        ]
      }]
    }]
  }, "cfb").games[0].details;

  const details = game({
    text: " Pass incomplete",
    team: { id: "66" },
    drive: { description: "6 plays, 45 yards, 2:31" }
  });

  assert.deepEqual(
    [details.situation, details.lastPlay, details.possession, details.redZone, details.drive],
    ["ISU ball · 4th & 20 at OKST 21", "Pass incomplete", "ISU", false, "6 plays, 45 yards, 2:31"]
  );

  const kickoff = game({ text: "Kickoff", drive: { description: "0 plays, 0 yards, 0:00" } }, { isRedZone: true });
  assert.deepEqual([kickoff.lastPlay, kickoff.drive, kickoff.redZone], ["Kickoff", null, true]);
});

test("normalizeScoreboard preserves indeterminate UFC outcomes as null", () => {
  const result = normalizeScoreboard({
    events: [{
      id: "draw-card",
      date: "2026-09-26T21:00Z",
      competitions: [{
        id: "draw-fight",
        status: { type: { state: "post", shortDetail: "Final" } },
        competitors: [
          { id: "1", athlete: { displayName: "Fighter A", shortName: "F. A" } },
          { id: "2", athlete: { displayName: "Fighter B", shortName: "F. B" } }
        ]
      }]
    }]
  }, "ufc");

  assert.equal(result.games[0].homeTeam.winner, null);
  assert.equal(result.games[0].awayTeam.winner, null);
});

test("ufc scoreboard and teams endpoints accept the league", async () => {
  const payload = await loadFixture("espn-ufc.json");
  const scores = await runHandlerWithPayload(payload, { league: "ufc" });
  assert.equal(scores.statusCode, 200);
  assert.match(scores.body, /Yazmin Jauregui/);

  const teams = await runTeamsHandlerWithPayload({ sports: [{ leagues: [{ teams: [] }] }] }, { league: "ufc" });
  assert.equal(teams.statusCode, 200);
});

test("handler uses a short cache header for live scoreboards", async () => {
  const response = await runHandlerWithPayload(
    { events: [eventWithState("in")] },
    { league: "nfl", date: "20200101" }
  );

  assert.equal(response.statusCode, 200);
  assert.equal(response.headers["Cache-Control"], "s-maxage=15, stale-while-revalidate=15");
});

test("handler uses a moderate cache header for scheduled games today", async () => {
  const response = await runHandlerWithPayload(
    { events: [eventWithState("pre")] },
    { league: "nba", date: currentEasternDateString() }
  );

  assert.equal(response.statusCode, 200);
  assert.equal(response.headers["Cache-Control"], "s-maxage=120, stale-while-revalidate=300");
});

test("handler uses today cache header for date ranges containing today", async () => {
  const response = await runHandlerWithPayload(
    { events: [eventWithState("pre")] },
    { league: "nba", date: `${shiftEasternDateString(-2)}-${shiftEasternDateString(2)}` }
  );

  assert.equal(response.statusCode, 200);
  assert.equal(response.headers["Cache-Control"], "s-maxage=120, stale-while-revalidate=300");
});

test("handler rejects oversized date ranges", async () => {
  const response = createResponseRecorder();

  await handler({ method: "GET", query: { league: "nba", date: "20200101-20200301" } }, response);

  assert.equal(response.statusCode, 400);
  assert.match(response.body, /yyyymmdd/i);
});

test("handler merges per-day games for date ranges", async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url) => ({
    ok: true,
    async json() {
      const dates = url.searchParams.get("dates");
      return { events: [{ ...eventWithState("post"), id: `game-${dates}` }] };
    }
  });

  try {
    const response = createResponseRecorder();
    await handler({ method: "GET", query: { league: "nfl", date: "20200101-20200102" } }, response);

    assert.equal(response.statusCode, 200);
    assert.deepEqual(JSON.parse(response.body).games.map((game) => game.id), ["game-20200101", "game-20200102"]);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("fetchLeagueScoreboard fans date ranges out into per-day requests", async () => {
  const requestedDates = [];

  const result = await fetchLeagueScoreboard(
    "nfl",
    { date: "20260920-20260922" },
    async (url) => {
      const dates = url.searchParams.get("dates");
      requestedDates.push(dates);
      return {
        ok: true,
        async json() {
          return { events: [{ id: `game-${dates}` }] };
        }
      };
    }
  );

  assert.deepEqual(requestedDates, ["20260920", "20260921", "20260922"]);
  assert.deepEqual(result.events.map((event) => event.id), ["game-20260920", "game-20260921", "game-20260922"]);
});

test("fetchLeagueScoreboard normalizes reversed ranges and dedupes games", async () => {
  const requestedDates = [];

  const result = await fetchLeagueScoreboard(
    "nba",
    { date: "20260922-20260920" },
    async (url) => {
      requestedDates.push(url.searchParams.get("dates"));
      return {
        ok: true,
        async json() {
          return { events: [{ id: "same-game" }] };
        }
      };
    }
  );

  assert.deepEqual(requestedDates, ["20260920", "20260921", "20260922"]);
  assert.deepEqual(result.events.map((event) => event.id), ["same-game"]);
});

test("fetchLeagueScoreboard rejects oversized and impossible ranges", async () => {
  const okFetch = async () => ({
    ok: true,
    async json() {
      return { events: [] };
    }
  });

  await assert.rejects(fetchLeagueScoreboard("nfl", { date: "20200101-20200301" }, okFetch), /Invalid date/);
  await assert.rejects(fetchLeagueScoreboard("nfl", { date: "20261301-20261305" }, okFetch), /Invalid date/);
});

test("handler uses a long cache header for historical final scoreboards", async () => {
  const response = await runHandlerWithPayload(
    { events: [eventWithState("post")] },
    { league: "nba", date: "20200101" }
  );

  assert.equal(response.statusCode, 200);
  assert.equal(response.headers["Cache-Control"], "s-maxage=86400, stale-while-revalidate=604800");
});

test("handler does not cache yesterday’s empty football board as historical", async () => {
  const today = currentEasternDateString();
  const previousDay = new Date(Date.UTC(
    Number(today.slice(0, 4)), Number(today.slice(4, 6)) - 1, Number(today.slice(6, 8)) - 1
  )).toISOString().slice(0, 10).replaceAll("-", "");
  const response = await runHandlerWithPayload({ events: [] }, { league: "nfl", date: previousDay });

  assert.equal(response.statusCode, 200);
  assert.equal(response.headers["Cache-Control"], "s-maxage=15, stale-while-revalidate=15");
});

test("handler uses a future cache header for empty future scoreboards", async () => {
  const response = await runHandlerWithPayload(
    { events: [] },
    { league: "mlb", date: "29990101" }
  );

  assert.equal(response.statusCode, 200);
  assert.equal(response.headers["Cache-Control"], "s-maxage=1800, stale-while-revalidate=3600");
});

test("fetchLeagueScoreboard omits dates for default scoreboards", async () => {
  let requestedURL = null;

  await fetchLeagueScoreboard(
    "nba",
    {},
    async (url) => {
      requestedURL = url;
      return {
        ok: true,
        async json() {
          return { events: [] };
        }
      };
    }
  );

  assert.ok(requestedURL instanceof URL);
  assert.equal(requestedURL.searchParams.has("dates"), false);
});

test("fetchLeagueScoreboard includes CFB postseason discovery during offseason", async () => {
  const requestedDates = [];

  const result = await fetchLeagueScoreboard(
    "cfb",
    { now: new Date("2026-05-04T12:00:00Z") },
    async (url) => {
      const dates = url.searchParams.get("dates");
      requestedDates.push(dates);

      return {
        ok: true,
        async json() {
          if (dates == null) {
            return { events: [{ id: "future-game", date: "2026-09-05T04:00Z" }] };
          }

          if (dates === "20260120") {
            return { events: [{ id: "championship", date: "2026-01-20T00:30Z" }] };
          }

          return { events: [] };
        }
      };
    }
  );

  assert.equal(requestedDates[0], null);
  assert.equal(requestedDates.length, 32);
  assert.equal(requestedDates[1], "20260101");
  assert.equal(requestedDates[31], "20260131");
  assert.deepEqual(result.events.map((event) => event.id), ["future-game", "championship"]);
});

test("fetchLeagueScoreboard keeps primary scoreboard when CFB discovery fails", async () => {
  const result = await fetchLeagueScoreboard(
    "cfb",
    { now: new Date("2026-05-04T12:00:00Z") },
    async (url) => {
      if (url.searchParams.has("dates")) {
        return { ok: false, status: 502 };
      }

      return {
        ok: true,
        async json() {
          return { events: [{ id: "future-game", date: "2026-09-05T04:00Z" }] };
        }
      };
    }
  );

  assert.deepEqual(result.events.map((event) => event.id), ["future-game"]);
});

test("fetchLeagueScoreboard uses an explicit requested date", async () => {
  let requestedURL = null;

  await fetchLeagueScoreboard(
    "nfl",
    { date: "20260425" },
    async (url) => {
      requestedURL = url;
      return {
        ok: true,
        async json() {
          return { events: [] };
        }
      };
    }
  );

  assert.ok(requestedURL instanceof URL);
  assert.equal(requestedURL.searchParams.get("dates"), "20260425");
});

test("fetchLeagueScoreboard requests all college games, not just Top 25", async () => {
  const groups = {};

  for (const league of ["cbb", "cfb"]) {
    await fetchLeagueScoreboard(league, { date: "20261106" }, async (url) => {
      groups[league] = url.searchParams.get("groups");
      return { ok: true, async json() { return { events: [] }; } };
    });
  }

  assert.deepEqual(groups, { cbb: "50", cfb: "80" });
});

test("fetchLeagueTeams requests an expanded team catalog", async () => {
  let requestedURL = null;

  await fetchLeagueTeams(
    "cbb",
    async (url) => {
      requestedURL = url;
      return {
        ok: true,
        async json() {
          return { sports: [] };
        }
      };
    }
  );

  assert.ok(requestedURL instanceof URL);
  assert.equal(requestedURL.pathname.endsWith("/teams"), true);
  assert.equal(requestedURL.searchParams.get("limit"), "1000");
});

test("broadcast context prioritizes US national TV, deduplicates, and falls back to the fight listing", () => {
  const event = eventWithState("in");
  const comp = event.competitions[0];
  const geo = (shortName, medium, market, region = "us") =>
    ({ type: { shortName: medium }, market: { type: market }, media: { shortName }, region });
  comp.broadcasts = [{ market: "home", names: ["Local Sports"] }, { market: "national", names: ["espn"] }];
  comp.geoBroadcasts = [geo("Radio", "Radio", "National"), geo("ESPN", "TV", "National"),
    geo("CBC", "TV", "National", "ca"), geo("Local Sports", "TV", "Home")];
  const details = normalizeScoreboard({ events: [event] }, "nba").games[0].details;
  assert.equal(details.primaryBroadcast, "ESPN");
  assert.equal(details.broadcast, "ESPN, Local Sports");
  const fight = { ...comp, id: "fight", status: event.status, broadcasts: [], geoBroadcasts: [],
    broadcast: "ESPN+", format: { regulation: { periods: 5 } }, type: { abbreviation: "Heavyweight" } };
  const fightDetails = normalizeScoreboard({ events: [{ ...event, competitions: [fight] }] }, "ufc").games[0].details;
  assert.equal(fightDetails.primaryBroadcast, "ESPN+");
  assert.equal(fightDetails.scheduledRounds, 5);
  assert.equal(fightDetails.note, "Heavyweight");
});

test("watch links open each app once, and only national TV allows live TV services", () => {
  const event = { ...eventWithState("pre"), id: "401" };
  const comp = event.competitions[0];
  const geo = (shortName, medium, market) =>
    ({ type: { shortName: medium }, market: { type: market }, media: { shortName }, region: "us" });
  const details = (league) => normalizeScoreboard({ events: [event] }, league).games[0].details;

  comp.geoBroadcasts = [geo("ESPN+", "Streaming", "National"), geo("ABC", "TV", "National"),
    geo("CBS", "TV", "National"), geo("Paramount+", "Streaming", "National"), geo("Local Sports", "TV", "Home")];
  assert.deepEqual(details("cfb").watchLinks, [
    { name: "ESPN", url: "https://www.espn.com/college-football/game/_/gameId/401" },
    { name: "Paramount+", url: "https://www.paramountplus.com/live-tv" }
  ]);
  assert.equal(details("cfb").nationalTV, true);
  // Local channels vary by market, so YouTube TV opens the network page.
  assert.deepEqual(details("cfb").liveTVLinks, { youTubeTV: "https://tv.youtube.com/browse/UCR_vKwOOcqnoe7hmGmWydNw" });

  comp.geoBroadcasts = [geo("ESPN+", "Streaming", "National"), geo("ESPN2", "TV", "National")];
  assert.deepEqual(details("cbb").liveTVLinks, { youTubeTV: "https://tv.youtube.com/watch/-4oogRppJZU?vp=0gEEEgIwAQ%3D%3D" });

  comp.geoBroadcasts = [geo("Prime Video", "Streaming", "National"), geo("Fox", "TV", "Home")];
  assert.deepEqual(details("nfl").watchLinks, [
    { name: "Prime Video", url: "https://www.primevideo.com/storefront/sports" },
    { name: "Fox One", url: "https://www.foxone.com/" }
  ]);
  assert.equal(details("nfl").nationalTV, null);

  // ESPN has no game page for fights, and unknown networks get no link.
  comp.geoBroadcasts = [geo("ESPN+", "Streaming", "National"), geo("Local Sports", "TV", "Home")];
  assert.equal(details("ufc").watchLinks, null);
  assert.equal(details("ufc").liveTVLinks, null);
});

test("football spot uses the labeled field side, never the raw absolute yard line", () => {
  const event = eventWithState("in");
  const comp = event.competitions[0];
  comp.competitors = [{ id: "1", homeAway: "home", team: { abbreviation: "CLE" } }];
  comp.situation = { downDistanceText: "3rd & 2 at BUF 17", possession: 1, yardLine: 83 };
  for (const league of ["nfl", "cfb"]) {
    const details = normalizeScoreboard({ events: [event] }, league).games[0].details;
    assert.equal(details.downAndDistance, "3rd & 2");
    assert.equal(details.ballSpot, "BUF 17");
    assert.equal(details.possession, "CLE");
  }
  comp.situation = { shortDownDistanceText: "1st & 10", possessionText: "50", yardLine: 50 };
  assert.equal(normalizeScoreboard({ events: [event] }, "cfb").games[0].details.ballSpot, "50");
  comp.situation = { shortDownDistanceText: "1st & 10", yardLine: 73 };
  assert.equal(normalizeScoreboard({ events: [event] }, "nfl").games[0].details.ballSpot, null);
});

test("NBA and college team comparisons show game totals and omit season stats or missing values", () => {
  const event = eventWithState("post");
  const comp = event.competitions[0];
  const team = (homeAway, score, stats) => ({ homeAway, score,
    statistics: Object.entries(stats).map(([name, displayValue]) => ({ name, displayValue })) });
  comp.neutralSite = true;
  comp.competitors = [team("away", "102", { points: "102", fieldGoalPct: "49.9%", rebounds: "42" }),
    team("home", "99", { points: "99", fieldGoalPct: "48", rebounds: "40", assists: "20" })];
  for (const league of ["nba", "cbb"]) {
    const details = normalizeScoreboard({ events: [event] }, league).games[0].details;
    assert.deepEqual(details.teamStats, [
      { label: "Field goals", away: "49.9%", home: "48%" },
      { label: "Rebounds", away: "42", home: "40" }
    ]);
    assert.equal(details.neutralSite, true);
  }
  comp.competitors[0].statistics[0].displayValue = "2391";
  assert.deepEqual(normalizeScoreboard({ events: [event] }, "nba").games[0].details.teamStats, []);
  const scheduled = { ...event, status: eventWithState("pre").status };
  assert.equal(normalizeScoreboard({ events: [scheduled] }, "cbb").games[0].details.teamStats, null);
});

test("MLB live count does not invent missing balls and strikes", () => {
  const event = eventWithState("in");
  event.competitions[0].situation = { outs: 2, onSecond: true };
  const { details } = normalizeScoreboard({ events: [event] }, "mlb").games[0];
  assert.equal(details.situation, "2 outs · On 2nd");
});

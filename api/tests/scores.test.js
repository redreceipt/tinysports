import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs/promises";

import handler from "../scores.js";
import { normalizeScoreboard } from "../lib/normalize.js";
import { fetchLeagueScoreboard } from "../lib/upstream.js";

async function loadFixture(name) {
  const raw = await fs.readFile(new URL(`../fixtures/${name}`, import.meta.url), "utf8");
  return JSON.parse(raw);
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

test("normalizeScoreboard maps NFL events to compact response", async () => {
  const payload = await loadFixture("espn-nfl.json");
  const result = normalizeScoreboard(payload, "nfl");

  assert.equal(result.league, "nfl");
  assert.equal(result.games.length, 2);
  assert.equal(result.games[0].status, "live");
  assert.equal(result.games[0].homeTeam.abbreviation, "NE");
  assert.equal(result.games[1].status, "scheduled");
});

test("normalizeScoreboard maps NBA final games", async () => {
  const payload = await loadFixture("espn-nba.json");
  const result = normalizeScoreboard(payload, "nba");

  assert.equal(result.games[0].status, "final");
  assert.equal(result.games[0].awayTeam.abbreviation, "NY");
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
  assert.match(response.body, /nfl, nba, mlb, cfb, or cbb/i);
});

test("handler rejects invalid dates", async () => {
  const response = createResponseRecorder();

  await handler({ method: "GET", query: { league: "nba", date: "2026-04-25" } }, response);

  assert.equal(response.statusCode, 400);
  assert.match(response.body, /yyyymmdd/i);
});

test("fetchLeagueScoreboard requests the current Eastern date explicitly", async () => {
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
  assert.equal(requestedURL.searchParams.get("dates"), new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/New_York",
    year: "numeric",
    month: "2-digit",
    day: "2-digit"
  }).format(new Date()).replaceAll("-", ""));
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

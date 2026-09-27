import test from "node:test";
import assert from "node:assert/strict";

import { getActiveProviderName, getProvider, listProviders } from "../lib/provider.js";
import { espnProvider } from "../lib/providers/espn.js";

test("default provider is espn and exposes the fetch+normalize contract", () => {
  delete globalThis.process.env.SPORTS_PROVIDER;
  assert.equal(getActiveProviderName(), "espn");
  assert.equal(getProvider(), espnProvider);
  assert.deepEqual(listProviders(), ["espn"]);

  for (const method of ["fetchLeagueScoreboard", "fetchLeagueTeams", "normalizeScoreboard", "normalizeTeams"]) {
    assert.equal(typeof espnProvider[method], "function");
  }
});

test("getProvider throws for unknown providers", () => {
  assert.throws(() => getProvider("paid-feed"), /Unsupported sports provider/);
});

test("SPORTS_PROVIDER selects the active provider", () => {
  globalThis.process.env.SPORTS_PROVIDER = "espn";
  try {
    assert.equal(getProvider(), espnProvider);
  } finally {
    delete globalThis.process.env.SPORTS_PROVIDER;
  }
});

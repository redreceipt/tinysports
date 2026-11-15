// Provider registry: the API handlers talk only to a provider object, never
// directly to ESPN. Provider config lives here plus the SPORTS_PROVIDER env
// var (defaults to "espn").
//
// A provider must implement:
//   fetchLeagueScoreboard(league, options, fetchImpl) -> raw payload
//   fetchLeagueTeams(league, fetchImpl) -> raw payload
//   normalizeScoreboard(rawPayload, league) -> { league, updatedAt, games }
//     (rawPayload.odds, when present, holds market odds keyed by game id)
//   normalizeTeams(rawPayload, league) -> { league, updatedAt, teams }
//
// To add a second (e.g. paid) feed: create api/lib/providers/<name>.js
// exporting a provider object with the same shape, then register it in the
// `providers` map below. No handler changes needed.
import { espnProvider } from "./providers/espn.js";

const providers = {
  espn: espnProvider
};

export function getActiveProviderName() {
  return globalThis.process?.env?.SPORTS_PROVIDER ?? "espn";
}

export function getProvider(name = getActiveProviderName()) {
  const provider = providers[name];

  if (!provider) {
    throw new Error(`Unsupported sports provider: ${name}`);
  }

  return provider;
}

export function listProviders() {
  return Object.keys(providers);
}

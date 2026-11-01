// Live excitement = how fast the win probability is expected to swing right now,
// boosted when the pregame underdog is outperforming and for high-quality matchups.
//
// Treating the score margin as a random walk, win probability p moves at a rate
// proportional to phi(z) / sqrt(fraction of game left), where p = Phi(z). That one
// term rewards close games and late games together, so no hand-tuned weights.

// Regulation length in seconds (innings for MLB) and the typical final margin spread,
// used to estimate win probability when ESPN doesn't publish one.
const SPORTS = {
  nfl: { length: 3600, periods: 4, margin: 13.5 },
  cfb: { length: 3600, periods: 4, margin: 13.5 },
  nba: { length: 2880, periods: 4, margin: 12 },
  cbb: { length: 2400, periods: 2, margin: 11 },
  mlb: { length: 9, periods: 9, margin: 4.5 }
};

// Overtime and the final seconds floor here instead of dividing by zero.
const MIN_GAME_LEFT = 0.01;

function clockSeconds(clock) {
  const [minutes, seconds] = String(clock ?? "").split(":").map(Number);
  return (minutes || 0) * 60 + (seconds || 0);
}

function gameLeft(sport, league, status, secondsLeft) {
  const period = status?.period ?? 1;

  if (league === "mlb") {
    // Bottom halves have half an inning less to play.
    const bottom = /^(Bot|End)/.test(status?.type?.shortDetail ?? "");
    return Math.max((sport.periods - period + (bottom ? 0.5 : 1)) / sport.length, MIN_GAME_LEFT);
  }

  const periodLength = sport.length / sport.periods;
  const remaining = secondsLeft
    ?? Math.max(sport.periods - period, 0) * periodLength + clockSeconds(status?.displayClock);
  return Math.max(remaining / sport.length, MIN_GAME_LEFT);
}

export function liveExcitement({ league, status, homeScore, awayScore, probability, predictor }) {
  const sport = SPORTS[league];
  if (!sport) {
    return null;
  }

  const left = gameLeft(sport, league, status, probability?.secondsLeft);
  const espnWinProbability = probability?.homeWinPercentage;
  // Logistic approximation of the normal quantile: z = logit(p) / 1.702.
  const clamped = Math.min(Math.max(espnWinProbability ?? 0.5, 0.001), 0.999);
  const z = espnWinProbability != null
    ? Math.log(clamped / (1 - clamped)) / 1.702
    : (homeScore - awayScore) / (sport.margin * Math.sqrt(left));
  const homeWinProbability = espnWinProbability != null ? clamped : 1 / (1 + Math.exp(-1.702 * z));
  const swing = Math.exp(-z * z / 2) / Math.sqrt(left);

  const pregame = predictor?.homeWinProbability;
  const upset = pregame == null
    ? 0
    : Math.max(0, pregame < 0.5 ? homeWinProbability - pregame : pregame - homeWinProbability);
  const quality = predictor?.matchupQuality ?? 50;

  return Math.round(swing * (1 + upset) * (1 + quality / 200) * 100) / 100;
}

// ESPN predictor payload -> pregame home win probability (0-1) and matchup quality (0-100).
export function predictorSummary(payload) {
  const stat = (side, name) => payload?.[side]?.statistics?.find((entry) => entry.name === name)?.value;
  const home = stat("homeTeam", "gameProjection");
  const away = stat("awayTeam", "gameProjection");
  const homeProjection = home ?? (away == null ? null : 100 - away);

  return {
    homeWinProbability: homeProjection == null ? null : homeProjection / 100,
    matchupQuality: stat("homeTeam", "matchupQuality") ?? stat("awayTeam", "matchupQuality") ?? null
  };
}

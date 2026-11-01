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
// Overtime restarts the clock (10:00 in the NFL), but one score can end it, so
// OT counts as at most the final two minutes of regulation on the clock scale.
const OVERTIME_MAX_SECONDS = 120;
// Win probabilities clamp to 0.1%-99.9% so log-odds stay finite.
const MAX_LOG_ODDS = Math.log(0.999 / 0.001);

function clampLogOdds(value) {
  return Math.min(Math.max(value, -MAX_LOG_ODDS), MAX_LOG_ODDS);
}

function logit(probability) {
  return clampLogOdds(Math.log(probability / (1 - probability)));
}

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
  // ESPN's lastPlay probability reports secondsLeft: 0 for live games, so only a
  // positive value is a real clock. Treating 0 as real floored every game at
  // MIN_GAME_LEFT and erased the late-game edge the swing term is built on.
  let remaining = secondsLeft > 0
    ? secondsLeft
    : Math.max(sport.periods - period, 0) * periodLength + clockSeconds(status?.displayClock);
  // Without this cap, a tied game craters the moment overtime starts its clock
  // over, even though the game just got more volatile, not less.
  if (period > sport.periods) {
    remaining = Math.min(remaining, OVERTIME_MAX_SECONDS);
  }
  return Math.max(remaining / sport.length, MIN_GAME_LEFT);
}

export function liveExcitement({ league, status, homeScore, awayScore, probability, predictor }) {
  const sport = SPORTS[league];
  if (!sport) {
    return null;
  }

  const left = gameLeft(sport, league, status, probability?.secondsLeft);
  const espnWinProbability = probability?.homeWinPercentage;
  const pregame = predictor?.homeWinProbability;
  // Work in log-odds; z = logit(p) / 1.702 is the logistic approximation of the normal quantile.
  // Without ESPN's number, the pregame edge still applies to the time left, plus the current margin.
  const homeLogOdds = espnWinProbability != null
    ? logit(espnWinProbability)
    : clampLogOdds(
      1.702 * (homeScore - awayScore) / (sport.margin * Math.sqrt(left))
        + (pregame == null ? 0 : logit(pregame) * Math.sqrt(left))
    );
  const z = homeLogOdds / 1.702;
  const swing = Math.exp(-z * z / 2) / Math.sqrt(left);

  // Log-odds gained by the pregame underdog: a 17% dog now at 54% (+1.7) counts far
  // more than a 45% dog now at 54% (+0.4).
  const upset = pregame == null
    ? 0
    : Math.max(0, pregame < 0.5 ? homeLogOdds - logit(pregame) : logit(pregame) - homeLogOdds);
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

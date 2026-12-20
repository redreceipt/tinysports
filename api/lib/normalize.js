import { liveExcitement, matchupQuality } from "./excitement.js";
import { liveTVLinks, watchLinks } from "./watch.js";

const STATUS_MAP = {
  pre: "scheduled",
  in: "live",
  post: "final"
};

function normalizeStatus(event) {
  const state = event?.status?.type?.state;
  return STATUS_MAP[state] ?? "scheduled";
}

function normalizeDisplayClock(event, status, league) {
  if (status === "scheduled") {
    return "";
  }

  const detail = event?.status?.type?.shortDetail || event?.status?.shortDetail || "";
  // ESPN occasionally returns a stale quarter label while the game is still live.
  // Trust the numeric period when it contradicts an ordinal in the text.
  if (status === "live" && (league === "cfb" || league === "nfl")) {
    const period = event?.status?.period;
    const match = detail.match(/\b(?:end of\s+)?(1st|2nd|3rd|4th)\b/i);
    const ordinal = { "1st": 1, "2nd": 2, "3rd": 3, "4th": 4 };
    if (Number.isInteger(period) && period >= 1 && period <= 4 && match && ordinal[match[1].toLowerCase()] !== period) {
      return detail.replace(match[1], ["", "1st", "2nd", "3rd", "4th"][period]);
    }
  }

  return (
    detail ||
    event?.status?.shortDetail ||
    event?.status?.displayClock ||
    ""
  );
}

function normalizeTeam(team) {
  // UFC competitors carry an athlete instead of a team.
  if (team?.athlete && !team?.team) {
    const athlete = team.athlete;
    const abbreviation = athlete.shortName || athlete.abbreviation || initialsOf(athlete.displayName || athlete.fullName) || "TBD";

    return {
      // Stable ESPN competitor id for identity (shortNames like "V. Demopoulos" can collide).
      id: team?.id || athlete?.id || abbreviation,
      name: athlete.displayName || athlete.fullName || athlete.shortName || abbreviation,
      abbreviation,
      score: Number.parseInt(team?.score ?? "0", 10) || 0,
      winner: team?.winner ?? null,
      record: recordOf(team)
    };
  }

  const abbreviation = team?.team?.abbreviation || team?.team?.shortDisplayName || team?.team?.id || "TBD";
  const rank = team?.curatedRank?.current;

  return {
    id: abbreviation,
    name: team?.team?.displayName || team?.team?.shortDisplayName || abbreviation,
    abbreviation,
    score: Number.parseInt(team?.score ?? "0", 10) || 0,
    winner: team?.winner ?? null,
    record: recordOf(team),
    // ESPN uses 99 for unranked.
    rank: rank >= 1 && rank <= 25 ? rank : null,
    linescores: team?.linescores?.map((line) => line.displayValue ?? String(line.value ?? "")) ?? null,
    hits: team?.hits ?? null,
    errors: team?.errors ?? null
  };
}

function recordOf(competitor) {
  const records = competitor?.records ?? [];
  return (records.find((record) => record.type === "total") ?? records[0])?.summary ?? null;
}

const FIGHT_METHODS = { Kotko: "KO/TKO", Submission: "Submission", Decision: "Decision" };

function fightResult(competition) {
  const text = competition?.details?.find((detail) => detail?.type?.text?.startsWith("Unofficial Winner"))?.type?.text;
  const method = text?.replace("Unofficial Winner ", "");
  const status = competition?.status;
  const ending = status?.period ? `R${status.period} ${status.displayClock ?? ""}`.trim() : null;
  return [FIGHT_METHODS[method] ?? method, ending].filter(Boolean).join(" · ") || null;
}

function teamAbbreviation(competition, teamID) {
  return (competition?.competitors ?? []).find((team) => teamID != null && String(team.id) === String(teamID))?.team?.abbreviation ?? null;
}

function situationText(situation, league, possession) {
  if (!situation) {
    return null;
  }

  if (league === "mlb") {
    if (situation.outs == null) {
      return null;
    }

    const bases = ["1st", "2nd", "3rd"].filter((_, index) => situation[["onFirst", "onSecond", "onThird"][index]]);
    return [
      [situation.balls != null && situation.strikes != null ? `${situation.balls}-${situation.strikes}` : null,
        `${situation.outs} out${situation.outs === 1 ? "" : "s"}`].filter(Boolean).join(", "),
      bases.length ? `On ${bases.join(", ")}` : null
    ].filter(Boolean).join(" · ");
  }

  return [possession ? `${possession} ball` : null, situation.downDistanceText].filter(Boolean).join(" · ") || null;
}

function leader(label, entry) {
  const name = entry?.athlete?.shortName || entry?.athlete?.displayName;
  return name ? { label, name, detail: entry?.displayValue ?? "" } : null;
}

function pitcherDetail(athlete) {
  const stats = Object.fromEntries((athlete?.statistics ?? []).map((stat) => [stat.abbreviation, stat.displayValue]));
  return stats.W != null ? `${stats.W}-${stats.L ?? 0}, ${stats.ERA ?? "-"} ERA` : (athlete?.record ?? "");
}

function normalizeLeaders(competition, league, status) {
  const competitors = competition?.competitors ?? [];
  const abbreviationFor = (id) => teamAbbreviation(competition, id);

  // Baseball: decisions after the game, probable starters before it.
  const featured = competition?.status?.featuredAthletes ?? [];
  if (featured.length) {
    return featured.map((athlete) => leader(athlete.abbreviation, { ...athlete, displayValue: pitcherDetail(athlete) }))
      .filter(Boolean);
  }

  // Football: game (or season) passing/rushing/receiving leaders.
  if ((league === "nfl" || league === "cfb") && competition?.leaders?.length) {
    return competition.leaders.map((category) => {
      const top = category?.leaders?.[0];
      const team = abbreviationFor(top?.team?.id ?? top?.athlete?.team?.id);
      return leader([category.shortDisplayName || category.abbreviation, team].filter(Boolean).join(" · "), top);
    }).filter(Boolean);
  }

  const leaders = [];
  for (const team of ["away", "home"].map((side) => competitors.find((entry) => entry.homeAway === side))) {
    const abbreviation = team?.team?.abbreviation;
    const probable = status === "scheduled" ? team?.probables?.[0] : null;
    // Basketball "rating" carries the team's top all-around line.
    const rating = team?.leaders?.find((category) => category.name === "rating")?.leaders?.[0];

    if (probable) {
      leaders.push(leader(`${abbreviation} SP`, { ...probable, displayValue: pitcherDetail(probable) }));
    } else if (rating) {
      leaders.push(leader(abbreviation, rating));
    }
  }

  return leaders.filter(Boolean);
}

function cleanText(value) {
  return typeof value === "string" && value.trim() ? value.trim() : null;
}

const broadcastMedium = (entry) => entry?.type?.shortName?.toLowerCase();
const nationalBroadcast = (entry) => String(entry?.market?.type ?? entry?.market ?? "").toLowerCase() === "national";

function usBroadcasts(competition) {
  return (competition?.geoBroadcasts ?? []).filter((entry) => {
    const medium = broadcastMedium(entry);
    return (medium === "tv" || medium === "streaming") && (!entry.region || entry.region.toLowerCase() === "us");
  });
}

function broadcastNames(competition) {
  const geo = usBroadcasts(competition);
  const listed = competition?.broadcasts ?? [];
  const media = (items) => items.map((entry) => entry?.media?.shortName);
  const names = (items) => items.flatMap((entry) => entry?.names ?? []);
  const candidates = [
    ...media(geo.filter(nationalBroadcast)), ...names(listed.filter(nationalBroadcast)),
    ...media(geo), ...names(listed)
  ];
  if (!candidates.some(cleanText)) candidates.push(competition?.broadcast);
  const unique = new Map();
  for (const candidate of candidates.map(cleanText).filter(Boolean)) {
    const key = candidate.toLowerCase();
    if (!unique.has(key)) unique.set(key, candidate);
  }
  return [...unique.values()];
}

function footballFieldPosition(situation) {
  const down = cleanText(situation?.downDistanceText) ?? cleanText(situation?.shortDownDistanceText);
  const split = down?.match(/^(.+?)\s+at\s+(.+)$/i);
  const spot = [cleanText(situation?.possessionText), cleanText(split?.[2])]
    .find((value) => value && /^(?:[\w.-]+\s+(?:[1-9]|[1-4]\d)|50)$/.test(value));
  return {
    downAndDistance: cleanText(split?.[1]) ?? down,
    // Absolute yardLine doesn't identify the side of the field; use the labeled spot only.
    ballSpot: spot ?? null
  };
}

function basketballStats(competition, status) {
  if (status === "scheduled") return null;
  const stats = (side) => {
    const team = competition?.competitors?.find((entry) => entry.homeAway === side);
    const values = Object.fromEntries((team?.statistics ?? []).map((stat) => [stat.name, cleanText(stat.displayValue)]));
    // Some scoreboard feeds carry season context; only show a comparison if both points
    // totals match the game score.
    return values.points != null && team?.score != null && Number(values.points) === Number(team.score) ? values : {};
  };
  const away = stats("away");
  const home = stats("home");
  return [
    ["Field goals", "fieldGoalPct", "%"], ["Three-pointers", "threePointFieldGoalPct", "%"],
    ["Free throws", "freeThrowPct", "%"], ["Rebounds", "rebounds", ""], ["Assists", "assists", ""]
  ].flatMap(([label, key, suffix]) => away[key] && home[key]
    ? [{ label, away: away[key].endsWith(suffix) ? away[key] : away[key] + suffix,
      home: home[key].endsWith(suffix) ? home[key] : home[key] + suffix }]
    : []);
}

function normalizeDetails(event, competition, league, status, market) {
  const venue = competition?.venue;
  const odds = competition?.odds?.[0];
  const broadcasts = broadcastNames(competition);
  const live = status === "live";
  const situation = live ? competition?.situation : null;
  const lastPlay = situation?.lastPlay;
  const playText = cleanText(lastPlay?.text);
  const football = league === "nfl" || league === "cfb";
  const possession = football ? teamAbbreviation(competition, situation?.possession) : null;
  // Football tags plays with the offense, not who acted (a defensive timeout reads as the offense's).
  const lastPlayTeam = league === "nfl" || league === "cfb" ? null : teamAbbreviation(competition, lastPlay?.team?.id);
  const drive = football ? lastPlay?.drive?.description : null;
  const rounds = competition?.format?.regulation?.periods;

  return {
    note: (league === "ufc" ? competition?.type?.abbreviation : competition?.notes?.[0]?.headline) || null,
    event: league === "ufc" ? event?.name ?? null : null,
    result: league === "ufc" && status === "final" ? fightResult(competition) : null,
    series: competition?.series?.summary || null,
    venue: venue?.fullName || null,
    location: [venue?.address?.city, venue?.address?.state].filter(Boolean).join(", ") || null,
    broadcast: broadcasts.join(", ") || null,
    primaryBroadcast: broadcasts[0] ?? null,
    watchLinks: watchLinks(broadcasts, league, event?.id),
    liveTVLinks: liveTVLinks(broadcasts),
    // Live TV services (YouTube TV, …) carry national TV channels, not streaming exclusives.
    nationalTV: usBroadcasts(competition).some((entry) => broadcastMedium(entry) === "tv" && nationalBroadcast(entry))
      || null,
    neutralSite: competition?.neutralSite === true ? true : null,
    scheduledRounds: league === "ufc" && Number.isInteger(rounds) && rounds > 0 ? rounds : null,
    ...(football && live ? footballFieldPosition(situation) : {}),
    teamStats: league === "nba" || league === "cbb" ? basketballStats(competition, status) : null,
    odds: status === "scheduled" && odds
      ? [odds.details, odds.overUnder != null ? `O/U ${odds.overUnder}` : null].filter(Boolean).join(" · ") || null
      : null,
    situation: situationText(situation, league, possession),
    lastPlay: playText ? [lastPlayTeam, playText].filter(Boolean).join(" · ") : null,
    // Football only: ESPN reports possession and drives for football.
    possession,
    redZone: possession ? situation?.isRedZone === true : null,
    // Kickoffs start a "0 plays" drive; nothing to summarize yet.
    drive: drive && !drive.startsWith("0 plays") ? drive : null,
    // Display only: a 0.995 market midpoint must not round to a certain 100% on the watch.
    homeWinProbability: market?.now == null ? null : Math.min(0.99, Math.max(0.01, market.now)),
    headline: status === "final" ? competition?.headlines?.[0]?.shortLinkText || null : null,
    leaders: league === "ufc" ? [] : normalizeLeaders(competition, league, status)
  };
}

function initialsOf(name) {
  const initials = String(name ?? "").split(/\s+/).filter(Boolean).map((part) => part[0]).join("").toUpperCase();
  return initials || null;
}

export function normalizeTeams(payload, league) {
  const seen = new Set();
  const teams = (payload?.sports?.[0]?.leagues?.[0]?.teams ?? [])
    .map((entry) => entry?.team ?? {})
    .filter((team) => team.isActive !== false)
    .map((team) => {
      const id = team.abbreviation || team.shortDisplayName || team.id;
      const name = team.displayName || team.name || team.shortDisplayName || id;

      return id && name ? { id, name } : null;
    })
    .filter((team) => {
      if (!team || seen.has(team.id)) {
        return false;
      }

      seen.add(team.id);
      return true;
    })
    .sort((first, second) => first.name.localeCompare(second.name));

  return {
    league,
    updatedAt: new Date().toISOString(),
    teams
  };
}

function normalizeGame(event, league, predictors, odds) {
  const competition = event?.competitions?.[0];
  const competitors = competition?.competitors ?? [];
  const home = competitors.find((team) => team.homeAway === "home");
  const away = competitors.find((team) => team.homeAway === "away");
  const status = normalizeStatus(event);
  const homeTeam = normalizeTeam(home);
  const awayTeam = normalizeTeam(away);

  return {
    id: event?.id || crypto.randomUUID(),
    status,
    startTime: event?.date,
    // Unknown, postponed, canceled, and TBD times must not become kickoff alerts.
    startTimeConfirmed: event?.status?.type?.name === "STATUS_SCHEDULED"
      && event?.competitions?.[0]?.timeValid === true,
    displayClock: normalizeDisplayClock(event, status, league),
    homeTeam,
    awayTeam,
    excitement: status === "live"
      ? liveExcitement({
        league,
        status: event?.status,
        homeScore: homeTeam.score,
        awayScore: awayTeam.score,
        secondsLeft: competition?.situation?.lastPlay?.probability?.secondsLeft,
        homeWinProbability: odds?.[event?.id]?.now,
        pregameHomeWinProbability: odds?.[event?.id]?.pregame,
        matchupQuality: matchupQuality(predictors?.[event?.id])
      })
      : null,
    details: normalizeDetails(event, competition, league, status, odds?.[event?.id])
  };
}

function normalizeFight(event, competition, index, odds) {
  const competitors = competition?.competitors ?? [];
  const home = competitors.find((fighter) => fighter?.order === 2) ?? competitors[1];
  const away = competitors.find((fighter) => fighter?.order === 1) ?? competitors[0];
  const status = normalizeStatus(competition);
  const id = competition?.id ?? `${event?.id ?? crypto.randomUUID()}-fight-${index}`;

  return {
    id,
    status,
    startTime: competition?.date ?? event?.date,
    displayClock: normalizeDisplayClock(competition, status, "ufc"),
    homeTeam: normalizeTeam(home),
    awayTeam: normalizeTeam(away),
    details: normalizeDetails(event, competition, "ufc", status, odds?.[id])
  };
}

export function normalizeScoreboard(payload, league) {
  // UFC events are fight cards: each competition is a fight, so flatten them into games.
  const games = (payload?.events ?? []).flatMap((event) =>
    league === "ufc"
      ? (event?.competitions ?? []).map((competition, index) => normalizeFight(event, competition, index, payload?.odds))
      : [normalizeGame(event, league, payload?.predictors, payload?.odds)]
  );

  return {
    league,
    updatedAt: new Date().toISOString(),
    games
  };
}

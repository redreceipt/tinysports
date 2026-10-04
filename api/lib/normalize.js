const STATUS_MAP = {
  pre: "scheduled",
  in: "live",
  post: "final"
};

function normalizeStatus(event) {
  const state = event?.status?.type?.state;
  return STATUS_MAP[state] ?? "scheduled";
}

function normalizeDisplayClock(event, status) {
  if (status === "scheduled") {
    return "";
  }

  return (
    event?.status?.type?.shortDetail ||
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
      winner: team?.winner ?? null
    };
  }

  const abbreviation = team?.team?.abbreviation || team?.team?.shortDisplayName || team?.team?.id || "TBD";

  return {
    id: abbreviation,
    name: team?.team?.displayName || team?.team?.shortDisplayName || abbreviation,
    abbreviation,
    score: Number.parseInt(team?.score ?? "0", 10) || 0,
    winner: team?.winner ?? null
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

function normalizeGame(event) {
  const competitors = event?.competitions?.[0]?.competitors ?? [];
  const home = competitors.find((team) => team.homeAway === "home");
  const away = competitors.find((team) => team.homeAway === "away");
  const status = normalizeStatus(event);

  return {
    id: event?.id || crypto.randomUUID(),
    status,
    startTime: event?.date,
    // Unknown, postponed, canceled, and TBD times must not become kickoff alerts.
    startTimeConfirmed: event?.status?.type?.name === "STATUS_SCHEDULED"
      && event?.competitions?.[0]?.timeValid === true,
    displayClock: normalizeDisplayClock(event, status),
    homeTeam: normalizeTeam(home),
    awayTeam: normalizeTeam(away)
  };
}

function normalizeFight(event, competition, index) {
  const competitors = competition?.competitors ?? [];
  const home = competitors.find((fighter) => fighter?.order === 2) ?? competitors[1];
  const away = competitors.find((fighter) => fighter?.order === 1) ?? competitors[0];
  const status = normalizeStatus(competition);

  return {
    id: competition?.id ?? `${event?.id ?? crypto.randomUUID()}-fight-${index}`,
    status,
    startTime: competition?.date ?? event?.date,
    displayClock: normalizeDisplayClock(competition, status),
    homeTeam: normalizeTeam(home),
    awayTeam: normalizeTeam(away)
  };
}

export function normalizeScoreboard(payload, league) {
  // UFC events are fight cards: each competition is a fight, so flatten them into games.
  const games = (payload?.events ?? []).flatMap((event) =>
    league === "ufc"
      ? (event?.competitions ?? []).map((competition, index) => normalizeFight(event, competition, index))
      : [normalizeGame(event)]
  );

  return {
    league,
    updatedAt: new Date().toISOString(),
    games
  };
}

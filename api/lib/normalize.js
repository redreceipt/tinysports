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
  const abbreviation = team?.team?.abbreviation || team?.team?.shortDisplayName || team?.team?.id || "TBD";

  return {
    id: abbreviation,
    name: team?.team?.displayName || team?.team?.shortDisplayName || abbreviation,
    abbreviation,
    score: Number.parseInt(team?.score ?? "0", 10) || 0
  };
}

export function normalizeScoreboard(payload, league) {
  const games = (payload?.events ?? []).map((event) => {
    const competitors = event?.competitions?.[0]?.competitors ?? [];
    const home = competitors.find((team) => team.homeAway === "home");
    const away = competitors.find((team) => team.homeAway === "away");
    const status = normalizeStatus(event);

    return {
      id: event?.id || crypto.randomUUID(),
      status,
      startTime: event?.date,
      displayClock: normalizeDisplayClock(event, status),
      homeTeam: normalizeTeam(home),
      awayTeam: normalizeTeam(away)
    };
  });

  return {
    league,
    updatedAt: new Date().toISOString(),
    games
  };
}

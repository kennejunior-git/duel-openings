export type QualificationPlayer = {
  id: string;
  points: number;
  lastResult: 'win' | 'loss' | null;
  opponents: string[];
};

export type QualificationPair = [string, string];

const POWER_OF_TWO = (n: number) => 2 ** Math.floor(Math.log2(n));

export function qualificationCutoff(participantCount: number): number {
  if (!Number.isInteger(participantCount) || participantCount < 2 || participantCount % 2 !== 0) {
    throw new Error('Le nombre de participants doit être pair et supérieur ou égal à 2.');
  }
  if (participantCount < 4) return participantCount;
  return POWER_OF_TWO(Math.floor(participantCount / 2));
}

function pairCost(a: QualificationPlayer, b: QualificationPlayer): number {
  const rematch = a.opponents.includes(b.id) || b.opponents.includes(a.id);
  const sameResultGroup = a.lastResult === b.lastResult;
  const scoreGap = Math.abs(a.points - b.points);
  // A rematch is forbidden whenever a complete rematch-free matching exists.
  // Result groups are preferred, but score proximity takes precedence when a
  // win/loss group has an odd size.
  return (rematch ? 1_000_000 : 0) + (sameResultGroup ? 0 : 10_000) + scoreGap * 100 + (a.id < b.id ? 0 : 1);
}

/**
 * Creates a complete pairing (no bye) for an even field. It first minimizes
 * rematches, then keeps similar scores together, then prefers win-vs-win and
 * loss-vs-loss pairings. If a perfect rematch-free matching is impossible,
 * the least disruptive rematch is used rather than giving anyone a bye.
 */
export function pairQualificationRound(players: QualificationPlayer[]): QualificationPair[] {
  if (players.length === 0 || players.length % 2 !== 0) {
    throw new Error('La manche doit contenir un nombre pair de participants.');
  }
  const ids = new Set(players.map((p) => p.id));
  if (ids.size !== players.length) throw new Error('Identifiants de participants en double.');
  const ordered = [...players].sort((a, b) => b.points - a.points || a.id.localeCompare(b.id));
  const memo = new Map<string, { cost: number; pairs: QualificationPair[] }>();
  const solve = (remaining: QualificationPlayer[]): { cost: number; pairs: QualificationPair[] } => {
    if (remaining.length === 0) return { cost: 0, pairs: [] };
    const key = remaining.map((p) => p.id).sort().join('|');
    const cached = memo.get(key);
    if (cached) return cached;
    const first = remaining[0];
    let best: { cost: number; pairs: QualificationPair[] } | null = null;
    for (let i = 1; i < remaining.length; i++) {
      const opponent = remaining[i];
      const rest = remaining.filter((_, index) => index !== 0 && index !== i);
      const tail = solve(rest);
      const candidate = {
        cost: pairCost(first, opponent) + tail.cost,
        pairs: [[first.id, opponent.id] as QualificationPair, ...tail.pairs],
      };
      if (!best || candidate.cost < best.cost) best = candidate;
    }
    if (!best) throw new Error('Impossible de créer les duels de qualification.');
    memo.set(key, best);
    return best;
  };
  return solve(ordered).pairs;
}

export function rankQualificationPlayers<T extends {
  id: string;
  points: number;
  wins: number;
  opponentPoints: number;
}>(players: T[]): T[] {
  return [...players].sort((a, b) =>
    b.points - a.points ||
    b.wins - a.wins ||
    b.opponentPoints - a.opponentPoints ||
    a.id.localeCompare(b.id)
  );
}

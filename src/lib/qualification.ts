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
  // Two players go straight to the final; four players produce a two-player
  // knockout after qualification. For larger fields, keep the largest power
  // of two that does not exceed half the starting field.
  if (participantCount === 2) return 2;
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
  const remaining = [...players].sort((a, b) => b.points - a.points || a.id.localeCompare(b.id));
  const pairs: QualificationPair[] = [];
  while (remaining.length > 0) {
    const first = remaining.shift()!;
    let bestIndex = -1;
    let bestCost = Number.POSITIVE_INFINITY;
    for (let i = 0; i < remaining.length; i++) {
      const cost = pairCost(first, remaining[i]);
      if (cost < bestCost) {
        bestCost = cost;
        bestIndex = i;
      }
    }
    if (bestIndex < 0) throw new Error('Impossible de créer les duels de qualification.');
    const [opponent] = remaining.splice(bestIndex, 1);
    pairs.push([first.id, opponent.id]);
  }
  return pairs;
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

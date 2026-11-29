-- Swiss-style qualification metadata. This migration is intentionally staged
-- in the feature branch; it is not applied to the production database.
alter table public.matches drop constraint if exists matches_phase_check;
alter table public.matches add constraint matches_phase_check
  check (phase = any (array['qualification','barrage','knockout','grand_final','small_final']::text[]));

alter table public.matches drop constraint if exists matches_round_check;
alter table public.matches add constraint matches_round_check
  check (round between 1 and 512);

create table if not exists public.tournament_qualification (
  tournament_id uuid primary key references public.tournaments(id) on delete cascade,
  stage text not null default 'qualification'
    check (stage in ('qualification','barrage','knockout')),
  qualification_round integer not null default 0
    check (qualification_round between 0 and 4),
  total_rounds integer not null default 4
    check (total_rounds = 4),
  qualified_count integer not null check (qualified_count >= 2),
  started_at timestamptz,
  updated_at timestamptz not null default now()
);

create table if not exists public.tournament_qualification_results (
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  code_id uuid not null references public.codes(id) on delete cascade,
  points integer not null default 0 check (points >= 0),
  wins integer not null default 0 check (wins >= 0),
  opponent_points integer not null default 0 check (opponent_points >= 0),
  final_rank integer,
  qualified boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (tournament_id, code_id)
);

create index if not exists tournament_qualification_results_rank_idx
  on public.tournament_qualification_results
  (tournament_id, points desc, wins desc, opponent_points desc, code_id);

alter table public.tournament_qualification enable row level security;
alter table public.tournament_qualification_results enable row level security;

-- SURVIVE: the 23 tables (stories/survivor/SERVER_TABLES.md). Empty drawers only: no trusted moves, no live lines yet.
-- Rules: a phone never writes to a table; secrets sit in a section phones cannot reach; the server's clock is the clock.

create schema if not exists private;   -- helpers the row rules call; not on the public side
create schema if not exists secret;    -- pile 3: host only; not on the public side
revoke all on schema private from public, anon;
revoke all on schema secret  from public, anon, authenticated;
grant usage on schema private to authenticated;

-- ---------- who is who ----------
create table public.seasons (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  rules jsonb not null default '{}'::jsonb,
  status text not null default 'setup' check (status in ('setup', 'running', 'over')),
  begun_at timestamptz,
  merged boolean not null default false,
  winner uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.tribes (
  season_id uuid not null references public.seasons on delete cascade,
  n int not null,
  name text not null,
  color int not null default 0,
  camp text,
  primary key (season_id, n)
);

create table public.players (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  n int not null,
  name text not null,
  look jsonb not null default '{}'::jsonb,
  tribe int,
  status text not null default 'in' check (status in ('queued', 'in', 'out', 'jury', 'leave')),
  necklace boolean not null default false,
  updated_at timestamptz not null default now(),
  unique (season_id, n),
  foreign key (season_id, tribe) references public.tribes (season_id, n)
);
create index players_season_tribe on public.players (season_id, tribe);
alter table public.seasons add constraint seasons_winner_fk foreign key (winner) references public.players (id) on delete set null;
create index seasons_winner on public.seasons (winner);

create table public.members (
  season_id uuid not null references public.seasons on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  role text not null check (role in ('host', 'crew', 'player')),
  discord_name text,
  player_id uuid unique references public.players on delete set null,
  joined_at timestamptz not null default now(),
  primary key (season_id, user_id)
);
create index members_user on public.members (user_id);

-- ---------- helpers for the row rules (pinned, closed to visitors) ----------
create function private.is_member(s uuid) returns boolean
  language sql stable security definer set search_path = '' as
$$ select exists (select 1 from public.members m where m.season_id = s and m.user_id = (select auth.uid())) $$;

create function private.is_staff(s uuid) returns boolean
  language sql stable security definer set search_path = '' as
$$ select exists (select 1 from public.members m where m.season_id = s and m.user_id = (select auth.uid()) and m.role in ('host', 'crew')) $$;

create function private.my_player(s uuid) returns uuid
  language sql stable security definer set search_path = '' as
$$ select m.player_id from public.members m where m.season_id = s and m.user_id = (select auth.uid()) $$;

create function private.touch() returns trigger
  language plpgsql set search_path = '' as
$$ begin new.updated_at := now(); return new; end $$;

-- ---------- pile 2: private ----------
create table public.player_state (
  player_id uuid primary key references public.players on delete cascade,
  season_id uuid not null references public.seasons on delete cascade,
  belly numeric not null default 0,
  thirst numeric not null default 0,
  area text,
  x int,
  y int,
  hand jsonb,
  pack jsonb not null default '{}'::jsonb,       -- ordinary things as counts: { "wood": 3 }
  doer numeric not null default 0,
  updated_at timestamptz not null default now()
);
create index player_state_season_area on public.player_state (season_id, area);

-- may this phone see this area? host and crew: always. A player: the area they stand in. (Neighbours come with the map chunks.)
create function private.sees_area(s uuid, a text) returns boolean
  language sql stable security definer set search_path = '' as
$$ select exists (select 1 from public.members m where m.season_id = s and m.user_id = (select auth.uid()) and m.role in ('host', 'crew'))
       or exists (select 1 from public.members m join public.player_state ps on ps.player_id = m.player_id
                   where m.season_id = s and m.user_id = (select auth.uid()) and ps.area = a) $$;

create table public.items (                      -- one special object = one row that moves
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  kind text not null check (kind in ('idol', 'advantage', 'key', 'necklace', 'page')),
  place text not null check (place in ('journal', 'pack', 'hand', 'gift', 'ground', 'played')),
  holder uuid references public.players on delete set null,
  area text,
  x int,
  y int,
  body jsonb not null default '{}'::jsonb,
  written_by uuid references public.players on delete set null,
  written_day int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (place <> 'ground' or (area is not null and x is not null and y is not null)),
  check (place in ('ground', 'played') or holder is not null),
  check (kind = 'page' or place <> 'journal')    -- only a page lives in the journal
);
create index items_season_place on public.items (season_id, place, area);
create index items_holder on public.items (holder);
create index items_written_by on public.items (written_by);

-- ---------- pile 1: shared ----------
create table public.things (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  area text not null,
  x int not null,
  y int not null,
  kind text not null,
  state jsonb not null default '{}'::jsonb,     -- never what is hidden in it (secret.hidden)
  updated_at timestamptz not null default now()
);
create index things_season_area on public.things (season_id, area);

create table public.ground (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  area text not null,
  x int not null,
  y int not null,
  item text not null,
  n int not null default 1 check (n > 0),
  owner uuid references public.players on delete set null,
  shows jsonb,                                   -- a set-down backpack: what can be seen in it
  updated_at timestamptz not null default now()
);
create index ground_season_area on public.ground (season_id, area);
create index ground_owner on public.ground (owner);

create table public.picked (
  season_id uuid not null references public.seasons on delete cascade,
  kind text not null,
  x int not null,
  y int not null,
  area text not null,
  n int not null default 1,
  picked_at timestamptz not null default now(),
  primary key (season_id, kind, x, y)
);
create index picked_season_area on public.picked (season_id, area);

create table public.live (
  season_id uuid primary key references public.seasons on delete cascade,
  state jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table public.schedule_posted (
  season_id uuid primary key references public.seasons on delete cascade,
  days jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

create table public.votes_read (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  tribal_id uuid not null,
  n int not null,
  vote_for uuid references public.players on delete set null,
  read_at timestamptz not null default now(),
  unique (tribal_id, n)
);
create index votes_read_season on public.votes_read (season_id);
create index votes_read_for on public.votes_read (vote_for);

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  body jsonb not null,
  posted_at timestamptz not null default now()
);
create index posts_season on public.posts (season_id);

create table public.played (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  item_id uuid references public.items on delete set null,
  kind text not null,
  by_player uuid references public.players on delete set null,
  for_player uuid references public.players on delete set null,
  tribal_id uuid,
  played_at timestamptz not null default now()
);
create index played_season on public.played (season_id);
create index played_item on public.played (item_id);
create index played_by on public.played (by_player);
create index played_for on public.played (for_player);

-- ---------- pile 3: secret ----------
create table secret.hidden (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  thing_id uuid references public.things on delete cascade,
  area text, x int, y int,
  kind text not null,
  body jsonb not null default '{}'::jsonb,
  need int not null default 1,
  lock jsonb,
  hidden_at timestamptz not null default now()
);
create index hidden_season on secret.hidden (season_id);
create index hidden_thing on secret.hidden (thing_id);

create table secret.tribals (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  state jsonb not null default '{}'::jsonb,
  round int not null default 1,
  opened_at timestamptz not null default now(),
  closed_at timestamptz
);
create index tribals_season on secret.tribals (season_id);
alter table public.votes_read add constraint votes_read_tribal_fk foreign key (tribal_id) references secret.tribals (id) on delete cascade;
alter table public.played add constraint played_tribal_fk foreign key (tribal_id) references secret.tribals (id) on delete set null;
create index played_tribal on public.played (tribal_id);

create table secret.votes (
  id uuid primary key default gen_random_uuid(),
  tribal_id uuid not null references secret.tribals on delete cascade,
  round int not null default 1,
  by_player uuid not null references public.players on delete cascade,
  vote_for uuid references public.players on delete set null,
  read_order int,
  cast_at timestamptz not null default now(),
  unique (tribal_id, round, by_player)           -- one vote a player a round
);
create index votes_by on secret.votes (by_player);
create index votes_for on secret.votes (vote_for);

create table secret.schedule (
  season_id uuid primary key references public.seasons on delete cascade,
  body jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table secret.scores (
  id bigint generated always as identity primary key,
  season_id uuid not null references public.seasons on delete cascade,
  player_id uuid references public.players on delete cascade,
  cat text not null,
  pts numeric not null,
  why text,
  split int,
  at timestamptz not null default now()
);
create index scores_season_player on secret.scores (season_id, player_id);
create index scores_player on secret.scores (player_id);

create table secret.weather (
  season_id uuid primary key references public.seasons on delete cascade,
  plan jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table secret.games (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons on delete cascade,
  kind text not null,
  body jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
create index games_season on secret.games (season_id);

create table secret.bots (
  player_id uuid primary key references public.players on delete cascade,
  season_id uuid not null references public.seasons on delete cascade,
  mind jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
create index bots_season on secret.bots (season_id);

create table secret.log (                        -- the referee's notebook: added to, never changed
  id bigint generated always as identity primary key,
  season_id uuid references public.seasons on delete cascade,
  at timestamptz not null default now(),
  user_id uuid,
  player_id uuid,
  move text not null,
  args jsonb,
  result jsonb
);
create index log_season_at on secret.log (season_id, at);

create function private.log_keeps() returns trigger
  language plpgsql set search_path = '' as
$$ begin raise exception 'the log is never changed'; end $$;
create trigger log_no_update before update on secret.log for each row execute function private.log_keeps();
-- (a whole season being deleted still takes its log lines with it: that is the cascade, not an edit)

-- ---------- updated_at ----------
do $$ declare t text; begin
  foreach t in array array['public.seasons','public.players','public.player_state','public.items','public.things','public.ground',
                           'public.live','public.schedule_posted','secret.schedule','secret.weather','secret.games','secret.bots'] loop
    execute format('create trigger touch before update on %s for each row execute function private.touch()', t);
  end loop; end $$;

-- ---------- grants: visitors get nothing; signed-in people may only read, and only what the rules allow ----------
revoke all on all tables in schema public from anon, authenticated;
revoke all on all tables in schema secret from public, anon, authenticated;
grant select on all tables in schema public to authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon;
revoke execute on all functions in schema private from public, anon;
grant execute on function private.is_member(uuid), private.is_staff(uuid), private.my_player(uuid), private.sees_area(uuid, text) to authenticated;

-- ---------- row rules ----------
do $$ declare t text; begin
  foreach t in array array['seasons','tribes','players','members','player_state','items','things','ground','picked','live',
                           'schedule_posted','votes_read','posts','played'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
  foreach t in array array['hidden','tribals','votes','schedule','scores','weather','games','bots','log'] loop
    execute format('alter table secret.%I enable row level security', t);   -- no rules at all: belt and braces
  end loop; end $$;

create policy "in the season" on public.seasons for select to authenticated using ((select private.is_member(id)));
create policy "own row, or host and crew" on public.members for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_staff(season_id)));

create policy "in the season" on public.tribes          for select to authenticated using ((select private.is_member(season_id)));
create policy "in the season" on public.players         for select to authenticated using ((select private.is_member(season_id)));
create policy "in the season" on public.live            for select to authenticated using ((select private.is_member(season_id)));
create policy "in the season" on public.schedule_posted for select to authenticated using ((select private.is_member(season_id)));
create policy "in the season" on public.votes_read      for select to authenticated using ((select private.is_member(season_id)));
create policy "in the season" on public.posts           for select to authenticated using ((select private.is_member(season_id)));
create policy "in the season" on public.played          for select to authenticated using ((select private.is_member(season_id)));

create policy "the area you are in" on public.things for select to authenticated using (private.sees_area(season_id, area));
create policy "the area you are in" on public.ground for select to authenticated using (private.sees_area(season_id, area));
create policy "the area you are in" on public.picked for select to authenticated using (private.sees_area(season_id, area));

create policy "your own, or host and crew" on public.player_state for select to authenticated
  using (player_id = (select private.my_player(season_id)) or (select private.is_staff(season_id)));

create policy "yours; on the ground where you are; played; or host and crew" on public.items for select to authenticated
  using (holder = (select private.my_player(season_id))
      or (place = 'played' and (select private.is_member(season_id)))
      or (place = 'ground' and private.sees_area(season_id, area))
      or (select private.is_staff(season_id)));

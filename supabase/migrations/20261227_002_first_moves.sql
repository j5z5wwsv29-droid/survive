-- SURVIVE: the first five trusted moves: join_season, find, pick_up, put_down, vote. (stories/survivor/SERVER_TABLES.md)
-- Each checks who is asking, checks the rules, makes the change and writes the referee's notebook, all or nothing.
-- Groundwork (Tom, 2026-12-27: "let's not get ahead of ourselves"): find checks the number of searches and a key.
-- Any other lock (night, facing, holding) is not understood yet and so stays shut: it answers "nothing", as a miss does.

create table secret.invites (                    -- a seat the host hands out; one use
  code text primary key,
  season_id uuid not null references public.seasons on delete cascade,
  role text not null check (role in ('host', 'crew', 'player')),
  player_id uuid references public.players on delete cascade,
  used_by uuid references auth.users on delete set null,
  used_at timestamptz
);
create index invites_season on secret.invites (season_id);
create index invites_player on secret.invites (player_id);
create index invites_used_by on secret.invites (used_by);

create table secret.searches (                   -- how far each player is into searching each spot
  player_id uuid not null references public.players on delete cascade,
  season_id uuid not null references public.seasons on delete cascade,
  area text not null, x int not null, y int not null,
  n int not null default 0,
  last_at timestamptz not null default now(),
  primary key (player_id, area, x, y)
);
create index searches_season on secret.searches (season_id);
alter table secret.invites enable row level security;
alter table secret.searches enable row level security;
revoke all on secret.invites, secret.searches from public, anon, authenticated;

alter table public.items add column owner uuid references public.players on delete set null;
create index items_owner on public.items (owner);

-- ---------- helpers ----------
create function private.note(s uuid, p uuid, mv text, a jsonb, r jsonb) returns void
  language sql security definer set search_path = '' as
$$ insert into secret.log (season_id, user_id, player_id, move, args, result) values (s, (select auth.uid()), p, mv, a, r) $$;

-- the player asking, in this season, still in the game; else it stops here
create function private.me_playing(s uuid) returns public.player_state
  language plpgsql security definer set search_path = '' as
$$ declare pid uuid; ps public.player_state;
begin
  if (select auth.uid()) is null then raise exception 'not signed in'; end if;
  select m.player_id into pid from public.members m where m.season_id = s and m.user_id = (select auth.uid());
  if pid is null then raise exception 'not a player in this season'; end if;
  if not exists (select 1 from public.players p where p.id = pid and p.status = 'in') then raise exception 'not in the game'; end if;
  select * into ps from public.player_state where player_id = pid for update;
  if ps.player_id is null or ps.area is null then raise exception 'not on the island yet'; end if;
  return ps;
end $$;

create function private.square_free(s uuid, a text, px int, py int) returns boolean
  language sql stable security definer set search_path = '' as
$$ select not exists (select 1 from public.things t where t.season_id = s and t.area = a and t.x = px and t.y = py)
      and not exists (select 1 from public.ground g where g.season_id = s and g.area = a and g.x = px and g.y = py)
      and not exists (select 1 from public.items i where i.season_id = s and i.place = 'ground' and i.area = a and i.x = px and i.y = py) $$;

create function private.hand_free(ps public.player_state) returns boolean
  language sql stable security definer set search_path = '' as
$$ select ps.hand is null and not exists (select 1 from public.items i where i.holder = ps.player_id and i.place = 'hand') $$;

-- ---------- 1. join: take the seat an invite names ----------
create function public.join_season(invite text) returns jsonb
  language plpgsql security definer set search_path = '' as
$$ declare inv secret.invites; uid uuid := (select auth.uid());
begin
  if uid is null then raise exception 'not signed in'; end if;
  select * into inv from secret.invites i where i.code = invite and i.used_by is null for update;
  if inv.code is null then raise exception 'that invite is not good'; end if;
  if exists (select 1 from public.members m where m.season_id = inv.season_id and m.user_id = uid) then raise exception 'already in this season'; end if;
  insert into public.members (season_id, user_id, role, player_id) values (inv.season_id, uid, inv.role, inv.player_id);
  update secret.invites i set used_by = uid, used_at = now() where i.code = inv.code;
  if inv.player_id is not null then
    insert into public.player_state (player_id, season_id) values (inv.player_id, inv.season_id) on conflict on constraint player_state_pkey do nothing;
  end if;
  perform private.note(inv.season_id, inv.player_id, 'join', jsonb_build_object('role', inv.role), null);
  return jsonb_build_object('season_id', inv.season_id, 'role', inv.role, 'player_id', inv.player_id);
end $$;

-- ---------- 2. find: one search of a spot. Answers more / nothing / stuck / found, and never why ----------
create function public.find(season uuid, x int, y int, drop_x int, drop_y int) returns jsonb
  language plpgsql security definer set search_path = '' as
$$ declare ps public.player_state := private.me_playing(season); h secret.hidden; k public.items; need int := 3; open boolean := false; cnt int; special boolean;
begin
  select * into h from secret.hidden q where q.season_id = season and q.area = ps.area and q.x = find.x and q.y = find.y order by q.hidden_at limit 1 for update;
  if h.id is not null then
    if h.lock is null or h.lock = '{}'::jsonb then open := true; need := greatest(h.need, 1);
    elsif h.lock ?& array['key'] and (select count(*) from jsonb_object_keys(h.lock)) = 1 then   -- a key and nothing else
      select * into k from public.items i where i.holder = ps.player_id and i.kind = 'key' and i.body->>'opens' = h.lock->>'key' limit 1 for update;
      if k.id is not null then open := true; need := 1; end if;                                -- with its key: one press
    end if;                                                                                    -- any other lock: not understood yet, so shut
  end if;
  insert into secret.searches as sr (player_id, season_id, area, x, y, n) values (ps.player_id, season, ps.area, find.x, find.y, 1)
    on conflict on constraint searches_pkey do update set n = sr.n + 1, last_at = now() returning sr.n into cnt;
  if cnt < need then return jsonb_build_object('result', 'more'); end if;
  delete from secret.searches sr where sr.player_id = ps.player_id and sr.area = ps.area and sr.x = find.x and sr.y = find.y;
  if not open then return jsonb_build_object('result', 'nothing'); end if;
  if greatest(abs(drop_x - find.x), abs(drop_y - find.y)) > 2 or not private.square_free(season, ps.area, drop_x, drop_y) then
    return jsonb_build_object('result', 'stuck');                                              -- it stays hidden: clear the ground first
  end if;
  special := h.kind in ('idol', 'advantage', 'key', 'necklace', 'page');
  if special then
    insert into public.items (season_id, kind, place, area, x, y, body) values (season, h.kind, 'ground', ps.area, drop_x, drop_y, h.body);
  else
    insert into public.ground (season_id, area, x, y, item, n) values (season, ps.area, drop_x, drop_y, h.kind, 1);
  end if;
  delete from secret.hidden q where q.id = h.id;
  if k.id is not null then delete from public.items i where i.id = k.id; end if;               -- the key is used up only once it has opened it
  perform private.note(season, ps.player_id, 'find', jsonb_build_object('area', ps.area, 'x', find.x, 'y', find.y), jsonb_build_object('kind', h.kind, 'hidden', h.id));
  return jsonb_build_object('result', 'found');
end $$;

-- ---------- 3. pick_up: something lying there, into a free hand ----------
create function public.pick_up(season uuid, id uuid) returns jsonb
  language plpgsql security definer set search_path = '' as
$$ declare ps public.player_state := private.me_playing(season); it public.items; g public.ground;
begin
  if not private.hand_free(ps) then raise exception 'your hand is full'; end if;
  select * into it from public.items i where i.id = pick_up.id and i.season_id = season and i.place = 'ground' and i.area = ps.area for update;
  if it.id is not null then
    if it.owner is not null and it.owner <> ps.player_id then raise exception 'that is not yours to take'; end if;
    update public.items i set place = 'hand', holder = ps.player_id, owner = ps.player_id, area = null, x = null, y = null where i.id = it.id;
    perform private.note(season, ps.player_id, 'pick_up', jsonb_build_object('item', it.id, 'kind', it.kind), null);
    return jsonb_build_object('result', 'taken', 'kind', it.kind, 'body', it.body);
  end if;
  select * into g from public.ground q where q.id = pick_up.id and q.season_id = season and q.area = ps.area for update;
  if g.id is null then raise exception 'nothing there'; end if;
  if g.owner is not null and g.owner <> ps.player_id then raise exception 'that is not yours to take'; end if;
  if g.n > 1 then update public.ground q set n = q.n - 1 where q.id = g.id; else delete from public.ground q where q.id = g.id; end if;
  update public.player_state s set hand = jsonb_build_object('item', g.item) where s.player_id = ps.player_id;
  perform private.note(season, ps.player_id, 'pick_up', jsonb_build_object('ground', g.id, 'item', g.item), null);
  return jsonb_build_object('result', 'taken', 'item', g.item);
end $$;

-- ---------- 4. put_down: what is in the hand, onto a free square where you are ----------
create function public.put_down(season uuid, x int, y int) returns jsonb
  language plpgsql security definer set search_path = '' as
$$ declare ps public.player_state := private.me_playing(season); it public.items;
begin
  if not private.square_free(season, ps.area, put_down.x, put_down.y) then raise exception 'that square is taken'; end if;
  select * into it from public.items i where i.holder = ps.player_id and i.place = 'hand' for update;
  if it.id is not null then
    update public.items i set place = 'ground', holder = null, area = ps.area, x = put_down.x, y = put_down.y where i.id = it.id;   -- still its owner's
    perform private.note(season, ps.player_id, 'put_down', jsonb_build_object('item', it.id, 'x', put_down.x, 'y', put_down.y), null);
    return jsonb_build_object('result', 'down');
  end if;
  if ps.hand is null then raise exception 'your hand is empty'; end if;
  insert into public.ground (season_id, area, x, y, item, n, owner) values (season, ps.area, put_down.x, put_down.y, ps.hand->>'item', 1, ps.player_id);
  update public.player_state s set hand = null where s.player_id = ps.player_id;
  perform private.note(season, ps.player_id, 'put_down', jsonb_build_object('thing', ps.hand->>'item', 'x', put_down.x, 'y', put_down.y), null);
  return jsonb_build_object('result', 'down');
end $$;

-- ---------- 5. vote: one vote a round, never read back ----------
create function public.vote(season uuid, vote_for uuid) returns jsonb
  language plpgsql security definer set search_path = '' as
$$ declare ps public.player_state := private.me_playing(season); tc secret.tribals;
begin
  select * into tc from secret.tribals t where t.season_id = season and t.closed_at is null order by t.opened_at desc limit 1 for update;
  if tc.id is null then raise exception 'no vote is open'; end if;
  if not (tc.state->'voters') ? ps.player_id::text then raise exception 'you do not vote at this Tribal'; end if;
  if vote_for = ps.player_id then raise exception 'you cannot vote for yourself'; end if;
  if not (tc.state->'names') ? vote_for::text then raise exception 'that name cannot be written down'; end if;
  begin
    insert into secret.votes (tribal_id, round, by_player, vote_for) values (tc.id, tc.round, ps.player_id, vote.vote_for);
  exception when unique_violation then raise exception 'your vote is already in';
  end;
  perform private.note(season, ps.player_id, 'vote', jsonb_build_object('tribal', tc.id, 'round', tc.round), null);   -- who for stays in secret.votes only
  return jsonb_build_object('result', 'in');
end $$;

-- ---------- who may call what: visitors nothing; signed-in people the five moves; the helpers nobody from outside ----------
revoke execute on all functions in schema public from public, anon;
revoke execute on all functions in schema private from public, anon, authenticated;
grant execute on function private.is_member(uuid), private.is_staff(uuid), private.my_player(uuid), private.sees_area(uuid, text) to authenticated;
grant execute on function public.join_season(text), public.find(uuid, int, int, int, int), public.pick_up(uuid, uuid), public.put_down(uuid, int, int), public.vote(uuid, uuid) to authenticated;

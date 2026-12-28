# The server's tables (server work, step 3: the plan)

Drawn 2026-12-27 from `SERVER_PILES.md`. Created 2026-12-27 as empty tables (`supabase/migrations/20261227_001_tables.sql`); the trusted moves and live lines are not built yet. Project: `survive` (Supabase, free plan,
US East). Checked against Supabase's own guidance the same day; the checks are at the bottom.

## The shape in one picture

```
 phone ──sign in with Discord──▶ who you are
   │
   ├─ reads ──▶ SHARED tables      (anyone in the season, only the area they are in)
   ├─ reads ──▶ PRIVATE tables     (only your own rows)
   ├─ asks  ──▶ TRUSTED MOVES      (functions: vote, find, pick up, give, build...)
   │                 │ the only way anything changes
   │                 ▼
   │            SECRET tables      (host only; a phone cannot even ask for them)
   └─ hears ◀── live changes       (one private line per area, one per player, one for the host)
```

Three rules hold it together:

1. **A phone never writes to a table.** Every change goes through a trusted move that checks who is asking and whether
   the rules allow it. That is what stops a player handing themselves an idol.
2. **Secrets sit in a room with no door.** The secret tables are in their own section (`secret`) that is not on the
   public side at all. A mistake in a rule elsewhere cannot leak a hiding place.
3. **The server's clock is the clock.** Every time is stamped by the server, never by a phone.

## Who is who

| Table | One row is | Who reads it |
|---|---|---|
| `seasons` | A season: name, rules, when it began, merged, winner | Anyone in that season |
| `members` | A signed-in person in a season: host, crew or player, and their Discord name | That person; host and crew |

A person's role comes only from `members`. It is never taken from anything the person can edit themselves.

## Pile 1: shared tables (10)

Readable by anyone in the season. World tables carry an `area` (the island now, the map chunk later) and a phone asks
only for its own area.

| Table | One row is |
|---|---|
| `tribes` | A tribe: name, color, camp |
| `players` | A player's public face: name, look, tribe, in / out / jury / on leave, wearing the necklace |
| `things` | Something built or standing: fire, shelter, well, crate, raft, torch stand. Never what is hidden in it |
| `ground` | Something lying there: loose items, a mat, a set-down backpack and what shows in it |
| `picked` | A plant or spot that was picked, and when. The phone works out regrowth from the time |
| `live` | What is happening now in a season: the event step, the weather now, the auction lot and bids, the fire race |
| `schedule_posted` | The schedule with the surprises left out |
| `votes_read` | A vote that has been read out at Tribal |
| `posts` | Scores the host chose to post |
| `played` | An idol or advantage played in the open |

Where people are standing is **not a table**. It changes several times a second, so it travels on the live line and
only a player's last place is saved (in `player_state`) now and then. That is the standard way for moving characters.

## Pile 2: private tables (2)

| Table | One row is | Who reads it |
|---|---|---|
| `player_state` | A player's own state: belly, thirst, last place, what is in hand, ordinary things in the backpack as counts (wood 3, coconut 2), doer points | That player; host and crew |
| `items` | One special object: an idol, an advantage, a key, the necklace, a journal page, a gift waiting. It has exactly one place: journal, backpack, hand, ground or played | Whoever holds it; anyone in that area once it is on the ground; everyone once it is played; host and crew always. In a hand, others see only a parcel, never what it is |

`items` is the heart of the fix. An idol is **one row that moves**. It cannot be copied and it cannot be in two places.
Every page is stamped by the server with who wrote it and the day (Tom, 2026-12-13: no forging production's notes).

## Pile 3: secret tables (9)

In the `secret` section. No phone can read them; host and crew reach them only through host moves.

| Table | One row is |
|---|---|
| `secret.hidden` | A hidden thing: what it is, where, how many it takes to find, its lock |
| `secret.tribals` | A Tribal Council: who is there, the round, the tie |
| `secret.votes` | A vote cast: by whom, for whom, when, the reading order |
| `secret.schedule` | The whole schedule: swap, merge, journeys, twists |
| `secret.scores` | A scoring moment: who, what for, how many points; and the splits |
| `secret.weather` | Rain and storms still to come |
| `secret.games` | A challenge or journey's answers and pieces |
| `secret.bots` | How each bot thinks |
| `secret.log` | Every trusted move ever made: who, what, when. Never edited, never deleted |

`secret.log` is the referee's notebook. If a player disputes something, or a bug eats an idol, the host can see exactly
what happened and put it right.

## The trusted moves

Each is one function. It checks who is asking, checks the rules, makes the change, writes the log line, all or nothing.

| Player moves | Host moves |
|---|---|
| `join` (take your seat) | `hide` (hide a thing) |
| `pick` (pick a plant, take from the ground) | `begin`, `step` (run the season and events) |
| `drop`, `set_down`, `pick_up` | `open_vote`, `read_vote` |
| `find` (a hidden thing becomes yours) | `post_scores`, `send_gift` |
| `give` (two doors: backpack GIVE and hand offer, each with its switch) | `set_schedule`, `set_weather` |
| `build`, `eat`, `drink` | `move_player`, `fix` (put something right by hand) |
| `write_page`, `tear_page` | |
| `vote`, `play_idol` | |

## Live changes

- One private line per area (`season:area`), one per player, one for the host and crew.
- When a table row changes, the database itself announces it on the right line. A phone can only join lines it is
  allowed on.
- A phone that reloads or drops out reads the tables again, then listens. The tables are always the truth.

## Mail is not here on purpose

Talk lives on Discord, things live in the game (Tom, 2026-12-27). There is no mail table. The journal's MAIL tab asks a
small server function, which holds the Discord bot's key, for that player's own mail and stores nothing.

## What this costs, honestly

| Limit on the free plan | What a season uses | Verdict |
|---|---|---|
| 200 phones connected at once | About 25 | Fine |
| 100 messages a second | A few | Fine |
| 2 million live messages a month | 1 to 2.5 million for 18 players, by estimate | **Close. Measure before a real season** |
| Pauses after a week with nobody on | A running season never pauses | Fine; wake it before a season |
| No automatic backups on the free plan | | Our own copy every night, kept off the server |

Walking around is what uses the messages: every step one phone sends is counted once for each phone that hears it.
The plan to stay under: a phone sends where it is going, not every step, and hears only its own area. If a full season
still goes over, the paid plan is $25 a month with 5 million. The tiny real season (step 8) is where this gets measured.

## Bots

Bots keep running on the host's page for season one and send their moves like any player. Moving them to the server is
later work and not needed for a friends' season.

## Double-check against Supabase's guidance (2026-12-27)

| Their guidance | This plan |
|---|---|
| Turn on row rules for every table on the public side; take away the default open grants | Every shared and private table has rules; nothing is granted to visitors who are not signed in |
| Do not base permissions on data a user can edit about themselves | Roles come only from `members`, written by host moves |
| Name who each rule is for; index what the rules look up | Every rule is for signed-in people only; `season`, `player` and `area` are indexed |
| Powerful functions: pin where they look things up, and do not leave them open to everyone | Every trusted move is pinned, closed to visitors, and checks the caller first |
| Use private live lines in production | All lines are private |
| Watching tables directly re-checks every change for every listener, on one thread | Not used. The database announces changes on lines instead |
| Free projects should export their own backups | Nightly copy is in the plan |

One thing to know: "the database announces changes" is marked public beta by Supabase. It is the approach their own
guide shows first for this. If it misbehaves, the fallback is the same announcement sent by the trusted move itself; the
tables do not change either way.

## Created and tested (2026-12-27)

23 tables: 14 on the public side, 9 secret. All 23 have row rules on. Visitors have no access to any; signed-in people
have read only, and no write of any kind.

Tried with four made-up people, then every trace removed:

| Who | Seasons | Players | Private states | World | Special objects | Secrets | Writing |
|---|---|---|---|---|---|---|---|
| Host | 1 | 2 | 2 | both islands | both | refused | refused |
| Player A (Tavua, holds an idol) | 1 | 2 | own only | Tavua only | own idol only | refused | refused |
| Player B (Monuriki, a page on the ground there) | 1 | 2 | own only | Monuriki only | that page only | refused | refused |
| Someone not in the season | 0 | 0 | 0 | nothing | nothing | refused | refused |

The host is refused the secret tables directly on purpose: he reaches them through host moves, which are next.
Supabase's security check: no errors, no warnings; 9 notes, one per secret table ("rules on, no rule written"), which
is the design. Speed check: nothing to fix.

Due with the next step: keep this try-out as a test file that can be run again after every change to the rules.

## The first five moves (2026-12-27, `supabase/migrations/20261227_002_first_moves.sql`)

On the server: `join_season`, `find`, `pick_up`, `put_down`, `vote`. Two small secret tables came with them: `invites`
(a one-use seat the host hands out) and `searches` (how far each player is into searching each spot). 25 tables now.

- Groundwork only (Tom: "let's not get ahead of ourselves"): `find` checks the number of searches and a key. A place
  with any other lock (night, facing, holding) stays shut and answers "nothing", as a miss does. The other locks slot
  into the same place later.
- As the game does it: the count is each player's own, an empty spot takes three presses too, and what is found drops
  onto a free square by the spot. It is then picked up with a free hand.
- A found thing belongs to nobody until someone takes it; once taken and put down it is its owner's alone to take.
- A vote: one a round, not for yourself, only a name on the list, only if you are at that Tribal.

Tried with made-up people, 46 tries, every one as it should be, then every trace removed: a made-up invite, a used
invite, searching from outside the season, before being placed, from the other island, a locked place, no free square,
a full hand, a taken square, taking someone's idol, writing an idol straight into the table, voting for yourself, for
someone not there, twice, from outside the Tribal, reading the votes, reading or writing the notebook, changing a
notebook line, searching without signing in. One idol row in existence at the end; one notebook line for each move.

Supabase's security check: no errors. Five warnings, one for each move: "a signed-in person can run this powerful
function". That is the design: the moves are the one door, and each checks the caller first.

Not yet: the position a move trusts is the last one saved, and nothing saves it yet (`here`, with the live lines).

## Sources

- https://supabase.com/docs/guides/database/postgres/row-level-security
- https://supabase.com/docs/guides/realtime/authorization
- https://supabase.com/docs/guides/realtime/broadcast
- https://supabase.com/docs/guides/realtime/benchmarks
- https://supabase.com/docs/guides/platform/manage-your-usage/realtime-messages
- https://supabase.com/docs/guides/platform/backups
- https://supabase.com/docs/guides/getting-started/features

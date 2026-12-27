# The three piles (server work, step 2)

Sorted 2026-12-27 from the code and a live demo board. Nothing in the game changes with this page: it is the map the
server tables get built from.

The test for every piece: **if a player dug into their phone and saw this, would it spoil anything?**

- No: pile 1, the shared world.
- It is theirs alone: pile 2, private to that player.
- Yes: pile 3, host only (host and crew).
- Unclear: it starts in pile 3. A phone only ever gets what that player is allowed to know.

Host and crew see all three piles (Tom, 2026-12-13: "already agreed upon and known by players").

## Where things live today

| Where | What | Trouble |
|---|---|---|
| The board (`crew`, saved in the host's browser) | The season, the world, the schedule, hidden things | Sent whole to every game window, hiding places included |
| Each player's own device (`survivor-set-save-v1`) | Hand, backpack, belly, thirst, journal, idols held | Lost if the browser is cleared; a player could edit it |
| The host page's memory only (`tc`) | A vote in progress | Not saved anywhere: a refresh in the middle of Tribal loses the votes |
| The host's browser (`survivor-score-feed-v1`) | The scoreboard's feed | Only on that one browser |
| Messages between pages (about 50 kinds) | Where people stand, what they do | Only works inside one browser |

All five move to the server. The second and third rows are the important finds: they are not on the board at all today.

## Pile 1: the shared world

Shared does not mean everybody. A phone gets the part of the world it is near (its island, later its map chunk);
another tribe's camp does not land on it.

| Piece | In the code | Note |
|---|---|---|
| Where people stand, what they hold in hand, sitting, sleeping | `people`, `alive`/`hello` messages, `sitting`, `tribalSeats` | Bots too (their place, not their thinking) |
| What stands built: fires, shelters, wells, crates, rafts, torch stands | `things` | Without what is hidden inside (pile 3) |
| What lies on the ground | `ground` | A parcel on the ground can be looked into by anyone |
| Mats and backpacks set down | `mats`, `packs` | A set-down backpack shows what is in it, never the journal |
| Plants and food as they stand: palms, pines, bamboo, rocks, sticks, stones, vau, shoals, nets, flint | `palms` `pines` `bamboo` `rocks` `sticks` `stones` `vau` `shoals` `nets` `flints` `flintSalt` `crabDay` `snailNight` | Becomes "when it was last picked"; the phone works out regrowth |
| The weather now | `weather` | Rain still to come is pile 3 |
| The season everyone knows: tribes, colors, camps, who is in, out, on the jury, merged, the winner, the rules, the clock | `season.tribes` `.cast` (name, look, tribe, out, jury) `.merged` `.winner` `.rules` `.clock` `.begunAt` `.sizes` `.leave` `.stand` | |
| Who wears the necklace | `season.neck` | Public, as on the show |
| The schedule with the surprises left out | `schedule` through `forPlayers` | The filter is already written |
| What is happening now at an event: the step, the auction lot and bids, the fire race, buffs dropped | `run` `auction` `fireRace` `buffs` `lightOn` `maroon` `call` | Only the parts players watch |
| Votes that have been read out | `tc.read` | Unread votes never leave pile 3 |
| Scores the host posts for players | `posts` | Only what he posts |

## Pile 2: private to each player

One row per player on the server. The player and the host read it; nobody else.

| Piece | In the code |
|---|---|
| Backpack and what is carried: tools, food, canteen, mat, torch, pole, key | the player's save (`hand` aside: what is in the hand shows, pile 1), `season.packs` |
| Idols and advantages held | `idol` `moreIdols` `advantage` |
| Belly and thirst | `belly` `thirst` |
| The journal: pages written, pages found, the map | `book` `finds` `gotMap` |
| Mail to this player, gifts waiting | `season.talk` (to one player), `gifts` |
| Their own doer points and deeds | `doer` `deeds` |
| Their own vote once cast | new |
| Real name and Discord name | `cast.real` `cast.discord` |

## Pile 3: host only

| Piece | In the code |
|---|---|
| What is hidden where: idols, advantages, keys, clues, locks | `things[].holds` `.found` `.need` `.lock`, hidden spots |
| A vote in progress: every vote, the order, the tie | `tc` |
| An idol or advantage set before Tribal | `pw` (`pretc`) |
| The scoreboard: totals, the feed, splits | `crew_score`, `splits`, the feed |
| The whole schedule: swap round, merge round, journeys, twists | `schedule` (all of it) |
| Rain and storms still to come | `weather` (ahead of now) |
| A challenge or journey's answers and pieces | `play` `jour` |
| How each bot thinks | `cast.dials` `.likes` `.style` `.bot` |
| The host's own backpack, stopwatch, notes to self | `hostPack` `splits` `homed` `firePaid` `season.me` |

## Things that move between piles

Each move is one server function, so it cannot be faked from a phone.

| Move | From | To |
|---|---|---|
| A player finds a hidden thing | 3 | 2 (the finder) |
| A backpack is set down | 2 | 1 (its contents, not the journal) |
| A backpack is picked up again | 1 | 2 |
| A page is torn out and handed over, or left on the ground | 2 | 2 (the other player) or 1 |
| An idol is played at Tribal | 2 | 1 |
| A vote is cast | the phone | 3 |
| A vote is read out | 3 | 1 |
| The host posts scores | 3 | 1 |
| Tree mail is sent | 3 | 2 for each player in the tribe |

## Settled: all talk lives on Discord (Tom, 2026-12-27)

"I would like to have all communication and that sort of data taking place on Discord. So that Discord is handling all
of the security and safety features for communication. And the game is only handling the skin of everything."

- Tree mail and the host's notes to a player are written to Discord and kept there. The game stores none of them:
  `season.talk` does not go to the server, and "mail to this player" leaves pile 2.
- The journal's MAIL tab becomes a window: it asks Discord for that player's mail when opened and shows it in the
  game's own look (Tom, 2026-12-13: the player "sees it as the game's own interface"). Nothing is copied.
- Who a player is comes from Discord sign-in. The one piece that is ours is the small door that hands a signed-in
  player their own mail and nobody else's.
- Still the game's: pages a player writes in the journal. They are things, like idols: torn out, handed over, left on
  the ground (2026-12-13: the page stores "any notes players make").
- Confirmed (Tom, 2026-12-27): "If it's a game piece, it should just live in the game. It's the communication that's
  important for me to be on Discord and the security and privacy being handled by Discord exclusively. The game is
  just a window into Discord."
- The rule from here on: talk lives on Discord, things live in the game.

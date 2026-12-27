# For any Claude working in this repo

This is SURVIVE, Tom's own game. It moved here from `tbehnaudio/gamekid-lab` on 2026-12-26 with its own copy of the engine (`src/`, `art/`). Nothing here is shared with Tyler; engine changes need no one else's say. Improvements Tyler makes to his engine do not arrive by themselves.

Read first: `stories/survivor/HANDOFF.md`, then `stories/survivor/RULES.md`. `stories/survivor/DESIGN.md` is the full decision log (very long: search it, don't read it whole).

How to work:
- One branch a work session (`tom/topic`), merged when the session's work is tested. Never one branch per small change.
- Log decisions in `DESIGN.md` in one batch at the end of the session, with the date and Tom's words.
- Quick tests for what changed; the full sweep (`stories/survivor/tests`, about 70 minutes) only when several builds have stacked up or shared files changed. Say when one is due.
- New tests wait for the thing to happen (`wait_for_function`), not for a timer.
- Season one is played with the core. What is parked is switched off in `catalog.js` (PARK), listed in `RULES.md` ("Parked for season one"), never removed. A new thing is asked the same question first: does a friend playing their first season need it?
- After a change to plants, camps or the set: `python3 tools/survivor_even.py`.
- Measure before and after any speed work.
- Tom is not a programmer. Lead on the technical side: recommend the standard way, say why, and push back when a request would be built wrong. Plain words, one next step at a time.

Agreed direction (2026-12-26), in order, no new features until the first two are in: one true copy of the board on a server (Supabase; Discord stays the record for talk); the map baked and cut into chunks; the host page a thin control panel.

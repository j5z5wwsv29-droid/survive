"""PARKED FOR SEASON ONE (Tom, 2026-12-27): the game as players get it, with every parked thing off. Each parked thing's own test still runs
with it brought back (sitecustomize.py); this one checks the parked state itself: the switches, what is off each list, what pays, no roof
wear, no husks, a torch lit at a fire with no husk, and a shelter with the tarp on it standing through the sword's break."""
import sys; sys.path.insert(0, "/home/claude/tools")
from lab import Lab
fails = []
def check(name, ok, d=""):
    print(("PASS  " if ok else "FAIL  ") + name + ("  " + str(d)[:300] if d != "" else ""), flush=True)
    if not ok: fails.append(name)
# ---- the host's page: the catalogue, the lists, the roof, the tarp
H = Lab("survivor_crew.html", phone=True); hp = H.pg; hev = H.ev
hev("() => localStorage.clear()"); hp.reload(); hp.wait_for_function("() => window.CREWVIEW && window.SURVIVOR_HOST", timeout=30000); hp.wait_for_timeout(2500)
C = hev("() => { const C = window.SURVIVOR_CATALOG; return { park: C.PARK, was: C.WAS, sleep: C.TUNE.sleep, roof: C.TUNE.roof, pole: C.TUNE.pole.lasts, net: C.TUNE.net.lasts, snail: C.TUNE.snail.perHead, grub: C.RESOURCES.rock.gives.grub.perHead, nights: C.TUNE.ttorch.nights, cats: [].concat.apply([], C.VIEWS.CATS().map(c => c[1].map(q => q[0]))), built: C.VIEWS.BUILT().map(q => q[0]), trap: !!C.BUILDS.trap }; }")
check("every switch is on (parked)", all(v is True for v in C["park"].values()) and len(C["park"]) == 12, C["park"])
check("the catalogue keeps what each dial was", C["was"] == {"poleLasts": 30, "netLasts": 20, "roofRain": 6, "roofStorm": 3, "pillowWoven": 0.05, "pillowReal": 0.25, "platform": 0.35, "snail": 0.35, "grub": 0.5, "nights": 3}, C["was"])
check("pillows pay nothing; a mat on a bare platform pays as on the ground; under a roof it pays double", C["sleep"]["pillowWoven"] == 0 and C["sleep"]["pillowReal"] == 0 and C["sleep"]["platform"] == C["sleep"]["mat"] and C["sleep"]["roof"] == 2 * C["sleep"]["mat"], C["sleep"])
check("made gear never wears out; a torch never burns out", C["pole"] >= 1e9 and C["net"] >= 1e9 and C["nights"] >= 1e9, [C["pole"], C["net"], C["nights"]])
check("no night snails; their share is on the rock grubs (0.5 + 0.35)", C["snail"] == 0 and abs(C["grub"] - 0.85) < 1e-9, [C["snail"], C["grub"]])
check("off the host's item list: clam, real pillow, husk; still on it: tarp, woven pillow, hammock, spear", not any(k in C["cats"] for k in ("clam", "pillow", "husk")) and all(k in C["cats"] for k in ("tarp", "wpillow", "hammock", "fishgear")), [k for k in ("clam", "pillow", "husk", "tarp", "wpillow", "hammock", "fishgear") if k in C["cats"]])
check("the fish trap is off the host's built list, and still in the catalogue", "trap" not in C["built"] and C["trap"] and "raft" in C["built"], C["built"])
hp.click("#tools [data-tool=gear]"); hp.wait_for_timeout(500)
hev("() => { CREWVIEW.fillAll(); document.querySelector('#begin').click(); }"); hp.wait_for_timeout(600)
hev("() => { CREWVIEW.crew.season.rules.bots = 'off'; CREWVIEW.crew.season.cast.forEach(c => { delete c.unplaced; }); CREWVIEW.skipOpening(true); }"); hp.wait_for_timeout(1200)
home = hev("() => CREWVIEW.bots()[0]")["home"]
def roof(tarp):
    hev("""([h, tarp]) => { const C = CREWVIEW.crew, now = Date.now(); C.things = C.things.filter(c => !/^tr/.test(c.id));
      C.things.push({ id: 'tr0', kind: 'shelter', walls: true, map: 'world', x: h.x, y: h.y, holds: null, found: null, wear: Object.assign({ v: 0, t: now - 40 * 3600000 }, tarp ? { tarp: now - 39 * 3600000 } : {}) });
      [1, 2].forEach(i => C.things.push({ id: 'tr' + i, kind: 'shelter', of: 'tr0', n: i, map: 'world', x: h.x + i, y: h.y, holds: null, found: null }));
      C.weather = { rain: [], storm: [[now - 40 * 3600000, 0]] }; }""", [home, tarp])
kind = lambda: hev("() => (CREWVIEW.crew.things.find(q => q.id === 'tr0') || {}).kind")
roof(False); w = hev("() => window.SURVIVOR_CATALOG.rain.wear(CREWVIEW.crew.weather, CREWVIEW.crew.things.find(q => q.id === 'tr0').wear, Date.now(), SURVIVOR_HOST.GK())")
check("forty hours of storm wear the roof nothing", w < 0.001, w)
def sword(): hev("() => { new BroadcastChannel('survivor-island').postMessage({ t: 'zorro', act: 'break', id: 'tr0' }); }"); hp.wait_for_timeout(700)
sword(); check("no tarp: the sword still takes the roof off (the walls go back first)", kind() == "platform", kind())
roof(True); sword(); check("the tarp on it: the sword does not break it", kind() == "shelter", kind())
check("no page errors on the host's page", not H.errs or all("403" in e or "ERR_" in e or "Failed to load" in e for e in H.errs), H.errs[:3]); H.close()
# ---- the player's game: the BUILD list, a coconut, a torch
L = Lab("survivor.html", phone=True); pg = L.pg; ev = L.ev
ev("() => localStorage.clear()"); pg.reload(); pg.wait_for_timeout(2500)
for i in range(60):
    if ev("() => G.state.scene === 'world' && !G.busy && !G.dlg && !G.listUI && G.map && !!G.map.world"): break
    pg.keyboard.press("z"); pg.wait_for_timeout(220)
pg.wait_for_timeout(2600)
spot = ev("""() => { const P = G.player, t = G.map.t, ok = (x, y) => t[y] && 'sgp'.includes(t[y][x]);
  for (let r = 0; r < 8; r++) for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) { const x = P.tx + dx, y = P.ty + dy; if (ok(x, y) && ok(x, y - 1) && ok(x, y + 1) && ok(x - 1, y)) { const w = G.ISLAND.where(G.mapId, x, y); return [w.x, w.y]; } } return null; }""")
ev("([x, y]) => { G.ISLAND.go({ x, y }, 'TEST'); }", spot); pg.wait_for_timeout(700)
items = lambda: ev("() => { const u = G.listUI; return u ? (u.items || u.list || []).map(t => String(t.label || t)) : null; }")
def close():
    for k in range(6):
        if not ev("() => !!G.dlg || !!G.listUI"): break
        pg.keyboard.press("x" if ev("() => !!G.listUI") else "z"); pg.wait_for_timeout(350)
pg.keyboard.press("Escape"); pg.wait_for_timeout(500)
for k in range(8):
    if ev("() => { const v = G.survivorPackAt(); return v && v.at === 'side' && v.side === 'build'; }"): break
    pg.keyboard.press("ArrowRight" if not ev("() => G.survivorPackAt().at === 'side'") else ("ArrowDown" if ev("() => ['sched', 'journal'].includes(G.survivorPackAt().side)") else "ArrowUp")); pg.wait_for_timeout(250)
pg.keyboard.press("z"); pg.wait_for_timeout(700); it = items() or []
check("the BUILD list has no fish trap; the chair and the trail torch are on it", it and not any("TRAP" in t for t in it) and any(t.startswith("CHAIR") for t in it) and any(t.startswith("TRAIL TORCH") for t in it), it)
close(); pg.keyboard.press("Escape"); pg.wait_for_timeout(400)
if ev("() => !!G.survivorPackAt()"): pg.keyboard.press("x"); pg.wait_for_timeout(400)
at = ev("() => G.islandPlace()")
ev("([x, y]) => { const c = JSON.parse(localStorage.getItem('survivor-crew-v1')) || {}; c.things = (c.things || []).filter(t => t.kind !== 'firepit'); c.things.push({ id: 'tfire', map: 'world', x, y: y - 1, kind: 'firepit', holds: null, need: 1, found: null, wood: 8, until: Date.now() + 3 * 3600000, lit: Date.now() }); localStorage.setItem('survivor-crew-v1', JSON.stringify(c)); new BroadcastChannel('survivor-island').postMessage({ t: 'crew' }); }", [at["x"], at["y"]]); pg.wait_for_timeout(900)
ev("() => { const f = G.S.flags; f.hand = 'ttorch'; f.husk = 0; G.player.dir = 'up'; }"); pg.wait_for_timeout(300)
pg.keyboard.press("z"); pg.wait_for_timeout(900); close()
check("a burning fire lights a trail torch with no husk", ev("() => G.S.flags.hand") == "ttorch_l" and ev("() => G.S.flags.husk || 0") == 0, [ev("() => G.S.flags.hand"), ev("() => G.S.flags.husk || 0")])
check("no page errors in the game", not L.errs or all("403" in e or "ERR_" in e or "Failed to load" in e for e in L.errs), L.errs[:3]); L.close()
print("RESULT", "FAIL " + str(fails) if fails else "PASS")

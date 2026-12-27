"""PARKED THINGS, IN THEIR OWN TESTS (2026-12-27). catalog.js PARK switches things off for season one; the test of a parked thing still has
to run it. Python loads this file by itself before a test starts (runone.sh puts this folder on PYTHONPATH). For a test named in UNPARK
below, every browser page it opens gets 'survivor-unpark' in its storage before the game loads, so the catalogue brings those things back
for that test only. A test not named here runs the game as players get it. UNPARK=trap,... in the environment does the same by hand."""
import os, sys
UNPARK = {
    'trap_test.py': 'trap', 'bot_trap_test.py': 'trap',
    'dive_test.py': 'diveSpear',
    'pole_test.py': 'gearWear', 'net_test.py': 'gearWear',
    'roof_test.py': 'roofWear,tarpOld,platformBonus', 'bot_roof_test.py': 'roofWear',
    'pillow_test.py': 'pillowPay,realPillow', 'shelter_test.py': 'platformBonus,pillowPay',
    'snail_night_test.py': 'nightSnails', 'per_player_test.py': 'nightSnails',   # (per_player: the sizing rule, on the numbers it was written for)
    'batch4_host_test.py': 'tarpOld', 'batch4_test.py': 'roofWear', 'belly_test.py': 'torchFuel',
    'bot_torch_test.py': 'torchFuel', 'trail_torch_test.py': 'torchFuel', 'torch_routine_test.py': 'torchFuel',
}
_keys = os.environ.get('UNPARK') or UNPARK.get(os.path.basename(sys.argv[0] if sys.argv else ''))
if _keys:
    try:
        from playwright.sync_api import Browser
        _js = "try { localStorage.setItem('survivor-unpark', %r); } catch (e) {}" % _keys
        _ctx, _page = Browser.new_context, Browser.new_page
        def new_context(self, *a, **k):
            c = _ctx(self, *a, **k); c.add_init_script(_js); return c
        def new_page(self, *a, **k):
            p = _page(self, *a, **k); p.context.add_init_script(_js); return p
        Browser.new_context, Browser.new_page = new_context, new_page
    except Exception as e:  # no playwright: nothing to do
        sys.stderr.write('sitecustomize: %s\n' % e)

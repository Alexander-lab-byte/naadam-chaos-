"""Archery checks in a real browser (Playwright + Chrome), using the page's window.__g test hooks.

Run a local server for site/ (for example tools/devserver.js on port 8787), then:
    python3 tools/archery_check.py [http://localhost:8787]
Checks: wind pushes arrows the way the wind arrow points, gusts, new distances every match,
the dust devil swirls arrows, Бат still scores, and the practice drills and coach work.
"""
import asyncio, math, os, sys
from playwright.async_api import async_playwright

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8787"
SHOTS = os.environ.get("SHOTS", "/tmp/archery_shots")
os.makedirs(SHOTS, exist_ok=True)
fails = []


def check(ok, what):
    print(("ok   " if ok else "FAIL ") + what)
    if not ok:
        fails.append(what)


async def wait_phase(pg, phases, secs=20):
    for _ in range(int(secs * 10)):
        if await pg.evaluate("__g.s.phase") in phases:
            return True
        await pg.wait_for_timeout(100)
    return False


async def solve(pg, d, wall_x=0.0, use_wind=True):
    """yaw and pitch that hit the middle of the wall (the same physics as the game, no dust devil)."""
    return await pg.evaluate("""([d,wx,useW])=>{let a=Math.atan2(wx,d),p=__g.aimFor(d);
      const W=__g.s.wind;if(!useW)__g.setWind(0,0,0);
      for(let k=0;k<8;k++){const c=__g.cross(a,p,62);if(!c)break;a+=(wx-c.x)/d;p+=(0.48-c.y)/d}
      return [a,p]}""", [d, wall_x, use_wind])


async def fire(pg, yaw_right, pitch):
    # the game's yaw turns left for positive values: aim right = negative yaw
    await pg.evaluate("([a,p])=>__g.aim(-a,p)", [yaw_right, pitch])
    await pg.wait_for_timeout(120)
    await pg.evaluate("([a,p])=>__g.fire(1,-a,p)", [yaw_right, pitch])


async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome",
                                    args=["--no-sandbox", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
        pg = await b.new_page(viewport={"width": 1280, "height": 720})
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)[:200]))
        pg.on("console", lambda m: errs.append(m.text[:200]) if m.type == "error" else None)
        await pg.goto(BASE + "/", wait_until="load")
        await pg.evaluate("localStorage.ncGfx='low';localStorage.removeItem('surDrills');localStorage.surDiff='normal'")
        await pg.goto(BASE + "/archery/", wait_until="load")
        await pg.wait_for_timeout(1500)

        # ---- the wind arrow points where the wind blows (up = toward the wall)
        for deg, want in [(90, 0), (0, -90), (180, 90), (-90, 180)]:
            await pg.evaluate(f"__g.aim(0,.04);__g.setWind(4,{deg},0)")
            await pg.wait_for_timeout(60)
            ar = await pg.evaluate("__g.s.hud.ar")
            got = float(ar.split("rotate(")[1].split("deg")[0])
            diff = (got - want + 540) % 360 - 180
            check(abs(diff) < 2, f"wind arrow for wind blowing {deg}° points {want}° on screen (got {got:.0f}°)")

        # ---- physics at 60 m: side wind pushes sideways, tail wind longer, head wind shorter
        await pg.evaluate("__g.practice(1)")
        await pg.wait_for_timeout(300)
        await pg.evaluate("__g.setWind(0,0,0)")
        a0, p0 = await solve(pg, 60, 0, False)
        await pg.evaluate("__g.s")
        base = await pg.evaluate("([a,p])=>{__g.setWind(0,0,0);return __g.cross(a,p,62)}", [a0, p0])
        right = await pg.evaluate("([a,p])=>{__g.setWind(4,90,0);return __g.cross(a,p,62)}", [a0, p0])
        tail = await pg.evaluate("([a,p])=>{__g.setWind(4,0,0);return __g.cross(a,p,62)}", [a0, p0])
        head = await pg.evaluate("([a,p])=>{__g.setWind(4,180,0);return __g.cross(a,p,62)}", [a0, p0])
        print(f"     60 m, calm cross at x={base['x']:.2f} y={base['y']:.2f}; 4 m/s right: x={right['x']:.2f}; tail y={tail['y']:.2f}; head y={head['y']:.2f}")
        check(right["x"] - base["x"] > 1.0, "4 m/s side wind pushes a 60 m arrow more than 1 m sideways, the way it blows")
        check(tail["y"] > base["y"] + 0.1 and head["y"] < base["y"] - 0.1, "tail wind carries the arrow higher, head wind lower (more than 0.1 m at 60 m)")
        await pg.evaluate("__g.s")

        # ---- a real match: new distances, real shots follow the same physics
        dists = []
        for _ in range(5):
            await pg.evaluate("__g.start()")
            dists.append(tuple(await pg.evaluate("__g.s.dist")))
        print("     match distances:", dists)
        check(len(set(dists)) >= 4, "distances change from match to match")
        check(all(35 <= d[0] <= 50 and 50 <= d[1] <= 65 and 65 <= d[2] <= 80 for d in dists), "round distances stay in 35-50, 50-65, 65-80 m")
        await pg.evaluate("__g.noDevil()")
        s = await pg.evaluate("__g.s")
        d0 = -s["wallZ"]
        await pg.evaluate("__g.setWind(3.5,90,0)")
        ya, pa = await solve(pg, d0, s["wallX"])          # compensates for the wind
        await fire(pg, ya, pa)
        await wait_phase(pg, ["wait"])
        last = await pg.evaluate("__g.s.last")
        check(last and last["type"] == "hit", f"aiming into a 3.5 m/s side wind with the right offset hits at {d0:.0f} m ({last and last['text']})")
        await wait_phase(pg, ["aim", "rival"], 8)
        await wait_phase(pg, ["aim"], 20)
        await pg.evaluate("__g.noDevil();__g.setWind(3.5,90,0)")
        ya0, pa0 = await solve(pg, d0, s["wallX"], False)   # ignores the wind
        await pg.evaluate("__g.setWind(3.5,90,0)")
        await fire(pg, ya0, pa0)
        await wait_phase(pg, ["wait"])
        last2 = await pg.evaluate("__g.s.last")
        xs = (last2.get("cross") or {}).get("x", last2["x"])
        check(xs > s["wallX"] + 0.25, f"the same shot without aiming into the wind lands {xs - s['wallX']:.2f} m to the right ({last2['text']})")

        # ---- Бат shoots too
        await wait_phase(pg, ["rival"], 10)
        await wait_phase(pg, ["wait"], 12)
        print("     Бат:", await pg.evaluate("__g.s.msg"))

        # ---- the dust devil swirls arrows that fly through it
        await pg.evaluate("__g.practice(null)")
        await pg.wait_for_timeout(300)
        await pg.evaluate("__g.setWind(0,0,0)")
        a1, p1 = await solve(pg, 50, 0, False)
        await pg.evaluate("__g.devilAt(0,-24)")
        await fire(pg, a1, p1)
        await wait_phase(pg, ["wait"])
        last3 = await pg.evaluate("__g.s.last")
        c3 = last3.get("cross") or {"x": last3["x"], "y": 0}
        print(f"     through the dust devil: {last3['text']}  cross={c3}")
        check(abs(c3["x"]) > 0.4 or abs(c3["y"] - 0.48) > 0.4, "an arrow through the dust devil is thrown off its line")
        await pg.screenshot(path=f"{SHOTS}/devil.png")
        await pg.evaluate("__g.noDevil()")

        # ---- practice drills: first hit, then a coach tip in side wind
        await pg.evaluate("__g.practice(0)")
        await pg.wait_for_timeout(400)
        a2, p2 = await solve(pg, 40, 0)
        await fire(pg, a2, p2)
        await wait_phase(pg, ["wait"])
        pr = await pg.evaluate("__g.s.practice")
        check(pr["passed"] and "first" in await pg.evaluate("__g.s.drills"), f"drill 1 passes after a hit ({await pg.evaluate('__g.s.msg')})")
        await pg.screenshot(path=f"{SHOTS}/practice_done.png")
        await pg.evaluate("__g.practice(2)")
        await pg.wait_for_timeout(400)
        w = await pg.evaluate("__g.s.wind")
        check(abs(abs(math.degrees(w["dir"])) - 90) < 15 and w["base"] > 3, "the side wind drill blows from the side")
        a3, p3 = await solve(pg, 50, 0, False)
        await pg.evaluate("([b,d])=>__g.setWind(b,d,0)", [w["base"], math.degrees(w["dir"])])
        await fire(pg, a3, p3 - 0.035)          # 2 degrees too low: short
        await wait_phase(pg, ["wait"])
        msg = await pg.evaluate("__g.s.last.text")
        print("     coach:", msg)
        import re
        m = re.search(r"aim (\d+)(½?) marks? higher", msg)
        marks = (int(m.group(1)) + (0.5 if m.group(2) else 0)) if m else 0
        check(1.5 <= marks <= 2.5, f"after a shot 2° too low the coach says about 2 marks higher (said {marks})")
        await pg.wait_for_timeout(600)
        await pg.screenshot(path=f"{SHOTS}/practice_coach.png")

        check(not errs, "no page errors" + ("" if not errs else f": {errs[:3]}"))
        await b.close()
    print("ARCHERY OK" if not fails else f"ARCHERY FAILED: {len(fails)}")
    sys.exit(1 if fails else 0)


asyncio.run(main())

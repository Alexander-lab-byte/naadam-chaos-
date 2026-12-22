# Naadam Chaos 🏹🐎🤼

A goofy party game about Mongolian **Naadam**, made with **Godot 4.7** (GDScript).

## How to run
1. Install **Godot 4.7.2** (standard version, not .NET) from https://godotengine.org/download
   - Everyone on the team must use the **same version**.
2. Open Godot → **Import** → choose the `project.godot` file in this folder.
3. Press **F5** (or the ▶ button) to play.

## Controls (Bökh / wrestling)
| | Move | Push | Grab |
|---|---|---|---|
| Player 1 (red) | W A S D | Space | Left Shift |
| Player 2 (blue) | Arrow keys | Enter | Right Shift |
| Gamepad 1 / 2 | Left stick | A | X |
| Phone / tablet (red) | Left thumb (the stick appears where you touch) | PUSH button | GRAB button |

**C** = Player 2 human / computer. **R** = restart. **Esc** (or P, or START) = pause menu.
After a match: **H** = Hall of Titles, **T** = archery (both are also in the pause menu).
On a touch screen: **II** (top right) = pause menu; after a match the **REMATCH** and **MENU** buttons appear.

**Real bökh rule:** you lose ONLY if your **knee, elbow or back** touches the grass. There is **no ring** and no ring-out:
if you drift too far, the zasuul pushes you back, and if you wander far away he brings both wrestlers back to the middle.
Your **palms are allowed** on the grass: when you are tipping over, press PUSH to
throw your palms down = **PALM SAVE**. It has a cooldown, so time it well.

### Grips and techniques (мэх)
1. **GRAB** when close = take a grip (барьц). Hold it **1.2 s** = **locked grip** (лав барьц), every technique gets stronger.
2. With a grip, **GRAB + a direction** = a real technique. The game picks the one that fits:

| Direction | Rival is... | Technique |
|---|---|---|
| toward him | leaning back | **Тахимдах** – knee-back pick |
| toward him | standing | **Дэгээдэх** – inside leg hook |
| away (pull) | coming in / leaning forward | **Ачих** – shoulder load throw |
| away (pull) | standing | **Сээрэн дунгуй** – hip roll |
| sideways | stepping sideways | **Өсгийдөх** – heel sweep |
| sideways | – (locked grip) | **Гуядах** – thigh lift |
| sideways / none | – | **Мушгих** – twist down |
| none | – (locked grip) | **Тонгорох** – lift and flip back |
| run at him + GRAB (no grip) | – | **Хөл авах** – leg grab dive |

3. When the rival starts a technique, a **!** appears over your head. Press **GRAB** fast = **Хариулт (counter)**: you throw *him*.
4. Tip: push and pull with the grip to make him lean, **then** throw the way he leans. Off-balance rivals fall much easier.
5. **PUSH** while he holds you = break his grip.
6. **No spamming.** Every move needs time to come back: push 0.9 s, a technique or counter 1.5 s, a grab at the air 0.8 s,
   and a new grip must settle 0.45 s before a technique. The **ring under your wrestler** shows it: left half = PUSH
   (your colour), right half = GRAB (gold). Mashing a button that is not ready = **TOO EAGER!** (that move waits 0.5 s
   longer and you wobble). The CPU follows the same rules. Tune it in the **Anti-spam** group on the player.

Each technique can land **clean** (hard fall), **partial** (you're tipping: PALM SAVE can still rescue you!) or **fail** (he dodges, зайллаа).

First to 3 wins becomes **Arslan (Lion)**. The loser becomes **Bayan Khodood** ("full stomach"),
like the last horse at Naadam: celebrated, arrogant, and starts the rematch heavier.

## Project structure
```
scenes/
  main.tscn        - wrestling arena (field, camera, UI)
  player.tscn      - one wobbly wrestler (RigidBody3D)
scripts/
  input_setup.gd   - keyboard controls for both players (change keys here)
  touch_controls.gd - phone controls: stick, PUSH, GRAB, pause, REMATCH, MENU (same input actions as the keys)
  gfx.gd           - graphics levels, touch screen and notch margins (autoload "Gfx")
  player.gd        - movement, wobble, push, grip, techniques, being thrown, CPU wrestler
  mekh.gd          - the techniques (мэх) table: names, chances, how each one throws
  field_builder.gd - the Naadam field: places terrain, grass, banners, gers, crowd, flags, trees, eagles
  archery_range.gd - the archery range behind the ring: archers draw and shoot, sur fall, judges sing "Уухай!"
  camera_rig.gd    - camera that follows the wrestlers and zooms
  arena.gd         - round rules (knee/elbow/back), score, Bayan Khodood ending
  title_forge.gd   - zasuul announcer: builds grand champion titles
  character_animator.gd - picks animations (placeholder or Blender model)
  juice.gd         - effects: camera shake, hit-stop, squash, dust, confetti
shaders/           - terrain, grass, sky, crowd, flag, horsehair, foliage, eagle (+ common.gdshaderinc)
tests/
  sim_cpu.gd       - CPU vs CPU balance test (headless)
  test_touch.gd    - phone controls: two fingers, pause, rematch, notch margins, the menu fits a phone
  test_range.gd    - the archery range: archers shoot in turns, arrows arc high, sur fall, nothing in the way
  shot_views.gd    - screenshots of the field from several cameras (for layout work, not a test)
assets/
  env/             - terrain.glb, naadam_props.glb, scatter.json, textures/ (made by the Blender scripts)
  models/          - Blender models go here (export as .glb)
  sounds/          - sound effects and music
```

## Tuning the fun
Click `Player1` / `Player2` in `main.tscn` and change values in the **Inspector**:
`move_force`, `push_strength`, `push_tip`, `upright_strength` (lower = more wobbly), etc.

**Important:** `push_strength` makes the rival SLIDE away. `push_tip` makes the rival
TIP OVER (knee/elbow/back falls). With the old value (push 7, tip 3) every test round ended
by ring-out, so the bökh rule never happened. New defaults: push 4, tip 8, upright 20.
(Ring-out was removed later: real bökh has no ring. The soft edge is `field_radius` / `reset_radius` on `Main`.)

Techniques: chances and throw shapes are in `scripts/mekh.gd` (`TABLE`). Grip feel is in the
**Grip and techniques** group on the player (`grip_spring`, `lock_time`, `grab_range`...).
Balance test: `godot --headless --fixed-fps 60 -s res://tests/sim_cpu.gd`.

## The Naadam field (environment)
Everything around the wrestlers is made in Blender by scripts, then brought to life by shaders:

| File | What it makes |
|---|---|
| `art/blender/make_textures.py` | felt, ger door ornaments (өлзий, үүлэн хээ), horsehair, Mongolian flag with Soyombo, grass, dirt, rock |
| `art/blender/build_environment.py` | `assets/env/terrain.glb` (steppe, hills, mountains), `assets/env/naadam_props.glb` (ger, banner, flag, grandstand, 8 crowd people, larch, rocks, eagle), `assets/env/scatter.json` |
| `scripts/field_builder.gd` | places it all when the game starts |
| `shaders/` | wind on grass, trees and horsehair; waving flags; moving clouds + cloud shadows; cheering crowd; eagles |

Rebuild after changing a script: `python3 art/blender/make_textures.py`, then
`blender -b -P art/blender/build_environment.py` (or run it from Blender's Scripting tab).

**Slow computer?** Click `Field` in `main.tscn` and lower `grass_density` / `crowd_density`.

## Adding Blender models + animations
See **[ANIMATIONS.md](ANIMATIONS.md)** – clip names, export steps, and how the
`Model` node replaces the placeholder shapes automatically.

## Web version (playtest build)
https://naadam-chaos.vercel.app opens on a **start screen** (pick an event). The wrestling game is at `/bokh/`
(`/bokh/?fast=1` = fast mode for slow computers), archery at `/archery/`, the Hall of Titles at `/hall/`.
Files are in `site/`, see `site/README.md`.
Phones: both games work with touch. `/bokh/?touch=1` shows the touch buttons on a computer (for testing).

### Full screen and phones
- **Full screen:** the first tap, click or key in a game (wrestling or archery) makes the page full screen.
  On Android it also turns the game sideways. If the player leaves full screen, a small **Full screen** button
  brings it back (the game does not force it again).
- **iPhone:** Safari has no full screen for web pages. The first tap shows a tip: Share, then **Add to Home
  Screen**. From that icon the site opens without the browser bars (`manifest.webmanifest` + Apple meta tags).
- **No black bars:** the pages use `viewport-fit=cover`, so the 3D view also fills the parts next to a notch.
  Buttons and text stay out of the notch and the home bar (`env(safe-area-inset-*)` on the pages,
  `Gfx.safe_margins()` in Godot). The wrestling loading screen fills the sides with the blurred picture.
- **Phone held upright:** a card asks to turn the phone sideways.
- **Phone menu:** bigger buttons and text, no "2 players" button (a phone has no keys for the blue wrestler).
- **Icon:** `site/icons/` (Naadam Chaos ornament frame, not the Godot logo).

## Backend (Express + MongoDB)
`api/index.js` runs on Vercel as one serverless function. It needs `MONGODB_URI` (set in Vercel).

| Route | What it does |
|---|---|
| `POST /api/matches` | the game sends every finished match: both players, every round (knee/elbow/back, which мэх, seconds). The server saves the match, the winner's title, both records and the live stats |
| `GET /api/titles` | the Hall of Titles: champions with most wins, each with a rank |
| `GET /api/champions/:name` | one champion: rank, wins and losses, favourite мэх, last matches |
| `GET /api/stats` | live numbers: which мэх win most, how wrestlers fall, palm saves, archery hit rate |
| `GET /api/matches` | the latest matches |
| `POST /api/titles` | old route, still works for old game builds |

**Ranks** grow with total wins, like the real state titles: Nachin (Falcon) 1 win → Khartsaga (Hawk) 3 →
Zaan (Elephant) 6 → Arslan (Lion) 10 → Avarga (Titan) 20.

**MongoDB design:** `champions` (one per name), `matches` (one per match), `stats` (one per event; every match adds
to its counters with `$inc`, so the Hall reads all stats in one quick lookup instead of counting every match),
`rate` (rate limits, deleted by a TTL index). The server checks every report: techniques and falls must be real
ones, the rounds must add up to the score, names are cleaned, and nothing from the client becomes a field name.

Tests (no MongoDB needed): `node tests/api_test.js` → `API OK`.

## One Naadam field (wrestling + archery)
Both games happen on the same map. Seen from the wrestling camera:
the ring → the archery lane (archers on the left, the sur wall 30 m away on the right) → the Nine White Banners →
the grandstand, which watches both. In the wrestling game the archers really shoot: arrows fly in a high arc,
sur fall off the wall and the judges throw their arms up and sing "Уухай!" (`scripts/archery_range.gd`).
In the archery game you stand on that same shooting line: the banners and the grandstand are on your left,
the wrestling ring (two wrestlers, zasuul, crowd) on your right.

| Map point (wrestling game coordinates, metres) | |
|---|---|
| Wrestling ring | (0, 0), radius 6 |
| Archery lane / shooting line | z = −15 / x = −15.5 (the arrows fly toward +x) |
| Nine White Banners | z = −23.5 |
| Grandstand | arc, radius 32 around the ring |

Archery page coordinates: `ax = z + 15`, `az = -(x + 15.5)` (`toA()` in `site/archery/index.html`).

## Archery (Sur Kharvaa): wind, distances, dust devils, practice

- **Wind is a direction and a speed, with gusts.** It pushes the arrow sideways (0.75 m/s² for each m/s of side wind) and longer or shorter (0.9 m/s² for each m/s along the lane). 4 m/s of side wind moves a 60 m arrow about 1.4 m. The flags, the blowing dust, the grass, the clouds and the wind arrow (up = toward the wall) all show the same wind. Between your shots it shifts a little; each round it starts from a new direction.
- **New distances every match:** round 1 at 35–50 m, round 2 at 50–65 m, round 3 at 65–80 m. Rounds 2 and 3 move the wall up to 1.8 m sideways. Boards and lines mark every 10 m.
- **Хуй салхи (dust devil):** on Normal (rounds 2–3) and Hard it can cross the range. An arrow that flies through it is turned (about 2° through the middle) and lifted. Бат cannot see it coming either.
- **Difficulty:** Easy = light wind (0.5–2.5 m/s), no dust devils, a coach after each miss, the full "Read the wind" path. Normal = 1.5–4.5 m/s with gusts, part of the path. Hard = 2.5–6.5 m/s, strong gusts, wind speed hidden (read the flags), arms shake sooner, Бат reads the wind well.
- **Misses say how the arrow missed the wall:** "0.3 m too high", "0.8 m left", or where it first hit the ground.
- **Practice range** (button on the archery menu): free practice (distance 30–90 m, calm / light / strong / gusty wind, dust devil on or off) and 7 drills: first hit, arrow drop, side wind, head and tail wind, gusts, dust devil, "Naadam ready" (3 hits from 6 arrows at 75 m). The coach turns each miss into an aim change in the 1° marks under the crosshair ("aim 2 marks higher", "aim 1.2 m left, the wind pushed it right"). Finished drills are saved in the browser.
- Checks: `python3 tools/archery_check.py http://localhost:8787` (Playwright + Chrome) tests the wind arrow, the physics, distances, a real match shot with and without aiming into the wind, the dust devil, Бат, the drills and the coach.

## Graphics levels (Low / Medium / High)

Weak laptops and phones lagged or did not load the 3D field, so every 3D page has three levels:

| | Low | Medium | High |
|---|---|---|---|
| Wrestling grass / crowd | 22% / 40% | 55% / 75% | 100% / 100% |
| Wrestling 3D picture height | max 540 px | max 810 px | full screen |
| Sun shadows | off | 2 splits, 45 m | 4 splits, 90 m |
| Ink outlines, glow, pollen | off | on | on |
| Archery grass / crowd | 9 000 / 180 | 20 000 / 300 | 36 000 / 420 |
| Archery pixel ratio, antialias, shadows | 0.8, off, off | up to 1.25, off, on | up to 2, on, soft |

- `site/gfx.js` keeps the choice (`localStorage.ncGfx`) for the start screen, archery and the game. `?gfx=low|medium|high` in the address wins (old `?fast=1` = low).
- First visit: it guesses. No WebGL, software graphics, a phone, 4 GB memory or 4 cores and fewer: Low. Built-in graphics (Intel, Mali, Adreno): Medium. Others: High.
- In the game: `scripts/gfx.gd` (autoload `Gfx`). The menu has Low / Medium / High buttons; a new level builds the field again.
- Software-GL benchmark (`tests/test_gfx.gd -- bench`, 1280x720): Low 374 ms, Medium 680 ms, High 1089 ms per frame; 289 / 459 / 770 draw calls. Archery in software GL: Low 20 fps, High 4.4 fps.
- If the browser has no WebGL 2 (blocked or old graphics card), the game page says how to turn on graphics acceleration instead of downloading the 40 MB engine. If the graphics card stops the game, it offers a restart on Low.

## Mongolian ornaments (хээ угалз)

- `site/ornaments/frame.svg`: a double-line frame whose corners roll into horn spirals (эвэр угалз). Used with CSS `border-image` (slice 40) on the start screen, the Hall's #1 champion card and the archery result card. The game menu draws the same frame in GDScript (`_draw_ugalz` in `scripts/main_menu.gd`).
- `site/ornaments/waves.svg`: a band of breaking waves (усан хээ) at the bottom of the Hall, with the red алхан хээ strip on top.
- Both are drawn by code (`tools/ornaments.py`: log spirals stroked as ribbons with a clear line inside), not traced from a book.
- The start screen shows ᠨᠠᠭᠠᠳᠤᠮ (Naadam) in Mongol bichig, top to bottom, with a self-hosted subset of Noto Sans Mongolian (6 KB, OFL).

## Security and privacy

- **Privacy and Terms:** `/privacy/` and `/terms/` say what is saved (nickname + match facts, public in the Hall), that there are no cookies, ads or analytics, and how to get a name removed (tell the team or open a GitHub issue).
- **Only our pages can call the API from a browser:** `api/index.js` answers CORS only for `naadam-chaos*.vercel.app`, `localhost` and the page's own domain. POSTs from other websites get `403`.
- **Input is checked on the server:** whitelists for events, мэх and falls, numbers only and in range, scores must make sense, names cut to a short length, 8 kB body limit, no `$` keys reach MongoDB, short error answers without stack traces.
- **Spam limits:** 20 match saves and 10 title saves per minute per IP. The counters delete themselves after 2 minutes; IPs are never stored with matches.
- **Safe output:** every name and title is escaped before it goes into the Hall page (no HTML injection).
- **Headers (`vercel.json`):** Content-Security-Policy (only our own scripts, fonts and API; Godot needs `wasm-unsafe-eval`/`unsafe-eval`), no framing by other sites, `nosniff`, Referrer-Policy, Permissions-Policy (no camera, mic, location), COOP.
- **Secrets:** `MONGODB_URI` lives only in Vercel environment variables, never in the repo or the browser.
- **Packages:** `npm audit --omit=dev` is clean (MongoDB driver 7.10, Node 22).

## Graphics for the browser
The website uses Godot's simpler WebGL renderer (no SSAO). To keep the game rich there:
- **Ink outline + rim light on the wrestlers** (like the brown ink of the menus and the loading screen), so they pop
  out of the busy field. Tune `outline_width` / `rim_strength` on the `Visual` node, or turn off `stylized`.
- **Contact shadow** under each wrestler (a soft dark spot that follows him, smaller when he flies).
- **Soft dust puffs, paper confetti, and a ground impact** (dust + grass bits + shock ring) when someone hits the grass: `Juice.impact()`.
- **Golden afternoon light:** warmer sun, deeper blue sky, clearer air so the mountains keep their colour.

Check the look without a GPU: `godot --rendering-method gl_compatibility -s res://tests/fx_shots.gd -- <out_dir>`.

## Creative direction
See **[CREATIVE_DIRECTION.md](CREATIVE_DIRECTION.md)** for the research, the big ideas, and the build order.

## Roadmap
- [x] Bökh prototype (2 players, push, fall = lose)
- [x] Real bökh rule (knee/elbow/back) + palm save
- [x] Bayan Khodood ending + zasuul titles
- [ ] Make wrestling feel fun (playtest with REAL people + tune!)
- [x] Grips + 10 real techniques (мэх) + counters, CPU opponent
- [x] Naadam field v2: Blender terrain + mountains, 95k wind-blown grass blades, detailed gers, horsehair banners, cloth flags, 600+ animated crowd, larch forests, sky with clouds, eagles, smoke
- [x] Animation system (placeholder animations, eagle dance, effects)
- [x] Real character model v2 (chunky human, detailed costume) + 23 clips – see ANIMATIONS.md
- [x] Main menu + pause menu
- [x] Sur kharvaa (archery) – web version (`site/archery/`), Godot port still to do
- [x] Backend v2: match history, live stats, ranks, champion pages (Express + MongoDB)
- [ ] Morin uraldaan (horse racing) mini-game
- [ ] Bonus: shagai

## Team rules
- Pull before you start: `git pull`
- Don't edit the same `.tscn` scene at the same time as someone else (scene merges break easily).
- Finish one mini-game fully before starting the next.

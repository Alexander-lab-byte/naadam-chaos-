# Naadam Chaos — website

Vercel serves this folder at https://naadam-chaos.vercel.app (see `vercel.json` in the repo root: it copies `site/` to `public/`).

| Path | What it is |
|---|---|
| `/` (`index.html`) | the start screen: pick Bökh, Archery or the Hall. Live ticker from the API, fast mode switch |
| `/bokh/` | the **3D Godot wrestling game** exported for the browser (`?fast=1` = less grass and crowd) |
| `/archery/` | Sur Kharvaa, 3D archery in three.js |
| `/hall/` | Hall of Titles: champions, ranks, live stats (Express + MongoDB API in `api/`) |

Do not edit the Godot files by hand. Only `bokh/index.html` (loading screen), `index.html`, `archery/` and `hall/` are hand-made.
All pages share one palette, "Naadam sunset": night `#160c08`, ember `#24140e`, cream `#fff3de`,
crimson `#e0303b`, saffron `#ffb400`, flame `#ff6a1a` (the game menus in `scripts/main_menu.gd` use the same).

## Update the website

1. `bokh/index.html` has our own loading screen, so do NOT export the whole project over it.
   Export only the game data:
   `godot --headless --export-pack "Web" site/bokh/index.pck`
   then put the new size of `index.pck` into `"fileSizes"` in `site/bokh/index.html` (the loading bar uses it).
   (A full export is only needed for a new Godot version. Then copy the loading screen back into `bokh/index.html`.)
2. Commit and push. Vercel updates the site by itself in about a minute.

## Notes

- Web uses Godot's **Compatibility** renderer (WebGL 2). Forward+ effects like SSAO are off in the browser.
- Single-threaded export (`thread_support = false`), so no special server headers are needed.
- `.gdignore` stops Godot from importing these files back into the project.
- Works best in Chrome or Safari on a laptop. Phones can be slow, and there are no touch buttons yet.

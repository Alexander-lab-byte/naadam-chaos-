# Naadam Chaos — web build

This folder is the **3D Godot game exported for the browser**. Vercel serves it at
https://naadam-chaos.vercel.app (see `vercel.json` in the repo root: it copies `site/` to `public/`).

Do not edit the Godot files by hand. Only `index.html` (loading screen), `archery/` and `hall/` are hand-made.

## Update the website

1. `index.html` has our own loading screen, so do NOT export the whole project over it.
   Export only the game data:
   `godot --headless --export-pack "Web" site/index.pck`
   then put the new size of `index.pck` into `"fileSizes"` in `site/index.html` (the loading bar uses it).
   (A full export is only needed for a new Godot version. Then copy the loading screen back into `index.html`.)
2. Commit and push. Vercel updates the site by itself in about a minute.

## Notes

- Web uses Godot's **Compatibility** renderer (WebGL 2). Forward+ effects like SSAO are off in the browser.
- Single-threaded export (`thread_support = false`), so no special server headers are needed.
- `.gdignore` stops Godot from importing these files back into the project.
- Works best in Chrome or Safari on a laptop. Phones can be slow, and there are no touch buttons yet.

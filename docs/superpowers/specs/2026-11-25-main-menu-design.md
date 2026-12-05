# Main menu — design (2026-11-25)

## Why
The website (naadam-chaos.vercel.app) drops people straight into a match with no idea of the
rules or controls. The menu is the first thing judges and playtesters see, so it should show off
the Naadam field and get people into a match in one click.

## Approved by Anar
- Menu sits **on top of the live 3D field**: camera slowly circles, both wrestlers do the eagle
  dance, crowd and flags keep moving.
- Buttons: **1 PLAYER vs CPU**, **2 PLAYERS**, **HOW TO PLAY**, **HALL OF TITLES**.
- Event row: **BÖKH** (playable) · Archery (locked) · Horse race (locked).
- **Esc** in a match = pause menu: Resume / Restart / Main menu.
- Works with mouse, keyboard and gamepad.

## Approaches considered
1. **Overlay on the live field (picked).** Shows the Blender work in the first second, no second
   scene to load on the web, the camera already exists.
2. Separate `menu.tscn` scene. Cleaner split, but a second field load (slow on the web) or a dead
   background.
3. HTML menu in the web page around the Godot canvas. Only works on the web, not in the editor build.

## Claude's calls (change any)
- **No SOUND button**: the Godot game has no audio yet.
- **Name boxes** for P1 / P2 in the menu (max 12 letters). Names show in messages and titles.
  vs CPU, P2 is called "CPU".
- **Hall of Titles saved locally** in `user://hall.json` (on the web this is the browser's
  storage). One entry per name: matches won + every title the zasuul gave. Later the same data
  goes to Express + MongoDB.
- Pressing **R** (rematch / restart) skips the menu. "Main menu" in the pause menu returns to it.
- UI is built in code (`scripts/main_menu.gd`), like `field_builder.gd`, so `main.tscn` only gets one node.
- Colours: Mongolian flag red/blue + gold on a dark see-through panel.

## Non-goals
Archery and horse race in 3D, sound, touch buttons, settings screen, MongoDB (later).

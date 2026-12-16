# Visual Sound — Thief: The Dark Project Remastered

A round sound tracker in the upper right of the screen, in the game's copper HUD style. You are
the stud in the middle and the pointer at the top is the way you face (it turns with your view).
Nearby AI that make noise show as glowing blips that fade out:

- white glow: hostile (guards and the like)
- green glow: common folk (AI the game counts as innocents, or on the good/neutral team)
- a talking AI's blip pulses; a walking one glows steadily

The copper rim is also a compass: **N** (cyan), E, S and W turn around it with your view, using
the same north as TDS HUD.

AI standing still and quiet don't show. Blips grow as the AI gets closer (1.5x next to you, 0.7x
at the edge) and are dimmer when far above or below you. Range: 60 units
(about 60 ft) to the edge of the face. Up to 10 hostile and 6 common-folk blips show at once;
if there are more, the farthest are left out.

## Download & install
1. Download **VisualSound-v<version>.zip** from [Releases](https://github.com/dunjeon/thief-remastered-visualsound/releases/latest) and unzip it anywhere.
2. Quit the game, then run the installer:
   - **Windows:** double-click `INSTALL.bat`
   - **Linux / Steam Deck:** run `./install_linux.sh`
3. Done. It finds the game through Steam, copies `visualsound.kpf` into the game's `mods` folder and
   adds it to the end of `mod_path` in `cam_mod.ini` (backup kept as `cam_mod.ini.bak-visualsound`).

To remove it: `UNINSTALL.bat` / `./uninstall_linux.sh`. Manual steps are in the zip's `INSTALL.txt`.
Works next to the TDS HUD mod (both draw their own art).

## Settings
Quit the game and add lines to `cam_user.cfg` (`Saved Games/Nightdive Studios/Thief Remastered/`):

    visualsound_scale 1.5
    visualsound_compass 0

- `visualsound_scale`: 0.5 to 3.0; 1.0 is 100 HUD-canvas px across (225 px on a 1080p screen).
- `visualsound_compass 0`: no compass letters on the rim (they're on by default).

The game keeps these lines when it rewrites the file.

## Building from source
`./build.sh install` (Linux) remakes the art (`tools/make_art.py`, needs Python 3 + Pillow and
Thief: Deadly Shadows for the copper grain, as TDS HUD), packs `build/visualsound.kpf` and copies it
to `<game>/mods/` (refuses while the game runs). `./release.sh` packs `src/` as it is (the art is
committed) into `dist/VisualSound-v<version>.zip` with the installers from `release/`.

## Debug
Set `VS_DEBUG = 1` in `visualsound.nut` and rebuild to write `[VisualSound]` lines (who is hostile or
folk, start/stop walking and talking, blip positions once a second) to `darkscript.log` in the Saved
Games folder.

## Files
- `src/sq_scripts/visualsound.nut`: detection + drawing.
- `src/dbmods/visualsound.dml`: `VisualSoundPlayer` on `Avatar` registers the HUD with the
  Remaster's player core (like TDS HUD).
- `src/intrface/vs_*_hr.png`: art made by `tools/make_art.py` (face, blips and compass letters at 6x,
  drawn scaled: sharp up to 4K at scale 1.33). The letters use the Remaster's own Marcellus SC font,
  read from `base.kpf` at build time.
- `src/modimage.png`: the picture in the game's Mods menu.
- `release.sh`, `release/`: release zip; `installer/install.ps1` (Windows, run by INSTALL.bat) and
  `install.py` (Linux), same logic.

## Facts learned (probes, 2026-12-11)
- `Object.GetAll(Creature)` returns archetypes only; `Object.FindDescendentsSpatial(player,
  Creature, radius, 64, true, true, false)` returns the AI near you.
- AI movement: position change per time works (walking 3.3-4.8 units/s, standing 0).
  `Physics.GetVelocity` is always 0 for AI.
- Speech: property `Face State`, field `Talking?` is on while an AI speaks (lip sync).
- Who: `DarkStat` bit 0 = Innocent (mission stats), `AI_Team` 0 Good, 1 Neutral, 2+ Bad.
- No script message tells that an AI made a sound (seen: PatrolPoint, Alertness, AIModeChange,
  ObjRoomTransit).
- Canvas 853x480 at 16:9, stretched to the screen.
- Scaled overlay items: filling an item (Begin/Fill/EndTOverlayUpdate) during play sometimes lands
  on the screen instead: one frame of black with the item's art at the upper left (the "white
  flash"). Items that are not drawn every frame lose their art. So every item is drawn every frame
  (unused blips 1x1 and nearly invisible) and filled only when made (mission start, after menus), plus one
  confirm pass (one item per frame); nothing is refilled during play.
- The game has a fixed table of 64 scaled-overlay items (ids 0-63) shared by every script, whatever
  their size (counted in game). Visual Sound uses 21 (face, 4 letters, 10 + 6 blips) to leave room
  for other HUD mods.
- The game sometimes skips the scaled-overlay call for a few frames, and at a load the sharp art
  only appears on the next frame. A different-looking fallback drawn in those frames shows as a
  flicker of the whole tracker, so the plain line tracker is drawn only if the sharp art never
  appears (30 HUD frames) or fails.

## License
MIT, see `LICENSE`.

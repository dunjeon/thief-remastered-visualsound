# Visual Sound — Thief: The Dark Project Remastered

A round sound tracker in the upper right of the screen, in the game's copper HUD style. You are
the stud in the middle and the pointer at the top is the way you face (it turns with your view).
Nearby AI that make noise show as glowing blips that fade out:

- green glow: the AI is moving (footsteps)
- amber glow: the AI is talking

AI standing still and quiet don't show. Blips far above or below you are dimmer. Range: 60 units
(about 60 ft) to the edge of the face.

## Size
Add a line to `cam_user.cfg` (`Saved Games/Nightdive Studios/Thief Remastered/`):

    visualsound_scale 1.5

0.5 to 3.0; 1.0 is 100 HUD-canvas px across (225 px on a 1080p screen).

## Status
0.1-dev, `VS_DEBUG = 1`: in testing, not released.

## Build / install (Linux)
`./build.sh install` makes the art (`tools/make_art.py`, needs Python 3 + Pillow and Thief:
Deadly Shadows for the copper grain, as TDS HUD) and copies `build/visualsound.kpf` to
`<game>/mods/` (refuses while the game runs). Add `kpf:/mods/visualsound` to `mod_path` in
`cam_mod.ini` and `cam_user.cfg`.

## Files
- `src/sq_scripts/visualsound.nut`: detection + drawing.
- `src/dbmods/visualsound.dml`: `VisualSoundPlayer` on `Avatar` registers the HUD with the
  Remaster's player core (like TDS HUD).
- `src/intrface/vs_*_hr.png`: art made by `tools/make_art.py` (face and blips at 4x, drawn scaled).

## Facts learned (probes, 2026-12-11)
- `Object.GetAll(Creature)` returns archetypes only; `Object.FindDescendentsSpatial(player,
  Creature, radius, 64, true, true, false)` returns the AI near you.
- AI movement: position change per time works (walking 3.3-4.8 units/s, standing 0).
  `Physics.GetVelocity` is always 0 for AI.
- Speech: property `Face State`, field `Talking?` is on while an AI speaks (lip sync).
- No script message tells that an AI made a sound (seen: PatrolPoint, Alertness, AIModeChange,
  ObjRoomTransit).
- Canvas 853x480 at 16:9, stretched to the screen.

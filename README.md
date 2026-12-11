# Visual Sound — Thief: The Dark Project Remastered

A round sound tracker in the lower right of the screen, in the spirit of a movie motion tracker.
You are the centre and the top is the way you face (it turns with your view). Nearby AI that make
noise show as blips that fade out:

- green: the AI is moving (footsteps)
- yellow: the AI is talking (if the game's lip-sync "Talking?" flag works for this; probe checks)

AI standing still make no sound, so they don't show (the probe build shows them as grey dots for
checking only).

## Status
Probe build (0.0-probe2, `VS_DEBUG = 1`): lines only, no art. Its job is to find out, in game, what
a script can detect. Everything is logged to `darkscript.log` with the `[VisualSound]` prefix.

## Build / install (Linux)
`./build.sh install` copies `build/visualsound.kpf` to `<game>/mods/` (refuses while the game runs).
Add `kpf:/mods/visualsound` to `mod_path` in `cam_mod.ini` and `cam_user.cfg`
(`Saved Games/Nightdive Studios/Thief Remastered/`).

## Files
- `src/sq_scripts/visualsound.nut`: tracker + probe logging.
- `src/dbmods/visualsound.dml`: `VisualSoundPlayer` on `Avatar` (registers the HUD with the
  Remaster's player core, like TDS HUD); probe-only `VisualSoundAI` on `Creature` (logs messages AI get).

## Open questions (probe)
1. Which creature listing works (`Object.GetAll`, `Object.GetDescendants`, id scan) and does
   `Object.FindDescendentsSpatial` work?
2. Does movement (position change, physics velocity) show walking AI reliably, and is 1.5 u/s right?
3. Does `Face State` → `Talking?` turn on while an AI speaks?
4. Does any script message mean "this AI made a sound"?
5. Is the direction on the tracker right (left is left), and where should it sit on screen?

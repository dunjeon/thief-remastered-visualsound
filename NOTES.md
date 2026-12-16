# Visual Sound — working notes

## RESUME HERE (2026-12-16, v0.5: nearest blips first)
- v0.5: blips are sorted nearest first each frame, so when there are more than 10 hostile / 6 folk
  the farthest are left out (before: arbitrary order). Released as v0.5 (GitHub + Workshop) at the
  user's request WITHOUT a run in the game: first thing to check is that the tracker still works.

## v0.4 (2026-12-12): white-flash fix
- White flash came back in v0.3 (user: a square from the upper left across the top, every few
  minutes). Found by elimination: no flash without Visual Sound (15 min); no flash with no refills
  (17 min) but blips/letters vanished; one fill per frame round-robin flashed nonstop, and its
  screenshot showed the mechanism: a black frame with a green blip at the upper left = a fill
  landing on the SCREEN. Fix: draw every item every frame (unused blips alpha 1 at the centre),
  fill only when made + one confirm pass, no refills in play. Verified 20 min: no flash, blips and
  letters stayed (user + log). Ruled out on the way: fill order inside the frame, making blip
  items mid-play (both kept: items made up front, fills before draws).
- Blip items: 10 hostile + 6 folk (user's choice), 21 items in all: the game has a fixed table
  of 64 overlay items shared by all scripts (probe 2026-12-12: 35 free with Visual Sound's 29,
  same for 8x8 and 414x414). A TDS HUD version with one item per arc frame (64) was tried and
  dropped for that reason; TDS HUD stays at v0.14 (one item, refilled while drawn: no flash seen).
- Released as v0.4 (GitHub + Workshop).

- v0.3 fix: the whole tracker flickered now and then (user, 2026-12-12). The plain line
  tracker was drawn whenever the sharp art missed 3+ HUD frames, and for 1 frame at every load.
  Now it shows only if the sharp art never appears (VS_FALLBACK_WAIT 30) or fails. Log-verified:
  no line-tracker frame at load anymore; mid-play skips weren't seen in ~12 min of logs, so that
  part is a guard only. User saw no flicker afterwards but thinks the earlier one may not be ours.
  Released as v0.3 (GitHub + Workshop).
- v0.2: compass letters N (cyan) / E / S / W on the bezel groove (r 46.25/50), 4 small overlay
  items moved, sized and refilled like the blips; north = camera facing 180 (TDS HUD's value).
  `visualsound_compass 0` turns them off. Verified in game (user + log, 7 min).
- GitHub repo dunjeon/thief-remastered-visualsound PUBLIC from v0.2; Steam Workshop item public
  for now (user's choice). workshop/ is local only (gitignored), as in the other mods.
- White full-screen flash: see the top entry (fixed after v0.3).

## What it does (agreed with the user)
- Round copper tracker in the UPPER RIGHT (minimap spot). Player = stud in the middle; pointer at
  the top = view direction; rotates with the view.
- Blips = sounds AI MAKE (not player sounds): AI walking (position change > 1.5 u/s) or talking
  (`Face State` / `Talking?`). Standing quiet AI: no blip. Blip fades over 1.5 s.
- Colour = who: WHITE hostile, GREEN common folk (DarkStat Innocent bit, or AI_Team Good/Neutral).
  All AI treated alike otherwise (user said no other distinctions).
- Talking = blip pulses (2.5 Hz, 55-100 % brightness, swells up to 20 %).
- Size by distance: 1.5x next to you -> 0.7x at the range edge (60 units). AI > 12 units above or
  below: 65 % brightness.
- Blips must NEVER leave the glass (user cares about this): track 0.752 of the radius + final
  clamp r <= glass - size/2.
- `visualsound_scale` (0.5-3.0) in cam_user.cfg; 1.0 = 100 canvas px = 225 px at 1080p. Survives
  the game's rewrite of cam_user.cfg.
- Art 6x (face 600x600, blips 84x84), sharp to 4K at scale 1.33. TDS HUD stays at 3x (user's
  decision).

## Verified in game (2026-12-11, opera mission; last run after the game update)
- Detection: walking 3.3-4.8 u/s; talking flag on/off with speech; colours right for guards,
  bowmen, guests, actors; directions match screenshots; menu return OK (user); scale read;
  600x600 overlay accepted; talking guard below the player visible.
- Bug found and fixed: the first blip overlay item drew at its full source size -> blip outside
  the tracker. Fix: UpdateTOverlaySize every frame for every blip.

## Engine facts
See README "Facts learned". Plus: overlay item sizes can be lost, so size each blip every frame;
blip art is lost too (refill every 60 frames), the face's art is not; OnUIEnterMode remakes items.

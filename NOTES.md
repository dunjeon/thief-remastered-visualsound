# Visual Sound — working notes

## RESUME HERE (2026-12-11)
- State: 0.1-dev, commit 41d60f0 + this file. NOT released; repo is local only (no GitHub, no
  Workshop). Installed in the game with `VS_DEBUG = 1`; `kpf:/mods/visualsound` at the end of
  `mod_path` in cam_mod.ini and cam_user.cfg (backups `.bak-visualsound`); `visualsound_scale 1.2`
  in cam_user.cfg (the user's own setting, keep it).
- Game update 2026-12-11 18:39-18:40 (new Thief1Remastered.exe, script DLLs, base/thief/thiefee
  kpfs). It broke the Movement mod. Visual Sound's last test (18:41-18:42, 6x art + talking guard
  below) ran ON the updated game and worked, so Visual Sound survives that update.
- Next steps, only when the user asks: VS_DEBUG 0; installers + release.sh like the other mods
  (test install.ps1 with the standalone pwsh on a fake game folder); full sweep of all changes;
  ask the user before any release.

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
See README "Facts learned". Plus: overlay item contents/sizes can be lost, so size each frame and
refill every 60 frames; OnUIEnterMode remakes items.

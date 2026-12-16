// Visual Sound for Thief: The Dark Project Remastered
//
// A round sound tracker in the upper right of the screen, in the game's copper HUD style. You are
// the stud in the middle; the pointer at the top is the way you face (the tracker turns with your
// view). AI near you that make noise (walking, or talking: the game's own lip-sync "Talking?"
// flag) show as glowing blips that fade out. The colour says who it is:
//   white glow = hostile (guards and the like)
//   green glow = common folk: AI the game counts as innocents (servants, guests...), or on the
//                good/neutral team
// A talking AI's blip pulses. AI standing still and quiet don't show. Blips get bigger as the AI
// gets closer, and dimmer when far above or below you.
//
// The bezel is a compass: N (cyan), E, S, W turn around it with your view.
//
// Size: add "visualsound_scale 1.5" (0.5 .. 3.0) to cam_user.cfg; 1.0 is 100 canvas px across
// (225 px on a 1080p screen). No compass letters: "visualsound_compass 0".
//
// Drawing: the art is drawn as scaled transparent overlay items (like TDS HUD), so it stays sharp
// on any screen. If those aren't available, a plain line tracker is drawn instead.
//
// Set VS_DEBUG to 1 to write "[VisualSound]" lines to darkscript.log.

const VS_DEBUG = 0;

const VS_RANGE = 60.0;          // world units (~feet) shown at the tracker's edge
const VS_TICK = 250;            // ms between AI checks
const VS_LIST_EVERY = 1000;     // ms between refreshing the list of AI near you
const VS_MOVE_SPEED = 1.5;      // units/s above which an AI counts as moving (walking is ~3.5)
const VS_FADE = 1500;           // ms a blip takes to fade
const VS_HEIGHT_DIM = 12.0;     // AI more than this far above/below you get dimmer blips ...
const VS_HEIGHT_ALPHA = 0.65;   // ... this bright
const VS_MODE_DEAD = 5;         // AI_Mode: Asleep, Super efficient, Efficient, Normal, Combat, Dead

// art: must match tools/make_art.py (D, HR, BLIP, R_TRACK / R_OUT)
const VS_FACE = 100;            // face size in canvas px at scale 1
const VS_HR = 6;                // the _hr images are this many times larger (sharp up to 4K at scale 1.33)
const VS_BLIP = 14;             // blip size in canvas px at scale 1
const VS_GLASS = 0.85;          // glass (inside the bezel) radius / face radius (42.5 / 50 in the art)
const VS_BLIP_NEAR = 1.5;       // blip size factor right next to you ...
const VS_BLIP_FAR = 0.7;        // ... shrinking to this at the edge of the range
const VS_TRACK = 0.752;         // blip centres go out to this fraction of the face's radius:
                                // (glass 42.5 - half an edge blip 4.9) / 50, so a whole blip stays
                                // on the glass at every distance (glass edge is reached only at the
                                // range's edge, where blips are smallest)
const VS_MARGIN = 12;           // canvas px from the top and right edges of the screen
// Blip overlay items per kind = most blips shown at once. The game has only 64 overlay item slots
// for ALL scripts (verified 2026-12-12), so Visual Sound keeps to 21: face, 4 letters, 10 + 6 blips.
const VS_BLIPS_HOSTILE = 10;
const VS_BLIPS_FOLK = 6;
const VS_PULSE_HZ = 2.5;        // talking blips pulse this many times a second ...
const VS_PULSE_LOW = 0.55;      // ... between this brightness and full ...
const VS_PULSE_GROW = 0.2;      // ... and swelling up to this much bigger at full brightness
const VS_NORTH_FACING = 180.0;  // camera facing (degrees) that looks north: same as TDS HUD
const VS_LETTER = 8;            // compass letter size in canvas px at scale 1 (LETTER in make_art.py)
const VS_FALLBACK_WAIT = 30;    // HUD frames without sharp art before the plain line tracker shows
const VS_LETTER_R = 0.925;      // letters sit on the bezel's groove: 46.25 / 50 of the face's radius

function VsLog(s)
{
	if (VS_DEBUG)
		print("[VisualSound] " + s);
}

function VsName(obj)
{
	local n = Object.GetName(obj);
	local a = Object.GetName(Object.Archetype(obj));
	if (n == null || n == "")
		return a + " " + obj;
	return n + " (" + a + " " + obj + ")";
}

class VisualSound
{
	m_name = "VisualSound";
	m_iw = null;
	m_ih = null;
	m_ai = null;              // obj id -> state table
	m_lastList = -100000;
	m_lastTick = -100000;
	m_listWay = 0;
	m_scale = 1.0;
	m_compass = true;
	m_scaleRead = false;

	// layout (canvas px), worked out each HUD frame
	m_size = 100;
	m_x = 0;
	m_y = 0;
	m_blipSize = 14;
	m_blips = null;           // [ {x, y, kind (0 hostile, 1 folk), a (0..1), size} ] for this frame
	m_letterSize = 8;
	m_letters = null;         // [ {x, y} ] centres of N, E, S, W for this frame (empty: compass off)

	// scaled overlay items
	m_frame = 0;
	m_tovFrame = -100;
	m_tovFailed = false;
	m_faceBm = -1;
	m_blipBm = null;          // [hostile, folk] bitmaps
	m_faceItem = -1;
	m_faceAt = null;          // [x, y, size] the face item is at
	m_blipItems = null;       // [[hostile items], [folk items]]
	m_letterBm = null;        // N, E, S, W bitmaps
	m_letterItems = null;     // N, E, S, W overlay items (-1: not made)
	m_fills = 0;              // items filled this HUD frame (debug log)
	m_filled = null;          // overlay items whose art has been filled at least once
	m_cycle = 0;              // next small item of the one-time confirm pass after items are made
	m_madeFrame = -1;         // HUD frame in which overlay items were last made

	m_logged = null;
	m_lastBlipLog = -100000;

	constructor()
	{
		m_iw = int_ref();
		m_ih = int_ref();
		m_ai = {};
		m_blips = [];
		m_blipBm = [-1, -1];
		m_blipItems = [[], []];
		m_letters = [];
		m_letterBm = [-1, -1, -1, -1];
		m_letterItems = [-1, -1, -1, -1];
		m_logged = {};
		m_filled = {};
	}

	function LogOnce(key, s)
	{
		if (!(key in m_logged))
		{
			m_logged[key] <- true;
			VsLog(s);
		}
	}

	function ReadScale()
	{
		m_scaleRead = true;
		local sc = 1.0;
		if (Engine.ConfigIsDefined("visualsound_scale"))
		{
			local r = float_ref();
			Engine.ConfigGetFloat("visualsound_scale", r);
			sc = r.tofloat();
			VsLog("visualsound_scale " + sc + " (from config)");
		}
		else
			VsLog("visualsound_scale not set: using 1.0");
		if (sc < 0.5) sc = 0.5;
		if (sc > 3.0) sc = 3.0;
		m_scale = sc;
		if (Engine.ConfigIsDefined("visualsound_compass"))
		{
			local r = float_ref();
			Engine.ConfigGetFloat("visualsound_compass", r);
			m_compass = r.tofloat() != 0.0;
		}
		VsLog("compass letters " + (m_compass ? "on" : "off"));
	}

	// ---- AI ----

	// Creatures near the player (Object.FindDescendentsSpatial; Object.GetAll on "Creature" gives
	// only archetypes). If the spatial query ever fails, scan object ids instead.
	function CreatureList(player)
	{
		local out = [];
		if (player <= 0)
			return out;
		local arch = Object.Named("Creature");
		if (m_listWay == 0)
		{
			try
			{
				foreach (o in Object.FindDescendentsSpatial(player, arch, VS_RANGE + 20.0, 64, true, true, false))
					out.append(o.tointeger());
				return out;
			}
			catch (e)
			{
				VsLog("FindDescendentsSpatial failed: " + e + "; scanning object ids");
				m_listWay = 1;
				out = [];
			}
		}
		for (local i = 1; i <= 8192; i++)
			if (Object.Exists(i) && Object.InheritsFrom(i, arch))
				out.append(i);
		return out;
	}

	// Common folk: the game counts it as an innocent (mission stats "DarkStat" Innocent bit), or it
	// is on the Good or Neutral team. Everyone else (guards, monsters...) is hostile.
	function IsFolk(obj)
	{
		local stat = Property.Get(obj, "DarkStat");
		local team = Property.Get(obj, "AI_Team");
		stat = stat == null ? 0 : stat.tointeger();
		team = team == null ? -1 : team.tointeger();
		local folk = (stat & 1) != 0 || team == 0 || team == 1;
		VsLog(VsName(obj) + ": DarkStat " + stat + ", team " + team + " -> " + (folk ? "common folk (green)" : "hostile (white)"));
		return folk;
	}

	function RefreshList(now, player)
	{
		m_lastList = now;
		local found = {};
		foreach (obj in CreatureList(player))
		{
			if (obj <= 0 || obj == player || !Object.Exists(obj))
				continue;
			found[obj] <- true;
			if (!(obj in m_ai))
				m_ai[obj] <- { pos = Object.Position(obj), t = now, moving = false, talking = false,
					blipT = -100000, blipPos = null, folk = IsFolk(obj) };
		}
		local gone = [];
		foreach (obj, st in m_ai)
			if (!(obj in found))
				gone.append(obj);
		foreach (obj in gone)
			delete m_ai[obj];
	}

	function Tick(now)
	{
		m_lastTick = now;
		local cam = Camera.GetPosition();
		foreach (obj, st in m_ai)
		{
			if (!Object.Exists(obj))
				continue;
			local p = Object.Position(obj);
			local dt = (now - st.t) / 1000.0;
			local speed = dt > 0.0 ? (p - st.pos).Length() / dt : 0.0;
			st.pos = p;
			st.t = now;

			local mode = Property.Possessed(obj, "AI_Mode") ? Property.Get(obj, "AI_Mode") : null;
			if (mode != null && mode.tointeger() == VS_MODE_DEAD)
			{
				st.moving = false;
				st.talking = false;
				continue;
			}
			local talking = false;
			if (Property.Possessed(obj, "Face State"))
				talking = Property.Get(obj, "Face State", "Talking?") ? true : false;
			local moving = speed > VS_MOVE_SPEED;

			if (VS_DEBUG)
			{
				local d = p - cam;
				local hd = sqrt(d.x * d.x + d.y * d.y);
				if (moving != st.moving)
					VsLog(VsName(obj) + (moving ? " starts moving" : " stops moving") + format(" (%.1f u/s, %.0f away)", speed, hd));
				if (talking != st.talking)
					VsLog(VsName(obj) + (talking ? " starts talking" : " stops talking") + format(" (%.0f away)", hd));
			}
			st.moving = moving;
			st.talking = talking;
			if (moving || talking)
			{
				st.blipT = now;
				st.blipPos = p;
			}
		}
	}

	// ---- per HUD frame ----

	function OnFrameUpdate(deltaTime = 0.0)
	{
		if (!m_scaleRead)
			ReadScale();
		local now = Engine.SimTime();
		local player = "g_VsPlayerObj" in getroottable() ? ::g_VsPlayerObj : 0;
		if (now - m_lastList >= VS_LIST_EVERY || now < m_lastList)
			RefreshList(now, player);
		if (now - m_lastTick >= VS_TICK || now < m_lastTick)
			Tick(now);

		Engine.GetCanvasSize(m_iw, m_ih);
		local cw = m_iw.tointeger();
		m_size = (VS_FACE * m_scale + 0.5).tointeger();
		m_blipSize = (VS_BLIP * m_scale + 0.5).tointeger();
		m_x = cw - VS_MARGIN - m_size;
		m_y = VS_MARGIN;
		LogOnce("layout", "canvas " + cw + "x" + m_ih.tointeger() + ", tracker at " + m_x + "," + m_y + ", size " + m_size);

		// blips for this frame, in canvas px
		m_blips = [];
		local cx = m_x + m_size / 2.0, cy = m_y + m_size / 2.0;
		local track = m_size / 2.0 * VS_TRACK;
		local glass = m_size / 2.0 * VS_GLASS;
		local cam = Camera.GetPosition();
		local yaw = Camera.GetFacing().z.tofloat();
		foreach (obj, st in m_ai)
		{
			local age = now - st.blipT;
			if (st.blipPos == null || age < 0 || age >= VS_FADE)
				continue;
			local d = st.blipPos - cam;
			local hd = sqrt(d.x * d.x + d.y * d.y);
			if (hd > VS_RANGE)
				continue;
			// angle relative to view: + = left (counter-clockwise); screen up = ahead
			local reld = atan2(d.y, d.x) * 180.0 / PI - yaw;
			while (reld > 180.0) reld -= 360.0;
			while (reld < -180.0) reld += 360.0;
			local rel = reld * PI / 180.0;
			// never past the track, so the blip can't leave the glass
			local r = hd / VS_RANGE * track;
			if (r > track)
				r = track;
			local a = 1.0 - age.tofloat() / VS_FADE;
			local grow = 1.0;
			if (st.talking)
			{
				local w = 0.5 + 0.5 * cos(2.0 * PI * VS_PULSE_HZ * now / 1000.0);
				a *= VS_PULSE_LOW + (1.0 - VS_PULSE_LOW) * w;
				grow += VS_PULSE_GROW * w;
			}
			if (fabs(d.z) > VS_HEIGHT_DIM)
				a *= VS_HEIGHT_ALPHA;
			local t = r / track;
			local size = (m_blipSize * (VS_BLIP_NEAR + (VS_BLIP_FAR - VS_BLIP_NEAR) * t) * grow + 0.5).tointeger();
			// final guard: the whole blip, at its actual size, stays on the glass
			local rmax = glass - size / 2.0;
			if (r > rmax)
				r = rmax > 0.0 ? rmax : 0.0;
			m_blips.append({ x = cx - r * sin(rel), y = cy - r * cos(rel), kind = st.folk ? 1 : 0, talk = st.talking, a = a, size = size,
				obj = obj, hd = hd, rel = rel * 180.0 / PI, r = r });
		}
		// nearest first: when there are more blips of a kind than VS_BLIPS_HOSTILE / VS_BLIPS_FOLK,
		// the farthest ones are the ones left out
		m_blips.sort(function(a, b) { return a.hd < b.hd ? -1 : (a.hd > b.hd ? 1 : 0); });

		// compass letters on the bezel: N, E, S, W at bearings 0, 90, 180, 270 (clockwise from north)
		m_letters = [];
		m_letterSize = (VS_LETTER * m_scale + 0.5).tointeger();
		if (m_compass)
		{
			local lr = m_size / 2.0 * VS_LETTER_R;
			for (local k = 0; k < 4; k++)
			{
				local rel = (VS_NORTH_FACING - 90.0 * k - yaw) * PI / 180.0;
				m_letters.append({ x = cx - lr * sin(rel), y = cy - lr * cos(rel) });
			}
		}

		m_frame++;
		if (m_frame - m_tovFrame <= 2)
			return;               // drawn sharp by DrawTOverlay
		// Once the sharp art has drawn, never swap to the plain line tracker for a moment when the
		// game skips a few sharp-art frames: that swap flickered the whole tracker. The line tracker
		// is only for when the sharp art never worked (or failed).
		// At a load the sharp art only appears on the next frame: wait VS_FALLBACK_WAIT HUD frames
		// before showing the line tracker, so it doesn't flash for one frame at every load.
		if (!m_tovFailed && (m_tovFrame >= 0 || m_frame <= VS_FALLBACK_WAIT))
		{
			if (m_tovFrame >= 0 && m_frame - m_tovFrame == 3)
				VsLog("sharp art missed 3 hud frames (line tracker NOT drawn), hud frame " + m_frame);
			return;
		}
		DrawFallback(cx, cy);
	}

	// Plain line tracker, used only if the scaled overlay isn't being drawn.
	function Circle(cx, cy, r, segs)
	{
		local px = cx + r, py = cy;
		for (local i = 1; i <= segs; i++)
		{
			local an = 2.0 * PI * i / segs;
			local x = cx + r * cos(an), y = cy + r * sin(an);
			DarkOverlay.DrawLine(px.tointeger(), py.tointeger(), x.tointeger(), y.tointeger());
			px = x; py = y;
		}
	}

	function DrawFallback(cx, cy)
	{
		LogOnce("fallback", "drawing the plain line tracker (no scaled overlay)");
		local R = m_size / 2.0;
		DarkOverlay.SetTextColor(159, 102, 57);
		Circle(cx, cy, R - 1, 48);
		Circle(cx, cy, R * 0.85, 48);
		DarkOverlay.SetTextColor(76, 48, 32);
		Circle(cx, cy, R * VS_TRACK / 3, 24);
		Circle(cx, cy, R * VS_TRACK * 2 / 3, 32);
		DarkOverlay.SetTextColor(226, 158, 96);
		local tx = cx.tointeger(), ty = (cy - R).tointeger();
		DarkOverlay.DrawLine(tx - 4, ty, tx, ty + 6);
		DarkOverlay.DrawLine(tx + 4, ty, tx, ty + 6);
		if (m_letters.len() == 4)
		{
			// north only: a small cyan diamond
			DarkOverlay.SetTextColor(90, 225, 255);
			local x = m_letters[0].x.tointeger(), y = m_letters[0].y.tointeger();
			for (local k = -2; k <= 2; k++)
				DarkOverlay.DrawLine(x - 2 + abs(k), y + k, x + 2 - abs(k), y + k);
		}
		foreach (b in m_blips)
		{
			local g = b.a;
			if (b.kind == 1)
				DarkOverlay.SetTextColor((120 * g).tointeger(), (255 * g).tointeger(), (140 * g).tointeger());
			else
				DarkOverlay.SetTextColor((240 * g).tointeger(), (240 * g).tointeger(), (230 * g).tointeger());
			local x = b.x.tointeger(), y = b.y.tointeger();
			local h = b.size / 6;
			if (h < 1) h = 1;
			for (local k = -h; k <= h; k++)
				DarkOverlay.DrawLine(x - h + abs(k), y + k, x + h - abs(k), y + k);
		}
	}

	// ---- scaled overlay (sharp art) ----

	function DestroyItems()
	{
		if (m_faceItem >= 0)
			DarkOverlay.DestroyTOverlayItem(m_faceItem);
		m_faceItem = -1;
		m_faceAt = null;
		foreach (list in m_blipItems)
			foreach (it in list)
				DarkOverlay.DestroyTOverlayItem(it);
		m_blipItems = [[], []];
		for (local k = 0; k < 4; k++)
		{
			if (m_letterItems[k] >= 0)
				DarkOverlay.DestroyTOverlayItem(m_letterItems[k]);
			m_letterItems[k] = -1;
		}
		m_filled = {};
		m_cycle = 0;
	}

	// The game rebuilt its UI (back from a menu or another screen): overlay items made before may
	// be gone, so make new ones.
	function ResetOverlay()
	{
		VsLog("UI re-entered: remaking overlay items, hud frame " + m_frame);
		DestroyItems();
		m_tovFailed = false;
	}

	function FillItem(it, bm)
	{
		m_fills += 1;
		if (!DarkOverlay.BeginTOverlayUpdate(it))
		{
			VsLog("fill: BeginTOverlayUpdate failed for item " + it);
			return false;
		}
		DarkOverlay.FillTOverlay(0, 0);
		DarkOverlay.DrawBitmap(bm, 0, 0);
		DarkOverlay.EndTOverlayUpdate();
		m_filled[it] <- true;
		return true;
	}

	// An overlay item of srcW x srcH (the HR art), filled with a bitmap, shown at w x h canvas px.
	function MakeItem(bm, srcW, srcH, x, y, w, h, fill = true)
	{
		local it = DarkOverlay.CreateTOverlayItem(x, y, srcW, srcH, 255, true);
		if (it < 0)
			return -1;
		m_madeFrame = m_frame;
		m_cycle = 0;                // run the confirm pass (again) over all small items
		if (fill && !FillItem(it, bm))
		{
			DarkOverlay.DestroyTOverlayItem(it);
			return -1;
		}
		DarkOverlay.UpdateTOverlaySize(it, w, h);
		VsLog(format("made overlay item %d (%dx%d src) at %d,%d", it, srcW, srcH, x, y));
		return it;
	}

	function Fail(s)
	{
		VsLog(s + "; using the plain line tracker");
		m_tovFailed = true;
		DestroyItems();
	}

	function DrawTOverlay()
	{
		if (m_tovFailed || m_frame == 0)
			return;
		m_fills = 0;
		if (m_faceBm < 0)
		{
			m_faceBm = DarkOverlay.GetBitmap("vs_face_hr");
			m_blipBm[0] = DarkOverlay.GetBitmap("vs_blip_hostile_hr");
			m_blipBm[1] = DarkOverlay.GetBitmap("vs_blip_folk_hr");
			if (m_faceBm < 0 || m_blipBm[0] < 0 || m_blipBm[1] < 0)
			{
				Fail("art not found");
				return;
			}
			foreach (k, ch in ["n", "e", "s", "w"])
				m_letterBm[k] = DarkOverlay.GetBitmap("vs_" + ch + "_hr");
		}
		local F = VS_FACE * VS_HR, B = VS_BLIP * VS_HR;

		// face
		if (m_faceItem < 0)
		{
			m_faceItem = MakeItem(m_faceBm, F, F, m_x, m_y, m_size, m_size);
			if (m_faceItem < 0)
			{
				Fail("couldn't make the face overlay");
				return;
			}
			m_faceAt = [m_x, m_y, m_size];
			LogOnce("tov", "drawing sharp art as scaled overlays (face " + m_size + " px)");
			// Make ALL blip items now, with the face (mission start / back from a menu), never during
			// play. VS_BLIPS_HOSTILE / VS_BLIPS_FOLK are the most blips ever shown at once.
			local bx = (m_x + m_size / 2 - m_blipSize / 2).tointeger(), by = (m_y + m_size / 2 - m_blipSize / 2).tointeger();
			for (local k = 0; k < 2; k++)
			{
				while (m_blipItems[k].len() < (k == 0 ? VS_BLIPS_HOSTILE : VS_BLIPS_FOLK))
				{
					local nit = MakeItem(m_blipBm[k], B, B, bx, by, m_blipSize, m_blipSize);
					if (nit < 0)
					{
						LogOnce("blipfail", "couldn't make a blip overlay (" + m_blipItems[k].len() + " made)");
						break;
					}
					m_blipItems[k].append(nit);
				}
			}
			VsLog("made blip items up front: " + m_blipItems[0].len() + " hostile, " + m_blipItems[1].len() + " folk");
		}
		else if (m_faceAt[0] != m_x || m_faceAt[1] != m_y || m_faceAt[2] != m_size)
		{
			DarkOverlay.UpdateTOverlayPosition(m_faceItem, m_x, m_y);
			DarkOverlay.UpdateTOverlaySize(m_faceItem, m_size, m_size);
			m_faceAt = [m_x, m_y, m_size];
		}
		// White-flash fix (v0.4). A fill (Begin/Fill/EndTOverlayUpdate) during play sometimes lands
		// on the SCREEN instead of in the item: one frame of black with the item's art at the upper
		// left (screenshot 2026-12-12); the more fills in play, the more flashes. The old
		// once-a-second refill was only there because blip items lost their art. Items drawn EVERY
		// frame keep their art (the face always did), so: every item is drawn every frame (unused
		// blips 1x1, alpha 1), filled when made, plus ONE confirm pass in the next frames (one
		// item per frame, before drawing); never refilled during play. Verified 20 min: no flash,
		// blips and letters stayed.
		if (m_frame != m_madeFrame)
		{
			local small = [];
			for (local k = 0; k < 4; k++)
				if (m_letterItems[k] >= 0)
					small.append([m_letterItems[k], m_letterBm[k]]);
			for (local k = 0; k < 2; k++)
				foreach (it in m_blipItems[k])
					small.append([it, m_blipBm[k]]);
			if (m_cycle < small.len())
			{
				FillItem(small[m_cycle][0], small[m_cycle][1]);
				m_cycle += 1;
				if (m_cycle == small.len())
					VsLog(format("confirm pass done: %d small items refilled once, hud frame %d", m_cycle, m_frame));
			}
		}
		local draws = [m_faceItem];

		// compass letters: small items like the blips (moved, sized and refilled the same way)
		if (m_letters.len() == 4)
		{
			local L = VS_LETTER * VS_HR, ls = m_letterSize, half = ls / 2.0;
			for (local k = 0; k < 4; k++)
			{
				if (m_letterBm[k] < 0)
				{
					LogOnce("letterart", "compass letter art not found");
					continue;
				}
				local lx = (m_letters[k].x - half + 0.5).tointeger(), ly = (m_letters[k].y - half + 0.5).tointeger();
				if (m_letterItems[k] == -1)
				{
					m_letterItems[k] = MakeItem(m_letterBm[k], L, L, lx, ly, ls, ls);
					if (m_letterItems[k] < 0)
					{
						m_letterItems[k] = -2;      // don't retry every frame (until the next menu)
						LogOnce("letterfail", "couldn't make a compass letter overlay");
					}
				}
				local it = m_letterItems[k];
				if (it < 0)
					continue;
				if (!(it in m_filled))
					continue;
				DarkOverlay.UpdateTOverlaySize(it, ls, ls);
				DarkOverlay.UpdateTOverlayPosition(it, lx, ly);
				draws.append(it);
			}
		}

		// blips: one item per shown blip, sized, moved and faded each frame. (Sizing only once at
		// creation isn't enough: in testing the first blip item made in a mission kept drawing at
		// its full 4x source size.)
		local used = [0, 0];
		local now = Engine.SimTime();
		local logBlips = VS_DEBUG && now - m_lastBlipLog >= 1000;
		if (logBlips)
		{
			m_lastBlipLog = now;
			VsLog(format("tracker %d,%d size %d, centre %.1f,%.1f, track r %.1f, blip size %d, %d blips",
				m_x, m_y, m_size, m_x + m_size / 2.0, m_y + m_size / 2.0, m_size / 2.0 * VS_TRACK, m_blipSize, m_blips.len()));
			if (m_letters.len() == 4)
				VsLog(format("  compass: facing %.0f, N at %.1f,%.1f, E at %.1f,%.1f, letter size %d",
					Camera.GetFacing().z.tofloat(), m_letters[0].x, m_letters[0].y, m_letters[1].x, m_letters[1].y, m_letterSize));
		}
		foreach (b in m_blips)
		{
			local k = b.kind;
			local list = m_blipItems[k];
			if (used[k] >= list.len())
				continue;               // all items are made up front with the face, never here
			local it = list[used[k]];
			used[k] += 1;
			if (!(it in m_filled))
				continue;
			local half = b.size / 2.0;
			DarkOverlay.UpdateTOverlaySize(it, b.size, b.size);
			DarkOverlay.UpdateTOverlayPosition(it, (b.x - half + 0.5).tointeger(), (b.y - half + 0.5).tointeger());
			DarkOverlay.UpdateTOverlayAlpha(it, (255 * b.a).tointeger());
			draws.append(it);
			if (logBlips)
				VsLog(format("  blip %s %s: %.0f away, %s %.0f deg, r %.1f -> centre %.1f,%.1f, size %d, item %d at %d,%d, alpha %d",
					VsName(b.obj), (b.kind == 1 ? "folk" : "hostile") + (b.talk ? " talking" : ""), b.hd, b.rel >= 0 ? "left" : "right", fabs(b.rel), b.r,
					b.x, b.y, b.size, it, (b.x - half + 0.5).tointeger(), (b.y - half + 0.5).tointeger(), (255 * b.a).tointeger()));
		}
		// unused blip items: drawn too so they keep their art, but 1x1 and alpha 1 at the tracker's
		// centre (full size they would stack into a faint glow)
		local cx = (m_x + m_size / 2).tointeger(), cy = (m_y + m_size / 2).tointeger();
		for (local k = 0; k < 2; k++)
		{
			local list = m_blipItems[k];
			for (local i = used[k]; i < list.len(); i++)
			{
				DarkOverlay.UpdateTOverlaySize(list[i], 1, 1);
				DarkOverlay.UpdateTOverlayPosition(list[i], cx, cy);
				DarkOverlay.UpdateTOverlayAlpha(list[i], 1);
				draws.append(list[i]);
			}
		}
		foreach (it in draws)
			DarkOverlay.DrawTOverlayItem(it);
		if (m_fills > 1 && m_frame != m_madeFrame)
			VsLog(format("more than one fill in a play frame: %d, hud frame %d", m_fills, m_frame));
		if (m_frame - m_tovFrame > 2 && m_tovFrame >= 0)
			VsLog(format("sharp art back after %d hud frames, hud frame %d", m_frame - m_tovFrame, m_frame));
		m_tovFrame = m_frame;
	}
}

// Fallback when the Remaster's player core isn't there: our own overlay handler.
class VisualSoundOverlay extends IDarkOverlayHandler
{
	function DrawHUD()
	{
		::g_VisualSound.OnFrameUpdate();
	}
	function DrawTOverlay()
	{
		::g_VisualSound.DrawTOverlay();
	}
	function OnUIEnterMode()
	{
		::g_VisualSound.ResetOverlay();
	}
}

if (!("g_VisualSound" in getroottable()))
	::g_VisualSound <- VisualSound();
if (!("g_VisualSoundOverlay" in getroottable()))
	::g_VisualSoundOverlay <- null;
if (!("g_VisualSoundTov" in getroottable()))
	::g_VisualSoundTov <- null;

// The Remaster's own overlay handler (ND.PlayerOverlay) doesn't pass DrawTOverlay on, so add a
// handler that extends it (same as TDS HUD): if the engine keeps only one handler per module,
// ours stands in for it and passes its per-frame updates on.
function VisualSoundAddTOverlayHandler()
{
	if (::g_VisualSoundTov != null || !("PlayerOverlay" in ::ND))
		return;
	local C = class extends ::ND.PlayerOverlay
	{
		m_lastSeen = -1;
		m_forward = false;
		function DrawHUD()
		{
			local f = ::g_VisualSound.m_frame;
			if (m_forward || f == m_lastSeen)
			{
				if (!m_forward)
					print("[VisualSound] core overlay handler replaced; forwarding its HUD updates");
				m_forward = true;
				base.DrawHUD();
			}
			m_lastSeen = ::g_VisualSound.m_frame;
		}
		function OnUIEnterMode()
		{
			::g_VisualSound.ResetOverlay();
		}
		function DrawTOverlay()
		{
			::g_VisualSound.DrawTOverlay();
		}
	};
	::g_VisualSoundTov = C();
	DarkOverlay.AddHandler(::g_VisualSoundTov);
	VsLog("added scaled-overlay handler");
}

function VisualSoundRegister()
{
	if ("ND" in getroottable() && "g_PlayerCore" in ::ND)
	{
		if (!("visualsound_registered" in ::ND))
		{
			::ND.visualsound_registered <- true;
			::ND.g_PlayerCore.AddHandler(::g_VisualSound);
			VsLog("drawing through the player core");
			VisualSoundAddTOverlayHandler();
		}
	}
	else if (::g_VisualSoundOverlay == null)
	{
		::g_VisualSoundOverlay = VisualSoundOverlay();
		DarkOverlay.AddHandler(::g_VisualSoundOverlay);
		VsLog("drawing through its own overlay handler");
	}
}

// On the player (dbmods/visualsound.dml puts it on "Avatar").
class VisualSoundPlayer extends SqRootScript
{
	function OnBeginScript()
	{
		::g_VsPlayerObj <- self;
		VisualSoundRegister();
	}
}

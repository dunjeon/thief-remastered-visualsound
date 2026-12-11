// Visual Sound for Thief: The Dark Project Remastered -- PROBE BUILD
//
// A round tracker in the lower right of the screen. You are the centre, the top is the way you
// face (it turns as you turn). An AI that makes noise near you shows as a blip that fades out:
//   green  = moving (footsteps)
//   yellow = talking (the game's lip-sync "Talking?" flag, if it turns out to work)
// Probe extras (VS_SHOW_STILL): AI standing still show as small grey dots, so placement and
// rotation can be checked against what you see.
//
// Everything goes to darkscript.log with the "[VisualSound]" prefix:
//   - which AI are in range, distance, height, direction relative to your view, speed, mode,
//     alert level and the talking flag (once a second while in range)
//   - changes: starts/stops moving, starts/stops talking, alert level changes
//   - script messages AI get (VisualSoundAI), so we can see if any of them means "made a sound"

const VS_DEBUG = 1;

const VS_RANGE = 60.0;          // world units (~feet) shown on the tracker's edge
const VS_LOG_RANGE = 80.0;      // AI logged out to this distance
const VS_TICK = 250;            // ms between AI checks
const VS_LIST_EVERY = 2000;     // ms between refreshing the list of AI
const VS_LOG_EVERY = 1000;      // ms between per-AI log lines
const VS_MOVE_SPEED = 1.5;      // units/s above which an AI counts as moving
const VS_FADE = 1500;           // ms a blip takes to fade
const VS_SHOW_STILL = 1;        // probe: grey dots for AI that are quiet

// tracker placement on the overlay canvas (~853x480 at 16:9): centre this far from the right and
// bottom edges, radius in canvas px
const VS_FROM_RIGHT = 60;
const VS_FROM_BOTTOM = 75;
const VS_RADIUS = 40;

const VS_MODE_DEAD = 5;          // AI_Mode: Asleep, Super efficient, Efficient, Normal, Combat, Dead

function VsLog(s)
{
	if (VS_DEBUG)
		print("[VisualSound] " + s);
}

function VsNow()
{
	return Engine.SimTime();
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
	m_ai = null;             // obj id -> state table
	m_lastList = -100000;
	m_lastTick = -100000;
	m_lastLog = -100000;
	m_lastSpatialTry = -100000;
	m_drawLogged = false;

	constructor()
	{
		m_iw = int_ref();
		m_ih = int_ref();
		m_ai = {};
	}

	// All creatures in the mission. Tries the documented query first, then the one the game's own
	// scripts use, then a plain scan of object ids (logs which one worked, once).
	m_listWay = -1;
	function CreatureList()
	{
		local out = [];
		if (m_listWay <= 0)
		{
			try
			{
				foreach (o in Object.GetAll(Object.Named("Creature")))
					out.append(o.tointeger());
				if (out.len() > 0)
				{
					if (m_listWay < 0)
						VsLog("listing creatures with Object.GetAll");
					m_listWay = 0;
					return out;
				}
				if (m_listWay < 0)
				{
					VsLog("Object.GetAll found no creatures; trying the next way");
					m_listWay = 1;
				}
			}
			catch (e)
			{
				VsLog("Object.GetAll failed: " + e);
				m_listWay = 1;
				out = [];
			}
		}
		if (m_listWay == 1)
		{
			try
			{
				foreach (o in Object.GetDescendants("Creature"))
					out.append(o.tointeger());
				return out;
			}
			catch (e)
			{
				VsLog("Object.GetDescendants failed: " + e + "; scanning object ids");
				m_listWay = 2;
				out = [];
			}
		}
		local arch = Object.Named("Creature");
		for (local i = 1; i <= 8192; i++)
			if (Object.Exists(i) && Object.InheritsFrom(i, arch))
				out.append(i);
		return out;
	}

	function RefreshList(now, player)
	{
		m_lastList = now;
		local found = {};
		local n = 0;
		foreach (obj in CreatureList())
		{
			if (obj <= 0 || obj == player || !Object.Exists(obj))
				continue;
			found[obj] <- true;
			n++;
			if (!(obj in m_ai))
				m_ai[obj] <- { pos = Object.Position(obj), t = now, moving = false, talking = false,
					alert = -1, blipT = -100000, blipPos = null, blipKind = 0, mode = -1 };
		}
		local gone = [];
		foreach (obj, st in m_ai)
			if (!(obj in found))
				gone.append(obj);
		foreach (obj in gone)
			delete m_ai[obj];

		// probe: does the faster spatial query work here? (compare counts once in a while)
		if (now - m_lastSpatialTry > 10000)
		{
			m_lastSpatialTry = now;
			local msg;
			try
			{
				local c = 0;
				foreach (o in Object.FindDescendentsSpatial(player, Object.Named("Creature"), VS_LOG_RANGE, 64, true, true, false))
					c++;
				msg = "FindDescendentsSpatial: " + c + " creatures within " + VS_LOG_RANGE;
			}
			catch (e)
			{
				msg = "FindDescendentsSpatial failed: " + e;
			}
			VsLog("creature list: " + n + " concrete creatures; " + msg);
		}
	}

	function Tick(now, player)
	{
		local dtMs = now - m_lastTick;
		m_lastTick = now;
		local cam = Camera.GetPosition();
		local yaw = Camera.GetFacing().z.tofloat();
		local log = now - m_lastLog >= VS_LOG_EVERY;
		if (log)
			m_lastLog = now;
		local v = vector();

		foreach (obj, st in m_ai)
		{
			if (!Object.Exists(obj))
				continue;
			local p = Object.Position(obj);
			local dt = (now - st.t) / 1000.0;
			local moved = (p - st.pos).Length();
			local speed = dt > 0.0 ? moved / dt : 0.0;
			st.pos = p;
			st.t = now;

			local d = p - cam;
			local hdist = sqrt(d.x * d.x + d.y * d.y);
			if (hdist > VS_LOG_RANGE)
			{
				st.moving = false;
				st.talking = false;
				continue;
			}

			local mode = Property.Possessed(obj, "AI_Mode") ? Property.Get(obj, "AI_Mode") : null;
			mode = mode == null ? -1 : mode.tointeger();
			if (mode != st.mode)
			{
				if (st.mode != -1)
					VsLog(VsName(obj) + ": AI mode " + st.mode + " -> " + mode);
				st.mode = mode;
			}
			if (mode == VS_MODE_DEAD)
				continue;

			local vel = 0.0;
			try
			{
				Physics.GetVelocity(obj, v);
				vel = v.Length();
			}
			catch (e)
			{
				vel = -1.0;
			}
			local talking = false;
			if (Property.Possessed(obj, "Face State"))
				talking = Property.Get(obj, "Face State", "Talking?") ? true : false;
			local alert = AI.GetAlertLevel(obj);
			alert = alert == null ? -1 : alert.tointeger();

			// direction relative to view: + = to the left (counter-clockwise), - = to the right
			local ang = atan2(d.y, d.x) * 180.0 / PI;
			local rel = ang - yaw;
			while (rel > 180.0) rel -= 360.0;
			while (rel < -180.0) rel += 360.0;

			local moving = speed > VS_MOVE_SPEED;
			if (moving != st.moving)
				VsLog(VsName(obj) + (moving ? " STARTS moving" : " stops moving") + format(" (%.1f u/s, %.0f away)", speed, hdist));
			if (talking != st.talking)
				VsLog(VsName(obj) + (talking ? " STARTS talking" : " stops talking") + format(" (%.0f away)", hdist));
			if (alert != st.alert)
			{
				if (st.alert != -1)
					VsLog(VsName(obj) + ": alert " + st.alert + " -> " + alert);
				st.alert = alert;
			}
			st.moving = moving;
			st.talking = talking;

			if ((moving || talking) && hdist <= VS_RANGE)
			{
				st.blipT = now;
				st.blipPos = p;
				st.blipKind = talking ? 2 : 1;
			}

			if (log)
				VsLog(format("  %s: %.0f away, height %+.0f, %s %.0f deg, speed %.1f (phys %.1f), mode %d, alert %d, talking %s",
					VsName(obj), hdist, d.z, rel >= 0.0 ? "left" : "right", fabs(rel), speed, vel, mode, alert,
					talking ? "yes" : "no"));
		}
		if (log)
			VsLog(format("view yaw %.0f, player at %.0f %.0f %.0f", yaw, cam.x, cam.y, cam.z));
	}

	function OnFrameUpdate(deltaTime = 0.0)
	{
		local now = VsNow();
		local player = "g_VsPlayerObj" in getroottable() ? ::g_VsPlayerObj : 0;
		if (now - m_lastList >= VS_LIST_EVERY || now < m_lastList)
			RefreshList(now, player);
		if (now - m_lastTick >= VS_TICK || now < m_lastTick)
			Tick(now, player);
		Draw(now);
	}

	// ---- drawing (DrawLine only: no art yet) ----

	function Circle(cx, cy, r, segs)
	{
		local px = cx + r, py = cy;
		for (local i = 1; i <= segs; i++)
		{
			local a = 2.0 * PI * i / segs;
			local x = cx + r * cos(a), y = cy + r * sin(a);
			DarkOverlay.DrawLine(px.tointeger(), py.tointeger(), x.tointeger(), y.tointeger());
			px = x; py = y;
		}
	}

	function Blip(x, y, s)
	{
		for (local k = -s; k <= s; k++)
			DarkOverlay.DrawLine(x - s + abs(k), y + k, x + s - abs(k), y + k);
	}

	function Draw(now)
	{
		Engine.GetCanvasSize(m_iw, m_ih);
		local cw = m_iw.tointeger(), ch = m_ih.tointeger();
		local cx = cw - VS_FROM_RIGHT, cy = ch - VS_FROM_BOTTOM;
		if (!m_drawLogged)
		{
			m_drawLogged = true;
			VsLog("drawing: canvas " + cw + "x" + ch + ", tracker centre " + cx + "," + cy + ", radius " + VS_RADIUS);
		}

		// frame: outer ring, half-range ring, cross, forward tick
		DarkOverlay.SetTextColor(70, 110, 80);
		Circle(cx, cy, VS_RADIUS, 40);
		DarkOverlay.SetTextColor(35, 60, 40);
		Circle(cx, cy, VS_RADIUS / 2, 24);
		DarkOverlay.DrawLine(cx - VS_RADIUS, cy, cx + VS_RADIUS, cy);
		DarkOverlay.DrawLine(cx, cy - VS_RADIUS, cx, cy + VS_RADIUS);
		DarkOverlay.SetTextColor(120, 180, 130);
		DarkOverlay.DrawLine(cx, cy - VS_RADIUS - 4, cx, cy - VS_RADIUS + 3);
		Blip(cx, cy, 1);

		local cam = Camera.GetPosition();
		local yaw = Camera.GetFacing().z.tofloat();
		foreach (obj, st in m_ai)
		{
			local age = now - st.blipT;
			local p = null, kind = 0, f = 0.0;
			if (st.blipPos != null && age >= 0 && age < VS_FADE)
			{
				p = st.blipPos;
				kind = st.blipKind;
				f = 1.0 - age.tofloat() / VS_FADE;
			}
			else if (VS_SHOW_STILL && st.mode != VS_MODE_DEAD)
			{
				p = st.pos;
				kind = 0;
			}
			if (p == null)
				continue;
			local d = p - cam;
			local hdist = sqrt(d.x * d.x + d.y * d.y);
			if (hdist > VS_RANGE)
				continue;
			local rel = (atan2(d.y, d.x) * 180.0 / PI - yaw) * PI / 180.0;
			local r = hdist / VS_RANGE * VS_RADIUS;
			local x = (cx - r * sin(rel) + 0.5).tointeger();
			local y = (cy - r * cos(rel) + 0.5).tointeger();
			if (kind == 0)
			{
				DarkOverlay.SetTextColor(90, 90, 90);
				Blip(x, y, 0);
				DarkOverlay.DrawLine(x, y, x + 1, y);
			}
			else
			{
				// dimmer when far above/below you
				local hf = fabs(d.z) > 12.0 ? 0.5 : 1.0;
				local g = f * hf;
				if (kind == 2)
					DarkOverlay.SetTextColor((255 * g).tointeger(), (220 * g).tointeger(), (60 * g).tointeger());
				else
					DarkOverlay.SetTextColor((90 * g).tointeger(), (255 * g).tointeger(), (110 * g).tointeger());
				Blip(x, y, 2);
			}
		}
	}
}

// Fallback when the Remaster's player core isn't there: our own overlay handler.
class VisualSoundOverlay extends IDarkOverlayHandler
{
	function DrawHUD()
	{
		::g_VisualSound.OnFrameUpdate();
	}
}

if (!("g_VisualSound" in getroottable()))
	::g_VisualSound <- VisualSound();
if (!("g_VisualSoundOverlay" in getroottable()))
	::g_VisualSoundOverlay <- null;
VsLog("script file loaded");

function VisualSoundRegister()
{
	if ("ND" in getroottable() && "g_PlayerCore" in ::ND)
	{
		if (!("visualsound_registered" in ::ND))
		{
			::ND.visualsound_registered <- true;
			::ND.g_PlayerCore.AddHandler(::g_VisualSound);
			VsLog("drawing through the player core");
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
		VsLog("player is " + self);
		VisualSoundRegister();
	}
}

// Probe only: on every creature, logs the script messages it gets (each kind at most once every
// 3 s per AI, and only near the player), to see whether any of them means "this AI made a sound".
if (!("g_VsMsgSeen" in getroottable()))
	::g_VsMsgSeen <- {};

class VisualSoundAI extends SqRootScript
{
	function OnMessage()
	{
		if (!VS_DEBUG)
			return;
		local name = message().message;
		local key = "" + self + ":" + name;
		local now = VsNow();
		if (key in ::g_VsMsgSeen && now - ::g_VsMsgSeen[key] < 3000 && now >= ::g_VsMsgSeen[key])
			return;
		::g_VsMsgSeen[key] <- now;
		local d = Object.Position(self) - Camera.GetPosition();
		local dist = sqrt(d.x * d.x + d.y * d.y);
		if (dist > VS_LOG_RANGE)
			return;
		local extra = "";
		if (name == "Alertness" || name == "HighAlert")
			extra = " level " + message().oldLevel + " -> " + message().level;
		VsLog(format("msg %s to %s, %.0f away%s", name, VsName(self), dist, extra));
	}
}

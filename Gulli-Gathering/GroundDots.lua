local _, ns = ...
local K = ns.Kit

-- The loop, the rings round the places and the way to one, drawn on the ground. Taken from NodeRadar 3.25.1, Copyright
-- (C) 2026 ThPi, GPL-3.0-or-later, after Guidelime Pathfinder's Nav/Dots.lua (Guidelime Pathfinder 0.8.0 by Jag,
-- GPL-3.0-or-later); changed by us: our pictures and colours, no recordings and probes, and the frame that draws is
-- made with the first thing to draw (Dots.Start). Addons cannot project world points to the screen, but the game projects one point for us: the
-- in-world navigation marker (K.GroundMarker). Knowing where that point is in the world, where the player stands and
-- how far the camera is zoomed out, we solve the camera's yaw and pitch so that our own projection lands exactly on
-- the marker, then project the route ahead with the same camera (pulled in where the ground is in the way, as the game
-- does).
-- The field of view follows the cameraFov CVar: the game's vertical field of view is 0.6 x cameraFov
-- (fitted by Pathfinder to probe data: within a pixel at every zoom and pitch measured).
-- Nothing rather than something wrong: no dots while the floor under the player is not sure (GroundTrack.Sure), where
-- there is no ground data, or where the camera cannot be trusted (the game pulls it in for a ceiling or a wall, which
-- the solve from one point cannot see; two solves that disagree: the self-check below). A dot is drawn only on ground
-- that was checked against the game's collision surface when the data was built (Ground.DrawZ: the square it is in
-- is within a third of a yard of the surface everywhere, at the height worked out for it); the player's own feet must
-- be on such ground too, or level with such ground a step away (Dots.PlayerZ), as everything is drawn relative to
-- them.
-- The game's own waypoint stays invisible: it is drawn at the player's height whatever the ground there, so it is
-- kept only as the point the camera is solved from (K.GroundMarker).

local Dots = {}
K.GroundDots = Dots

local sin, cos, tan, sqrt, abs, min, max, rad, pi = math.sin, math.cos, math.tan, math.sqrt, math.abs, math.min, math.max, math.rad, math.pi
local ART = "Interface\\AddOns\\Gulli-Gathering\\Art\\"
local DOT = ART .. "GroundDot"
-- the gold of the loop, the dots' discs (their rim stays dark)
local COLOR = { 1, 0.78, 0.15 }
-- yards between dots, yards of route drawn either way, a dot's size in yards, the camera's pivot over the feet in
-- yards (Pathfinder's); fov nil: the cameraFov CVar's
local DB = { dotSpacing = 4, dotRange = 60, dotSize = 1, focusHeight = 1.9, fov = nil }
local MAX_DOTS = 48
local VFOV_PER_FOV = 0.6
-- A marker nearer than the camera's distance has two cameras that put it on the same spot: the real one
-- and its mirror on the far side of the player looking back (often under the floor). Of the cameras that fit,
-- the one nearest the way the character faces wins (the game swings the camera behind a moving character);
-- one under the player's floor counts BELOW_COST per yard under it.
local BELOW_COST, FLOOR_SLACK = 4, 0.5
local KEEP_CAMERA = 0.25 -- seconds the last solved camera is used while the marker's spot is not ours yet
-- seconds after the anchor moved in which the game may not show it yet (no screen place, or one at the old spot's
-- distance): the last camera goes on being used meanwhile, rather than nothing drawn
local MOVE_GRACE = 0.35
-- radians a second of the camera's turn up to which the last camera holds over an anchor's move: a turning camera's
-- last place is stale at once
local GRACE_TURN = 0.2
-- share of the two spots' distance apart on the screen by which the waypoint's screen place jumps when the game
-- switches to the new spot
local SWITCH_SHARE = 0.5
local switchSeen, navBefore = nil, {}
local NAV_FRESH = 0.1 -- seconds the waypoint's last screen place counts as the frame before
local MOVED_WAIT = 0.15  -- seconds after the waypoint moves in which the game may still show the spot before
local DRAW_NEAR = 1      -- yards: the checked ground must be this near the height the walk along the route gives
-- The self-check: when the game's waypoint moves to another spot, the camera solved from the new spot must put the
-- old spot where the game drew it a moment before (CHECK_GAP seconds at most). It is a test only of a camera that
-- holds still: between the two frames before the move and between the two after it, the solved camera must not have
-- turned more than CHECK_STEADY of the screen's height (counted in pixels a frame, not in radians a second: at a low
-- frame rate a slow turn is many pixels a frame, and would be taken for a camera that does not fit).
-- CHECK_PX of the screen's height or more apart (the probes' cameras fit to under 0.7% of it 95 times in 100) is a
-- miss: the camera model may be wrong here (a pull-in the data does not know, another camera height). One miss
-- hides nothing: the marker is asked to move the waypoint again within CHECK_AGAIN seconds for a second look
-- (Dots.WantsLook). Nothing is drawn in the world once two looks in a row missed, or CHECK_BAD of the last
-- CHECK_LAST did, until two in a row fit; meanwhile a look is asked for every CHECK_RETRY seconds, standing still
-- too, so the dots are back within seconds of the camera fitting again.
local CHECK_GAP, CHECK_STEADY, CHECK_PX, CHECK_BAD, CHECK_LAST, CHECK_AGAIN, CHECK_RETRY = 0.3, 0.003, 0.01, 3, 6, 0.4, 1
-- The game pulls the camera in where the line back from the player to it runs into the ground (a slope behind the
-- player, looking up from low down): it stays CAM_CLEAR yards over the ground, checked every CAM_STEP yards.
local CAM_CLEAR, CAM_STEP = 0.3, 0.5
-- The camera is doubted where the line back to it rises to within CEILING yards under a floor that is more than HEAD
-- yards over the player's floor there (it came through a ceiling), or, indoors, leaves the player's floor (through a wall).
local HEAD, CEILING = 2.5, 1
local function plain(v) return not K.IsSecret(v) and v ~= nil end

local layer -- (Dots.Start makes it)
local pool = {}

local cam = { yaw = nil, pitch = 0.3, t = nil }
local steady, drawPath, linesUsed -- (below draw's helpers)
-- seconds the last camera, turned on with the character, stands in where the game shows nothing to solve from (a far
-- flight point gone off the screen until the next is picked, the frame after a switch): the camera turns with the
-- character while the player steers, so it holds unless the left mouse button turns the camera alone
local BRIDGE = 0.5
local function canBridge(now)
	local left = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
	return cam.yaw ~= nil and cam.t ~= nil and now - cam.t <= BRIDGE and plain(left) and not left
end
local check = { n = 0, bad = 0, streak = 0, passes = 0, recent = {}, off = false, asked = -100 } -- the self-check's state
Dots.check = check
-- camera basis and position (world axes: E = east, N = north, U = up), focal length and screen centre
local fx, fy, fz, rx, ry, ux, uy, uz, Cx, Cy, Cz, focal, scx, scy

local function setCamera(yaw, pitch, Fx, Fy, Fz, d)
	local cyw, syw, cp, sp = cos(yaw), sin(yaw), cos(pitch), sin(pitch)
	fx, fy, fz = -syw * cp, cyw * cp, -sp
	rx, ry = cyw, syw
	ux, uy, uz = ry * fz, -rx * fz, rx * fy - ry * fx
	Cx, Cy, Cz = Fx - d * fx, Fy - d * fy, Fz - d * fz
end

local function project(E, N, U)
	local vx, vy, vz = E - Cx, N - Cy, U - Cz
	local cf = vx * fx + vy * fy + vz * fz
	if cf < 0.3 then return end
	local cr = vx * rx + vy * ry
	local cu = vx * ux + vy * uy + vz * uz
	return scx + focal * cr / cf, scy + focal * cu / cf, cf, vz / sqrt(vx * vx + vy * vy + vz * vz)
end

-- Gauss-Newton on two unknowns. `set(a, b)` configures the camera; returns a, b when the marker matches.
local function solve2(a, b, set, ox, oy, mE, mN, mU)
	local function res(p, q)
		set(p, q)
		local sx, sy = project(mE, mN, mU)
		if sx then return sx - ox, sy - oy end
	end
	for _ = 1, 8 do
		local r1, r2 = res(a, b)
		if not r1 then return end
		if r1 * r1 + r2 * r2 < 0.25 then return a, b end
		local e = 1e-3
		local a1, a2 = res(a + e, b)
		local b1, b2 = res(a, b + e)
		if not a1 or not b1 then return end
		local j11, j21, j12, j22 = (a1 - r1) / e, (a2 - r2) / e, (b1 - r1) / e, (b2 - r2) / e
		local det = j11 * j22 - j12 * j21
		if abs(det) < 1e-9 then return end
		local da = -(j22 * r1 - j12 * r2) / det
		local db = -(-j21 * r1 + j11 * r2) / det
		local s = max(abs(da), abs(db))
		if s > 0.4 then da, db = da * 0.4 / s, db * 0.4 / s end
		a, b = a + da, b + db
	end
	local r1, r2 = res(a, b)
	if r1 and r1 * r1 + r2 * r2 < 9 then return a, b end
end

local function cvarFov()
	local v = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("cameraFov") or (GetCVar and GetCVar("cameraFov"))
	return plain(v) and tonumber(v) or 90
end

-- W, H: the world view's size in UI units. DB.fov (degrees across) overrides the CVar.
local function focalFor(W, H)
	local fov = DB.fov
	if fov and fov > 0 then return (W / 2) / tan(rad(fov) / 2) end
	return (H / 2) / tan(rad(cvarFov() * VFOV_PER_FOV) / 2)
end

local function wrap(a)
	return (a + pi) % (2 * pi) - pi
end

-- How far back from the pivot F the camera at (yaw, pitch) really is: the zoom, or less where the line back to it
-- runs into the ground on the player's level (at height pz).
local function cameraDistance(instance, F, yaw, pitch, zoom, pz)
	if zoom <= CAM_STEP or not K.Ground.HasGround(instance) then return zoom end
	local bx, by, bz = sin(yaw) * cos(pitch), -cos(yaw) * cos(pitch), sin(pitch)
	for d = CAM_STEP, zoom, CAM_STEP do
		local g = K.Ground.GroundZ(instance, -(F[1] + bx * d), F[2] + by * d, pz, d)
		if g and F[3] + bz * d < g + CAM_CLEAR then return max(CAM_STEP, d - CAM_STEP) end
	end
	return zoom
end
Dots.CameraDistance = cameraDistance

-- The camera (yaw, pitch) that puts marker m on screen at (ox, oy), pivoting at F at distance d: every fit
-- from guesses around the facing and the last camera, scored by how far it turns from the last camera solved within
-- FOLLOW_CAMERA seconds (the camera turns a little from frame to frame; its mirror is half a turn away), else from
-- the facing, and how far under the player's floor it puts the camera. Returns yaw, pitch or nil.
local FOLLOW_CAMERA = 0.3
local function solveCamera(facing, F, d, ox, oy, m, floor)
	local set = function(yaw, pitch) setCamera(yaw, pitch, F[1], F[2], F[3], d) end
	local bestYaw, bestPitch, bestScore
	local follow = cam.yaw and cam.t and GetTime() - cam.t <= FOLLOW_CAMERA
	local function try(y0, p0)
		local yaw, pitch = solve2(y0, p0, set, ox, oy, m[1], m[2], m[3])
		if not yaw or abs(pitch) >= 1.55 then return end
		local below = max(0, floor - FLOOR_SLACK - (F[3] + d * sin(pitch)))
		local turn = follow and abs(wrap(yaw - cam.yaw)) + abs(pitch - cam.pitch) or abs(wrap(yaw - facing))
		local score = turn + BELOW_COST * below
		if not bestScore or score < bestScore then bestYaw, bestPitch, bestScore = wrap(yaw), pitch, score end
	end
	if cam.yaw then try(cam.yaw, cam.pitch) end
	for _, dy in ipairs({ 0, 0.8, -0.8, pi }) do
		for _, p0 in ipairs({ cam.pitch, 0.9, -0.3 }) do try(facing + dy, p0) end
	end
	return bestYaw, bestPitch
end

-- Whether the camera at (yaw, pitch), d yards back from the pivot F of a player on the floor at height pz, is one
-- the game would have pulled in for a ceiling or a wall (the walk grid tells floors, not walls: indoors, the end of
-- the player's floor on the way back is taken for one). Looked at again only when the player or the camera moves.
local doubt = {}
local function cameraDoubt(instance, F, yaw, pitch, d, pz)
	local c = doubt
	if c.instance == instance and abs(c.x - F[1]) < 0.5 and abs(c.y - F[2]) < 0.5 and abs(c.z - pz) < 0.5 and abs(wrap(c.yaw - yaw)) < 0.03
			and abs(c.pitch - pitch) < 0.03 and abs(c.d - d) < 0.3 then
		return c.result
	end
	c.instance, c.x, c.y, c.z, c.yaw, c.pitch, c.d = instance, F[1], F[2], pz, yaw, pitch, d
	local G = K.Ground
	local bx, by, bz = sin(yaw) * cos(pitch), -cos(yaw) * cos(pitch), sin(pitch)
	local indoor = G.LayerTag(instance, -F[1], F[2], pz)
	local z, result = pz, false
	for k = 1, d do
		local x, y = -(F[1] + bx * k), F[2] + by * k
		local g = G.GroundZ(instance, x, y, z, 1) -- the player's floor going on under the line (a slope is no ceiling)
		if indoor and not g then result = true break end
		z = g or z
		if G.LayerBetween(instance, x, y, z + HEAD, F[3] + bz * k + CEILING) then result = true break end
	end
	c.result = result
	return result
end
Dots.CameraDoubt = cameraDoubt

-- Whether the self-check wants the game's waypoint moved to another spot now, for another look: after a miss, and
-- every CHECK_RETRY seconds while nothing is drawn for it. (Asked once: the marker moves it if it can.)
function Dots.WantsLook(now)
	local c = check
	if not (c.off or c.streak > 0) or now - c.asked < (c.off and CHECK_RETRY or CHECK_AGAIN) then return false end
	c.asked = now
	return true
end

-- Whether the game could show its waypoint at (x, y) on screen (it draws it at the player's height), not nearer an
-- edge than `inset` of the screen's width and height: by the camera solved within the last second, else by a camera
-- behind the character (where the game puts it while the player walks). For choosing an anchor that can be seen.
-- nil where that cannot be told (no position, the game hiding the camera in combat). With `yaw`: by a camera looking
-- that way instead (a guess of the marker's). With `dz`: a point that many yards over the player's ground instead (a
-- flight point, which the game draws at its own height).
local GUESS_AFTER = 1
-- The camera's yaw now: the one solved within GUESS_AFTER, turned on as far as the character has turned since (the
-- camera turns with it while the player steers), else the character's facing.
local function guessYaw(facing)
	if cam.yaw and cam.t and GetTime() - cam.t <= GUESS_AFTER then
		return facing and cam.facing and cam.yaw + wrap(facing - cam.facing) or cam.yaw
	end
	return facing
end
function Dots.WouldShow(x, y, inset, yaw, dz)
	local px, py = K.GroundRoute.Position()
	local zoom, facing, mounted = GetCameraZoom(), GetPlayerFacing(), IsMounted()
	if not px or not zoom or not plain(zoom) or (facing ~= nil and not plain(facing)) or (mounted ~= nil and not plain(mounted)) then return end
	local pitch = cam.pitch
	yaw = yaw or guessYaw(facing)
	if not yaw then return end
	local ui, wf = UIParent:GetEffectiveScale(), WorldFrame:GetEffectiveScale()
	local wcx, wcy = WorldFrame:GetCenter()
	local W, H = WorldFrame:GetWidth() * wf / ui, WorldFrame:GetHeight() * wf / ui
	scx, scy = wcx * wf / ui, wcy * wf / ui
	focal = focalFor(W, H)
	setCamera(yaw, pitch, -px, py, DB.focusHeight, zoom)
	local sx, sy = project(-x, y, dz or 0)
	if not sx then return false end
	return abs(sx - scx) <= W * (0.5 - inset) and abs(sy - scy) <= H * (0.5 - inset)
end

-- Yards ahead of the player up to which the camera last solved shows a point at the player's height, not nearer the
-- screen's top edge than `inset` of its height: a camera tilted far down shows nothing far off. (Its tilt is kept
-- while no camera can be solved: the player seldom tilts it, and with a stale one too steep, a nearer anchor is still
-- on screen.) nil where no camera was solved yet, or it shows the ground ahead out to the horizon.
function Dots.FarthestShown(inset)
	if not (cam.pitch and cam.d and focal) then return end
	local H = WorldFrame:GetHeight() * WorldFrame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local tilt = cam.pitch - math.atan(H * (0.5 - inset) / focal)
	if tilt <= 0.02 then return end
	local p = cam.pitch
	return (DB.focusHeight + cam.d * sin(p)) / tan(tilt) - cam.d * cos(p)
end

-- The way the camera looks, as far as it is known (Dots.WouldShow's): the one solved within the last second, else the
-- way the character faces; nil in combat where the game hides that.
function Dots.Yaw()
	local facing = GetPlayerFacing()
	return guessYaw(facing ~= nil and plain(facing) and facing or nil)
end

-- The side of the screen's centre the game holds its waypoint at while it cannot show it where it is (the side its
-- place is on): 1 right, -1 left; nil when that cannot be told (held at the top or bottom, hidden in combat).
function Dots.Side()
	local nav = C_Navigation.GetFrame and C_Navigation.GetFrame()
	local nx = nav and nav:GetCenter()
	if not nx or not plain(nx) then return end
	local ui, wf = UIParent:GetEffectiveScale(), WorldFrame:GetEffectiveScale()
	local off = nx * nav:GetEffectiveScale() / ui - WorldFrame:GetCenter() * wf / ui
	if abs(off) < WorldFrame:GetWidth() * wf / ui * 0.1 then return end
	return off > 0 and 1 or -1
end

-- The height the player's feet are drawn at: the checked ground under them on the floor that is sure. Beside a wall,
-- a kerb or a post the square under the feet cannot be checked (a player seldom walks the middle of the street: a
-- quarter of the steps in a city are on such squares); there the tracked height counts when checked ground a step
-- away (FEET_STEP yards, eight ways) is level with it within FEET_LEVEL yards. (On simulated walks over the real
-- surfaces the tracked height is then within a third of a yard of the true one 9 times in 10, and within three
-- quarters 39 in 40.) nil where nothing may be drawn in the world: no ground data, the floor not sure, or ground under
-- the player that is not known (a stair, an edge, something rougher than the data).
local FEET_STEP, FEET_LEVEL = 1.5, 0.35
local FEET_X, FEET_Y = {}, {}
for k = 1, 8 do FEET_X[k], FEET_Y[k] = FEET_STEP * sin(k * pi / 4), FEET_STEP * cos(k * pi / 4) end
local feet = {} -- the last answer (asked several times a frame)
function Dots.PlayerZ(instance, px, py)
	local Track, G = K.GroundTrack, K.Ground
	if not G.HasGround(instance) or not Track.Sure() then return end
	local z = Track.Z()
	if feet.instance == instance and feet.x == px and feet.y == py and feet.z == z then return feet.result end
	feet.instance, feet.x, feet.y, feet.z, feet.result = instance, px, py, z, nil
	local dz = G.DrawZ(instance, px, py, z)
	if dz and abs(dz - z) <= DRAW_NEAR then
		feet.result = dz
		return dz
	end
	for k = 1, 8 do
		local d = G.DrawZ(instance, px + FEET_X[k], py + FEET_Y[k], z)
		if d and abs(d - z) <= FEET_LEVEL then
			feet.result = z
			return z
		end
	end
end

-- The route's ground round the player at (px, py), as the dots show it: fn(x, y, z, along, hidden) every dot spacing
-- along the route both ways from the player's spot on it (K.GroundRoute.SampleLoop), along the yards from that spot,
-- hidden where the ground there is not known exactly (no dot). Returns false, without calling fn, where no dots are
-- drawn at all (Dots.PlayerZ); else the player's ground height.
function Dots.Ground(instance, px, py, fn)
	local pz = Dots.PlayerZ(instance, px, py)
	if not pz then return false end
	local G = K.Ground
	K.GroundRoute.SampleLoop(instance, DB.dotSpacing, DB.dotRange, function(x, y, z, along, unsure)
		local dz = not unsure and G.DrawZ(instance, x, y, z)
		if dz and abs(dz - z) > DRAW_NEAR then dz = nil end
		return fn(x, y, dz or z, along, not dz)
	end)
	return pz
end

local function dot(i)
	local t = pool[i]
	if not t then
		t = layer:CreateTexture(nil, "BACKGROUND")
		t:SetTexture(DOT)
		t:SetVertexColor(COLOR[1], COLOR[2], COLOR[3])
		pool[i] = t
	end
	return t
end

-- One look of the self-check (see CHECK_GAP): the two cameras put the spot `apart` pixels from each other.
local function checked(apart, H)
	local c = check
	c.n = c.n + 1
	local miss = apart >= CHECK_PX * H
	local r = c.recent
	r[#r + 1] = miss
	if #r > CHECK_LAST then table.remove(r, 1) end
	local bad = 0
	for i = 1, #r do bad = bad + (r[i] and 1 or 0) end
	c.streak, c.passes = miss and c.streak + 1 or 0, miss and 0 or c.passes + 1
	if not c.off then
		c.off = c.streak >= 2 or bad >= CHECK_BAD
	elseif c.passes >= 2 then -- two looks in a row that fit: drawn again, the misses before forgotten
		c.off = false
		for i = #r, 1, -1 do r[i] = nil end
	end
	if miss then c.bad = c.bad + 1 end
end

-- Why nothing is drawn in the world this frame (Dots.why; nil while dots or rings are drawn): a few fixed words.
local OFF, NO_ROUTE, NONE_AHEAD = "switched off", "no route and no node in reach", "no ground in view that is known exactly"
local function no(why)
	Dots.why = why
	return 0
end
local NO_DATA, FLOOR, UNKNOWN = "no ground data here", "the floor under you is not sure", "the ground under you is not known exactly"
local CEILING = "the camera may be pulled in by a ceiling or a wall"
local HERE = { [NO_DATA] = true, [FLOOR] = true, [UNKNOWN] = true, [CEILING] = true }

-- Is it this very spot where nothing can be drawn (a cave, a floor the data does not know): true, false while it is
-- drawn or there is nothing to draw, nil when only the view or the moment is in the way. For Circle.lua.
function Dots.CannotHere()
	local why = Dots.why
	if why == nil or why == OFF or why == NO_ROUTE then return false end
	return HERE[why]
end

-- Rings on the ground round the known places near the player (K.near), also right behind the player,
-- where the game marks no node; the one the light of Near.lua stands at has no ring.
local RING = ART .. "GroundRing"
-- yards: the ring's radius; no ring nearer than RING_NEAR; yards from there over which a ring fades in as the player
-- moves away
local RING_RADIUS, RING_NEAR = 1.5, 2
local RING_FADE = 4
local RING_MIN, RING_MAX = 14, 100 -- pixels across
-- the column of light standing on each ringed node: yards high and wide, pixels wide at least and at most
local BEAM = ART .. "GroundBeam"
local BEAM_HEIGHT, BEAM_WIDTH, BEAM_MIN, BEAM_MAX = 8, 0.7, 4, 28
local RING_COLOR = { 1, 0.78, 0.15 } -- a place without a skill colour
local rings, ringsUsed = {}, 0

-- the light round the ring of a node that stands there now (Live.lua), and how much wider than the ring it is
local HALO, HALO_WIDE = ART .. "Halo", 1.8
local halos = {}
local function halo(i)
	local t = halos[i]
	if not t then
		t = layer:CreateTexture(nil, "BORDER")
		t:SetTexture(HALO)
		t:SetBlendMode("ADD")
		halos[i] = t
	end
	return t
end

local beams = {}
local function beam(i)
	local t = beams[i]
	if not t then
		t = layer:CreateTexture(nil, "ARTWORK")
		t:SetTexture(BEAM)
		t:SetBlendMode("ADD")
		beams[i] = t
	end
	return t
end

-- the price over a ring
local labels = {}
local function label(i)
	local t = labels[i]
	if not t then
		t = layer:CreateFontString(nil, "OVERLAY")
		ns.Skin.SetFont(t, 13, "OUTLINE")
		labels[i] = t
	end
	return t
end

-- What a node there would bring, or nil without a price or with the setting off. Only over the place the player is led
-- to: over every ring the prices lay on each other.
local function priceText(e)
	return K.PriceOn() and K.IsAim(e) and K.PriceText(e) or nil
end

local function ring(i)
	local t = rings[i]
	if not t then
		t = layer:CreateTexture(nil, "ARTWORK")
		t:SetTexture(RING)
		rings[i] = t
	end
	return t
end

-- Per place (its key): the ring's ground height, worked out once from the player's height when it first shows
-- (else a walk up a slope can switch the layer it is read on), and its smoothed place on the screen.
local ringZ, ringAt = {}, {}
-- seconds the screen place follows the projected one within at rest, and the pixels a second at which that halves:
-- the camera solved anew every frame jitters by a pixel or two, which a ring 80 yards off magnifies; a turn of the
-- camera moves it fast and goes through at once
local RING_SMOOTH, RING_FAST = 0.15, 300
-- radians a second of the solved camera's turn from which the rings follow it unsmoothed: smoothing a turn of the
-- camera only drags them behind
local RING_TURNING = 0.3
local turning, lastTurn = false, {}
local RING_FORGET = 2 -- seconds a node off the screen keeps its state

-- The camera solved wrong for a frame or two (the ground behind the player pulls it in, which the game does smoothly
-- and the solve does at once) throws a far ring off by many pixels: of the last RING_MEDIAN places the middle one counts.
local RING_MEDIAN = 5
local sorted = {}
local function median(list, n)
	for i = 1, n do
		local v, j = list[i], i - 1
		while j >= 1 and sorted[j] > v do
			sorted[j + 1] = sorted[j]
			j = j - 1
		end
		sorted[j + 1] = v
	end
	return sorted[math.floor((n + 1) / 2)]
end

local function smoothed(key, sx, sy, now)
	local at = ringAt[key]
	if not at or now - at.t > RING_FORGET then
		at = { x = sx, y = sy, t = now, xs = { sx }, ys = { sy }, n = 1, next = 2 }
		ringAt[key] = at
		return sx, sy
	end
	-- a turning camera moves the rings for real: the median would only drag them frames behind it
	if turning then
		at.xs[1], at.ys[1], at.n, at.next = sx, sy, 1, 2
		at.x, at.y, at.t = sx, sy, now
		return sx, sy
	end
	at.xs[at.next], at.ys[at.next] = sx, sy
	at.n, at.next = math.min(at.n + 1, RING_MEDIAN), at.next % RING_MEDIAN + 1
	sx, sy = median(at.xs, at.n), median(at.ys, at.n)
	local dt = now - at.t
	local speed = sqrt((sx - at.x) ^ 2 + (sy - at.y) ^ 2) / max(dt, 1e-3)
	local k = 1 - math.exp(-dt * (1 + speed / RING_FAST) / RING_SMOOTH)
	at.x, at.y, at.t = at.x + (sx - at.x) * k, at.y + (sy - at.y) * k, now
	return at.x, at.y
end

-- Where a place lies on the screen right now, or nil while its ring is not drawn.
function Dots.At(place)
	local at = ringAt[ns.PlaceKey(place)]
	if at and GetTime() - at.t < 0.1 then return at.x, at.y end
end

local function noteTurn(yaw, pitch)
	local now = GetTime()
	local dt = lastTurn.t and now - lastTurn.t or 0
	turning = dt > 0 and (abs(wrap(yaw - lastTurn.yaw)) + abs(pitch - lastTurn.pitch)) / dt > RING_TURNING
	lastTurn.t, lastTurn.yaw, lastTurn.pitch = now, yaw, pitch
end

-- The place behind the player the light of Near.lua stands at (K.behind): where it is on the screen now, or nil; the
-- second value says that the drawing works and the camera just does not show it.
local spot = {}
local SPOT_UP = 0.5 -- yards from the ground to the middle of a plant
function Dots.Spot(place)
	if Dots.spotT and GetTime() - Dots.spotT < 0.2 and spot.place == place then return spot.x, spot.y, spot.x == nil end
end
local function findSpot(instance, px, py, pz)
	local p = K.behind
	local x, y = -p.east, p.north
	if spot.place ~= p then
		local g, nearest = K.Ground.GroundZ(instance, x, y, pz, sqrt((x - px) ^ 2 + (y - py) ^ 2))
		spot.place, spot.z = p, g or nearest
	end
	spot.x, spot.y = nil, nil
	if not spot.z then return end
	local sx, sy = project(-x, y, spot.z + SPOT_UP)
	if sx then spot.x, spot.y = smoothed("spot:" .. ns.PlaceKey(p), sx, sy, GetTime()) end
	Dots.spotT = GetTime()
end

-- Each place near the player gets a ring on the ground at its spot and a column of light standing on it, in the
-- colour of what it gives the skill; with the camera set (setCamera) and the player's ground at pz.
local function drawRings(instance, px, py, pz)
	local entries, now = K.near, GetTime()
	for index = 1, K.nearCount do
		local e = entries[index]
		local x, y = -e.east, e.north
		local d = sqrt((x - px) ^ 2 + (y - py) ^ 2)
		-- (the place under the blue mark of Ping.lua is worked out also right beside the player)
		if d >= RING_NEAR or K.lit == e.place then
			local key = e.key
			local z = ringZ[key]
			if not z or z.x ~= x or z.y ~= y then
				-- a node up or down a slope steeper than a walk from the player reaches: the layer nearest the player's
				local g, nearest = K.Ground.GroundZ(instance, x, y, pz, d)
				g = g or nearest
				z = g and { x = x, y = y, z = g }
				ringZ[key] = z
			end
			local sx, sy, cf, dirz
			if z then sx, sy, cf, dirz = project(-x, y, z.z + 0.1) end
			if sx then
				local rawX, rawY = sx, sy
				sx, sy = smoothed(key, sx, sy, now)
				ringsUsed = ringsUsed + 1
				local t = ring(ringsUsed)
				local size = min(RING_MAX, max(RING_MIN, 2 * RING_RADIUS * focal / cf))
				t:SetSize(size, size * min(1, max(0.15, -dirz)))
				t:ClearAllPoints()
				t:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx, sy)
				local c = K.ColorOf(e) or RING_COLOR
				t:SetVertexColor(c[1], c[2], c[3])
				local alpha = K.shines == e.place and 0 or min(1, max(0, (d - RING_NEAR) / RING_FADE))
				t:SetAlpha(alpha)
				t:Show()
				local h = halo(ringsUsed)
				if ns.Grows(e.place) then
					local wide = size * HALO_WIDE
					h:SetSize(wide, wide * min(1, max(0.15, -dirz)))
					h:ClearAllPoints()
					h:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx, sy)
					h:SetAlpha(alpha)
					h:Show()
				else
					h:Hide()
				end
				-- the column from the ring's middle up, moved with it by the smoothing, turned as the camera sees it
				local tx, ty, tcf = project(-x, y, z.z + BEAM_HEIGHT)
				local b = beam(ringsUsed)
				local text, l = priceText(e), label(ringsUsed)
				if text then
					l:SetText(text)
					l:ClearAllPoints()
					if tx then
						l:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", tx + sx - rawX, ty + sy - rawY + 2)
					else
						l:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", sx, sy + size / 2 + 2)
					end
					l:SetAlpha(alpha)
					l:Show()
				else
					l:Hide()
				end
				if tx then
					tx, ty = tx + sx - rawX, ty + sy - rawY
					local dx, dy = tx - sx, ty - sy
					local length = sqrt(dx * dx + dy * dy)
					local width = min(BEAM_MAX, max(BEAM_MIN, BEAM_WIDTH * focal / min(cf, tcf)))
					b:SetSize(width, max(length, 1))
					b:ClearAllPoints()
					b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (sx + tx) / 2, (sy + ty) / 2)
					b:SetRotation(math.atan2(-dx, dy))
					b:SetVertexColor(c[1], c[2], c[3])
					b:SetAlpha(alpha)
					b:Show()
				else
					b:Hide()
				end
			end
		end
	end
end

-- The player's feet over the ground while in the air: the game says only that they are (IsFalling), and the camera
-- and the game's waypoint rise and fall with them. The feet follow a throw from where they left the ground: up at JUMP
-- yards a second for a jump (the jump key pressed within JUMP_PRESS seconds before), at none for a walk off an edge,
-- against GRAVITY, no faster than TERMINAL (Pathfinder's measures: a jump's top 1.6 yards up after 0.4 s, 60 yards a
-- second after 3.1 s of falling). Where the jump key cannot be heard, a walk off an edge is told by the ground under
-- the player dropping DROP yards within WALK_OFF seconds, which a jump down a steep slope does too.
local GRAVITY, JUMP, TERMINAL, DROP, WALK_OFF, JUMP_PRESS = 19.29, 7.96, 60, 0.5, 0.15, 0.3
local air = {} -- t0, z0, v0: when the player left the ground, the ground's height there, the speed up
local jumpHeard, jumped = false, -100
local function hearJumps()
	if jumpHeard or not JumpOrAscendStart then return end
	hooksecurefunc("JumpOrAscendStart", function() jumped = GetTime() end)
	jumpHeard = true
end
local function inAir()
	local falling = IsFalling()
	return falling ~= nil and plain(falling) and falling
end

local function takeOff(now, z)
	air.t0, air.z0 = now, z
	air.v0 = (not jumpHeard or now - jumped <= JUMP_PRESS) and JUMP or 0
end

-- The takeoff is noted every frame, drawn or not: a jump begun while nothing is drawn (the anchor off screen) would
-- else be taken for one begun mid-air, its rise starting late and the dots high over the ground on landing.
local function noteTakeoff(now)
	if not inAir() then
		air.t0 = nil
		return
	end
	local z = K.GroundTrack.Z()
	if not air.t0 and z then takeOff(now, z) end
end

local function feetOverGround(pz, now)
	if not inAir() then
		air.t0 = nil
		return 0
	end
	if not air.t0 then takeOff(now, pz) end
	local t = now - air.t0
	if not jumpHeard and t <= WALK_OFF and air.z0 - pz > DROP then air.v0 = 0 end
	-- the speed down stops growing at TERMINAL
	local tTerminal = (air.v0 + TERMINAL) / GRAVITY
	local rise = t <= tTerminal and air.v0 * t - 0.5 * GRAVITY * t * t
		or air.v0 * tTerminal - 0.5 * GRAVITY * tTerminal * tTerminal - TERMINAL * (t - tTerminal)
	return max(0, air.z0 + rise - pz)
end

-- The game gives the player's place in tenths of a yard while the camera follows it smoothly: a step of a tenth moves
-- a ring 30 yards off by about two pixels. The place drawn from goes on at the speed and the way of the last WAY_SPAN
-- seconds, held within HALF_STEP of the place the game gives (a jump of more than a yard: taken as it is).
local HALF_STEP, WAY_SPAN = 0.05, 0.3
local placed = { n = 0 }
local function smoothPlace(px, py, now)
	local P = placed
	if not P.t or now - P.t > WAY_SPAN or abs(px - P.x) > 1 or abs(py - P.y) > 1 then
		P.x, P.y, P.t, P.n = px, py, now, 0
	end
	P.n = P.n + 1
	P[P.n] = P[P.n] or {}
	P[P.n][1], P[P.n][2], P[P.n][3] = now, px, py
	local first = 1
	while first < P.n and now - P[first][1] > WAY_SPAN do first = first + 1 end
	if first > 1 then
		for i = first, P.n do P[i - first + 1][1], P[i - first + 1][2], P[i - first + 1][3] = P[i][1], P[i][2], P[i][3] end
		P.n = P.n - first + 1
	end
	local span = now - P[1][1]
	local vx, vy = 0, 0
	if span > 0.1 then vx, vy = (px - P[1][2]) / span, (py - P[1][3]) / span end
	local dt = now - P.t
	local x = min(px + HALF_STEP, max(px - HALF_STEP, P.x + vx * dt))
	local y = min(py + HALF_STEP, max(py - HALF_STEP, P.y + vy * dt))
	P.x, P.y, P.t = x, y, now
	return x, y
end

-- A way to one place, K.WayTo's, farther than WAY.near yards and within K.PATH_RANGE (K.GroundPath searches it): a
-- line in the target's colour from the player's spot on it to the place, from points at whole multiples of WAY.step yards
-- counted from the way's start, so it lies still on the ground while the player walks along (the part behind the
-- player is left out); it breaks where the ground is not known exactly. A way is looked for anew when the player
-- strays WAY.leave yards from it, and the old one stays until the new one is found, up to WAY.lost yards off.
-- line: yards wide, pixels at least and at most
local WAY = { near = 15, leave = 12, lost = 40, step = 2, maxLines = 400, samples = {}, keep = {},
	lineWidth = 0.3, lineMin = 2, lineMax = 6, lines = {}, colors = {} }
linesUsed = 0
function WAY.lineAt(i)
	local l = WAY.lines[i]
	if not l then
		l = layer:CreateLine(nil, "BACKGROUND", nil, 1)
		WAY.lines[i] = l
	end
	local color = WAY.color
	if WAY.colors[i] ~= color then
		l:SetColorTexture(color[1], color[2], color[3], 0.85)
		WAY.colors[i] = color
	end
	return l
end

-- One line piece from (x1, y1) to (x2, y2) on the screen, `width` pixels wide; false when the pool is used up.
function WAY.piece(x1, y1, x2, y2, width)
	if linesUsed >= WAY.maxLines or not layer.CreateLine then return false end
	linesUsed = linesUsed + 1
	local l = WAY.lineAt(linesUsed)
	l:SetThickness(width)
	l:SetStartPoint("BOTTOMLEFT", UIParent, x1, y1)
	l:SetEndPoint("BOTTOMLEFT", UIParent, x2, y2)
	l:Show()
	return true
end

-- A way's points every WAY.step yards from its start, worked out once per way: { along, x, y, z (the drawable ground,
-- or false where it is not known exactly) }.
local function waySamples(instance, points)
	local cached = WAY.samples[points]
	if cached then return cached end
	local G = K.Ground
	local corners = { 0 }
	for i = 1, #points - 1 do
		corners[i + 1] = corners[i] + sqrt((points[i + 1][1] - points[i][1]) ^ 2 + (points[i + 1][2] - points[i][2]) ^ 2)
	end
	local total = corners[#corners]
	local function pointAt(along)
		along = max(0, min(total, along))
		for i = 1, #points - 1 do
			if along <= corners[i + 1] or i == #points - 1 then
				local L = corners[i + 1] - corners[i]
				local t = L > 0 and (along - corners[i]) / L or 0
				return points[i][1] + (points[i + 1][1] - points[i][1]) * t, points[i][2] + (points[i + 1][2] - points[i][2]) * t,
					points[i][3] + (points[i + 1][3] - points[i][3]) * t
			end
		end
	end
	local list, z = {}, points[1][3]
	for m = 0, total, WAY.step do
		local x, y, lz = pointAt(m)
		-- the height on the layer the way is on, a step on from the last
		local gz = G.GroundZ(instance, x, y, z, WAY.step) or G.GroundZ(instance, x, y, lz, WAY.step)
		if gz then z = gz end
		local dz = gz and G.DrawZ(instance, x, y, gz)
		list[#list + 1] = { m, x, y, dz and abs(dz - gz) <= DRAW_NEAR and dz or false }
	end
	WAY.samples[points] = list
	return list
end

-- One way on the screen: the line from the player's spot on it on.
local function drawWay(samples, playerAlong, px, py)
	local lastX, lastY
	for _, sample in ipairs(samples) do
		local m, x, y, dz = sample[1], sample[2], sample[3], sample[4]
		if m >= playerAlong then
			local sx, sy, cf
			if dz then sx, sy, cf = project(-x, y, dz + 0.05) end
			if sx and sqrt((x - px) ^ 2 + (y - py) ^ 2) > 2 then
				local width = min(WAY.lineMax, max(WAY.lineMin, WAY.lineWidth * focal / cf))
				if lastX and not WAY.piece(lastX, lastY, sx, sy, width) then return end
				lastX, lastY = sx, sy
			else
				lastX, lastY = nil, nil
			end
		end
	end
end

drawPath = function(instance, px, py, pz)
	local Path, G = K.GroundPath, K.Ground
	local keep = WAY.keep
	wipe(keep)
	local east, north, key, color = K.WayTo()
	WAY.color = color
	local tx, ty = east and -east, north
	local d = tx and sqrt((tx - px) ^ 2 + (ty - py) ^ 2)
	if d and d >= WAY.near and d <= K.PATH_RANGE then
		keep[key] = true
		local z = ringZ[key]
		local tz = z and z.z or G.GroundZ(instance, tx, ty, pz, d) or pz
		local points = Path.Points(key)
		local away, leg, share = math.huge, 1, 0
		if points then away, leg, share = Path.Nearest(points, px, py) end
		Path.Want(instance, key, px, py, pz, tx, ty, tz, away > WAY.leave)
		if points and away <= WAY.lost then
			local along = 0
			for i = 1, leg - 1 do
				along = along + sqrt((points[i + 1][1] - points[i][1]) ^ 2 + (points[i + 1][2] - points[i][2]) ^ 2)
			end
			along = along + share * sqrt((points[leg + 1][1] - points[leg][1]) ^ 2 + (points[leg + 1][2] - points[leg][2]) ^ 2)
			drawWay(waySamples(instance, points), along, px, py)
		end
	end
	Path.Keep(keep)
	-- (the samples of ways no longer known go with them)
	for points in pairs(WAY.samples) do
		local known = false
		for key in pairs(keep) do known = known or Path.Points(key) == points end
		if not known then WAY.samples[points] = nil end
	end
end

-- The camera drawn with: the one solved this frame, steadied. The solve jitters by a pixel or two from frame to frame
-- (the game's screen place and the player's position are rounded), and jumps by a few when the game switches to
-- another spot (each spot's small error is its own). Against the camera drawn a frame before, turned on as far as the
-- character turned (the camera turns with it while the player steers), a small difference is followed within
-- VIEW_SMOOTH seconds, the quicker the faster it moves (VIEW_FAST pixels a second halve it: a turn of the camera goes
-- through at once); after a switch of spot, the jump is spread over VIEW_SWITCH seconds unless it moves faster.
local VIEW_SMOOTH, VIEW_FAST, VIEW_SWITCH, VIEW_FORGET = 0.08, 800, 0.15, 0.5
local view = {}
steady = function(yaw, pitch, facing, now, spot)
	local v = view
	if not v.t or now - v.t > VIEW_FORGET then
		v.yaw, v.pitch, v.facing, v.t, v.spot, v.switched = yaw, pitch, facing, now, spot, -100
		return yaw, pitch
	end
	if spot ~= v.spot then v.spot, v.switched = spot, now end
	local ahead = v.yaw + wrap(facing - v.facing)
	local dy, dp = wrap(yaw - ahead), pitch - v.pitch
	local dt = max(now - v.t, 1e-3)
	local speed = sqrt(dy * dy + dp * dp) * focal / dt
	local tau = now - v.switched < VIEW_SWITCH and VIEW_SWITCH or VIEW_SMOOTH
	local k = 1 - math.exp(-dt * (1 + speed / VIEW_FAST) / tau)
	v.yaw, v.pitch, v.facing, v.t = wrap(ahead + dy * k), v.pitch + dp * k, facing, now
	return v.yaw, v.pitch
end

local function draw()
	noteTakeoff(GetTime())
	local db, p = DB, K.GroundRoute.path
	local rings = K.RingsOn()
	if not (K.LoopOn() or rings or K.PathOn()) then return no(OFF) end
	if not p or not p.seg then return no(NO_ROUTE) end
	if not K.GroundMarker.IsActive() then return no("the game's waypoint is not ours") end
	local nav = C_Navigation.GetFrame()
	local valid, clamped = C_Navigation.HasValidScreenPosition(), C_Navigation.WasClampedToScreen()
	if not nav or not plain(valid) or not plain(clamped) then return no("the game hides the waypoint's place (combat)") end
	local now = GetTime()
	local moving = now - (K.GroundMarker.moved or -100) < MOVE_GRACE and cam.yaw and cam.t and now - cam.t <= MOVE_GRACE
		and (cam.rate or 0) < GRACE_TURN
	local navLost = not valid or clamped
	if navLost and not moving and not canBridge(now) then return no("the anchor ahead on the route is off screen") end
	local px, py, instance = K.GroundRoute.Position()
	if not px then return no("no position") end
	px, py = smoothPlace(px, py, now)
	-- (in combat the restricted client may hide these: no dots then)
	local gd = C_Navigation.GetDistance and C_Navigation.GetDistance()
	local zoom, facing, mounted = GetCameraZoom(), GetPlayerFacing(), IsMounted()
	if (gd ~= nil and not plain(gd)) or (zoom ~= nil and not plain(zoom)) or (facing ~= nil and not plain(facing)) or (mounted ~= nil and not plain(mounted)) then
		return no("the game hides the camera (combat)")
	end
	-- the ground under the player: only a floor that is sure; with no ground data, nothing
	local ground = K.Ground.HasGround(instance)
	if not ground or not K.GroundTrack.Sure() then
		cam.yaw = nil
		return no(ground and FLOOR or NO_DATA)
	end

	local ui = UIParent:GetEffectiveScale()
	local wf = WorldFrame:GetEffectiveScale()
	local wcx, wcy = WorldFrame:GetCenter()
	local W, H = WorldFrame:GetWidth() * wf / ui, WorldFrame:GetHeight() * wf / ui
	scx, scy = wcx * wf / ui, wcy * wf / ui
	local nx, ny = nav:GetCenter()
	if not navLost and (not plain(nx) or not plain(ny)) then return no("the game hides the waypoint's place (combat)") end
	local ns_ = nav:GetEffectiveScale() / ui
	local ox, oy = (nx or 0) * ns_, (ny or 0) * ns_
	focal = focalFor(W, H)

	local pz = Dots.PlayerZ(instance, px, py)
	if not pz then
		cam.yaw = nil
		return no(UNKNOWN)
	end
	local lift = feetOverGround(pz, GetTime())
	-- Where the game shows the marker: just after it moves on, the game may still show (and measure) it at the
	-- last corner for a frame, so of the spot it was put on and the one before, the one at the game's distance.
	-- The game draws a user waypoint at the player's own height, whatever height it was given, so the marker sits pz + 0 while the camera pivots at pz + focus height.
	local m, md, spot
	-- a far flight point the game navigates to: where it is, in 3D, once the game's distance is the one to it (the
	-- frame after a switch it may still measure the one before)
	local far = K.GroundMarker.far
	if far and not navLost then
		local h = sqrt((far.x - px) ^ 2 + (far.y - py) ^ 2)
		local d3 = sqrt(h * h + (far.z - pz - lift) ^ 2)
		if gd and abs(gd - d3) <= max(3, 0.01 * d3) then
			m, md, spot = { -far.x, far.y, far.z }, h, far
			Dots.farFits = now
		end
	end
	for _, at in ipairs((navLost or far) and {} or { K.GroundMarker.at, K.GroundMarker.before }) do
		local d2 = sqrt((at[1] - px) ^ 2 + (at[2] - py) ^ 2)
		if not gd or abs(gd - d2) <= max(1.5, 0.05 * d2) then
			m, md, spot = { -at[1], at[2], pz + lift }, d2, at
			break
		end
	end
	if m and md < 6 then return no("the anchor is too near") end -- marker too close to solve against
	-- just moved, and both spots are at the game's distance: no telling which one the game shows this frame (the last
	-- camera for a moment)
	local was, moved = K.GroundMarker.before, K.GroundMarker.moved
	if m and gd and spot == K.GroundMarker.at and was and moved ~= switchSeen and now - (moved or -100) < MOVED_WAIT then
		local d2 = sqrt((was[1] - px) ^ 2 + (was[2] - py) ^ 2)
		if abs(gd - d2) <= max(1.5, 0.05 * d2) then
			-- the game shows the new spot from the frame its screen place jumps by about the two spots' distance apart
			-- on the screen; until then it still shows the one before
			local apart
			if cam.yaw and cam.t and now - cam.t <= KEEP_CAMERA then
				setCamera(cam.yaw, cam.pitch, cam.Fx, cam.Fy, cam.Fz, cam.d)
				local ax, ay = project(m[1], m[2], m[3])
				local bx, by = project(-was[1], was[2], m[3])
				apart = ax and bx and sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
			end
			local jump = navBefore.x and now - navBefore.t <= NAV_FRESH and sqrt((ox - navBefore.x) ^ 2 + (oy - navBefore.y) ^ 2)
			if not apart then
				m = nil
			elseif jump and jump >= SWITCH_SHARE * apart then
				switchSeen = moved
			else
				m, spot = { -was[1], was[2], m[3] }, was
			end
		end
	end
	navBefore.x, navBefore.y, navBefore.t = ox, oy, now
	local F = { -px, py, pz + lift + db.focusHeight }
	local d = zoom or 0
	facing = facing or 0
	-- the camera pulled in by the ground behind stays so from frame to frame: the solve starts from the last distance
	if cam.d and cam.t and now - cam.t <= KEEP_CAMERA then d = min(d, cam.d) end

	-- no spot at the game's distance (it has not caught up yet): the last camera for a moment
	local yaw, pitch
	if m then
		yaw, pitch = solveCamera(facing, F, d, ox, oy, m, pz)
		-- pulled in by the ground: solve again from there with the nearer camera, until it settles
		for _ = 1, 3 do
			local cd = yaw and cameraDistance(instance, F, yaw, pitch, zoom or 0, pz)
			if not cd or abs(cd - d) < 0.25 then break end
			d = cd
			local y2, p2 = solve2(yaw, pitch, function(a, b) setCamera(a, b, F[1], F[2], F[3], d) end, ox, oy, m[1], m[2], m[3])
			if not y2 then break end
			yaw, pitch = wrap(y2), p2
		end
	end
	if yaw then
		-- the self-check: the game's waypoint has just moved to another spot; this camera must put the spot before
		-- where the game drew it then
		local last = cam.spot
		local steady = CHECK_STEADY * H
		if last and spot ~= last and not spot.id and not last.id then
			-- moved: how far apart the two cameras put the spot before; judged a frame on, when the camera is seen
			-- to have held still after the move as well as before it
			cam.look = nil
			if cam.t and now - cam.t <= CHECK_GAP and cam.stepT == cam.t and cam.step <= steady
					and abs(wrap(facing - cam.facing)) * focal <= steady -- (the camera turns with the character)
					and sqrt((last[1] - px) ^ 2 + (last[2] - py) ^ 2) >= 6
					and abs(F[1] - cam.Fx) + abs(F[2] - cam.Fy) < 5 and abs(d - cam.d) < 0.5 then -- (no teleport, no zooming)
				setCamera(yaw, pitch, cam.Fx, cam.Fy, cam.Fz, cam.d) -- from where the player stood then
				local sx, sy = project(-last[1], last[2], cam.mz)
				if sx then
					cam.look = sqrt((sx - cam.ox) ^ 2 + (sy - cam.oy) ^ 2)
				end
			end
		elseif cam.yaw and cam.t and now > cam.t then
			-- the same spot as a frame ago: how far the camera turned between the two, in pixels
			cam.step, cam.stepT = (abs(wrap(yaw - cam.yaw)) + abs(pitch - cam.pitch)) * focal, now
			if cam.look then
				if now - cam.t <= CHECK_GAP and cam.step <= steady then checked(cam.look, H) end
				cam.look = nil
			end
		end
		-- how fast the camera turns, radians a second (MOVE_GRACE holds a still camera only)
		if cam.yaw and cam.t and now > cam.t then
			cam.rate = (abs(wrap(yaw - cam.yaw)) + abs(pitch - cam.pitch)) / (now - cam.t)
		end
		cam.yaw, cam.pitch, cam.t, cam.d, cam.spot, cam.ox, cam.oy, cam.facing = yaw, pitch, now, d, spot, ox, oy, facing
		cam.Fx, cam.Fy, cam.Fz, cam.mz = F[1], F[2], F[3], pz + lift
	elseif canBridge(now) then
		yaw, pitch, d = wrap(cam.yaw + wrap(facing - cam.facing)), cam.pitch, cam.d or d
	elseif cam.yaw and cam.t and now - cam.t <= (moving and MOVE_GRACE or KEEP_CAMERA) then
		yaw, pitch, d = cam.yaw, cam.pitch, cam.d or d
	else
		cam.yaw = nil
		return no(m and "the camera does not fit the waypoint" or "the game's waypoint is not where the anchor was put")
	end
	yaw, pitch = steady(yaw, pitch, facing, now, spot)
	if cameraDoubt(instance, F, yaw, pitch, d, pz) then return no(CEILING) end
	-- (a far flight point leaves no doubt about the way the camera looks: the check is for the anchor's camera)
	if check.off and not (spot and spot.id) then return no("the camera does not fit what the game shows (looking again every second)") end
	Dots.why = nil
	setCamera(yaw, pitch, F[1], F[2], F[3], d)

	local n = 0
	local range, size = db.dotRange, db.dotSize
	local function show(x, y, z, along, hidden)
		if n >= MAX_DOTS then return false end
		if hidden then return end -- no dot in the air where the ground is not known
		local sx, sy, cf, dirz = project(-x, y, z + 0.05)
		if not sx then return end
		n = n + 1
		local t = dot(n)
		local s = min(40, max(3, size * focal / cf))
		t:SetSize(s, s * min(1, max(0.15, -dirz)))
		t:ClearAllPoints()
		t:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx, sy)
		-- (none under the player's feet)
		local fadeIn = max(0, min(1, (sqrt((x - px) ^ 2 + (y - py) ^ 2) - 2) / 6))
		local fadeOut = min(1, (range - along) / (range * 0.35))
		t:SetAlpha(0.85 * fadeIn * fadeOut)
		t:Show()
	end
	if p.route then Dots.Ground(instance, px, py, show) end
	noteTurn(yaw, pitch)
	if rings then drawRings(instance, px, py, pz) end
	if K.behind then findSpot(instance, px, py, pz) end
	drawPath(instance, px, py, pz) -- (K.WayTo chooses the place led to, also where no way is drawn)
	if n == 0 and ringsUsed == 0 then Dots.why = NONE_AHEAD end
	return n
end

-- An error in the drawing must not show every frame: nothing is drawn for ERROR_WAIT seconds, then it is tried
-- again; after ERROR_MAX errors it stays off until /reload. Each is told once (K.Error).
local ERROR_WAIT, ERROR_MAX = 5, 5
local offUntil = -100
Dots.errors = 0

local function hideFrom(list, first)
	for i = first, #list do list[i]:Hide() end
end

local function onUpdate()
	local ok, res = false, nil
	ringsUsed, linesUsed = 0, 0
	if Dots.errors < ERROR_MAX and GetTime() >= offUntil then
		ok, res = pcall(draw)
		if not ok then
			Dots.errors = Dots.errors + 1
			offUntil = GetTime() + ERROR_WAIT
			K.Error(res)
			res = nil
			ringsUsed, linesUsed = 0, 0
		end
	end
	Dots.shown, Dots.rings = res or 0, ringsUsed
	hideFrom(rings, ringsUsed + 1)
	hideFrom(halos, ringsUsed + 1)
	hideFrom(beams, ringsUsed + 1)
	hideFrom(labels, ringsUsed + 1)
	hideFrom(WAY.lines, linesUsed + 1)
	hideFrom(pool, (res or 0) + 1)
end

-- Nothing is built before there is something to draw (GroundRoute starts and stops it).
function Dots.Start()
	if not layer then
		layer = CreateFrame("Frame", nil, UIParent)
		layer:SetAllPoints(UIParent)
		layer:SetFrameStrata("BACKGROUND")
		hearJumps()
	end
	layer:SetScript("OnUpdate", onUpdate)
	layer:Show()
end

function Dots.Stop()
	if not layer then return end
	layer:SetScript("OnUpdate", nil)
	layer:Hide()
	cam.yaw = nil
	Dots.shown, Dots.rings = 0, 0
end

-- The pictures of the loop's dots on the screen now.
function Dots.Shown()
	local out = {}
	for i = 1, Dots.shown or 0 do out[i] = pool[i] end
	return out
end

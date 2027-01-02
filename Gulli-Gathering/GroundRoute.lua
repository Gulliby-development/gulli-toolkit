local _, ns = ...
local K = ns.Kit

-- What is drawn on the ground, and when: the loop followed, the rings round the places near the player and the way to
-- the nearest of them. Taken from NodeRadar 3.25.1 (its GroundRoute.lua), Copyright (C) 2026 ThPi, GPL-3.0-or-later,
-- with Guidelime Pathfinder's ground dots (GroundDots), marker (GroundMarker) and floor tracking (GroundTrack);
-- changed by us: our loops have no heights of their own (loopZ), and it runs only while something is to be drawn.
-- They take the way ahead of the player as Pathfinder's paths: corners x, y (world coordinates: x west, y north),
-- their ground heights z, n corners, the leg the player is on (seg, from corner seg to seg + 1, segT along it) and the
-- next corner k. That is the loop ahead while one is followed in its zone and drawn, else, for the rings alone, a
-- straight way the player faces along (Path.route tells them apart). The tick runs every TICK seconds.
local GroundRoute = {}
K.GroundRoute = GroundRoute

local sqrt, min, max, abs, floor = math.sqrt, math.min, math.max, math.abs, math.floor

-- seconds between ticks (GroundTrack's falls count on it)
local TICK = 0.1
-- yards of route ahead in the path: the dots' 60, the marker's anchors to 90, and the way onto the route
local AHEAD = 200
-- yards from a corner within which the next one is the one headed for (Pathfinder's Nav.Follow)
local ADVANCE = 7

GroundRoute.at = {}  -- the player: x, y, instance (HereBeDragons)
GroundRoute.path = nil

local function plain(v) return not K.IsSecret(v) and v ~= nil end

local function dist(ax, ay, bx, by)
	return sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
end

-- The player's position (x west, y north, instance); nil, nil, nil, true while the client hides it (in combat).
function GroundRoute.Position()
	local north, west, _, instance = UnitPosition("player")
	if north ~= nil and not plain(north) then return nil, nil, nil, true end
	if type(north) ~= "number" or not plain(west) or not plain(instance) then return end
	return west, north, instance
end

-- The route as a path ----------------------------------------------------------------------------------------------

local path = { x = {}, y = {}, z = {}, graph = true }

-- the loop's segment holding `along` (yards from its first point): its index
local function segmentAt(route, along)
	local cum, lo, hi = route.along, 1, #route.path
	while lo < hi do
		local mid = floor((lo + hi + 1) / 2)
		if cum[mid] <= along then lo = mid else hi = mid - 1 end
	end
	return lo
end

-- The way round the loop the player faces along at the loop's segment s: 1 or -1, kept until the facing is clearly
-- the other way (TURN_AROUND past square to the loop), so the anchor does not swap sides; the way the player goes
-- where the facing cannot be told. (Not the solved camera's yaw: a wrong solve would put the anchor behind, and the
-- next solve from there be wrong too.)
local TURN_AROUND = 0.2
local facingWay
local function lookingWay(active, s)
	local facing = GetPlayerFacing()
	if not plain(facing) then return facingWay or active.direction or 1 end
	local points = active.route.path
	local a, b = points[s], points[s % #points + 1]
	local dx, dy = b[1] - a[1], b[2] - a[2]
	local length = sqrt(dx * dx + dy * dy)
	if length == 0 then return facingWay or active.direction or 1 end
	-- facing 0 is north, turning anticlockwise
	local along = (dx * -math.sin(facing) + dy * math.cos(facing)) / length
	if not facingWay or along * facingWay < -TURN_AROUND then facingWay = along >= 0 and 1 or -1 end
	return facingWay
end

-- The route ahead of the player at (px, py), from the leg they are on, the way the camera looks along the loop: the
-- marker's anchors have to be on screen.
local function build(active, px, py)
	local route = active.route
	local points, n = route.path, #route.path
	local along = active.along % route.loop
	local s = segmentAt(route, along)
	local dir = lookingWay(active, s)
	local length = route.along[s + 1] - route.along[s]
	local t = length > 0 and (along - route.along[s]) / length or 0
	local x, y, z = path.x, path.y, path.z
	local heights = K.Ground.LoopHeights(route)
	local count, index, total = 0, dir > 0 and s or s % n + 1, 0
	repeat
		local point = points[index]
		count = count + 1
		x[count], y[count], z[count] = -point[1], point[2], heights[index]
		if count > 1 then total = total + dist(x[count - 1], y[count - 1], x[count], y[count]) end
		index = (index - 1 + dir) % n + 1
	until (count > 2 and total >= AHEAD) or count > n
	for k = path.n or 0, count + 1, -1 do x[k], y[k], z[k] = nil, nil, nil end
	path.n, path.seg, path.segT = count, 1, dir > 0 and t or 1 - t
	path.k = 2
	if count > 2 and dist(px, py, x[2], y[2]) < ADVANCE then path.k = 3 end
	path.id = route.zone .. ":" .. route.which .. ":" .. route.number .. ":" .. dir
	path.route = true
	return path
end

-- For the rings alone: a straight way AHEAD yards long from the player at (px, py) the way they face, for the
-- marker's anchor (the camera mostly looks the way the player faces; where it does not, the marker finds a spot the
-- camera shows).
local function straight(px, py)
	local facing = GetPlayerFacing()
	if not plain(facing) then return GroundRoute.path end
	local x, y, z = path.x, path.y, path.z
	for k = path.n or 0, 1, -1 do x[k], y[k], z[k] = nil, nil, nil end
	x[1], y[1] = px, py
	x[2], y[2] = px + AHEAD * math.sin(facing), py + AHEAD * math.cos(facing)
	path.n, path.seg, path.segT, path.k, path.id, path.route = 2, 1, 0, 2, "ahead", false
	return path
end

-- yards over no known ground, or over ground too steep to walk, after which a dot's height is a guess (as
-- Pathfinder's Track.SampleGround); yards from a corner's layer the walked height may be before it goes back on it
local UNSURE_HOLE, UNSURE_STEEP, CORNER_SNAP = 2, 3, 3
-- yards beside the loop within which the player's floor is the loop's; a height over every ground there is
local NEAR_LOOP, TOP = 25, 5000

-- The ground at a loop's corners where there is only one floor, false where there are several (a bridge, a cave under
-- the hill) or none: read once per loop, as far as it is asked for.
local loopHeights = setmetatable({}, { __mode = "k" })
function K.Ground.LoopHeights(route)
	local points = route.path
	local known = loopHeights[points]
	if known then return known end
	known = setmetatable({}, { __index = function(t, i)
		local p = points[i]
		if not p then return nil end
		local layers = K.Ground.Layers(route.continent, -p[1], p[2])
		local z = layers and #layers == 1 and layers[1] or false
		rawset(t, i, z)
		return z
	end })
	loopHeights[points] = known
	return known
end

-- Calls fn(x, y, z, along, unsure) at every whole multiple of `spacing` yards along the followed loop, both ways from
-- the player's spot on it up to `range` yards each way: z the ground walked on the walk grid along the loop (Ground.Walk: up stairs, along a
-- bridge and not the river under it) from the ground at that spot, back on each corner's own layer at the corner;
-- along the yards from the spot; unsure where the walk has gone UNSURE_HOLE yards over no known ground or
-- UNSURE_STEEP over ground too steep to walk. fn returning false ends that way.
function GroundRoute.SampleLoop(instance, spacing, range, fn)
	local active = K.Farm:Active()
	local route = active and active.route
	if not (route and active.along) then return end
	local G, points, n = K.Ground, route.path, #route.path
	local along = active.along % route.loop
	local s = segmentAt(route, along)
	local length = route.along[s + 1] - route.along[s]
	local t = length > 0 and (along - route.along[s]) / length or 0
	local a, b = points[s], points[s % n + 1]
	local x0, y0 = -(a[1] + (b[1] - a[1]) * t), a[2] + (b[2] - a[2]) * t
	-- the floor the player stands on, near the loop; else the loop's own floor there
	local heights = G.LoopHeights(route)
	local feet = (active.off or 0) <= NEAR_LOOP and K.GroundTrack.Z() or nil
	local ref = feet or heights[s] or heights[s % n + 1]
	local z0, guess
	if ref then
		z0, guess = G.GroundZ(instance, x0, y0, ref, feet and (active.off or 0) or 0)
		z0 = z0 or guess
	end
	z0 = z0 or G.GroundZ(instance, x0, y0, TOP, 0, true)
	if not z0 then return end
	-- the dots stand at whole multiples of `spacing` along the loop, so they stay where they are as the player moves
	local phase = along % spacing
	for _, dir in ipairs({ 1, -1 }) do
		local ax, ay, z, walked, nextS = x0, y0, z0, 0, dir > 0 and spacing - phase or phase
		local index, done, hole, steep = dir > 0 and s % n + 1 or s, false, 0, 0
		for _ = 1, n do
			local corner = points[index]
			local bx, by = -corner[1], corner[2]
			local L = dist(ax, ay, bx, by)
			local prevD, prevZ = 0, z
			z = G.Walk(instance, ax, ay, z, bx, by, function(_, _, wz, d, overHole, onSteep)
				hole = overHole and hole + d - prevD or 0
				steep = onSteep and steep + d - prevD or 0
				while nextS <= walked + d + 1e-6 do
					if nextS > range then done = true return false end
					local u = (nextS - walked - prevD) / max(d - prevD, 1e-6)
					local f = (nextS - walked) / max(L, 1e-6)
					if fn(ax + (bx - ax) * f, ay + (by - ay) * f, prevZ + (wz - prevZ) * u, nextS,
							hole > UNSURE_HOLE or steep > UNSURE_STEEP) == false then
						done = true
						return false
					end
					nextS = nextS + spacing
				end
				prevD, prevZ = d, wz
			end, true)
			walked = walked + L
			if done or walked >= range then break end
			local own = heights[index]
			local cz = G.GroundZ(instance, bx, by, own or z, 0)
			if cz and (abs(cz - z) <= CORNER_SNAP or hole > 0) then z = cz end
			hole = 0
			ax, ay = bx, by
			index = (index - 1 + dir) % n + 1
		end
	end
end

-- The followed route's ground height at its point nearest (x, y), within `reach` yards; nil farther off.
function K.Ground.RouteZ(x, y, reach)
	local active = K.Farm:Active()
	local points = active and active.route.path
	if not points then return end
	local best, bestAt, bestU = reach, nil, 0
	for i = 1, #points do
		local a, b = points[i], points[i % #points + 1]
		local ax, ay, bx, by = -a[1], a[2], -b[1], b[2]
		local dx, dy = bx - ax, by - ay
		local l2 = dx * dx + dy * dy
		local u = l2 > 0 and max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / l2)) or 0
		local d = dist(x, y, ax + dx * u, ay + dy * u)
		if d <= best then best, bestAt, bestU = d, i, u end
	end
	if not bestAt then return nil end
	local heights = K.Ground.LoopHeights(active.route)
	local za, zb = heights[bestAt], heights[bestAt % #points + 1]
	if za and zb then return za + (zb - za) * bestU end
	return za or zb or nil
end

local running

-- The tick -----------------------------------------------------------------------------------------------------------

-- While a loop is followed and something is drawn, the game's waypoint is ours for the camera: the loop's own pin
-- stands back.
function ns.GroundHolds()
	return running == true and GroundRoute.path ~= nil and GroundRoute.path.route == true and ns.Following()
end

-- yards from the loop within which it is drawn, and those it is drawn on to once it is: farther off, the loop's own pin
-- on the world map and in the game's marker leads there
local DRAW_LOOP, KEEP_LOOP = 150, 200

local followed
local function step()
	local active = K.LoopOn() and K.Farm:Active() or nil
	local px, py, instance, hidden = GroundRoute.Position()
	if hidden then return end -- (in combat everything holds still until the position is back)
	local at = GroundRoute.at
	at.x, at.y, at.instance = px, py, instance
	local scanning = px ~= nil and K.IsScanning()
	local route = active and active.route
	local wasOn = followed ~= nil and followed ~= "rings"
	local onRoute = scanning and route and active.along and instance == route.continent
		and (active.off or 0) <= (wasOn and KEEP_LOOP or DRAW_LOOP)
	if scanning and (K.RingsOn() or K.PathOn()) then K.ReadNear(GetTime()) else K.nearCount = 0 K.NearStale() end
	local rings = not onRoute and (K.nearCount > 0 or K.behind ~= nil)
	local key = scanning and (onRoute and active.zone .. ":" .. active.which .. ":" .. active.loop or "rings") or nil
	if key ~= followed then
		followed = key
		if wasOn then -- the loop is drawn no more: its own pin is back, or what the player had
			GroundRoute.path = nil
			K.GroundMarker.Release()
			if ns.Following() then ns.LoopPin() end
		end
		K.GroundMarker.ResetOverride()
	end
	if not ((onRoute or rings) and K.Ground.Preload(instance)) then
		GroundRoute.path = nil
		K.GroundMarker.Update(nil)
		return
	end
	K.GroundTrack.Update(px, py, instance)
	GroundRoute.path = onRoute and build(active, px, py) or straight(px, py)
	K.GroundMarker.Update(GroundRoute.path)
end

local function tick()
	local held = ns.GroundHolds()
	step()
	-- a cave, or another continent: the loop's pin leads there
	if held and not ns.GroundHolds() and ns.Following() then ns.LoopPin() end
end

local ticker
local since = 0

-- Is something to be drawn on the ground at all: a switch is on, the character gathers (or follows a loop) and the
-- ground of this continent is installed.
local function wanted()
	if ns.paused or not ns.db or not ns.entered then return false end
	local loop = K.LoopOn() and ns.Following()
	if not (loop or (K.RingsOn() or K.PathOn()) and ns.Looks()) then return false end
	local _, _, instance, hidden = GroundRoute.Position()
	if hidden then return running == true end -- (a fight hides the place: as it was, asked again after it)
	local state = instance and K.Ground.State(instance)
	return state == "ready" or state == "there"
end

-- Starts or stops the drawing. Asked after a loading screen, a setting, a loop that starts or ends and a pause; nothing
-- of it exists before the first start, and nothing of it runs after a stop.
function ns.GroundApply()
	K.NearStale()
	local on = wanted()
	if on and not ticker then
		ticker = CreateFrame("Frame")
		ticker:Hide()
		ticker:SetScript("OnUpdate", function(_, elapsed)
			since = since + elapsed
			if since < TICK then return end
			since = 0
			local ok, err = pcall(tick)
			if not ok then K.Error(err) end
		end)
		ticker:SetScript("OnEvent", function() K.GroundMarker.OnWaypointUpdated() end)
	end
	if on == (running or false) then return end
	running = on
	if on then
		ticker:RegisterEvent("USER_WAYPOINT_UPDATED")
		since = TICK
		ticker:Show()
		K.GroundDots.Start()
	else
		ticker:UnregisterAllEvents()
		ticker:Hide()
		GroundRoute.path, followed = nil, nil
		K.GroundMarker.Release()
		K.GroundDots.Stop()
		if ns.Following() then ns.LoopPin() end
	end
end

-- The ground is read during the loading screen when it will be drawn, so the game never stops for it later.
function ns.GroundEnter()
	K.GroundTrack.Reset()
	ns.GroundLeftover()
	if ns.paused or not ns.db then return end
	local loop = K.LoopOn() and ns.cdb and ns.cdb.loop
	if not (loop or (K.RingsOn() or K.PathOn()) and ns.Looks()) then return end
	local _, _, instance = GroundRoute.Position()
	if instance and K.Ground.State(instance) == "there" then K.Ground.Preload(instance) end
end

-- The game keeps a waypoint over a logout: ours go, the player's stays there.
function ns.GroundLeave()
	K.GroundTrack.Save()
	ns.DropPin()
	K.GroundMarker.Release(true)
end

-- A loop ended: what the player had before it comes back.
function ns.GroundDone()
	K.GroundMarker.Release(true)
	K.GroundMarker.ResetOverride()
end

-- For the settings: what of the player's the drawing waits for, "quest" or "pin"; nil when it does not wait.
function ns.GroundWaits()
	local why = running and K.GroundMarker.Why()
	if why == "quest" then return "quest" end
	return (why == "pin" or why == "flight") and not ns.Pinned() and "pin" or nil
end

-- For the settings: is the ground of the continent the player is on there (Ground.State); in a dungeon the first one's.
function ns.GroundState()
	local _, _, instance = GroundRoute.Position()
	local state = instance and K.Ground.State(instance)
	if not state or state == "none" then state = K.Ground.State(0) end
	return state
end

function ns.GroundRunning() return running == true end
K.Tick = tick

local _, ns = ...
local K = ns.Kit

-- Where the player's feet are. Taken from NodeRadar 3.25.1, Copyright (C) 2026 ThPi, GPL-3.0-or-later, after Guidelime
-- Pathfinder's Nav/Track.lua (Guidelime Pathfinder 0.8.0 by Jag, GPL-3.0-or-later); changed by us: no chat lines, and
-- the height at logout is saved by the module's own events (Track.Save). The game gives add-ons the player's x and y but no height, so the floor the player stands on is
-- inferred from the ground along the farm routes (K.Ground). Track keeps a belief over the floors they can be on
-- (a few candidate heights, each with a share of the belief) and weighs it by everything that tells floors apart:
--   the walk         each candidate is walked on its own layer of the walk grid as the player moves (Ground.Walk); one
--                    whose layer has no ground where the player goes loses its share by the yard
--   falls            the game says while the player is in the air (IsFalling): a candidate that drops off a ledge
--                    needs a fall of about that length; a long fall needs a candidate that dropped
--   indoors, water   the walk grid's layers are tagged (Ground.LayerTag) with what IsIndoors() and IsSwimming() say on
--                    them
--   known heights    where the player logged out (saved ground), the route's own height near it (Ground.Floors)
-- Track.Z() is the likeliest floor's height; Track.Sure() says whether it is known well enough to draw on (the dots
-- hold back until it is). K.GroundRoute's tick calls Track.Update.

local Track = {}
K.GroundTrack = Track

local function plain(v) return not K.IsSecret(v) and v ~= nil end

local sqrt, abs, max, min, exp, floor = math.sqrt, math.abs, math.max, math.min, math.exp, math.floor

local SURE = 0.9          -- the likeliest floor's share from which the floor counts as known
local GUESS, RIVAL = 0.8, 0.03 -- the most the likeliest floor gets from where the path nodes are alone while there
                               -- is another floor here at all, however unlikely, and the least each other floor
                               -- keeps: a guess is never sure, until the walk, the game's flags or a known height
                               -- tell the floors apart (a rarely walked floor is still walked)
local EVIDENCE = 0.3      -- see Track.Sure
local MAX_FLOORS = 6      -- candidates kept
local FORGET = 1e-4       -- share under which a candidate is dropped
local MERGE = 1.5         -- yards: candidates this close are one
local TELEPORT = 40       -- yards moved between two updates that are no walk
local LOST_RATE = 0.7     -- per yard walked where the candidate's layer has no ground (nor any under it)
local FLOAT_RATE = 0.35   -- per yard a candidate keeps its height over nothing (a jump across, something not in the grid)
local STEEP_RATE = 0.7    -- per yard climbed on ground too steep to walk
local OFF_GROUND = 3      -- yards without ground after which the floor is not sure, and looked for again
local LOOK_EVERY = 2      -- yards between such looks
local NEAR = 6            -- yards: looking again, floors count less by e for every NEAR yards off the lost height
local FALL_MIN = 2        -- yards: a candidate dropping more than this is a fall the game must have seen
local STAY = 0.25         -- share of a dropping candidate that stays up instead (a jump across the gap, a plank)
local FALL_WAIT, FALL_BEFORE = 0.6, 1 -- seconds after a drop by which the game must have said falling; before it
local GRAVITY, JUMP, TERMINAL_T = 19.29, 7.96, 3.1 -- yards/s2, a jump's speed up, seconds to the terminal 60 yd/s
local FALL_JUMP, FALL_MISS = 0.3, 0.05 -- a fall that fits a candidate only as a jump; not at all
local LONG_FALL = 1.0     -- seconds in the air that no jump on level ground lasts
local TICK = 0.1          -- seconds between updates (K.GroundRoute's tick): a fall is seen about that much shorter
local SENSE_EVERY = 3     -- yards between looks at the indoor and swimming flags
local SWIM_MISS, IN_MISS, OUT_MISS = 0.2, 0.15, 0.5 -- a floor whose tag is not what the game says
local DOUBT = 3           -- such looks in a row against the only floor before all floors are looked at again
                                              -- its car is); a floor that near a landing's height is that end
local GAP = 10            -- yards moved between two updates (the position was hidden for a while) that are no walk
                          -- to follow step by step: the floors there again, the nearer the last height the likelier
local SAVED = 3000 -- how much the height saved at logout counts for the floors near it
local SAVED_NEAR = 3 -- yards from where it was saved within which it counts
local SELF_MIN, SELF_MISS = 40, 0.25 -- looks before a signal is judged; share of them wrong that switches it off
-- Floors no player gets to on foot (Ground.Floors' cut: no path node of a reachable piece near on them): a roof, a
-- ledge, a piece cut off from the world; "sealed" ones lie under a floor that is not (the ground 35 yd under
-- Stormwind's streets). Such floors keep their own small prior (no RIVAL share), together they get at most CUT_MAX
-- of the belief while a floor that is not cut still has ground under the player (only the walk, the other floors'
-- ground ending, can make one the likeliest), a height saved or bound on a sealed one is not restored, and a sealed
-- one with at most SEALED_IGNORE of the belief does not keep another floor from being sure. (0.8.0's first run in
-- Stormwind: the street, tagged indoor, lost to the ground under it by the game's outdoors flag look after look, and
-- the tracking was sure of the sealed ground.)
local CUT_MAX, SEALED_IGNORE = 0.25, 0.05
local NO_WAY = 0.3 -- a floor from which no route goes where one goes from another floor here (Track.NoWay)

-- Which of the assumed signals are used: IsIndoors() against indoor layers, IsSwimming() against water layers,
-- IsFalling() against drops (indoor: the game says indoors on a layer that is not; outdoor: the other way round).
-- (Benchmarks switch them; the self-test switches one off for good when it is wrong.)
Track.use = { indoor = true, outdoor = true, swim = true, fall = true, city = true }

-- Where the game says outdoors inside (probe data: IsIndoors() is false in Ironforge's halls, which the map data has
-- as indoor; and on Stormwind's streets, whose city model's groups are flagged interior: the self-test of 0.8.0 in the
-- Trade District, IsIndoors() false on a street the data tags indoor): { instance, x0, x1, y0, y1 }. More are learned
-- (K.Saved().navSense.lies, by 64-yard cell).
local OUTDOOR_INSIDE = { { 0, -1504, -714, -5097, -4569 }, { 0, 250, 1180, -9130, -8300 } }
-- A city inside a mountain has a map of its own, which the game gives as the player's (C_Map.GetBestMapForUnit) only
-- inside it: there the player is on a layer of the city (the map data's indoor layers), not on the mountainside over
-- it; and with another map within the city's bounds, the other way round. { map, instance, x0, x1, y0, y1 }.
-- Ironforge: a probe in the Military Ward says map 1455 (confirmed); that the mountainside says another is assumed.
local CITIES = { { 1455, 0, -1504, -714, -5097, -4569 } }
local CITY_MISS, CITY_OUT = 0.1, 0.3 -- a layer outside the city with the city's map; a layer of the city without

-- the candidates: z, w (share), x, y (where it was last walked to), float (yards its height has been kept over no
-- ground, false on ground), lost (yards walked without ground), drop (yards it has dropped that the game has not
-- confirmed as a fall yet, else false), dropT (when), cut (false, "cut" or "sealed": Ground.Floors' where it was
-- seeded)
local floors, nF = {}, 0
local at = {}         -- instance, x, y of the last update
local best, conf      -- the likeliest candidate and its share
local source          -- what the belief comes from: "prior", "saved", "walked", "flags", "fall" (Track.Source)
local mark            -- (below)
local savedLive = true -- the saved ground still counts (the player has not walked off it yet)
local air = { on = false, t0 = 0, t1 = -100, T = 0, done = false } -- the game's falling flag over time
local odo, lookAt, doubt, walked = 0, 0, 0, 0

local function dist(ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	return sqrt(dx * dx + dy * dy)
end

local function clear()
	nF, best, conf = 0, nil, 0
end

local function add(z, w, x, y, float, cut)
	local k
	if nF < MAX_FLOORS then
		nF = nF + 1
		k = nF
	else -- in place of the least likely one, if this is likelier
		k = 1
		for i = 2, nF do
			if floors[i].w < floors[k].w then k = i end
		end
		if floors[k].w >= w then return end
	end
	local f = floors[k]
	if not f then
		f = {}
		floors[k] = f
	end
	f.z, f.w, f.p, f.x, f.y, f.float, f.lost, f.drop, f.dropT, f.cut = z, w, w, x, y, float or false, 0, false, 0, cut or false
	return f
end

local function remove(i)
	floors[i], floors[nF] = floors[nF], floors[i]
	nF = nF - 1
end

-- shares add up to 1; candidates at the same height become one, those with next to no share go; the likeliest
local function settle()
	local i = 1
	while i <= nF do
		local a, merged = floors[i], false
		for j = i + 1, nF do
			local b = floors[j]
			if abs(a.z - b.z) <= MERGE and not a.float == not b.float then
				-- one candidate: the likelier one's state, both shares
				if b.w > a.w then
					b.w, b.p = a.w + b.w, a.p + b.p
					remove(i)
				else
					a.w, a.p = a.w + b.w, a.p + b.p
					remove(j)
				end
				merged = true
				break
			end
		end
		if not merged then i = i + 1 end
	end
	local sum = 0
	for k = 1, nF do sum = sum + floors[k].w end
	best = nil
	local cutSum, open = 0, false
	for k = 1, nF do
		local f = floors[k]
		f.w = sum > 0 and f.w / sum or 1 / nF
		if f.cut then cutSum = cutSum + f.w elseif not f.float and f.lost <= OFF_GROUND then open = true end
	end
	if open and cutSum > CUT_MAX then -- floors no one walks to: at most CUT_MAX while another still has ground
		local a, b = CUT_MAX / cutSum, (1 - CUT_MAX) / max(1 - cutSum, 1e-12)
		for k = 1, nF do
			local f = floors[k]
			f.w = f.w * (f.cut and a or b)
		end
	end
	for k = nF, 1, -1 do
		if floors[k].w < FORGET and nF > 1 then
			remove(k)
		end
	end
	for k = 1, nF do
		if not best or floors[k].w > best.w then best = floors[k] end
	end
	conf = best and best.w or 0
end

-- How well a time T in the air fits a drop of D yards: 1 when it is the fall from walking off (D = g T2 / 2), less
-- when only a jump off explains it (a jump goes up first: anything down to g T2 / 2 - JUMP x T), little otherwise.
local function fallFit(D, T)
	local dw = T <= TERMINAL_T and 0.5 * GRAVITY * T * T or 0.5 * GRAVITY * TERMINAL_T * TERMINAL_T + GRAVITY * TERMINAL_T * (T - TERMINAL_T)
	local tol = 1.5 + 3 * T
	if abs(D - dw) <= tol then return 1 end
	if D <= dw and D >= max(0, dw - JUMP * T) - tol then return FALL_JUMP end
	return FALL_MISS
end

-- the game's indoor flag cannot be trusted here: it says outdoors inside
local function liesAt(instance, x, y)
	for _, b in ipairs(OUTDOOR_INSIDE) do
		if b[1] == instance and x >= b[2] and x <= b[3] and y >= b[4] and y <= b[5] then return true end
	end
	local sense = K.Saved() and K.Saved().navSense
	local lies = sense and sense.lies
	return lies and lies[instance * 1048576 + floor((x + 17100) / 64) + floor((y + 17100) / 64) * 1024] or false
end

-- A signal's self-test: while the floor is sure, count the looks where the signal agrees with the floor's tag and
-- where it does not; a signal wrong too often is switched off (kept in K.Saved().navSense).
local function selfTest(kind, agrees)
	local db = K.Saved()
	if not db then return end
	local sense = db.navSense
	if not sense or sense.version ~= K.Version() then
		sense = { version = K.Version(), ok = {}, miss = {}, off = {}, lies = sense and sense.lies }
		db.navSense = sense
	end
	local t = agrees and sense.ok or sense.miss
	t[kind] = (t[kind] or 0) + 1
	local ok, miss = sense.ok[kind] or 0, sense.miss[kind] or 0
	if ok + miss >= SELF_MIN and miss > SELF_MISS * (ok + miss) and not sense.off[kind] then
		sense.off[kind] = true
	end
end

local function using(kind)
	if not Track.use[kind] then return false end
	local sense = K.Saved() and K.Saved().navSense
	return not (sense and sense.version == K.Version() and sense.off[kind])
end

-- Weighs the candidates by the game's indoor and swimming flags against their layers' tags. With one candidate
-- only, flags that keep saying otherwise make every floor here a candidate again.
local function sense(instance, px, py)
	if not (IsIndoors and IsSwimming) then return end
	local G = K.Ground
	local indoors, swimming = IsIndoors(), IsSwimming()
	if (indoors ~= nil and not plain(indoors)) or (swimming ~= nil and not plain(swimming)) then return end -- hidden in combat
	indoors, swimming = indoors and true or false, swimming and true or false
	local useIn, useSwim = using("indoor"), using("swim")
	local useOut = useIn and using("outdoor") and not liesAt(instance, px, py)
	local inCity -- true or false within a city's bounds, by the map the game gives
	if using("city") and C_Map and C_Map.GetBestMapForUnit then
		for _, c in ipairs(CITIES) do
			if c[2] == instance and px >= c[3] and px <= c[4] and py >= c[5] and py <= c[6] then
				local map = C_Map.GetBestMapForUnit("player")
				if plain(map) then inCity = map == c[1] end
			end
		end
	end
	-- the floor is sure from the walk: the signals are tested against it (not against a floor no one walks to: a
	-- signal that put the player there would only confirm itself)
	local testing = conf >= 0.98 and walked > 30 and best and not best.cut
	local against = false
	for i = 1, nF do
		local f = floors[i]
		if not f.float then
			local tin, twater = G.LayerTag(instance, px, py, f.z)
			if tin ~= nil then
				local factor = 1
				if useSwim and swimming ~= twater then factor = factor * SWIM_MISS end
				if not swimming and not twater then
					if indoors and not tin then
						if useIn then factor = factor * IN_MISS end
					elseif tin and not indoors then
						if useOut then factor = factor * OUT_MISS end
					end
				end
				if inCity ~= nil and not twater and inCity ~= tin then factor = factor * (inCity and CITY_MISS or CITY_OUT) end
				if f == best then
					if testing and inCity ~= nil and not twater then selfTest("city", inCity == tin) end
					against = factor < 1
					if testing then
						selfTest("swim", swimming == twater)
						if not swimming and not twater then
							if indoors then selfTest("indoor", tin) elseif not liesAt(instance, px, py) then selfTest("outdoor", not tin) end
							if tin and not indoors then -- the game says outdoors inside here: remembered
								local s = K.Saved() and K.Saved().navSense
								if s then
									s.lies = s.lies or {}
									s.lies[instance * 1048576 + floor((px + 17100) / 64) + floor((py + 17100) / 64) * 1024] = true
								end
							end
						end
					end
				end
				f.w = f.w * factor
			end
		end
	end
	doubt = against and doubt + 1 or 0
end

local zs, ps, cuts = {}, {}, {}
-- Candidates anew: every floor the walk grid has at (px, py), by how likely each is with nothing else known
-- (Ground.Floors) and what the game's flags say. With nearZ (the height the ground was lost at) nearer floors count
-- more; with fromZ and T (a fall of T seconds from height fromZ), floors that far down. False where the walk grid has
-- no ground.
local function seed(instance, px, py, nearZ, fromZ, T)
	local n, known = K.Ground.Floors(instance, px, py, zs, ps, cuts)
	if n == 0 then return false end
	if n == 1 and nF == 1 and abs(zs[1] - floors[1].z) <= OFF_GROUND and not floors[1].float then -- nothing else it can be
		local f = floors[1]
		doubt, f.lost, f.z, f.x, f.y = 0, 0, zs[1], px, py
		return true
	end
	clear()
	for i = 1, n do add(zs[i], ps[i], px, py, nil, cuts[i]) end
	settle()
	if nF > 1 and not known then -- a guess, until the game's flags, the walk or a known height tell
		local c = min(conf, GUESS)
		for i = 1, nF do
			local f = floors[i]
			-- (a floor no one walks to keeps its own small share: the RIVAL share is for floors walked rarely)
			f.w = f == best and c or f.cut and f.w or max(RIVAL, f.w * (1 - c) / max(1 - conf, 1e-9))
		end
	end
	for i = 1, nF do floors[i].p = floors[i].w end -- (from here on, what changes a share is evidence)
	if nearZ or fromZ then -- what tells already: how near the height before, how the fall fits
		for i = 1, nF do
			local f = floors[i]
			if nearZ then f.w = f.w * exp(-abs(f.z - nearZ) / NEAR) end
			if fromZ then f.w = f.w * fallFit(fromZ - f.z, T) end
		end
	end
	settle()
	doubt, walked = 0, 0
	sense(instance, px, py)
	doubt = 0
	settle()
	return true
end

-- The player is known to be within tol yards of height z (the height saved at logout): floors off it
-- count `strength` times less; with none near it, the walk grid's ground there (or the height itself) joins them.
local function observe(z, tol, strength)
	if not at.x then return end
	local near = false
	for i = 1, nF do
		local f = floors[i]
		if abs(f.z - z) <= tol then
			near, f.cut = true, false -- (a floor the player is known to be on is walked to, whatever the path data says)
		else
			f.w = f.w / strength
		end
	end
	if not near then
		local g = K.Ground.GroundZ(at.instance, at.x, at.y, z, 0)
		add(g and abs(g - z) <= tol and g or z, 1, at.x, at.y, (not g or abs(g - z) > tol) and 0 or nil)
	end
	settle()
end

-- From scratch at (px, py): the floors there, the one the player logged out on, the one the hearthstone was set on.
local function start(instance, px, py)
	clear()
	at.instance, at.x, at.y = instance, px, py
	if not seed(instance, px, py) then
		-- no walk grid ground here (a boat, a roof): the height of the path nodes around, kept until ground shows
		local z = K.Ground.LikelyZ(instance, px, py)
		if z then
			add(z, 1, px, py, 0)
			settle()
		end
	end
	source = "prior"
	-- a height known from before, unless it is on a sealed floor (no player walks there: the tracking was wrong then)
	local function sealed(z)
		for i = 1, nF do
			if floors[i].cut == "sealed" and abs(floors[i].z - z) <= 3 then return true end
		end
		return false
	end
	local db = K.Saved()
	local saved = db and db.feet
	-- (an update may track heights better: its saved ground starts afresh)
	if type(saved) == "table" and savedLive and saved[5] == K.Version() and saved[1] == instance and dist(px, py, saved[2], saved[3]) < SAVED_NEAR and not sealed(saved[4]) then
		observe(saved[4], 3, SAVED)
		source = "saved"
	end
	lookAt = 0
end

-- Ground.Floors' cut for the floor at height z at (px, py) (false where there is none such)
local czs, cps, ccuts = {}, {}, {}
local function cutAt(instance, px, py, z)
	local n = K.Ground.Floors(instance, px, py, czs, cps, ccuts)
	local k
	for i = 1, n do
		if abs(czs[i] - z) <= OFF_GROUND and (not k or abs(czs[i] - z) < abs(czs[k] - z)) then k = i end
	end
	return k and ccuts[k] or false
end

-- one candidate's walk to (px, py), d yards on
local function walk(f, instance, px, py, d, now)
	local G = K.Ground
	local z0 = f.z
	if f.float then
		local g = G.GroundZ(instance, px, py, z0, 0)
		if g then
			f.z, f.float = g, false
		else
			f.float = f.float + d
			f.w = f.w * exp(-FLOAT_RATE * d)
		end
	else
		local z, fell, lost, steep = G.Walk(instance, f.x, f.y, z0, px, py)
		if lost then
			f.lost = f.lost + d
			f.w = f.w * exp(-LOST_RATE * d)
		else
			f.lost = 0
			if fell and z0 - z > FALL_MIN then
				-- off a ledge: or (less likely) across the gap, or on something the grid does not have
				add(z0, f.w * STAY, px, py, 0, f.cut)
				f.w = f.w * (1 - STAY)
				f.drop, f.dropT = (f.drop or 0) + z0 - z, f.drop and f.dropT or now
				f.cut = cutAt(instance, px, py, z) -- (down onto another floor: a sealed one too, the ground under a city)
			end
			if steep and z > z0 then f.w = f.w * exp(-STEEP_RATE * (z - z0)) end
			f.z = z
		end
	end
	f.x, f.y = px, py
end

-- yards from (px, py) to the line from (ax, ay) to (bx, by)
local function segDist(px, py, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local l2 = dx * dx + dy * dy
	local t = l2 > 0 and max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / l2)) or 0
	return dist(px, py, ax + dx * t, ay + dy * t)
end

-- The game's falling flag over time, and what it says about the candidates: when a fall ends, each is weighed by how
-- its drop fits the time in the air; a candidate that dropped without the game ever saying falling is unlikely; a
-- long fall no candidate dropped for means the floor is not what it was taken for.
local function falls(now, instance, px, py)
	local falling = IsFalling and IsFalling()
	if falling ~= nil and not plain(falling) then -- hidden in combat: no telling a fall's length now
		air.on, air.done = false, false
		for i = 1, nF do floors[i].drop, floors[i].dropT = false, 0 end
		return
	end
	if falling then
		if not air.on then air.on, air.t0 = true, now end
		air.t1 = now
	elseif air.on then
		air.on, air.done, air.T = false, true, air.t1 - air.t0 + TICK
	end
	if not using("fall") then
		air.done = false
		return
	end
	if air.done then
		air.done = false
		if nF == 0 then return end
		local T, fits = air.T, false
		local from = best.z + (best.drop or 0)
		local b0, s0 = best, Track.Sure()
		for i = 1, nF do
			local f = floors[i]
			local fit = fallFit(f.drop or 0, T)
			fits = fits or fit > FALL_MISS
			f.w = f.w * fit
			f.drop, f.dropT = false, 0
		end
		settle()
		if T > LONG_FALL and not fits then seed(instance, px, py, nil, from, T) end
		mark("fall", b0, s0)
	elseif not air.on then
		local changed = false
		for i = 1, nF do
			local f = floors[i]
			if f.drop and now - f.dropT > FALL_WAIT then
				if air.t1 < f.dropT - FALL_BEFORE then
					f.w = f.w * FALL_MISS
					changed = true
				end
				f.drop, f.dropT = false, 0
			end
		end
		if changed then settle() end
	end
end

-- The tracked ground height under the player: the likeliest floor's; nil when unknown (no walk grid here, nothing
-- tracked yet).
function Track.Z()
	return best and best.z
end

-- Whether the floor is known well enough to draw on: one candidate has nearly all of the belief, is on ground the
-- walk grid has, and something seen (the walk, the game's flags, a fall, a known height,
-- the player's own word) speaks against every other floor there is here.
function Track.Sure()
	if not (best ~= nil and conf >= SURE and not best.float and best.lost <= OFF_GROUND) then return false end
	-- and every other floor still a candidate has lost against it by what was seen, not by being unlikely to begin
	-- with: its share has gone down to EVIDENCE of what it was, measured against the likeliest one's
	-- (a sealed floor with next to no share is ruled out by being sealed: no one walks there)
	for i = 1, nF do
		local f = floors[i]
		if f ~= best and not (f.cut == "sealed" and not best.cut and f.w <= SEALED_IGNORE) and f.w * best.p > EVIDENCE * f.p * best.w then return false end
	end
	return true
end

-- What the belief comes from: "prior" (the floors there, the route's height near), "saved" (the height at logout),
-- "walked" (the walk: other floors' ground ended), "flags" (the game's indoor, swimming, map flags), "fall"; nil with
-- nothing tracked. (The last of these that changed the likeliest floor or made it sure.)
function Track.Source()
	return best and source
end

-- what changed the likeliest floor, or made it sure, is the belief's source now
mark = function(kind, before, wasSure)
	if best and (best ~= before or (not wasSure and Track.Sure())) then source = kind end
end

-- The likeliest floor's share of the belief, 0..1 (0 with nothing tracked).
function Track.Confidence()
	return conf or 0
end

-- Forget the tracked height: the next update starts from scratch (the floors there, the saved ground).
function Track.Reset()
	clear()
	at.x, at.y, at.instance = nil, nil, nil
	savedLive = true
	air.on, air.done = false, false
end

-- Follows the player to (px, py): walks every candidate floor there on its own layer, weighs them by what the walk
-- and the game's flags say, and starts from scratch after a teleport (or with nothing tracked). Returns the likeliest
-- floor's height (nil without ground data here).
function Track.Update(px, py, instance)
	if not K.Ground.HasGround(instance) then
		Track.Reset()
		return nil
	end
	local now = GetTime()
	local moved = at.x and at.instance == instance and dist(px, py, at.x, at.y)
	if nF == 0 and moved and moved < LOOK_EVERY then return nil end -- nothing here a moment ago: not every update
	if nF == 0 or not moved or moved > TELEPORT then
		start(instance, px, py)
	elseif moved > GAP then
		if seed(instance, px, py, best.z) then source = "prior" else start(instance, px, py) end
	elseif moved > 0 then
		local b0, s0 = best, Track.Sure()
		for i = 1, nF do walk(floors[i], instance, px, py, moved, now) end -- (candidates added on the way are at (px, py))
		odo, walked = odo + moved, walked + moved
		if odo >= SENSE_EVERY then
			odo = 0
			settle()
			mark("walked", b0, s0)
			b0, s0 = best, Track.Sure()
			sense(instance, px, py)
			settle()
			mark("flags", b0, s0)
		else
			settle()
			mark("walked", b0, s0)
		end
		-- no ground where the likeliest floor went, or the flags keep saying it is another: every floor here again
		if (best.lost > OFF_GROUND or (best.float and best.float > OFF_GROUND) or doubt >= DOUBT) and walked >= lookAt then
			local why = doubt < DOUBT and "walked" or "flags"
			b0, s0 = best, Track.Sure()
			lookAt = seed(instance, px, py, why == "walked" and best.z or nil) and 0 or walked + LOOK_EVERY
			mark(why, b0, s0)
		end
		if savedLive and walked > SAVED_NEAR then
			savedLive = false
			if K.Saved() then K.Saved().feet = nil end
		end
	end
	at.instance, at.x, at.y = instance, px, py
	falls(now, instance, px, py)
	local z = best and best.z
	return z
end


-- a teleport that ends near where it began (an instance's door, a summon) is still no walk; the height at logout
-- (also on /reload) is where the next session starts from, if it is known
function Track.Save()
	local db = K.Saved()
	if db then db.feet = at.x and Track.Sure() and { at.instance, at.x, at.y, best.z, K.Version() } or nil end
end

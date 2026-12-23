local _, ns = ...
local K = ns.Kit

-- The heights of the ground along the loops and round the places. Taken from NodeRadar 3.25.1, Copyright (C) 2026 ThPi,
-- GPL-3.0-or-later, whose reader is that of Guidelime Pathfinder 0.8.0 by Jag, GPL-3.0-or-later (its Nav/Graph.lua, the
-- walk grid, the steep grid and the layer tags); changed by us: no chat lines, its own data folders. Each continent's
-- ground is a load-on-demand addon of its own (DATA_ADDON), a download apart from this module, loaded when something
-- is to be drawn there (Ground.Preload), never in combat. Coordinates are HereBeDragons world coordinates as Pathfinder's: x west, y
-- north (UnitPosition's second and first), heights in yards.
local Ground = {}
K.Ground = Ground

local byte, floor, sqrt, abs, min, max = string.byte, math.floor, math.sqrt, math.abs, math.min, math.max

local ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local DEC = {}
for i = 1, 64 do DEC[byte(ALPHA, i)] = i - 1 end

local OFFSET_XY, OFFSET_Z = 17100, 4000

local DATA_ADDON = { [0] = "Gulli-GatheringGround_Azeroth", [1] = "Gulli-GatheringGround_Kalimdor", [2991] = "Gulli-GatheringGround_Zephras" }
-- seconds before a data add-on that did not load is asked for again (the player may have enabled it meanwhile)
local RETRY = 20
local loads = {} -- [instance] = { failed, reason, retryAt }

-- (the global the data folders of tools/gathering/ground.py fill)
local function packed(instance)
	local all = _G.GulliGroundData
	return type(all) == "table" and all[instance] or nil
end

local function loadData(instance)
	local name = DATA_ADDON[instance]
	if not name then return end
	local info = loads[instance] or {}
	loads[instance] = info
	local now = GetTime()
	if info.failed and now < info.retryAt then return end
	if ns.Game.InCombat() then return end -- (it waits)
	local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
	local ok, loaded, reason = pcall(load, name)
	local data = packed(instance)
	if ok and data and data.complete then
		info.failed = nil
		return
	end
	info.failed, info.retryAt = true, now + RETRY
	info.reason = type(reason) == "string" and not ns.Game.Secret(reason) and reason or (loaded and "NO_DATA") or "MISSING"
end

-- the continents' ground once loaded; asking for one loads it (out of combat)
local graphs = setmetatable({}, { __index = function(t, instance)
	local data = packed(instance)
	if not (data and data.complete) then
		loadData(instance)
		data = packed(instance)
		if not (data and data.complete) then return end
	end
	rawset(t, instance, data)
	return data
end })

-- Loads a continent's ground now if it is not loaded (not in combat). True when it is there.
function Ground.Preload(instance)
	return graphs[instance] ~= nil
end

-- Is the ground of this continent there, asked without loading it: "ready" (loaded), "there" (installed and on),
-- "off" (installed, switched off in the game's list) or "none" (not installed, or no data for this place).
function Ground.State(instance)
	if rawget(graphs, instance) then return "ready" end
	local name = DATA_ADDON[instance]
	if not name then return "none" end
	local able = C_AddOns and C_AddOns.IsAddOnLoadable
	if not able then return "none" end
	-- (a character is asked for by its GUID and by its name, since clients differ; one of them may say it is off)
	local there = false
	for _, who in ipairs({ UnitGUID("player") or "", UnitName("player") or "" }) do
		local ok, can, reason = pcall(able, name, who, true)
		if ok and reason == "DISABLED" then return "off" end
		there = there or ok and can
	end
	return there and "there" or "none"
end

local layersAt -- every walkable layer's height at a spot, from the walk grid (below)
local walkLine -- Ground.Walk's straight walk on the walk grid (below)

local function v3(s, p)
	local a, b, c = byte(s, p, p + 2)
	return (DEC[a] * 64 + DEC[b]) * 64 + DEC[c]
end

local function v2(s, p)
	local a, b = byte(s, p, p + 1)
	return DEC[a] * 64 + DEC[b]
end

local function v4(s, p)
	local a, b, c, d = byte(s, p, p + 3)
	return ((DEC[a] * 64 + DEC[b]) * 64 + DEC[c]) * 64 + DEC[d]
end

-- The walk grid (navbuild walkgrid, tools/walkpack.py): ground points every 2 yards, every walkable layer (bridges,
-- caves, floors, the surface of deep water), at the height of the surface the feet are on, by 64-yard cell. A smooth
-- 8-yard block keeps only its corner point: its other points are the blend of its four corners. Heights are in
-- quarter yards above -4000.
--   wcells: wc records of 9 chars: cellKey(4) offset(5) into walk, sorted by key
--   walk, per cell:
--     the 64 block corners (points 0, 4, ..., 28 of rows 0, 4, ..., 28) in serpentine order, as a chain
--     which blocks are kept in full: 11 chars of 6 bits, block j * 8 + i the (j * 8 + i)-th bit from the top
--     each full block in order: its 15 other points, serpentine over its 4 x 4 after the corner, as a chain
--       going on from the corner's height
--     extra layers: count(3), then per extra layer the point's index as a step from the last one's (1 char below
--       63, else 63 and the index(2)), and its height above the point's first + 2048 (2; 4095 then an absolute
--       height(3) when over 511 yards away)
--     edges: count(3), then per layer that ends before one of its 4 neighbours: the point's index as a step from
--       the last one's (1 char: the step - 1 below 62, else 62 and the index(2)), the edge bits (2: 3 bits each for
--       +x, -x, +y, -y from the low bits, how far it reaches in 2/7 yards, 7 all the way), and at a point with more
--       than one layer, the layer's rank from the lowest (1). A point with an edge is in a full block.
--   scells, steep: the steep grid, the same way without edges: ground within 12 yards of the walk grid's that is
--   too steep to walk (an embankment, a hillside) but under a player who slides on it
--   tcells, tags: the walk grid's layer tags (1 indoors: the game's IsIndoors() there; 2 the surface of water too
--   deep to stand in: IsSwimming(); 4 drawable: in the grid square from the layer's point towards +x, +y the blend
--   of the four corners' heights is the real surface to within a third of a yard, with nothing over it: checked
--   against the collision surface every half yard when the grid was built; 8 open ground: that square lies on the
--   navmesh in full, see "Straight over open ground"), for the cells that have any: tcells as wcells; tags, per
--   cell: the number of runs (2; from 4095 on "//" and the number in the next 3), then per run of layers with the
--   same tag (in the grid's order: by point, lowest
--   layer first) 2 chars: the tag (tb bits: 4; 3 in data without tb, which has no open-ground tag), the run's
--   length - 1 (the other 12 - tb bits). Layers after the last run have none.
--   A chain codes each point as a step from the one before: 0-48 two points' steps a, b in -3..3 as
--   (a + 3) * 7 + b + 3; 49-55 one step of c - 52; 56-59 one step of -5, -4, 4 or 5; 60 no ground; 61 four points
--   without ground; 62 a step of the next char - 32; 63 an absolute height in the next 3 chars.
local WP, WB, WN, WS, WQ = 32, 4, 8, 2, 4
local MIDS = { [56] = -5, [57] = -4, [58] = 4, [59] = 5 }
local CORNERS, BLOCK_PTS = {}, {}
for bj = 0, WN - 1 do
	for k = 0, WN - 1 do CORNERS[#CORNERS + 1] = bj * WB * WP + (bj % 2 == 0 and k or WN - 1 - k) * WB end
end
for b = 0, WN * WN - 1 do
	local bj, bi, list = floor(b / WN), b % WN, {}
	for oj = 0, WB - 1 do
		for k = 0, WB - 1 do
			local oi = oj % 2 == 0 and k or WB - 1 - k
			if oj > 0 or oi > 0 then list[#list + 1] = (bj * WB + oj) * WP + bi * WB + oi end
		end
	end
	BLOCK_PTS[b] = list
end
local CACHE_CELLS = 256
-- a grid point fits a reference height within CLIMB + SLOPE x its distance + REACH x how far back the reference
-- was measured (SLOPE: a little over the steepest ground the game lets a player walk up, 50 degrees; STEEP_SLOPE on
-- the steep grid, 70 degrees)
local CLIMB, SLOPE, REACH, STEEP_SLOPE = 1.3, 1.3, 0.4, 2.75
local NO_EDGE = 4095
-- the two grids' fields in the data and their caches
local WALK = { c = "wc", cells = "wcells", data = "walk", cache = "wcache", n = "wcached", edges = true }
local STEEP = { c = "sc", cells = "scells", data = "steep", cache = "scache", n = "scached", slope = true }
local WALK_STEP = 1 -- yards between the points Ground.Walk tries

local function v5(s, p)
	return v4(s, p) * 64 + DEC[byte(s, p + 4)]
end

-- decodes a chain of points into z (quarter-yard heights by point index) going on from height prev
local function chain(s, p, pts, z, prev)
	local k, n = 1, #pts
	while k <= n do
		local c = DEC[byte(s, p)]
		p = p + 1
		if c < 49 then
			prev = prev + floor(c / 7) - 3
			z[pts[k]] = prev
			prev = prev + c % 7 - 3
			z[pts[k + 1]] = prev
			k = k + 2
		elseif c < 60 then
			prev = prev + (c < 56 and c - 52 or MIDS[c])
			z[pts[k]] = prev
			k = k + 1
		elseif c == 60 then
			k = k + 1
		elseif c == 61 then
			k = k + 4
		elseif c == 62 then
			prev = prev + DEC[byte(s, p)] - 32
			z[pts[k]] = prev
			p, k = p + 1, k + 1
		else
			prev = v3(s, p)
			z[pts[k]] = prev
			p, k = p + 3, k + 1
		end
	end
	return p
end

-- Where a cell's data starts: the string and the position (1-based) of offset off (0-based) in a cell field (walk,
-- steep, tags), which is one string or, in data of several files (pack.py's write_parts), a list of pieces cut
-- between cells, at[k] the offset piece k starts at.
local function cellData(s, off)
	if type(s) == "string" then return s, off + 1 end
	local at, k = s.at, #s
	while at[k] > off do k = k - 1 end
	return s[k], off - at[k] + 1
end

local function walkCell(g, key, grid)
	local cache = g[grid.cache]
	if not cache then cache = {}; g[grid.cache], g[grid.n] = cache, 0 end
	local cell = cache[key]
	if cell ~= nil then return cell end
	local s, lo, hi, off = g[grid.cells], 1, g[grid.c] or 0, nil
	while lo <= hi do
		local mid = floor((lo + hi) / 2)
		local k = v4(s, (mid - 1) * 9 + 1)
		if k == key then off = v5(s, (mid - 1) * 9 + 5) break end
		if k < key then lo = mid + 1 else hi = mid - 1 end
	end
	cell = false
	if off then
		local p
		s, p = cellData(g[grid.data], off)
		local z, full, more = {}, {}, {}
		p = chain(s, p, CORNERS, z, nil)
		for c = 0, 10 do
			local v = DEC[byte(s, p + c)]
			for b = 0, 5 do
				if floor(v / 2 ^ (5 - b)) % 2 == 1 then full[c * 6 + b] = true end
			end
		end
		p = p + 11
		for b = 0, WN * WN - 1 do
			if full[b] then p = chain(s, p, BLOCK_PTS[b], z, z[floor(b / WN) * WB * WP + b % WN * WB]) end
		end
		local idx, extras = -1, v3(s, p)
		p = p + 3
		for _ = 1, extras do
			local gap = DEC[byte(s, p)]
			if gap < 63 then
				idx, p = idx + gap, p + 1
			else
				idx, p = v2(s, p + 1), p + 3
			end
			local list = more[idx] or {}
			more[idx] = list
			local dq = v2(s, p)
			if dq == 4095 then
				list[#list + 1] = v3(s, p + 2)
				p = p + 5
			else
				list[#list + 1] = z[idx] + dq - 2048
				p = p + 2
			end
		end
		cell = { z = z, full = full, more = more }
		if grid.edges then
			local n, edge = v3(s, p), nil
			p, idx = p + 3, -1
			for _ = 1, n do
				local gap = DEC[byte(s, p)]
				if gap < 62 then
					idx, p = idx + gap + 1, p + 1
				else
					idx, p = v2(s, p + 1), p + 3
				end
				local bits, rank = v2(s, p), 0
				p = p + 2
				if more[idx] then rank, p = DEC[byte(s, p)], p + 1 end
				edge = edge or {}
				edge[idx * 8 + rank] = bits
			end
			cell.edge = edge
		end
	end
	if g[grid.n] >= CACHE_CELLS then wipe(cache); g[grid.n] = 0 end
	cache[key], g[grid.n] = cell, g[grid.n] + 1
	return cell
end

-- The layers at walk grid point (sx, sy) (global 2-yard indices) in quarter yards: the first, and a list of the
-- others or nil. A point in a smooth block is the blend of its corners.
local function walkPoint(g, sx, sy, grid)
	grid = grid or WALK
	local cx, cy = floor(sx / WP), floor(sy / WP)
	local cell = walkCell(g, cx + cy * 1024, grid)
	if not cell then return end
	local i, j = sx - cx * WP, sy - cy * WP
	local oi, oj = i % WB, j % WB
	local z = cell.z
	if (oi == 0 and oj == 0) or cell.full[floor(j / WB) * WN + floor(i / WB)] then return z[j * WP + i], cell.more[j * WP + i] end
	local c00 = z[(j - oj) * WP + i - oi]
	if not c00 then return end
	local c10 = walkPoint(g, sx - oi + WB, sy - oj, grid) or c00
	local c01 = walkPoint(g, sx - oi, sy - oj + WB, grid) or c00
	local c11 = walkPoint(g, sx - oi + WB, sy - oj + WB, grid) or c00
	local fx, fy = oi / WB, oj / WB
	return c00 * (1 - fx) * (1 - fy) + c10 * fx * (1 - fy) + c01 * (1 - fx) * fy + c11 * fx * fy
end

-- of a point's layers, the one nearest ref (yards; the first without ref), or with below the highest at most ref
local function layer(first, more, ref, below)
	local h = first / WQ - OFFSET_Z
	if below and h > ref then h = nil end
	if more and ref then
		for _, q in ipairs(more) do
			local z = q / WQ - OFFSET_Z
			if below then
				if z <= ref and (not h or z > h) then h = z end
			elseif abs(z - ref) < abs(h - ref) then
				h = z
			end
		end
	end
	return h
end

layersAt = function(g, x, y)
	if not g.wc then return {} end
	local first, more = walkPoint(g, floor((x + OFFSET_XY) / WS + 0.5), floor((y + OFFSET_XY) / WS + 0.5))
	local out = {}
	if first then out[1] = first / WQ - OFFSET_Z end
	for _, q in ipairs(more or {}) do out[#out + 1] = q / WQ - OFFSET_Z end
	table.sort(out)
	return out
end

-- Every layer's height at the walk grid point nearest (x, y), lowest first.
function Ground.Layers(instance, x, y)
	local g = graphs[instance]
	return g and layersAt(g, x, y) or {}
end

-- The continent's flight points as { id, x, y, z } (x west, y north), from the ground data; empty without it.
local taxis = {}
function Ground.Taxi(instance)
	local list = taxis[instance]
	if list then return list end
	local g = graphs[instance]
	if not g then return {} end
	list = {}
	local t = g.taxi or {}
	for i = 1, #t - 3, 4 do list[#list + 1] = { id = t[i], x = t[i + 1], y = t[i + 2], z = t[i + 3] } end
	taxis[instance] = list
	return list
end

function Ground.HasGround(instance)
	local g = graphs[instance]
	return g ~= nil and (g.wc or 0) > 0
end

-- Whether the walk grid's layer at height h at point (sx, sy) reaches (rx, ry) grid steps from it (each within
-- -1..1): as far as its edges say towards each side.
local function withinEdges(g, sx, sy, h, rx, ry)
	local cx, cy = floor(sx / WP), floor(sy / WP)
	local cell = walkCell(g, cx + cy * 1024, WALK)
	local edge = cell and cell.edge
	if not edge then return true end
	local idx = (sy - cy * WP) * WP + sx - cx * WP
	local more, rank = cell.more[idx], 0
	if more then
		local q = floor((h + OFFSET_Z) * WQ + 0.5)
		if cell.z[idx] < q then rank = 1 end
		for _, m in ipairs(more) do if m < q then rank = rank + 1 end end
	end
	local bits = edge[idx * 8 + rank]
	if not bits then return true end
	local cx3 = rx >= 0 and bits % 8 or floor(bits / 8) % 8
	local cy3 = ry >= 0 and floor(bits / 64) % 8 or floor(bits / 512) % 8
	return (cx3 == 7 or abs(rx) <= (cx3 + 0.5) / 7) and (cy3 == 7 or abs(ry) <= (cy3 + 0.5) / 7)
end

-- One grid's ground at (x, y) (see Ground.GroundZ); with edge (the walk grid), only within the edges of a point
-- that fits.
local function gridZ(g, grid, x, y, ref, reach, below, edge)
	if not g[grid.c] then return end
	local gx, gy = (x + OFFSET_XY) / WS, (y + OFFSET_XY) / WS
	local ix, iy = floor(gx), floor(gy)
	local fx, fy = gx - ix, gy - iy
	local slope = grid.slope and STEEP_SLOPE or SLOPE
	local sum, wsum, any, anyW, inside = 0, 0, 0, 0, not edge
	for c = 0, 3 do
		local dx, dy = c % 2, floor(c / 2)
		local w = (dx == 1 and fx or 1 - fx) * (dy == 1 and fy or 1 - fy)
		if w > 0 then
			local first, more = walkPoint(g, ix + dx, iy + dy, grid)
			local h = first and layer(first, more, ref, below)
			if h then
				any, anyW = any + w * h, anyW + w
				local d = WS * sqrt((dx - fx) ^ 2 + (dy - fy) ^ 2)
				if below or not ref or abs(h - ref) <= CLIMB + slope * d + REACH * (reach or 0) then
					sum, wsum = sum + w * h, wsum + w
					inside = inside or withinEdges(g, ix + dx, iy + dy, h, fx - dx, fy - dy)
				end
			end
		end
	end
	if wsum > 1e-3 and inside then return sum / wsum end
	if anyW > 1e-3 then return nil, any / anyW end
end

-- Ground height at (x, y), on the layer that continues from height `ref` measured `reach` yards away: the blend of
-- the four grid points around, each on its layer nearest ref, of those that fit ref (not the water under a bridge);
-- where the walk grid has none, the steep grid's (a player sliding down a bank). Returns nil, guess when none fits
-- ref (guess: the blend of the layers nearest ref), and nil without ground here. With below, the highest layer at
-- most ref at each point instead (where a fall lands).
function Ground.GroundZ(instance, x, y, ref, reach, below)
	local g = graphs[instance]
	if not g or not g.wc then return end
	local z, guess = gridZ(g, WALK, x, y, ref, reach, below)
	if below then
		local sz = gridZ(g, STEEP, x, y, ref, reach, true)
		return sz and (not z or sz > z) and sz or z
	end
	if z then return z end
	local sz, sguess = gridZ(g, STEEP, x, y, ref, reach)
	if sz then return sz end
	return nil, guess or sguess
end

-- The layer continuing from height z at the nearest of the walk grid points a step further out than the four around
-- (x, y): a deck, ramp or walkway the four around miss, at about the same height (not the ledge beside it). nil if
-- none of the 16 has one.
local BRIDGE_SLOPE = 0.4
local function layerNearby(g, x, y, z)
	local gx, gy = (x + OFFSET_XY) / WS, (y + OFFSET_XY) / WS
	local ix, iy = floor(gx), floor(gy)
	local best, bestD
	for sy = iy - 1, iy + 2 do
		for sx = ix - 1, ix + 2 do
			local d = WS * sqrt((sx - gx) ^ 2 + (sy - gy) ^ 2)
			if not bestD or d < bestD then
				local first, more = walkPoint(g, sx, sy)
				local h = first and layer(first, more, z)
				if h and abs(h - z) <= CLIMB + BRIDGE_SLOPE * d then best, bestD = h, d end
			end
		end
	end
	return best
end

-- Walks from (x0, y0) at height z0 to (x1, y1) a yard at a time like a player: up and down the ground the feet are
-- on (stairs, a bridge, not the river under it), falling where it drops away (no ground on its layer within a grid
-- step and a half), keeping the height over a hole. fn(x, y, z, yards, overHole, onSteep) at each step, if given,
-- can stop the walk by returning false. Returns the last height, whether the walk fell somewhere, and whether it crossed a hole or ran
-- into ground too high to climb (a wall, a cliff), and whether it went over ground too steep to walk (the steep
-- grid: a player slides down it). With edge (the dots and the ways they show), the walk grid's ground ends where its
-- edges say, not up to a grid step past them.
function Ground.Walk(instance, x0, y0, z0, x1, y1, fn, edge)
	local g = graphs[instance]
	if not g or not g.wc then return z0, false, true, false end
	return walkLine(g, x0, y0, z0, x1, y1, fn, edge)
end
walkLine = function(g, x0, y0, z0, x1, y1, fn, edge)
	local dx, dy = x1 - x0, y1 - y0
	local len = sqrt(dx * dx + dy * dy)
	local n = max(1, floor(len / WALK_STEP + 0.999))
	local z, fell, lost, steep = z0, false, false, false
	for k = 1, n do
		local t = k / n
		local x, y = x0 + dx * t, y0 + dy * t
		local nz = gridZ(g, WALK, x, y, z, 0, nil, edge) or (not edge and layerNearby(g, x, y, z))
		local onSteep = false
		if not nz then
			nz = gridZ(g, STEEP, x, y, z, 0)
			if nz then steep, onSteep = true, true end
		end
		local hole = false
		if not nz then
			-- the highest ground under the feet on either grid; at an edge, under the layer that ends there
			local ref = edge and z - CLIMB or z + CLIMB
			local wz, sz = gridZ(g, WALK, x, y, ref, 0, true), gridZ(g, STEEP, x, y, ref, 0, true)
			nz = wz and sz and max(wz, sz) or wz or sz
			if nz then fell = true else nz, lost, hole = z, true, true end
		end
		z = nz
		if fn and fn(x, y, z, len * t, hole, onSteep) == false then break end
	end
	return z, fell, lost, steep
end

-- The floors a player at (x, y) can be standing on, when nothing else is known (a login, a teleport): every layer
-- the walk grid has at the four grid points around, as heights zs[1..n] at (x, y) and how likely each is ps[1..n]
-- (they add up to 1). A layer within LAYER_GAP of the followed route's own height near the spot
-- (Ground.RouteZ, within ROUTE_REACH yards) counts ROUTE_WEIGHT; any other a little (FLOOR_ANY). Returns n (0 where
-- the walk grid has no ground) and false (no floor is known rather than likely). No floor is cut off: cut[i] false.
local FLOOR_MERGE, FLOOR_ANY, ROUTE_WEIGHT, LAYER_GAP, ROUTE_REACH = 2.5, 0.005, 1, 8, 40
function Ground.Floors(instance, x, y, zs, ps, cut)
	local g = graphs[instance]
	if not g or not g.wc then return 0 end
	local gx, gy = (x + OFFSET_XY) / WS, (y + OFFSET_XY) / WS
	local ix, iy = floor(gx), floor(gy)
	local n = 0
	local function add(h)
		for i = 1, n do
			if abs(zs[i] - h) <= FLOOR_MERGE then return end
		end
		n = n + 1
		zs[n] = h
	end
	local nx, ny = floor(gx + 0.5) - ix, floor(gy + 0.5) - iy -- the nearest grid point first: its heights are kept
	for c = 0, 3 do
		local first, more = walkPoint(g, ix + (c % 2 == 0 and nx or 1 - nx), iy + (c < 2 and ny or 1 - ny))
		if first then
			local h = gridZ(g, WALK, x, y, first / WQ - OFFSET_Z, 0)
			add(h or first / WQ - OFFSET_Z)
			for _, q in ipairs(more or {}) do
				h = gridZ(g, WALK, x, y, q / WQ - OFFSET_Z, 0)
				add(h or q / WQ - OFFSET_Z)
			end
		end
	end
	for i = 1, n do if cut then cut[i] = false end end
	if n == 0 then return 0 end
	if n == 1 then
		ps[1] = 1
		return 1, false
	end
	local routeZ = Ground.RouteZ and Ground.RouteZ(x, y, ROUTE_REACH)
	local total = 0
	for i = 1, n do
		ps[i] = FLOOR_ANY + (routeZ and abs(zs[i] - routeZ) < LAYER_GAP and ROUTE_WEIGHT or 0)
		total = total + ps[i]
	end
	for i = 1, n do ps[i] = ps[i] / total end
	return n, false
end

-- Most likely ground height at (x, y) where the walk grid has none (a boat, a roof): the followed route's own height
-- within ROUTE_REACH yards, or nil.
function Ground.LikelyZ(instance, x, y)
	return Ground.RouteZ and Ground.RouteZ(x, y, ROUTE_REACH)
end


-- The layers' tags ------------------------------------------------------------------------------------------------
-- how many layers the point idx of a decoded cell has (a point of a smooth block has one where its block has ground)
local function slots(cell, idx)
	local i, j = idx % WP, floor(idx / WP)
	if (i % WB == 0 and j % WB == 0) or cell.full[floor(j / WB) * WN + floor(i / WB)] then
		local m = cell.more[idx]
		return (cell.z[idx] and 1 or 0) + (m and #m or 0)
	end
	return cell.z[(j - j % WB) * WP + i - i % WB] and 1 or 0
end

-- a decoded cell's tags: [point index * 8 + the layer's rank from the lowest] = tag, only where there is one;
-- false for a cell without tags
local function cellTags(g, key, cell)
	local t = cell.tags
	if t ~= nil then return t end
	t = false
	local s, lo, hi, off = g.tcells, 1, g.tc or 0, nil
	while lo <= hi do
		local mid = floor((lo + hi) / 2)
		local k = v4(s, (mid - 1) * 9 + 1)
		if k == key then off = v5(s, (mid - 1) * 9 + 5) break end
		if k < key then lo = mid + 1 else hi = mid - 1 end
	end
	if off then
		t = {}
		local p
		s, p = cellData(g.tags, off)
		local runs, idx, rank, n = v2(s, p), 0, 0, slots(cell, 0)
		p = p + 2
		if runs == 4095 then runs, p = v3(s, p), p + 3 end -- (a cell of more runs: their number in the next 3 chars)
		local wide = 2 ^ (6 - (g.tb or 3)) -- (what a run's first char holds over the tag: tb bits of 6)
		for _ = 1, runs do
			local a, b = byte(s, p, p + 1)
			a, b = DEC[a], DEC[b]
			local tag = floor(a / wide)
			for _ = 1, a % wide * 64 + b + 1 do
				while rank >= n and idx < WP * WP do
					idx, rank = idx + 1, 0
					n = slots(cell, idx)
				end
				if tag > 0 then t[idx * 8 + rank] = tag end
				rank = rank + 1
			end
			p = p + 2
		end
	end
	cell.tags = t
	return t
end

-- the tag of the layer nearest height q (quarter yards; within reach yards) at grid point (sx, sy), and the layer's
-- height (quarter yards); nil without such a layer
local TAG_REACH = 3
local function pointTag(g, sx, sy, q, reach)
	local first, more = walkPoint(g, sx, sy)
	if not first then return end
	local best = first
	if more then
		for i = 1, #more do
			if abs(more[i] - q) < abs(best - q) then best = more[i] end
		end
	end
	if abs(best - q) > (reach or TAG_REACH) * WQ then return end
	local rank = first < best and 1 or 0
	if more then
		for i = 1, #more do
			if more[i] < best then rank = rank + 1 end
		end
	end
	local cx, cy = floor(sx / WP), floor(sy / WP)
	local key = cx + cy * 1024
	local tags = cellTags(g, key, walkCell(g, key, WALK))
	return tags and tags[((sy - cy * WP) * WP + sx - cx * WP) * 8 + rank] or 0, best
end

-- the height (quarter yards) of the layer nearest q at grid point (sx, sy); nil without ground there
local function nearestLayer(g, sx, sy, q)
	local first, more = walkPoint(g, sx, sy)
	if not first then return end
	local best = first
	if more then
		for i = 1, #more do
			if abs(more[i] - q) < abs(best - q) then best = more[i] end
		end
	end
	return best
end

-- The ground height at (x, y) on the layer at height z, where it is known to be the real surface: in a grid square
-- tagged drawable, the blend of its four corners' layers, exactly as the square was checked when the grid was built
-- (against the collision surface every half yard, nothing over it). nil anywhere else: at an edge, a step, a fence,
-- on ground rougher than the grid, where the grid's layer is not the surface, or more than DRAW_OFF yards from z. Ground dots and the beacon are
-- drawn only on such ground.
local DRAW_REACH, DRAW_FIT, DRAW_OFF = 3.5, 1.3 + 1.3 * 2, 1
function Ground.DrawZ(instance, x, y, z)
	local g = graphs[instance]
	if not g or not g.tc then return end
	local gx, gy = (x + OFFSET_XY) / WS, (y + OFFSET_XY) / WS
	local ix, iy = floor(gx), floor(gy)
	local tag, c0 = pointTag(g, ix, iy, (z + OFFSET_Z) * WQ, DRAW_REACH)
	if not tag or tag % 8 < 4 then return end
	local c1, c2, c3 = nearestLayer(g, ix + 1, iy, c0), nearestLayer(g, ix, iy + 1, c0), nearestLayer(g, ix + 1, iy + 1, c0)
	if not (c1 and c2 and c3) or abs(c1 - c0) > DRAW_FIT * WQ or abs(c2 - c0) > DRAW_FIT * WQ or abs(c3 - c0) > DRAW_FIT * WQ then return end
	local fx, fy = gx - ix, gy - iy
	local h = (c0 * (1 - fx) * (1 - fy) + c1 * fx * (1 - fy) + c2 * (1 - fx) * fy + c3 * fx * fy) / WQ - OFFSET_Z
	if abs(h - z) <= DRAW_OFF then return h end -- (else it is another layer's square: not the ground asked for)
end

-- What the game says of a player standing on the layer at height z at (x, y): indoors (IsIndoors()), swimming
-- (IsSwimming(): the layer is the surface of water too deep to stand in), and third whether it is road (the client
-- paints it with a road texture). nil where the walk grid has no such layer (or the data has no tags).
function Ground.LayerTag(instance, x, y, z)
	local g = graphs[instance]
	if not g or not g.tc then return end
	local gx, gy = (x + OFFSET_XY) / WS, (y + OFFSET_XY) / WS
	local q = (z + OFFSET_Z) * WQ
	local tag = pointTag(g, floor(gx + 0.5), floor(gy + 0.5), q)
	if not tag then
		local ix, iy = floor(gx), floor(gy)
		for c = 0, 3 do
			tag = tag or pointTag(g, ix + c % 2, iy + floor(c / 2), q)
		end
	end
	if tag then return tag % 2 == 1, floor(tag / 2) % 2 == 1, floor(tag / 16) % 2 == 1 end
end

-- Whether the walk grid has a layer higher than lo and at most hi at the grid point nearest (x, y) (a floor over
-- the player's head: a ceiling for the camera).
function Ground.LayerBetween(instance, x, y, lo, hi)
	local g = graphs[instance]
	if not g or not g.wc then return false end
	local first, more = walkPoint(g, floor((x + OFFSET_XY) / WS + 0.5), floor((y + OFFSET_XY) / WS + 0.5))
	if not first then return false end
	local h = first / WQ - OFFSET_Z
	if h > lo and h <= hi then return true end
	if more then
		for i = 1, #more do
			h = more[i] / WQ - OFFSET_Z
			if h > lo and h <= hi then return true end
		end
	end
	return false
end

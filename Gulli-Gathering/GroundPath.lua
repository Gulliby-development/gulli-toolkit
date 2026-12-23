local _, ns = ...
local K = ns.Kit

-- Taken from NodeRadar 3.25.1, Copyright (C) 2026 ThPi, GPL-3.0-or-later; changed by us: the frame that runs the
-- searches is made with the first one, no reports.
-- A walkable way from the player all the way to a node, for the dots drawn on the ground to it: the straight line where
-- a player walks it, else A* over the ground data's walk grid (K.Ground) in steps of STEP yards, each step walked as a
-- player would (Ground.Walk: up no more than a player climbs, down any drop, round holes, walls and cliffs), ground too
-- steep to walk and water costing more, then pulled straight. The search runs a slice per frame (BUDGET milliseconds)
-- so it never stalls the game; one that finds no way within MAX_NODES grid points gives up, and is tried again RETRY
-- seconds later.

local Path = {}
K.GroundPath = Path

local sqrt, floor, max = math.sqrt, math.floor, math.max
-- yards between the grid points the search steps on
local STEP = 4
-- cost factors: a step over ground too steep to walk, through water; yards a drop counts extra
local STEEP_COST, SWIM_COST, DROP_COST = 3, 2, 4
-- A stretch climbing harder than CLIMB_MAX over GRADE_SPAN yards no player gets up, whatever the walk grid says: 45
-- degrees. The game's limit is 50 (cMaNGOS: "slopes between 50 and 60: walkable for mobs, unwalkable for players"),
-- but the 2-yard grid smooths the ground, and players stuck on stretches it measured at 46 to 50 degrees. The grade
-- of a step is that of its steepest such stretch, not its average (a short wall in a gentle step).
local CLIMB_MAX, GRADE_SPAN = math.tan(math.rad(45)), 3
-- yards a step may rise on ground too steep to walk (a player slides down it, never up), however gentle its measured grade
local STEEP_RISE = 1
-- grid points the search may look at; milliseconds a frame it may take; seconds before a failed search is tried again
local MAX_NODES, BUDGET, RETRY = 6000, 2, 3
-- yards around the straight line between the two ends the search keeps to
local MARGIN = 60

local job          -- the search under way: { co, key, instance }
local queue = {}   -- [target] = the search asked for: { sx, sy, sz, tx, ty, tz, instance = }
local results = {} -- [target] = { instance, points = { {x, y, z}, ... } } or { failedAt }

-- binary heap of open nodes by f
local function push(heap, node)
	heap[#heap + 1] = node
	local i = #heap
	while i > 1 do
		local parent = floor(i / 2)
		if heap[parent].f <= node.f then break end
		heap[i], heap[parent] = heap[parent], node
		i = parent
	end
end
local function pop(heap)
	local top, last = heap[1], heap[#heap]
	heap[#heap] = nil
	if #heap > 0 then
		heap[1] = last
		local i, n = 1, #heap
		while true do
			local l, r, small = 2 * i, 2 * i + 1, i
			if l <= n and heap[l].f < heap[small].f then small = l end
			if r <= n and heap[r].f < heap[small].f then small = r end
			if small == i then break end
			heap[i], heap[small] = heap[small], heap[i]
			i = small
		end
	end
	return top
end

local function key(ix, iy, z)
	return ix * 1048576 + iy * 64 + floor(z / 6) % 64
end

-- The steepest climb of the walk from (x0, y0, z0) to (x1, y1) over GRADE_SPAN yards: the walk's end height, whether it
-- fell, ran into a hole or a wall, went over ground too steep to walk, that grade, and the yards it rose on that ground.
local heights = {}
local function climb(instance, x0, y0, z0, x1, y1)
	wipe(heights)
	heights[1] = z0
	local worst, steepUp = 0, 0
	-- (with the walk grid's edges: its ground ends where they say, so a wall between two floors stops the walk)
	local z, fell, lost, steep = K.Ground.Walk(instance, x0, y0, z0, x1, y1, function(_, _, wz, _, _, onSteep)
		local before = heights[#heights]
		heights[#heights + 1] = wz
		if onSteep and wz > before then steepUp = steepUp + wz - before end
		local back = heights[#heights - GRADE_SPAN]
		if back then
			local grade = (wz - back) / GRADE_SPAN
			if grade > worst then worst = grade end
		end
	end, true)
	if #heights <= GRADE_SPAN then
		local d = sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
		worst = d > 0 and max(0, (z - z0) / d) or 0
	end
	return z, fell, lost, steep, worst, steepUp
end
Path.Climb = climb

-- The cost of walking from (x0, y0, z0) to (x1, y1): its height there and the cost, or nil where no player gets through.
local function step(instance, x0, y0, z0, x1, y1)
	local G = K.Ground
	local z, fell, lost, steep, grade, steepUp = climb(instance, x0, y0, z0, x1, y1)
	if lost or grade > CLIMB_MAX or steepUp > STEEP_RISE then return end
	local cost = sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) * (steep and STEEP_COST or 1)
	if fell then cost = cost + DROP_COST + max(0, z0 - z) * 0.2 end
	local _, swimming = G.LayerTag(instance, x1, y1, z)
	if swimming then cost = cost * SWIM_COST end
	return z, cost
end

-- Whether a player walks from (x0, y0, z0) straight to (x1, y1): no hole, drop or ground too steep to walk on the way,
-- no climb over CLIMB_MAX.
local function straight(instance, x0, y0, z0, x1, y1)
	local _, fell, lost, steep, grade = climb(instance, x0, y0, z0, x1, y1)
	return not (fell or lost or steep or grade > CLIMB_MAX)
end

-- Straightens the way: a corner goes where the walk past it runs straight on.
local function straighten(instance, points, yieldIfDue)
	local out, i = { points[1] }, 1
	while i < #points do
		local j = #points
		while j > i + 1 do
			local a, b = points[i], points[j]
			if straight(instance, a[1], a[2], a[3], b[1], b[2]) then break end
			yieldIfDue()
			j = j - 1
		end
		out[#out + 1] = points[j]
		i = j
	end
	return out
end

local function search(instance, sx, sy, sz, tx, ty, tz)
	local spent = debugprofilestop()
	local function pause()
		if debugprofilestop() - spent > BUDGET then
			coroutine.yield()
			spent = debugprofilestop()
		end
	end
	if straight(instance, sx, sy, sz, tx, ty) then return { { sx, sy, sz }, { tx, ty, tz } } end
	local mx, my = (sx + tx) / 2, (sy + ty) / 2
	local reach = sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2) / 2 + MARGIN
	local heap, best, seen = {}, {}, 0
	local start = { x = sx, y = sy, z = sz, g = 0, f = sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2) }
	push(heap, start)
	while #heap > 0 do
		local node = pop(heap)
		if sqrt((node.x - tx) ^ 2 + (node.y - ty) ^ 2) <= STEP then
			local points = {}
			while node do
				table.insert(points, 1, { node.x, node.y, node.z })
				node = node.from
			end
			-- on to the node itself, where the last step there can be walked
			local last = points[#points]
			if step(instance, last[1], last[2], last[3], tx, ty) then points[#points + 1] = { tx, ty, tz } end
			return straighten(instance, points, pause)
		end
		if not node.closed then
			node.closed = true
			seen = seen + 1
			if seen > MAX_NODES then return end
			local ix, iy = floor(node.x / STEP + 0.5), floor(node.y / STEP + 0.5)
			for dx = -1, 1 do
				for dy = -1, 1 do
					if dx ~= 0 or dy ~= 0 then
						local x, y = (ix + dx) * STEP, (iy + dy) * STEP
						if (x - mx) ^ 2 + (y - my) ^ 2 <= reach * reach then
							local z, cost = step(instance, node.x, node.y, node.z, x, y)
							if z then
								local k = key(ix + dx, iy + dy, z)
								local g = node.g + cost
								local known = best[k]
								if not known or g < known.g then
									local child = { x = x, y = y, z = z, g = g, from = node,
										f = g + sqrt((tx - x) ^ 2 + (ty - y) ^ 2) }
									best[k] = child
									push(heap, child)
								end
							end
						end
					end
				end
			end
			pause()
		end
	end
end

local runner, advance

-- the next search waiting, if none is under way
local function nextJob()
	if job then return end
	local key, want = next(queue)
	if not key then
		if runner then runner:Hide() end
		return
	end
	queue[key] = nil
	job = { key = key, instance = want.instance,
		co = coroutine.create(function() return search(want.instance, unpack(want, 1, 6)) end) }
	if not runner then
		runner = CreateFrame("Frame")
		runner:SetScript("OnUpdate", advance)
	end
	runner:Show()
end

function advance()
	if not job then return nextJob() end
	local ok, points = coroutine.resume(job.co)
	if not ok then
		K.Error(points)
		results[job.key], job = { failedAt = GetTime() }, nil
	elseif coroutine.status(job.co) == "dead" then
		results[job.key] = points and { instance = job.instance, points = points } or { failedAt = GetTime() }
		job = nil
	end
	if not job then nextJob() end
end

-- Asks for a way from the player at (sx, sy, sz) to the node `target` at (tx, ty, tz) on `instance`: queued when it is
-- not under way already and no way to it is known (or the player has left the one known, `leave`); the searches run
-- one after the other.
function Path.Want(instance, target, sx, sy, sz, tx, ty, tz, leave)
	if job and job.key == target then return end
	local known = results[target]
	if known then
		if known.failedAt then
			if GetTime() - known.failedAt < RETRY then return end
		elseif not leave then
			return
		end
	end
	queue[target] = { sx, sy, sz, tx, ty, tz, instance = instance }
	nextJob()
end

-- The way to `target` found last: { {x, y, z}, ... } from where the player stood, or nil.
function Path.Points(target)
	local known = results[target]
	return known and known.points or nil
end

-- Forgets the ways and searches of nodes not in `keep` (a set of targets; nil: all).
function Path.Keep(keep)
	for key in pairs(results) do
		if not (keep and keep[key]) then results[key] = nil end
	end
	for key in pairs(queue) do
		if not (keep and keep[key]) then queue[key] = nil end
	end
	if job and not (keep and keep[job.key]) then job = nil end
end

-- How far (x, y) is from the way, in yards, and the index of the leg nearest it with the share along it (0..1).
function Path.Nearest(points, x, y)
	local bestD, bestI, bestT
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local ex, ey = b[1] - a[1], b[2] - a[2]
		local L = ex * ex + ey * ey
		local t = L > 0 and math.min(1, max(0, ((x - a[1]) * ex + (y - a[2]) * ey) / L)) or 0
		local d = sqrt((a[1] + ex * t - x) ^ 2 + (a[2] + ey * t - y) ^ 2)
		if not bestD or d < bestD then bestD, bestI, bestT = d, i, t end
	end
	return bestD or math.huge, bestI or 1, bestT or 0
end

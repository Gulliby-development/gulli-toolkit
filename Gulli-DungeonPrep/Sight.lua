local _, ns = ...

-- Where the player stands, worked out from the screen: the game's navigation mark points at whatever is
-- tracked, so the marks of several flight masters, whose places in the world are known, give as many
-- lines of sight, and the camera (and with it the player) is where they meet.
--
-- Taken from ForeverDungeonRoutes 1.8.3 by Checkov23 (SightSolver.lua, Projection.lua, PositionFilter.lua),
-- GNU General Public License 3.0, the licence of this repository. Changed: put into one file, each sample
-- brings how far the camera had turned (the original has one rate for all of them), the floors
-- and the log taken out of the filter. Keep it close to the original, so a fix there can be carried over.
-- Locate.lua asks the game and decides; nothing here runs before it does.

local function safe(value)
	if value == nil or not ns.Game.Readable(value) then return nil end
	return value
end

-- The solver: where the lines of sight from several known marks meet.
do
	local Solver = {}
	ns.SightSolver = Solver

	local PI = math.pi
	local EYE_HEIGHT = 1.6
	local MIN_OBSERVATIONS = 3
	local MAX_ERROR = 5
	local OUTLIER_ERROR = 9
	local MAX_EVALUATIONS = 1000

	local function finite(value)
		return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
	end

	local function angle(value)
		return (value + PI) % (2 * PI) - PI
	end

	local function clamp(value, low, high)
		if value < low then return low end
		if value > high then return high end
		return value
	end

	local function valid(sample)
		return finite(sample.x) and finite(sample.y) and finite(sample.z)
			and finite(sample.right) and finite(sample.up) and finite(sample.zoom)
			and sample.zoom >= 0
	end

	local function intersection(a, b, c, d, e, f, r, s, t)
		local trace = a + d + f
		local determinant = a * (d * f - e * e) - b * (b * f - c * e) + c * (b * e - c * d)
		if trace <= 1e-9 or math.abs(determinant) <= trace * trace * trace * 1e-8 then return nil end
		local x = (r * (d * f - e * e) + s * (c * e - b * f) + t * (b * e - c * d)) / determinant
		local y = (r * (c * e - b * f) + s * (a * f - c * c) + t * (b * c - a * e)) / determinant
		local z = (r * (b * e - c * d) + s * (b * c - a * e) + t * (a * d - b * b)) / determinant
		if not finite(x) or not finite(y) or not finite(z) then return nil end
		return x, y, z
	end

	local function evaluate(context, yaw, pitch)
		local cy, sy = math.cos(yaw), math.sin(yaw)
		local cp, sp = math.cos(pitch), math.sin(pitch)
		local fx, fy, fz = cp * cy, cp * sy, -sp
		local ux, uy, uz = sp * cy, sp * sy, cp
		local a, b, c, d, e, f, r, s, t = 0, 0, 0, 0, 0, 0, 0, 0, 0
		local samples = context.samples
		for i = 1, #samples do
			local sample = samples[i]
			local right, up = sample.right, sample.up
			local dx = fx + right * sy + up * ux
			local dy = fy - right * cy + up * uy
			local dz = fz + up * uz
			local length = math.sqrt(dx * dx + dy * dy + dz * dz)
			if length < 1e-9 then return nil end
			dx, dy, dz = dx / length, dy / length, dz / length
			local x, y, z = sample.x - context.ox, sample.y - context.oy, sample.z - context.oz
			local dot = dx * x + dy * y + dz * z
			a, b, c = a + 1 - dx * dx, b - dx * dy, c - dx * dz
			d, e, f = d + 1 - dy * dy, e - dy * dz, f + 1 - dz * dz
			r, s, t = r + x - dx * dot, s + y - dy * dot, t + z - dz * dot
		end
		local x, y, z = intersection(a, b, c, d, e, f, r, s, t)
		if not x then return nil end
		x, y, z = x + context.ox, y + context.oy, z + context.oz
		local px, py, pz = x + fx * context.zoom, y + fy * context.zoom, z + fz * context.zoom - EYE_HEIGHT
		local bounds = context.bounds
		local penalty = 0
		if bounds then
			local margin = bounds.margin or 120
			local over = math.max((bounds.minX or -math.huge) - margin - px, 0,
				px - (bounds.maxX or math.huge) - margin)
			local away = math.max((bounds.minY or -math.huge) - margin - py, 0,
				py - (bounds.maxY or math.huge) - margin)
			penalty = over * over + away * away
			if bounds.z and bounds.tall then
				local height = math.max(math.abs(pz - bounds.z) - bounds.tall, 0)
				penalty = penalty + height * height
			end
		end
		local previous = context.previous
		if previous then
			penalty = penalty + 0.000002 * ((px - previous.x) ^ 2 + (py - previous.y) ^ 2)
				+ 0.0000005 * (pz - previous.z) ^ 2
		end
		local total = 0
		for i = 1, #samples do
			local sample = samples[i]
			local vx, vy, vz = sample.x - x, sample.y - y, sample.z - z
			local right, up = sample.right, sample.up
			local dx, dy, dz = fx + right * sy + up * ux, fy - right * cy + up * uy, fz + up * uz
			local length = math.sqrt(dx * dx + dy * dy + dz * dz)
			local along = (vx * dx + vy * dy + vz * dz) / length
			local squared = math.max(0, vx * vx + vy * vy + vz * vz - along * along)
			if sample.clamped then along = math.abs(along) end
			local error = math.abs(math.atan2(math.sqrt(squared), along)) * context.focal
			total = total + math.min(error * error, 6400)
		end
		return total / #samples + penalty * 20, px, py, pz
	end

	local function measured(context, pose)
		local cy, sy = math.cos(pose.yaw), math.sin(pose.yaw)
		local cp, sp = math.cos(pose.pitch), math.sin(pose.pitch)
		local fx, fy, fz = cp * cy, cp * sy, -sp
		local ux, uy, uz = sp * cy, sp * sy, cp
		local x = pose.x - fx * pose.zoom
		local y = pose.y - fy * pose.zoom
		local z = pose.z + EYE_HEIGHT - fz * pose.zoom
		local total, count, outliers = 0, 0, 0
		for i = 1, #context.samples do
			local sample = context.samples[i]
			local vx, vy, vz = sample.x - x, sample.y - y, sample.z - z
			local right, up = sample.right, sample.up
			local dx, dy, dz = fx + right * sy + up * ux, fy - right * cy + up * uy, fz + up * uz
			local length = math.sqrt(dx * dx + dy * dy + dz * dz)
			local along = (vx * dx + vy * dy + vz * dz) / length
			local across = math.sqrt(math.max(0, vx * vx + vy * vy + vz * vz - along * along))
			if sample.clamped then along = math.abs(along) end
			local error = math.abs(math.atan2(across, along)) * context.focal
			if error <= OUTLIER_ERROR then
				total, count = total + error * error, count + 1
			else
				outliers = outliers + 1
			end
		end
		if count < MIN_OBSERVATIONS or count * 5 < #context.samples * 3 then return nil end
		local error = math.sqrt(total / count)
		if error > MAX_ERROR then return nil end
		pose.error, pose.count, pose.outliers = error, count, outliers
		return pose
	end

	local function estimate(context, sample)
		local x, y, z = context.hint.x, context.hint.y, context.hint.z
		local pitch0 = context.previous and context.previous.pitch or math.rad(20)
		local yaw = Solver.YawAt(sample, x, y, z, pitch0) or 0
		local horizontal = math.sqrt((sample.x - x) ^ 2 + (sample.y - y) ^ 2)
		local elevation = math.atan2(sample.z - z - EYE_HEIGHT, math.max(horizontal, 1))
		local pitch = math.atan2(sample.up, math.sqrt(1 + sample.right * sample.right)) - elevation
		return yaw, clamp(pitch, math.rad(-80), math.rad(80))
	end

	function Solver.YawAt(sample, x, y, z, pitch, nearYaw)
		if not valid(sample) or not finite(x) or not finite(y) then return nil end
		local dx, dy = sample.x - x, sample.y - y
		local bearing = math.atan2(dy, dx)
		if not finite(z) or not finite(pitch) then return angle(bearing + math.atan(sample.right)) end
		local horizontal = math.sqrt(dx * dx + dy * dy)
		if horizontal < 1e-8 then return nil end
		local dz = sample.z - z - EYE_HEIGHT
		local cp, sp = math.cos(pitch), math.sin(pitch)
		local a = sample.right
		local radius = horizontal * math.sqrt(1 + a * a * cp * cp)
		local ratio = clamp(a * (sample.zoom - sp * dz) / radius, -1, 1)
		local phase = math.atan(a * cp)
		local offset = math.asin(ratio)
		local roots = { phase + offset, phase + PI - offset }
		local first, second = angle(bearing + roots[1]), angle(bearing + roots[2])
		if finite(nearYaw) then
			if math.abs(angle(second - nearYaw)) < math.abs(angle(first - nearYaw)) then return second end
			return first
		end
		local firstDepth = cp * horizontal * math.cos(roots[1]) - sp * dz + sample.zoom
		local secondDepth = cp * horizontal * math.cos(roots[2]) - sp * dz + sample.zoom
		if secondDepth > 0 and firstDepth <= 0 then return second end
		return first
	end

	local function search(context)
		local ranked = {}
		local evaluations = 0
		local limit = context.previous and 500 or MAX_EVALUATIONS
		local function consider(yaw, pitch, step)
			if evaluations >= limit then return nil end
			yaw, pitch = angle(yaw), clamp(pitch, math.rad(-80), math.rad(80))
			local score, x, y, z = evaluate(context, yaw, pitch)
			evaluations = evaluations + 1
			coroutine.yield()
			if not score then return nil end
			local candidate = { yaw = yaw, pitch = pitch, step = step or math.rad(12),
				score = score, x = x, y = y, z = z, zoom = context.zoom }
			local at = #ranked + 1
			for i = 1, #ranked do
				if score < ranked[i].score then at = i break end
			end
			table.insert(ranked, at, candidate)
			if #ranked > 32 then table.remove(ranked) end
			return candidate
		end
		if context.previous then
			consider(context.previous.yaw or 0, context.previous.pitch or 0, math.rad(4))
		end
		for i = 1, #context.samples do
			local yaw, pitch = estimate(context, context.samples[i])
			consider(yaw, pitch)
			consider(yaw, pitch + math.rad(12))
			consider(yaw, pitch - math.rad(12))
		end
		if not ranked[1] or ranked[1].score > 16 then
			for pitch = -10, 70, 20 do
				for part = 0, 15 do
					consider(-PI + part * PI / 8, math.rad(pitch), math.rad(16))
				end
			end
		end
		local best
		local seeds = {}
		local wanted = context.previous and 2 or 6
		for i = 1, #ranked do
			local candidate, distinct = ranked[i], true
			for j = 1, #seeds do
				if math.abs(angle(candidate.yaw - seeds[j].yaw)) < math.rad(15)
					and math.abs(candidate.pitch - seeds[j].pitch) < math.rad(15) then
					distinct = false
					break
				end
			end
			if distinct then seeds[#seeds + 1] = candidate end
			if #seeds >= wanted then break end
		end
		if #seeds == 0 and ranked[1] then seeds[1] = ranked[1] end
		for i = 1, #seeds do
			local current = seeds[i]
			best = not best and current or best.score < current.score and best or current
			local step = current.step
			local attempts = 0
			while step > math.rad(0.005) and attempts < 48 and evaluations < limit do
				local winner = current
				for direction = 0, 7 do
					local turn = direction * PI / 4
					local candidate = consider(current.yaw + math.cos(turn) * step,
						current.pitch + math.sin(turn) * step * 0.75, step)
					if candidate and candidate.score < winner.score then winner = candidate end
				end
				if winner ~= current then
					current = winner
					if not best or current.score < best.score then best = current end
				else
					step = step * 0.5
				end
				attempts = attempts + 1
				if current.score < 1e-6 then break end
			end
			if best and best.score < 1e-6 then break end
		end
		if not best then return nil, "no geometric solution", evaluations end
		best.evaluations = evaluations
		return measured(context, best), best and "ok" or "inconsistent observations", evaluations
	end

	function Solver.Start(samples, geometry, hint, previous)
		local context = { samples = {}, focal = geometry.focal, zoom = geometry.zoom or 0,
			hint = hint, previous = previous, bounds = hint }
		if not finite(context.focal) or context.focal < 20 or #samples < MIN_OBSERVATIONS then return nil end
		local zoomCount = 0
		for i = 1, #samples do
			local sample = samples[i]
			if valid(sample) and math.abs(sample.zoom - context.zoom) <= 0.1 then
				context.samples[#context.samples + 1] = sample
				zoomCount = zoomCount + 1
			end
		end
		if zoomCount < MIN_OBSERVATIONS then return nil end
		context.ox, context.oy, context.oz = hint.x, hint.y, hint.z or 0
		local task = { pulses = 0 }
		task.thread = coroutine.create(function()
			local pose, reason, evaluations = search(context)
			task.result, task.reason, task.evaluations = pose, reason, evaluations
		end)
		return task
	end

	function Solver.Step(task, budget)
		if not task or task.done then return task and task.result or nil end
		local started = debugprofilestop and debugprofilestop() or nil
		repeat
			local ok, failure = coroutine.resume(task.thread)
			task.pulses = task.pulses + 1
			if not ok then
				task.done, task.error, task.thread = true, tostring(failure), nil
				return nil
			end
			if coroutine.status(task.thread) == "dead" then
				task.done, task.thread = true, nil
				return task.result
			end
		until not started or debugprofilestop() - started >= clamp(budget or 1.25, 0.25, 2)
		return nil
	end

	Solver.WrapAngle = angle
	Solver.EyeHeight = EYE_HEIGHT
end

-- The camera: what the game says about the screen, and a mark seen on it.
do
	local Projection = {}
	ns.SightView = Projection

	local Solver = ns.SightSolver

	local function call(fn, ...)
		if type(fn) ~= "function" then return nil end
		local values = { pcall(fn, ...) }
		if not values[1] then return nil end
		return unpack(values, 2)
	end

	function Projection.Geometry()
		local nav = call(C_Navigation and C_Navigation.GetFrame)
		if not nav or not WorldFrame then return nil end
		local size = safe(call(nav.GetSize, nav))
		if size == nil and issecretvalue and issecretvalue(call(nav.GetSize, nav)) then return false end
		local width = safe(call(WorldFrame.GetWidth, WorldFrame))
		local height = safe(call(WorldFrame.GetHeight, WorldFrame))
		local cx, cy = call(WorldFrame.GetCenter, WorldFrame)
		cx, cy = safe(cx), safe(cy)
		if type(width) ~= "number" or type(height) ~= "number" or width <= 0 or height <= 0 then return nil end
		local worldScale = safe(call(WorldFrame.GetEffectiveScale, WorldFrame)) or 1
		local navScale = safe(call(nav.GetEffectiveScale, nav)) or 1
		local fov = tonumber(safe(call(GetCVar, "cameraFov"))) or 90
		local vertical = math.tan(math.rad(fov) * 0.3)
		if vertical <= 0 then return nil end
		return { w = width, h = height, cx = cx or width / 2, cy = cy or height / 2,
			mark = (type(size) == "number" and size > 0 and size or 16) * navScale / worldScale,
			markerScale = navScale / worldScale, focal = height / (2 * vertical), vertical = vertical,
			zoom = safe(call(GetCameraZoom)) or 0 }
	end

	function Projection.Project(pose, sample, geometry)
		local cy, sy = math.cos(pose[4]), math.sin(pose[4])
		local cp, sp = math.cos(pose[5]), math.sin(pose[5])
		local zoom = sample.zoom or 0
		local fx, fy, fz = cp * cy, cp * sy, -sp
		local ux, uy, uz = sp * cy, sp * sy, cp
		local dx = sample.xw - (pose[1] - fx * zoom)
		local dy = sample.yw - (pose[2] - fy * zoom)
		local dz = sample.zw - (pose[3] + Solver.EyeHeight - fz * zoom)
		local depth = dx * fx + dy * fy + dz * fz
		if math.abs(depth) < 1e-8 then return nil end
		local right = dx * sy - dy * cy
		local up = dx * ux + dy * uy + dz * uz
		local scale = geometry.markerScale or 1
		return (geometry.cx + right * geometry.focal / depth) / scale,
			(geometry.cy + up * geometry.focal / depth) / scale
	end

	local function convert(samples, geometry, previous)
		local out = {}
		local newest, oldest = samples[1] and samples[1].t or 0, samples[1] and samples[1].t or 0
		local reference = 1
		for i = 1, #samples do
			local t = samples[i].t or newest
			if t > newest then newest, reference = t, i end
			oldest = math.min(oldest, t)
			local sample = samples[i]
			local scale = geometry.markerScale or 1
			out[i] = { id = sample.id, x = sample.xw, y = sample.yw, z = sample.zw,
				right = (sample.x * scale - geometry.cx) / geometry.focal,
				up = (sample.y * scale - geometry.cy) / geometry.focal,
				zoom = sample.zoom or geometry.zoom or 0, clamped = sample.kind ~= "free" }
		end
		local vx, vy = previous and previous.vx or 0, previous and previous.vy or 0
		local current
		if previous and previous.pitch and newest - oldest > 1e-6 then
			local at = previous.at or newest
			local pitch = previous.pitch
			local cp, sp = math.cos(pitch), math.sin(pitch)
			-- how far the camera had turned at each sample: with it a walk is not taken for a turn
			local turned = samples[reference].turned
			for i = 1, #samples do if not samples[i].turned then turned = nil end end
			local function yawAt(sample, t, i)
				if turned then return previous[4] + samples[i].turned - turned end
				local x = previous[1] + vx * (t - at)
				local y = previous[2] + vy * (t - at)
				return Solver.YawAt(sample, x, y, previous[3], pitch, previous[4])
			end
			local targetYaw = yawAt(out[reference], newest, reference)
			if targetYaw then
				local targetCy, targetSy = math.cos(targetYaw), math.sin(targetYaw)
				for i = 1, #out do
					local sample = out[i]
					local t = samples[i].t or newest
					local sourceYaw = yawAt(sample, t, i)
					if sourceYaw then
						local sourceCy, sourceSy = math.cos(sourceYaw), math.sin(sourceYaw)
						local a, b = sample.right, sample.up
						local dx = cp * sourceCy + a * sourceSy + b * sp * sourceCy
						local dy = cp * sourceSy - a * sourceCy + b * sp * sourceSy
						local dz = b * cp - sp
						local depth = cp * targetCy * dx + cp * targetSy * dy - sp * dz
						if math.abs(depth) > 1e-8 then
							sample.right = (dx * targetSy - dy * targetCy) / depth
							sample.up = (dx * sp * targetCy + dy * sp * targetSy + dz * cp) / depth
						end
					end
				end
				current = { x = previous[1] + vx * (newest - at), y = previous[2] + vy * (newest - at),
					z = previous[3], yaw = targetYaw, pitch = pitch, vx = vx, vy = vy, at = newest }
			end
		end
		for i = 1, #out do
			local dt = newest - (samples[i].t or newest)
			out[i].x = out[i].x + vx * dt
			out[i].y = out[i].y + vy * dt
		end
		return out, current
	end

	function Projection.Start(samples, geometry, hint, previous)
		if not geometry or not hint then return nil end
		geometry.zoom = samples[1] and samples[1].zoom or geometry.zoom or 0
		local old = previous and { previous[1], previous[2], previous[3], previous[4], previous[5],
			x = previous[1], y = previous[2], z = previous[3], yaw = previous[4], pitch = previous[5],
			vx = previous.vx, vy = previous.vy, at = previous.at } or nil
		local converted, current = convert(samples, geometry, old)
		local inner = Solver.Start(converted, geometry, hint, current or old)
		if not inner then return nil end
		return { inner = inner, count = #samples, pulses = 0 }
	end

	function Projection.Step(search, budget)
		if not search or search.done then return nil end
		local inner = search.inner
		local pose = Solver.Step(inner, budget)
		search.pulses = inner.pulses
		if inner.error then search.done, search.error = true, inner.error return nil end
		if not inner.done then return nil end
		search.done = true
		if not pose then return nil end
		return pose.x, pose.y, pose.z, pose.yaw, pose.pitch, pose.error, pose.count
	end

	function Projection.Solve(samples, geometry, hint, previous)
		local search = Projection.Start(samples, geometry, hint, previous)
		if not search then return nil end
		local a, b, c, d, e, f, g
		while not search.done and search.pulses < 5000 do
			a, b, c, d, e, f, g = Projection.Step(search, 1000)
		end
		return a, b, c, d, e, f, g
	end

	Projection.Wrap = Solver.WrapAngle
end

-- The filter: a new place is believed when it fits the last one, a jump only twice.
do
	local Filter = {}
	ns.SightFilter = Filter

	local MAX_SPEED = 14
	local PREDICT_FOR = 0.16
	local CONFIRM_WITHIN = 6

	local function finite(value)
		return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
	end

	local function distance(a, b)
		return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
	end

	local Model = {}
	Model.__index = Model

	function Filter:New()
		return setmetatable({ moving = false }, Model)
	end

	function Model:SetMoving(on, t)
		on = on == true
		if self.moving == on then return end
		if self.pose and not on then
			local x, y, z = self:Predict(t)
			self.pose.x, self.pose.y, self.pose.z, self.pose.at = x, y, z, t
			self.pose.vx, self.pose.vy = 0, 0
		end
		self.moving, self.pending = on, nil
	end

	function Model:Speed()
		local speed = safe(GetUnitSpeed and GetUnitSpeed("player"))
		if finite(speed) and speed >= 0 then self.speed = math.min(speed, MAX_SPEED) end
		return self.speed or (self.moving and 7 or 0)
	end

	function Model:Velocity()
		local pose = self.pose
		return pose and pose.vx or 0, pose and pose.vy or 0, pose and pose.at or nil
	end

	function Model:Predict(t)
		local p = self.pose
		if not p then return nil end
		if not self.moving then return p.x, p.y, p.z end
		local dt = math.max(0, math.min((t or p.at) - p.at, PREDICT_FOR))
		return p.x + (p.vx or 0) * dt, p.y + (p.vy or 0) * dt, p.z
	end

	function Model:Commit(raw, t)
		local old = self.pose
		local vx, vy = old and old.vx or 0, old and old.vy or 0
		if old and self.moving then
			local dt = t - (old.fixAt or old.at)
			if dt >= 0.04 and dt <= 1 then
				local blend = dt / (dt + 0.18)
				vx = vx * (1 - blend) + (raw.x - old.x) / dt * blend
				vy = vy * (1 - blend) + (raw.y - old.y) / dt * blend
				local speed = math.sqrt(vx * vx + vy * vy)
				local limit = math.max(2, math.min(MAX_SPEED, self:Speed() * 1.3 + 1))
				if speed > limit then vx, vy = vx * limit / speed, vy * limit / speed end
			end
		else
			vx, vy = 0, 0
		end
		self.pending = nil
		self.pose = { x = raw.x, y = raw.y, z = raw.z, yaw = raw.yaw, pitch = raw.pitch, zoom = raw.zoom,
			at = t, fixAt = t, vx = vx, vy = vy, error = raw.error, count = raw.count }
		return self.pose
	end

	function Model:Accept(raw, t)
		raw.error = raw.error or raw.residual
		for _, key in ipairs({ "x", "y", "z", "yaw", "pitch", "zoom", "error", "count" }) do
			if not finite(raw[key]) then return nil, "invalid" end
		end
		if raw.count < 3 or raw.error < 0 or raw.error > 5 or raw.zoom < 0 then return nil, "invalid" end
		local current = self.pose
		if not current then
			return self:Commit(raw, t), true
		end
		local dt = math.max(0, math.min(t - (current.fixAt or current.at), 1.5))
		local px, py, pz = self:Predict(t)
		local flat = math.sqrt((raw.x - px) ^ 2 + (raw.y - py) ^ 2)
		local speed = self:Speed()
		local allowed = 2 + speed * dt + math.min(raw.error * 0.3, 2)
		local vertical = 3 + 5 * dt + math.min(raw.error * 0.4, 2)
		if flat <= allowed and math.abs(raw.z - pz) <= vertical then
			return self:Commit(raw, t), true
		end
		local pending = self.pending
		-- a runner has gone on since the place that waits (the original does not count that)
		local gone = pending and self.moving and speed * math.min(t - pending.at, 1) or 0
		local tolerance = math.max(2.5, speed * 0.22 + 1) + gone
		if pending and t - pending.at <= CONFIRM_WITHIN and t > pending.seen
			and distance(raw, pending) <= tolerance and math.abs(raw.z - pending.z) <= 5 then
			return self:Commit(raw, t), true
		end
		if not pending or t - pending.at > CONFIRM_WITHIN or distance(raw, pending) > tolerance then
			self.pending = { x = raw.x, y = raw.y, z = raw.z, at = t, seen = t }
		else
			self.pending.seen = t
		end
		return nil, "jump"
	end
end

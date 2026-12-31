local _, ns = ...
local K = ns.Kit

-- Drives the game's own in-world navigation marker (a super-tracked user waypoint) for what is drawn on the ground.
-- Taken from NodeRadar 3.25.1, Copyright (C) 2026 ThPi, GPL-3.0-or-later, after Guidelime Pathfinder's Nav/Marker.lua
-- (Guidelime Pathfinder 0.8.0 by Jag, GPL-3.0-or-later); changed by us: no chat lines (Marker.Why says who took over),
-- a pin is taken away only while it is ours, the rings alone never take the game's navigation from a pin or a quest,
-- and what the player had is noted once for the loop's own pin (Loop.lua) and this marker together (note) and given
-- back when the last of them is done. The game draws
-- the waypoint at the player's own height whatever height it is given, and says where on the screen: the one world
-- point the game projects for an add-on. The ground dots (K.GroundDots) solve the camera from it, so its picture
-- (the diamond and its distance) is hidden while it is ours, and it is only an anchor: a point of the route ahead of
-- the player, moved on before the player gets near it, so the game never counts it as reached (nothing of the game's
-- marker code is replaced or written to: that would taint it, and tainted code fails on hidden values in combat).
-- The anchor has to be on screen: the game only says where it draws a waypoint it can show, and the dots need
-- that. So it is the point of the route nearest ANCHOR yards ahead that the camera can see (GroundDots.WouldShow),
-- which on a way that turns is often nearer or farther than that; it is moved when the game cannot show it, before it
-- leaves the screen, and when the dots' camera check asks for another look (GroundDots.WantsLook). With the camera
-- turned away from the way on, no such point of the route is on screen: the anchor is then a point straight ahead
-- of the camera, beside the route (Marker.beside), until a point of the route can be seen again.
-- A far flight point the game shows on the screen serves better than any anchor: from a point a thousand yards off the
-- screen tells the way the camera looks alone, whatever its distance (measured: the game draws a flight point at its
-- own height and measures the distance to it in 3D). So while one of the continent's flight points (the ground
-- data's) is in view, the game navigates to it (super-tracked as a map pin) instead, and the waypoint is cleared; the
-- anchor ahead comes back where none is.
-- A waypoint we did not place that appears while it draws (the player's own map pin, another addon's) takes over: the
-- marker stands back until it is gone (Marker.OnWaypointUpdated); so does a quest the player tracks while it draws,
-- until it is no longer tracked. The player's map pin and tracked quest from before a loop was drawn are kept
-- (K.Saved().kept, for a session that ends without a logout) and given back when it stands down.

local Marker = {}
K.GroundMarker = Marker

local function plain(v) return not K.IsSecret(v) and v ~= nil end
local abs, sqrt, atan2, rad, sin, cos = math.abs, math.sqrt, math.atan2, math.rad, math.sin, math.cos
local own        -- {m = uiMapID, x, y} of the waypoint this addon placed
local override   -- another waypoint or a tracked quest took over, or the player removed ours: stand back until it is gone
local kept       -- what the player had before the marker took the game's navigation: {m, x, y, tracked, quest}
local restoring  -- the player's map pin is being put back (the game reports the change inside the call)
local TOLERANCE = 2e-3
local looked = -100
local ANCHOR, ANCHOR_MIN, ANCHOR_MAX = 35, 18, 70 -- yards ahead the anchor is put; nearer or farther than these it moves
-- yards between the route points tried as anchors and the farthest along the route; how far from the screen's edges
-- (a share of its size) a new anchor must be, and the old one may get before it is moved; seconds an anchor is left
-- alone after it was put; yards a second look's anchor must differ in distance (the dots tell the two spots apart by
-- the game's distance); the distances along tried in turn where the camera is not known, and seconds between rounds
local ANCHOR_STEP, ANCHOR_FAR, INSET, KEEP_INSET, SETTLE, LOOK_APART = 4, 90, 0.15, 0.04, 0.3, 5
-- An anchor nearer than the camera has two cameras that put it on the same spot, the real one and its mirror looking
-- back (GroundDots.solveCamera picks the one nearer the facing, not always the real one: every frame of a recording
-- with no dot on the screen had the anchor nearer than the camera zoomed out to 29 yards). So the anchor is at least
-- CAMERA_CLEAR yards farther off than the camera's zoom, and aimed MIN_TO_AIM yards past that; never nearer than
-- ANCHOR_MIN, and not so near ANCHOR_MAX that no room is left. (The frames after a move, before the game shows it
-- there, are bridged by the last camera: GroundDots' MOVE_GRACE.)
-- A camera tilted far down shows no spot at the player's height that far off (GroundDots.FarthestShown): then the
-- anchor may come to STEEP_ROOM yards inside the farthest one shown, not nearer than STEEP_MIN; the dots tell the
-- mirror apart there by keeping to the camera solved a moment before (GroundDots.solveCamera).
local CAMERA_CLEAR, MIN_TO_AIM, ROOM = 6, 6, 15
local STEEP_ROOM, STEEP_MIN = 10, 10
local function reach()
	local zoom = GetCameraZoom()
	zoom = plain(zoom) and zoom or 0
	local near = math.min(math.max(ANCHOR_MIN, zoom + CAMERA_CLEAR), ANCHOR_MAX - ROOM)
	local far = K.GroundDots.FarthestShown(KEEP_INSET)
	if far and far - STEEP_ROOM < near then near = math.max(STEEP_MIN, far - STEEP_ROOM) end
	return near, math.max(ANCHOR, near + MIN_TO_AIM)
end
-- seconds between the tries for an anchor the game cannot show (it says where it draws a moved waypoint within a frame
-- or two: a recording took 1.2 s to find one again at Pathfinder's SETTLE between them)
local BLIND_SETTLE = 0.15
local INSETS = { INSET, KEEP_INSET }
-- (the last ones nearer than the camera's zoom: a camera tilted far down shows nothing farther, and no camera solved
-- yet tells how far it shows)
local BLIND, BLIND_WAIT = { 35, 22, 50, 70, 15, 11 }, 1.5
-- degrees the camera may be turned from an anchor the game cannot show, tried in turn before the usual spots (to the
-- side the game holds the waypoint at; either side in turn where it does not say)
local TURNS = { 55, 85, 120, 160 }
local blind, blindAt = 0, -100
local REACHED = 14 -- yards from the waypoint within which its going away is the game's doing (reached), not the player's
-- Far flight points: yards across the ground they are at least; how far inside the screen's edges (a share of its
-- size) a new one must be, and one in use may get before another takes over; seconds between looks for one while
-- the anchor serves, and a flight point the game did not show is passed over
local FAR_MIN, FAR_INSET, FAR_KEEP, FAR_LOOK, FAR_PASS, FAR_FIT = 150, 0.12, 0.03, 1, 10, 1.5
local TAXI_PIN = Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode or 2
local farLooked, farPassed = -100, {}

-- the map the waypoint goes on: of the player's map and the ones it lies in, the first that holds (x, y) and takes
-- a waypoint; m, its x and y (0..1)
local function mapPointFor(x, y)
	local m = C_Map.GetBestMapForUnit("player")
	for _ = 1, 6 do
		if not m or m == 0 then return end
		local top, left, bottom, right = K.ZoneFrame(m)
		if top and left ~= right and top ~= bottom then
			local mx, my = (left - x) / (left - right), (top - y) / (top - bottom)
			if mx >= 0 and mx <= 1 and my >= 0 and my <= 1 and C_Map.CanSetUserWaypointOnMap(m) then
				return m, mx, my
			end
		end
		local info = C_Map.GetMapInfo(m)
		m = info and info.parentMapID
	end
end

local function isOwn(wp)
	return own and wp and wp.uiMapID == own.m and abs(wp.position.x - own.x) < TOLERANCE and abs(wp.position.y - own.y) < TOLERANCE
end

-- whether it is the pin of the loop followed (Loop.lua)
local function isLoopPin(wp)
	local pin = ns.Pinned()
	return pin and wp and wp.uiMapID == pin[1] and abs(wp.position.x - pin[2]) < TOLERANCE and abs(wp.position.y - pin[3]) < TOLERANCE
end

-- whether the game navigates to the far flight point in use
local function farTracked()
	local far = Marker.far
	if not far or not C_SuperTrack.GetSuperTrackedMapPin then return false end
	local kind, id = C_SuperTrack.GetSuperTrackedMapPin()
	return kind == TAXI_PIN and id == far.id
end

function Marker.IsActive()
	if Marker.far then return farTracked() end
	return own ~= nil and C_SuperTrack.IsSuperTrackingUserWaypoint() and isOwn(C_Map.GetUserWaypoint())
end

local function trackedQuest()
	local q = C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
	return plain(q) and q ~= 0 and q or nil
end

-- a pin of the world map the player navigates to (a flight point, a place): its kind and id; nil for none or our own
-- far flight point
local function trackedPin()
	if not C_SuperTrack.GetSuperTrackedMapPin then return end
	local kind, id = C_SuperTrack.GetSuperTrackedMapPin()
	if not plain(kind) or not plain(id) then return end
	if Marker.far and kind == TAXI_PIN and id == Marker.far.id then return end
	return kind, id
end

-- Dungeon Journal's arrow tracks flight points of its own while it measures: it gives the player's tracking back first,
-- so ours never notes one of them, nor what we give back is lost
local function trackingBack()
	local f = GulliHUD and GulliHUD.trackingBack
	if type(f) == "function" then pcall(f) end
end

local function forget()
	kept = nil
	local saved = K.Saved()
	if saved then saved.kept = nil end
end

-- Before a waypoint of ours goes on the map, the loop's own or the marker's: the player's map pin, whether it was
-- navigated to, the tracked quest and map pin. A pin the player set since is noted in place of the one before.
local function note()
	local wp = C_Map.GetUserWaypoint()
	local theirs = wp and plain(wp.uiMapID) and plain(wp.position.x) and plain(wp.position.y) and not isOwn(wp)
		and not isLoopPin(wp) and not ns.IsStopPin(wp.uiMapID, wp.position.x, wp.position.y)
	if kept and not theirs then return end
	trackingBack()
	if not kept then
		kept = { own = {}, quest = trackedQuest() }
		kept.pinKind, kept.pinId = trackedPin()
	end
	if theirs then
		kept.m, kept.x, kept.y = wp.uiMapID, wp.position.x, wp.position.y
		kept.tracked = C_SuperTrack.IsSuperTrackingUserWaypoint and C_SuperTrack.IsSuperTrackingUserWaypoint() == true
	end
	local saved = K.Saved()
	if saved then saved.kept = kept end
end
function ns.NoteWaypoint()
	if C_Map and C_Map.GetUserWaypoint and C_SuperTrack then note() end
end

local function take()
	note()
	restoring = true
	ns.DropPin() -- the loop's own pin makes room
	restoring = false
end

-- A quest the game would navigate to before ours (a quest outranks a waypoint): no longer tracked. steered: the quest
-- still tracked after that (nil unless the game refuses), so that only another one counts as the player's pick.
local steered
local function steer()
	if trackedQuest() then C_SuperTrack.SetSuperTrackedQuestID(0) end
	steered = trackedQuest()
end

-- What take kept, back: the map pin where none is (with `replace` ours goes first: it is left over from a session
-- that ended without a logout), navigated to as before, and the quest unless the player tracks another now.
local function giveBack(replace)
	local k = kept
	forget()
	if not k then return end
	trackingBack()
	restoring = true
	if replace and k.own then ns.Game.ClearWaypoint(k.own.m, k.own.x, k.own.y) end
	if k.m and not C_Map.GetUserWaypoint() then
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(k.m, k.x, k.y))
	end
	restoring = false
	if trackedQuest() or trackedPin() then return end
	if k.quest and (not (C_QuestLog and C_QuestLog.IsOnQuest) or C_QuestLog.IsOnQuest(k.quest)) then
		C_SuperTrack.SetSuperTrackedQuestID(k.quest)
	elseif k.pinKind and C_SuperTrack.SetSuperTrackedMapPin then
		C_SuperTrack.SetSuperTrackedMapPin(k.pinKind, k.pinId)
	elseif k.tracked and k.m then
		C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	end
end

-- Puts the super-tracked waypoint on a world point (HereBeDragons coordinates). False if no map takes it.
function Marker.Place(x, y, z)
	local m, mx, my = mapPointFor(x, y)
	if not m then return false end
	take()
	own = { m = m, x = mx, y = my }
	if kept then kept.own = own end
	Marker.before, Marker.at = Marker.at, { x, y, z } -- world spots, for the ground dots
	Marker.moved = GetTime()
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(m, mx, my, z))
	C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	steer()
	return true
end

-- shows or hides the game's picture of the waypoint (its frame's own regions and children: the game sets the
-- frame's alpha itself every frame)
local shown = true
local function gameVisual(show)
	if show == shown then return end
	local f = (C_Navigation.GetFrame and C_Navigation.GetFrame()) or SuperTrackedFrame
	if not f or not f.GetRegions then return end
	shown = show
	pcall(function()
		local a = show and 1 or 0
		for _, r in ipairs({ f:GetRegions() }) do r:SetAlpha(a) end
		for _, c in ipairs({ f:GetChildren() }) do c:SetAlpha(a) end
	end)
end
function Marker.GameVisualHidden() return not shown end

-- the point of the route `along` yards ahead of the player (on past its end, the way the last leg goes)
local function anchor(p, along)
	local at = K.GroundRoute.at
	if not at.x then return end
	local x, y, left, dx, dy = at.x, at.y, along or select(2, reach()), 0, 1
	for i = p.k, p.n do
		local ex, ey = p.x[i] - x, p.y[i] - y
		local L = sqrt(ex * ex + ey * ey)
		if L > 1e-3 then dx, dy = ex / L, ey / L end
		if L >= left then return x + dx * left, y + dy * left end
		left, x, y = left - L, p.x[i], p.y[i]
	end
	return x + dx * left, y + dy * left
end

-- The point of the route the camera can see, as near ANCHOR yards ahead as there is one: x, y; nil when none can be
-- seen (or it cannot be told), by the dots' camera or one looking along `yaw`. Not nearer the player or farther than
-- an anchor may be. With `apart` (a second look
-- for the dots' camera check, the anchor now that far from the player): the one whose distance from the player
-- differs most from it, by LOOK_APART yards at least. (A camera that does not fit is told by two spots that differ:
-- a wrong camera height puts spots at 34 and 40 yards alike, spots at 20 and 40 not; and the dots tell the two
-- spots apart by the game's distance.)
local function seen(p, apart, yaw)
	local pl, Dots = K.GroundRoute.at, K.GroundDots
	if not (pl.x and Dots and Dots.WouldShow) then return end
	local near, aim = reach()
	for _, inset in ipairs(INSETS) do -- well inside the screen if any is, else anywhere on it
		local bx, by, best
		for along = ANCHOR_STEP * 2, ANCHOR_FAR, ANCHOR_STEP do
			local x, y = anchor(p, along)
			local d = sqrt((x - pl.x) ^ 2 + (y - pl.y) ^ 2)
			local score = apart and abs(d - apart) or -abs(along - aim)
			if d >= near + 2 and d <= ANCHOR_MAX - 2 and (not apart or score >= LOOK_APART) and (not best or score > best) then
				local show = Dots.WouldShow(x, y, inset, yaw)
				if show == nil then return end
				if show then bx, by, best = x, y, score end
			end
		end
		if bx then return bx, by end
	end
end

-- A point the way a camera at `yaw` looks that it shows (the game draws its waypoint at the player's height): x, y.
-- The anchor when no point of the route far enough off is on screen (the camera turned away from the way on): only
-- the dots' camera needs it, the part of the route that is on screen is drawn all the same. With `apart`, not within
-- LOOK_APART yards of that distance (a second look).
local BESIDE = { 26, 20, 34, 44, 56, 64, 16, 12 }
local function beside(yaw, apart)
	local pl, Dots = K.GroundRoute.at, K.GroundDots
	if not (yaw and pl.x) then return end
	for _, inset in ipairs(INSETS) do
		local near = reach()
		for _, r in ipairs(BESIDE) do
			local x, y = pl.x + r * sin(yaw), pl.y + r * cos(yaw)
			if r >= near and (not apart or abs(r - apart) >= LOOK_APART) and Dots.WouldShow(x, y, inset, yaw) then return x, y end
		end
	end
end

-- whether the game says it cannot show the waypoint where it is (off the screen, or held at its edge); false where
-- the game does not say (in combat)
local function unseen()
	local N = C_Navigation
	if not (N and N.HasValidScreenPosition and N.WasClampedToScreen) then return false end
	local valid, clamped = N.HasValidScreenPosition(), N.WasClampedToScreen()
	if not plain(valid) or not plain(clamped) then return false end
	return not valid or clamped
end

-- Who has the game's navigation while the marker stands back: "pin" (the player's own map pin or another guide's),
-- "quest" (a tracked quest), "flight" (a pin of the world map the player tracks), "removed" (the player took ours
-- away); nil while it draws.
function Marker.Why()
	if not override then return nil end
	return override:match("^%a+")
end

-- The flight point of the continent farthest off that the camera shows FAR_INSET inside the screen's edges, not `but`
-- and not one passed over: { id, x, y, z }, or nil.
local function farPick(but, now)
	local pl, Dots = K.GroundRoute.at, K.GroundDots
	local z = K.GroundTrack.Z()
	if not (pl.x and pl.instance and z) then return end
	local best, bestD
	for _, n in ipairs(K.Ground.Taxi(pl.instance)) do
		local d = sqrt((n.x - pl.x) ^ 2 + (n.y - pl.y) ^ 2)
		if n ~= but and d >= FAR_MIN and (not bestD or d > bestD) and now - (farPassed[n.id] or -100) > FAR_PASS
				and Dots.WouldShow(n.x, n.y, FAR_INSET, nil, n.z - z) then
			best, bestD = n, d
		end
	end
	return best
end

local function farTrack(n, now)
	local mine = own
	own = nil
	if mine then ns.Game.ClearWaypoint(mine.m, mine.x, mine.y) end
	take()
	Marker.far, Marker.moved = n, now
	C_SuperTrack.SetSuperTrackedMapPin(TAXI_PIN, n.id)
	steer()
end

local function farStop()
	if farTracked() and C_SuperTrack.ClearSuperTrackedMapPin then C_SuperTrack.ClearSuperTrackedMapPin() end
	Marker.far = nil
end

-- The far flight point's turn: true while one is in use (kept, or another taking over); false where the anchor serves.
local function farStep(now)
	if not C_SuperTrack.SetSuperTrackedMapPin then return false end
	local far = Marker.far
	if far then
		if now - (Marker.moved or -100) < SETTLE then return true end
		local z = K.GroundTrack.Z()
		-- (one the dots have not found at the game's distance for a while does not serve either)
		local lost = not farTracked() or unseen() or now - math.max(Marker.moved, K.GroundDots.farFits or -100) > FAR_FIT
		if not lost and z and K.GroundDots.WouldShow(far.x, far.y, FAR_KEEP, nil, far.z - z) ~= false then return true end
		if lost then farPassed[far.id] = now end
		local n = farPick(far, now)
		if n then
			farTrack(n, now)
			return true
		end
		farStop()
		return false
	end
	if now - farLooked < FAR_LOOK then return false end
	farLooked = now
	local n = farPick(nil, now)
	if not n then return false end
	farTrack(n, now)
	return true
end

local function update(p)
	if (override == "quest" or override == "quest before") and not trackedQuest() then override = false end
	if override == "pin before" and not C_Map.GetUserWaypoint() then override = false end
	if (override == "flight" or override == "flight before") and not trackedPin() then override = false end
	-- the rings alone never take a pin (the loop's own neither) or a tracked quest that was there before them
	if p and not p.route and not own and not Marker.far and not override then
		if C_Map.GetUserWaypoint() then
			override = "pin before"
		elseif trackedQuest() then
			override = "quest before"
		elseif trackedPin() then
			override = "flight before"
		end
	end
	if (own or Marker.far) and trackedQuest() and trackedQuest() ~= steered then
		override = "quest"
	elseif (own or Marker.far) and trackedPin() then
		override = "flight"
	end
	-- the player picked something else to go to: that stays, and what was before is not brought back over it
	if (own or Marker.far) and (override == "quest" or override == "flight") then forget() end
	if not p or override then return Marker.Release() end
	local k, now = p.k, GetTime()
	if farStep(now) then return end
	-- an anchor for the camera, kept ahead of the player and on screen
	local at, pl, Dots = Marker.at, K.GroundRoute.at, K.GroundDots
	local x, y, off
	if Marker.pathId == p.id and at and pl.x and own then
		local d = sqrt((at[1] - pl.x) ^ 2 + (at[2] - pl.y) ^ 2)
		if d >= reach() and d <= ANCHOR_MAX then
			-- in range: it stays unless the game cannot show it, it is about to leave the screen, a point of the
			-- route can take over from one beside it, or the dots' camera check wants a second look
			if now - (Marker.moved or -100) < SETTLE then return end
			if unseen() then
				-- The dots' camera says which points are on screen, when it agrees that the anchor is not and has
				-- not just been wrong about one (else the player has turned theirs since it was solved): then
				-- cameras turned further and further from the anchor in turn, then the usual spots, then a pause.
				local yaw
				if blind == 0 and Dots.WouldShow(at[1], at[2], 0) == false then
					blind, blindAt, yaw = 1, now, Dots.Yaw()
				else
					local round = #TURNS + #BLIND
					if blind == 0 then blind = 1 end
					if now - blindAt < ((blind - 1) % round == 0 and blind > 1 and BLIND_WAIT or BLIND_SETTLE) then return end
					local i = (blind - 1) % round + 1
					blind, blindAt = blind + 1, now
					if i <= #TURNS then
						yaw = atan2(at[1] - pl.x, at[2] - pl.y) + (Dots.Side() or (i % 2 == 0 and 1 or -1)) * rad(TURNS[i])
					else
						x, y = anchor(p, math.max(BLIND[i - #TURNS], STEEP_MIN))
					end
				end
				if yaw then
					x, y = seen(p, nil, yaw)
					if not x then x, y = beside(yaw) off = x ~= nil end
				end
			else
				blind = 0
				local leaving = Dots.WouldShow(at[1], at[2], KEEP_INSET) == false
				if Dots.WantsLook(now) then
					x, y = seen(p, d)
					if not x then x, y = beside(Dots.Yaw(), d) off = x ~= nil end
				elseif leaving or Marker.beside then
					x, y = seen(p)
					if not x and leaving then x, y = beside(Dots.Yaw()) off = x ~= nil end
				end
			end
			if not x then return end
		end
	end
	if now - looked < 0.2 then return end -- (a map that takes no waypoint: not every update)
	looked = now
	if not x then x, y = seen(p) end
	-- no point of the route on screen (a hairpin behind the player, the camera turned away): one straight ahead of the
	-- camera, before the point along the route, which may be behind it
	if not x then
		x, y = beside(K.GroundDots.Yaw())
		off = x ~= nil
	end
	if not x then x, y = anchor(p) end
	if x and not Marker.Place(x, y) then x = nil end
	if x or Marker.Place(p.x[k], p.y[k], p.z and p.z[k] or nil) then
		Marker.pathId, Marker.k, Marker.partial, Marker.beside = p.id, k, true, off or false
	end
end

function Marker.Update(p)
	update(p)
	gameVisual(not Marker.IsActive())
end

-- Ours goes; what the player had comes back once no loop needs the game's navigation any more, or at once with `all`.
function Marker.Release(all)
	gameVisual(true)
	farStop()
	local mine = own
	own = nil
	if mine then ns.Game.ClearWaypoint(mine.m, mine.x, mine.y) end
	Marker.pathId, Marker.k = nil, nil
	if all or not ns.Following() then giveBack() end
end

function Marker.ResetOverride()
	override = false
end

-- The game's waypoint changed: another one than ours (the player's map pin, another add-on's) takes over until it is
-- gone; ours gone near it is the game's doing (reached: placed again at the next update), else the player removed it
-- (the marker stands back until a route is followed or the scanning starts anew).
function Marker.OnWaypointUpdated()
	local wp = C_Map.GetUserWaypoint()
	if restoring or isOwn(wp) then return end
	if isLoopPin(wp) then own = nil return end -- ours too: the marker takes it over when it needs it
	if wp then
		if own or Marker.far then forget() end -- (the player wants to go there now)
		own, override = nil, "pin"
		Marker.pathId, Marker.k = nil, nil
		gameVisual(true)
	elseif own then
		local at, pl = Marker.at, K.GroundRoute.at
		local reached = at and pl.x and sqrt((at[1] - pl.x) ^ 2 + (at[2] - pl.y) ^ 2) <= REACHED
		own = nil
		Marker.pathId, Marker.k = nil, nil
		if not reached then
			override = "removed"
		end
	elseif override == "pin" or override == "pin before" then
		override = false
	end
end

-- The game keeps the waypoint over a reload and a logout: ours goes with the session, and one left over from a session
-- that ended without a logout is taken away as the character enters the game.
function ns.GroundLeftover()
	local saved = K.Saved()
	local k = saved and saved.kept
	if type(k) ~= "table" or kept then return end
	kept = k
	giveBack(true)
end

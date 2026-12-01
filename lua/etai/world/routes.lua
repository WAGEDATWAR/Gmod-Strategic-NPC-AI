-- Flank routes (§10.3). A* on the navmesh with the cost of areas the threat
-- can see inflated, toward a goal area that has line of sight to the threat
-- at least FLANK_MIN_ANGLE off the squad's main line of fire. Area centres
-- along the path become waypoints snapped to node-graph ground nodes so the
-- engine NPC can path between them.
local R = {}
ETAI.Routes = R

-- Binary min-heap keyed by .f
local function push(h, item)
	h[#h + 1] = item
	local i = #h
	while i > 1 do
		local p = math.floor(i / 2)
		if h[p].f <= h[i].f then break end
		h[p], h[i] = h[i], h[p]
		i = p
	end
end

local function pop(h)
	local n = #h
	if n == 0 then return nil end
	local top = h[1]
	h[1] = h[n]
	h[n] = nil
	n = n - 1
	local i = 1
	while true do
		local l, r, s = i * 2, i * 2 + 1, i
		if l <= n and h[l].f < h[s].f then s = l end
		if r <= n and h[r].f < h[s].f then s = r end
		if s == i then break end
		h[s], h[i] = h[i], h[s]
		i = s
	end
	return top
end

-- Generic A*. g = { neighbors(id) -> array of ids, cost(a, b), heuristic(a, b) }.
-- Returns array of ids from start to goal, or nil, reason.
function R.AStar(startId, goalId, g, maxExpansions)
	maxExpansions = maxExpansions or 1000
	local open, gScore, came, closed = {}, { [startId] = 0 }, {}, {}
	push(open, { id = startId, f = g.heuristic(startId, goalId) })
	local expansions = 0
	while true do
		local cur = pop(open)
		if not cur then return nil, "no_path" end
		local id = cur.id
		if id == goalId then
			local path = { id }
			while came[id] do
				id = came[id]
				table.insert(path, 1, id)
			end
			return path
		end
		if not closed[id] then
			closed[id] = true
			expansions = expansions + 1
			if expansions > maxExpansions then return nil, "too_far" end
			local nbrs = g.neighbors(id)
			for i = 1, #nbrs do
				local nb = nbrs[i]
				if not closed[nb] then
					local tentative = gScore[id] + g.cost(id, nb)
					if gScore[nb] == nil or tentative < gScore[nb] then
						gScore[nb] = tentative
						came[nb] = id
						push(open, { id = nb, f = tentative + g.heuristic(nb, goalId) })
					end
				end
			end
		end
	end
end

-- Pure goal scoring. Returns score (higher is better) or nil if unusable.
-- angle is measured at the threat between the squad's line and the goal.
function R.ScoreFlankGoal(goalPos, threatPos, squadPos, flankerPos, T)
	local toGoal = goalPos - threatPos
	local toSquad = squadPos - threatPos
	local dist = toGoal:Length2D()
	if dist < T.FLANK_RING_MIN or dist > T.FLANK_RING_MAX then return nil end
	local angle = ETAI.Util.Angle2D(toGoal, toSquad)
	if angle < T.FLANK_MIN_ANGLE then return nil end
	local ringMid = (T.FLANK_RING_MIN + T.FLANK_RING_MAX) * 0.5
	local score = 100
		+ math.min(angle, 120) * 0.5                 -- wider is better, up to 120 deg
		- math.abs(dist - ringMid) * 0.04            -- prefer middle of the ring
		- (goalPos - flankerPos):Length() * 0.03     -- prefer reachable quickly
		- math.abs(goalPos.z - threatPos.z) * 0.1    -- avoid big height changes
	return score
end

-- Simplify a dense list of points: keep points at least `spacing` apart, and
-- always the last one.
function R.Thin(points, spacing)
	local out = {}
	local last
	for i = 1, #points do
		local p = points[i]
		if i == #points or not last or (p - last):Length() >= spacing then
			out[#out + 1] = p
			last = p
		end
	end
	return out
end

-- ---------------------------------------------------------------- engine --

local EYE = Vector(0, 0, 60)
local CHEST = Vector(0, 0, 40)

local function canSee(fromPos, toPos)
	local tr = util.TraceLine({ start = fromPos, endpos = toPos, mask = MASK_SOLID_BRUSHONLY })
	return not tr.Hit
end

-- Plan a flank for one flanker.
-- Returns { goal = Vector, waypoints = {Vector...}, areas = n, exposed = n } or nil, reason.
function R.PlanFlank(flankerPos, threatPos, squadPos, avoidGoals)
	local T = ETAI.Config.T
	local startArea = navmesh.GetNearestNavArea(flankerPos, false, 512, false, true) -- [VERIFY signature]
	local threatArea = navmesh.GetNearestNavArea(threatPos, false, 512, false, true)
	if not IsValid(startArea) or not IsValid(threatArea) then return nil, "no_nav_area" end

	-- 1. Goal: rank candidate areas around the threat, LOS-check the best few.
	local cands = {}
	for _, area in ipairs(navmesh.Find(threatPos, T.FLANK_RING_MAX, 256, 256)) do -- [VERIFY signature]
		local c = area:GetCenter()
		local s = R.ScoreFlankGoal(c, threatPos, squadPos, flankerPos, T)
		if s and avoidGoals then
			for _, g in ipairs(avoidGoals) do
				if (g - c):Length() < 300 then s = s - 60 end -- spread multiple flankers
			end
		end
		if s then cands[#cands + 1] = { area = area, pos = c, score = s } end
	end
	if #cands == 0 then return nil, "no_flank_goal" end
	table.sort(cands, function(a, b) return a.score > b.score end)
	local goal
	for i = 1, math.min(#cands, T.FLANK_GOAL_TRACES) do
		if canSee(cands[i].pos + EYE, threatPos + CHEST) then goal = cands[i]; break end
	end
	if not goal then return nil, "no_flank_goal_los" end

	-- 2. A* with exposure cost. Exposure is a trace from the threat's eye to
	-- each area centre, cached and capped per plan. Navmesh potential
	-- visibility (IsPotentiallyVisible) is the cheaper option once we know
	-- it is populated after nav_generate [VERIFY]; see DEFERRALS.
	local areaById = {}
	local exposure, traces = {}, 0
	local function exposed(area)
		local id = area:GetID()
		local e = exposure[id]
		if e ~= nil then return e end
		if traces >= T.FLANK_MAX_TRACES then return false end
		traces = traces + 1
		e = canSee(threatPos + EYE, area:GetCenter() + CHEST)
		exposure[id] = e
		return e
	end
	areaById[startArea:GetID()] = startArea
	areaById[goal.area:GetID()] = goal.area
	local g = {
		neighbors = function(id)
			local out = {}
			for _, a in ipairs(areaById[id]:GetAdjacentAreas()) do
				local aid = a:GetID()
				areaById[aid] = a
				out[#out + 1] = aid
			end
			return out
		end,
		cost = function(a, b)
			local A, B = areaById[a], areaById[b]
			local bc = B:GetCenter()
			local d = (bc - A:GetCenter()):Length()
			local mult = 1
			if exposed(B) then mult = mult + T.FLANK_EXPOSURE_COST end
			if (bc - threatPos):Length2D() < T.FLANK_NEAR_THREAT then mult = mult + 3 end
			return d * mult
		end,
		heuristic = function(a, b)
			return (areaById[a]:GetCenter() - areaById[b]:GetCenter()):Length()
		end,
	}
	local path, why = R.AStar(startArea:GetID(), goal.area:GetID(), g, T.FLANK_MAX_EXPANSIONS)
	if not path then return nil, why end

	-- 3. Waypoints: area centres, thinned, snapped to ground nodes.
	local pts, nExposed = {}, 0
	for i = 2, #path do
		local a = areaById[path[i]]
		pts[#pts + 1] = a:GetCenter()
		if exposure[path[i]] then nExposed = nExposed + 1 end
	end
	pts[math.max(1, #pts)] = goal.pos -- also covers start area == goal area
	local thin = R.Thin(pts, T.FLANK_WAYPOINT_SPACING)
	for i = 1, #thin do
		thin[i] = ETAI.NodeGraph.Snap(thin[i], 200)
	end
	return { goal = thin[#thin], waypoints = thin, areas = #path, exposed = nExposed, traces = traces }
end

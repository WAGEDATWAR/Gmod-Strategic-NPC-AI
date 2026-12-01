-- suppress_and_flank (§7.2): pin a dug-in threat with suppressors while
-- one or two flankers move along a route the threat can't see, then assault
-- from the side.
--
-- Phases: setup -> telegraph -> execute -> assault -> (done | abort)
--   setup      pick roles, plan a route per flanker, decide the telegraph
--   telegraph  suppressors open fire; flankers wait out the lead time
--   execute    flankers walk waypoints; suppressors keep the threat down and
--              check fire when a flanker nears their lane
--   assault    flankers engage from the side; suppressors lift and shift
--
-- Roles are biases, not puppet strings: each member's mind still decides
-- whether to follow the order, take cover or hunker (pillar 1).
local P = { id = "suppress_and_flank" }
ETAI.Plays = ETAI.Plays or {}
ETAI.Plays.suppress_and_flank = P

-- Pure role picker. cands = { {key, health01, suppression, boldness}... }.
-- Returns set of flanker keys (n of them), best first.
function P.PickFlankers(cands, n)
	local scored = {}
	for i, c in ipairs(cands) do
		scored[i] = { key = c.key, i = i, s = c.health01 * 30 - c.suppression * 0.05 + c.boldness * 20 }
	end
	table.sort(scored, function(a, b)
		if a.s == b.s then return a.i < b.i end
		return a.s > b.s
	end)
	local out = {}
	for i = 1, math.min(n, #scored) do out[i] = scored[i].key end
	return out
end

function P.FlankerCount(alive)
	return alive >= 5 and 2 or 1
end

local function setOrder(st, order)
	st.orderSeq = (st.orderSeq or 0) + 1
	order.seq = st.orderSeq
	st.order = order
end

local function orderStatus(st)
	local act = st.act
	if st.order and act and act.orderSeq == st.order.seq then return act.status, act.reason end
	return nil
end

local function targetDown(ent)
	if not IsValid(ent) then return true end
	if ent:IsPlayer() then return not ent:Alive() end
	return ent:Health() <= 0
end
P.TargetDown = targetDown

local function finish(squad, outcome, reason, now)
	squad.lastPlayResult = { id = P.id, outcome = outcome, reason = reason, t = now }
	-- Aborts back off longer than successes so a squad doesn't loop on a bad flank.
	local T = ETAI.Config.T
	squad.flankCooldownUntil = now + (outcome == "abort" and T.FLANK_COOLDOWN or T.FLANK_COOLDOWN * 0.4)
	squad.ps.finished = true
	ETAI.Debug.SquadReason(squad, P.id .. ":" .. outcome .. ":" .. reason)
end

function P.Enter(squad, now, contact)
	squad.ps = { phase = "setup", started = now, contactEnt = contact.ent, flankers = {}, suppressors = {} }
	for _, npc in ipairs(ETAI.Squads.Alive(squad)) do
		npc.ETAI.role, npc.ETAI.order = nil, nil
	end
end

local function setup(squad, ps, contact, now)
	local alive = ETAI.Squads.Alive(squad)
	local cands = {}
	for i, npc in ipairs(alive) do
		local st = npc.ETAI
		cands[i] = { key = npc, health01 = st.health01 or 1, suppression = st.suppression, boldness = st.profile.boldness }
	end
	local picked = P.PickFlankers(cands, P.FlankerCount(#alive))
	local isFlanker = {}
	for _, npc in ipairs(picked) do isFlanker[npc] = true end

	local supPts = {}
	for _, npc in ipairs(alive) do
		if not isFlanker[npc] then
			supPts[#supPts + 1] = npc:GetPos()
			ps.suppressors[npc] = true
			npc.ETAI.role = "suppressor"
		end
	end
	local squadLine = ETAI.Util.Centroid(supPts) or ETAI.Util.Centroid(ETAI.Squads.Positions(alive))

	local goals = {}
	for _, npc in ipairs(picked) do
		local route, why = ETAI.Routes.PlanFlank(npc:GetPos(), contact.pos, squadLine, goals)
		if route then
			goals[#goals + 1] = route.goal
			ps.flankers[npc] = { route = route, wp = 1, fails = 0 }
			npc.ETAI.role = "flanker"
			ETAI.Debug.Reason(npc, string.format("flank_route:%d wps, %d exposed", #route.waypoints, route.exposed))
		else
			ps.suppressors[npc] = true
			npc.ETAI.role = "suppressor"
			ETAI.Debug.Reason(npc, "flank_route_failed:" .. tostring(why))
		end
	end
	if next(ps.flankers) == nil then return finish(squad, "abort", "no_route", now) end

	ps.telegraph = ETAI.Telegraph.Plan(ETAI.Config.Difficulty01(), math.random())
	ps.goAt = now + ps.telegraph.lead
	ps.phase = "telegraph"
	local barker = next(ps.flankers)
	if ps.telegraph.bark then ETAI.Actuator.Bark(barker, barker.ETAI, "flank") end
	for npc in pairs(ps.suppressors) do
		if IsValid(npc) then setOrder(npc.ETAI, { kind = "suppress", pos = contact.pos }) end
	end
	local anySup = next(ps.suppressors)
	if anySup then ETAI.Actuator.Bark(anySup, anySup.ETAI, "suppress") end
end

local function flankersAdvance(squad, ps, contact)
	local arrived = false
	for npc, f in pairs(ps.flankers) do
		local st = IsValid(npc) and npc.ETAI
		if not st then
			ps.flankers[npc] = nil
		else
			local status, reason = orderStatus(st)
			if not st.order or st.order.kind ~= "move" then
				setOrder(st, { kind = "move", pos = f.route.waypoints[f.wp], style = "run" })
			elseif status == "done" then
				if f.wp >= #f.route.waypoints then
					arrived = true
				else
					f.wp = f.wp + 1
					setOrder(st, { kind = "move", pos = f.route.waypoints[f.wp], style = "run" })
				end
			elseif status == "failed" then
				f.fails = f.fails + 1
				local route = f.fails <= 1 and ETAI.Routes.PlanFlank(npc:GetPos(), contact.pos,
					ETAI.Util.Centroid(ETAI.Squads.Positions(ETAI.Squads.Alive(squad))))
				if route then
					f.route, f.wp = route, 1
					setOrder(st, { kind = "move", pos = route.waypoints[1], style = "run" })
					ETAI.Debug.Reason(npc, "flank_replan:" .. tostring(reason))
				else
					ps.flankers[npc] = nil
					ps.suppressors[npc] = true
					st.role = "suppressor"
					setOrder(st, { kind = "suppress", pos = contact.pos })
					ETAI.Debug.Reason(npc, "flank_dropped:" .. tostring(reason))
				end
			end
		end
	end
	return arrived
end

-- Suppressors keep firing at the believed position and check fire when a
-- flanker is near their fire lane.
local function suppressorsThink(ps, contact)
	local T = ETAI.Config.T
	for npc in pairs(ps.suppressors) do
		local st = IsValid(npc) and npc.ETAI
		if not st then
			ps.suppressors[npc] = nil
		else
			local blocked = false
			local eye = npc:EyePos()
			for f in pairs(ps.flankers) do
				-- Only a flanker downrange counts; one standing beside the shooter is not in the lane.
				if IsValid(f) and (f:GetPos() - npc:GetPos()):Length2D() > T.CHECK_FIRE_RADIUS
					and ETAI.Util.DistPointToSegment(eye, contact.pos, f:GetPos()) < T.CHECK_FIRE_RADIUS then
					blocked = true
					break
				end
			end
			local want = blocked and "hold_fire" or "suppress"
			if not st.order or st.order.kind ~= want then
				setOrder(st, { kind = want, pos = contact.pos })
				if blocked then ETAI.Debug.Reason(npc, "check_fire:flanker_in_lane") end
			else
				st.order.pos = contact.pos -- follow the belief as it updates
			end
		end
	end
end

function P.Think(squad, now)
	local T = ETAI.Config.T
	local ps = squad.ps
	if ps.finished then return end
	local contact = squad.contacts.list[ps.contactEnt]
	if not contact or contact.confidence < T.CONTACT_MIN_CONF then
		return finish(squad, "abort", "lost_contact", now)
	end
	if targetDown(ps.contactEnt) then
		return finish(squad, "done", "target_down", now)
	end
	if now - ps.started > T.FLANK_TIMEOUT then
		return finish(squad, "abort", "timeout", now)
	end
	if #ETAI.Squads.Alive(squad) < 2 then
		return finish(squad, "abort", "squad_too_small", now)
	end

	if ps.phase == "setup" then
		return setup(squad, ps, contact, now)
	end

	suppressorsThink(ps, contact)

	if ps.phase == "telegraph" then
		if now >= ps.goAt then
			ps.phase = "execute"
			local f = next(ps.flankers)
			if f and IsValid(f) then ETAI.Actuator.Bark(f, f.ETAI, "moving") end
		end
		return
	end

	if ps.phase == "execute" then
		if next(ps.flankers) == nil then
			return finish(squad, "abort", "flankers_lost", now)
		end
		if flankersAdvance(squad, ps, contact) then
			ps.phase, ps.assaultAt = "assault", now
			local f = next(ps.flankers)
			if f and IsValid(f) then ETAI.Actuator.Bark(f, f.ETAI, "assault") end
			for npc in pairs(ps.flankers) do
				if IsValid(npc) then setOrder(npc.ETAI, { kind = "engage", ent = contact.ent }) end
			end
		end
		return
	end

	if ps.phase == "assault" then
		-- Lift and shift: after a beat, suppressors stop area fire and fight normally.
		if now - ps.assaultAt > 1.5 then
			for npc in pairs(ps.suppressors) do
				if IsValid(npc) and (not npc.ETAI.order or npc.ETAI.order.kind ~= "engage") then
					setOrder(npc.ETAI, { kind = "engage", ent = contact.ent })
				end
			end
		end
		if now - ps.assaultAt > T.ASSAULT_TIME or targetDown(contact.ent) then
			return finish(squad, "done", "assault_complete", now)
		end
	end
end

function P.Exit(squad)
	for _, npc in ipairs(ETAI.Squads.Alive(squad)) do
		local st = npc.ETAI
		st.role, st.order = nil, nil
		ETAI.Actuator.StopSuppress(npc, st)
	end
	squad.ps = nil
end

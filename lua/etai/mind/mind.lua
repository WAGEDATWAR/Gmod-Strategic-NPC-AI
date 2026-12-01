-- Member mind, prototype cut of §6: no temperament/affect/coping yet (M3).
-- Each member arbitrates between following its play order, engaging, taking
-- cover and hunkering, then the chosen action is carried out by the actuator.
local M = {}
ETAI.Mind = M

local function threatPos(st)
	local squad = st.squad
	local best = squad and ETAI.Contacts.Best(squad.contacts)
	if best and best.confidence >= ETAI.Config.T.CONTACT_MIN_CONF then return best.pos, best.ent end
	return nil
end

local function execOrder(npc, st, order)
	local A = ETAI.Actuator
	local act
	if order.kind == "move" then
		act = A.MoveTo(npc, st, order.pos, order.style or "run", "order")
	elseif order.kind == "suppress" then
		local why
		act, why = A.SuppressArea(npc, st, order.pos)
		if not act then
			-- No fire lane from here: let the engine find one (M4: reposition).
			A.Engage(npc, st, nil)
			act = st.act
			act.status, act.reason, act.failT = "failed", why, ETAI.Util.Now()
		end
	elseif order.kind == "hold_fire" then
		A.StopSuppress(npc, st)
		st.act = { kind = "hold_fire", status = "running" }
		act = st.act
	elseif order.kind == "engage" then
		A.Engage(npc, st, order.ent)
		act = st.act
	end
	if act then act.orderSeq = order.seq end
end

function M.Think(npc, st, now)
	local T = ETAI.Config.T
	local tpos = threatPos(st)
	local inCover = st.act and st.act.tag == "cover" and st.act.status == "done"
	local ctx = {
		role = st.role,
		hasOrder = st.order ~= nil,
		suppression = st.suppression,
		health01 = st.health01 or 1,
		courage = st.profile.courage,
		discipline = st.profile.discipline,
		inCover = inCover,
		hasThreat = tpos ~= nil,
	}
	local cands = ETAI.Arbitrate.MemberCandidates(ctx)
	local choice, switched = ETAI.Arbitrate.Choose(cands, st.action, T.HYSTERESIS, T.INTERRUPT_MARGIN)
	if not choice then return end
	st.lastCands = cands
	local prev = st.action
	st.action = choice.id
	if switched then
		ETAI.Debug.Reason(npc, "action:" .. choice.id .. " (" .. tostring(prev) .. ")")
		hook.Run("ETAI_ActionChosen", npc, choice.id, choice)
	end

	local A = ETAI.Actuator
	if choice.id == "follow_order" then
		local order = st.order
		local act = st.act
		local current = act and act.orderSeq == order.seq
		-- Re-issue on a new order, or renew a finished suppress burst / moved target.
		local renew = current and order.kind == "suppress" and act.status ~= "running"
			and not (act.status == "failed" and now - (act.failT or 0) < 2)
		if not current or renew then
			execOrder(npc, st, order)
		end
	elseif choice.id == "seek_cover" then
		if switched or not st.act or (st.act.status ~= "running" and st.act.tag ~= "cover") then
			A.SeekCover(npc, st, tpos)
		end
	elseif choice.id == "hunker" then
		if switched then A.Hunker(npc, st) end
	elseif choice.id == "engage" then
		if switched then
			local _, ent = threatPos(st)
			A.Engage(npc, st, ent)
		end
	end
end

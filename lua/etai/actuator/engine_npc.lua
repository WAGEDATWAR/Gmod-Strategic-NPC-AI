-- Engine-NPC actuator (§8). Turns decisions into stock-NPC commands and
-- re-asserts them when the engine's own SelectSchedule overwrites them.
-- Every engine lever used here is on the [VERIFY] list (docs/PROTOTYPE.md).
local A = {}
ETAI.Actuator = A

local function now() return ETAI.Util.Now() end

-- Schedules we let through without counting an override: reloading is
-- something we want, and scripted/dead states are hands-off.
local function letThrough(npc)
	local state = npc:GetNPCState()
	if state == NPC_STATE_SCRIPT or state == NPC_STATE_DEAD then return true end
	return npc:IsCurrentSchedule(SCHED_RELOAD) or npc:IsCurrentSchedule(SCHED_HIDE_AND_RELOAD)
end

local function issueMove(npc, act)
	npc:SetLastPosition(act.pos)
	npc:SetSchedule(act.sched)
	act.lastIssue = now()
end

-- style: "run" | "walk"
function A.MoveTo(npc, st, pos, style, tag)
	A.StopSuppress(npc, st)
	local act = {
		kind = "move", pos = pos, tag = tag,
		sched = style == "walk" and SCHED_FORCED_GO or SCHED_FORCED_GO_RUN,
		overrides = 0, status = "running", startT = now(),
		stuckPos = npc:GetPos(), stuckT = now(),
	}
	st.act = act
	issueMove(npc, act)
	return act
end

-- Hand control back to the engine's own attack schedules.
function A.Engage(npc, st, target)
	A.StopSuppress(npc, st)
	st.act = { kind = "engage", status = "done" }
	if IsValid(target) then
		npc:SetEnemy(target)
		npc:UpdateEnemyMemory(target, target:GetPos())
	end
end

function A.Hunker(npc, st)
	A.StopSuppress(npc, st)
	st.act = { kind = "hunker", status = "done" }
	-- Prototype: the engine's own take-cover schedule. A real crouch-in-place
	-- hunker needs SetMovementActivity / arrival stance work (M3).
	npc:SetSchedule(SCHED_TAKE_COVER_FROM_ENEMY)
end

function A.SeekCover(npc, st, threatPos)
	local pos = ETAI.Cover.Find(npc, threatPos, st.squad, now())
	if pos then
		return A.MoveTo(npc, st, pos, "run", "cover")
	end
	A.StopSuppress(npc, st)
	st.act = { kind = "cover_engine", status = "done", tag = "cover" }
	npc:SetSchedule(SCHED_TAKE_COVER_FROM_ENEMY)
end

-- Suppress an area: find the point where this NPC's fire lane meets cover
-- near the target and make an invisible npc_bullseye there its enemy. Shots
-- then chip the cover the target is behind, which cracks the target.
-- Returns act or nil, reason ("no_fire_lane").
function A.SuppressArea(npc, st, targetPos, duration)
	local T = ETAI.Config.T
	local eye = npc:EyePos()
	local aim = targetPos + Vector(0, 0, 40)
	local tr = util.TraceLine({ start = eye, endpos = aim, mask = MASK_SHOT, filter = npc })
	local point = aim
	if tr.Hit and tr.Fraction < 1 then
		if tr.Fraction < T.SUPPRESS_MIN_LANE then return nil, "no_fire_lane" end
		point = tr.HitPos - (aim - eye):GetNormalized() * 8
	end
	local be = st.bullseye
	if not IsValid(be) then
		be = ents.Create("npc_bullseye")
		if not IsValid(be) then return nil, "no_bullseye" end
		-- 65536 not solid + 131072 take no damage [VERIFY flag values]
		be:SetKeyValue("spawnflags", "196608")
		be:SetPos(point)
		be:Spawn()
		be:Activate()
		be:SetNoDraw(true)
		st.bullseye = be
	else
		be:SetPos(point)
	end
	if not st.realEnemy or not IsValid(st.realEnemy) then
		local e = npc:GetEnemy()
		if IsValid(e) and e ~= be then st.realEnemy = e end
	end
	npc:AddEntityRelationship(be, D_HT, 99)
	npc:SetEnemy(be)
	npc:UpdateEnemyMemory(be, point)
	npc:SetSchedule(SCHED_RANGE_ATTACK1)
	st.act = {
		kind = "suppress", status = "running", point = point, target = targetPos,
		untilT = now() + (duration or T.SUPPRESS_BURST), sched = SCHED_RANGE_ATTACK1,
		lastIssue = now(), overrides = 0,
	}
	return st.act
end

function A.StopSuppress(npc, st)
	local be = st.bullseye
	if IsValid(be) then
		if IsValid(npc) then npc:AddEntityRelationship(be, D_NU, 0) end
		be:Remove()
	end
	st.bullseye = nil
	if IsValid(npc) and IsValid(st.realEnemy) then
		npc:SetEnemy(st.realEnemy)
	end
	st.realEnemy = nil
	if st.act and st.act.kind == "suppress" then st.act.status = "done" end
end

function A.Release(npc, st)
	A.StopSuppress(npc, st)
	st.act = nil
end

local function countOverride(npc, act, why)
	local T = ETAI.Config.T
	if now() - act.lastIssue < T.REASSERT_INTERVAL then return end
	act.overrides = act.overrides + 1
	if act.overrides > T.MAX_OVERRIDES then
		act.status, act.reason = "failed", why
		return
	end
	if act.kind == "move" then
		issueMove(npc, act)
	else
		npc:SetSchedule(act.sched)
		act.lastIssue = now()
	end
end

-- Per-NPC actuator tick: completion, re-assertion, proficiency.
function A.Tick(npc, st)
	local T = ETAI.Config.T
	local t = now()
	npc:SetCurrentWeaponProficiency(
		ETAI.Suppression.Proficiency(st.profile.proficiency, st.suppression, ETAI.Config.Difficulty01()))
	local act = st.act
	if not act or act.status ~= "running" then return end
	if act.kind == "move" then
		local pos = npc:GetPos()
		if (pos - act.pos):Length2D() < T.ARRIVE_DIST then
			act.status = "done"
			return
		end
		if t - act.stuckT > T.STUCK_TIME then
			if (pos - act.stuckPos):Length() < T.STUCK_DIST then
				act.status, act.reason = "failed", "stuck"
				return
			end
			act.stuckPos, act.stuckT = pos, t
		end
		if npc:IsCurrentSchedule(act.sched) then
			act.overrides = 0
		elseif not letThrough(npc) then
			countOverride(npc, act, "engine_override")
		end
	elseif act.kind == "suppress" then
		if t >= act.untilT then
			A.StopSuppress(npc, st)
			return
		end
		if npc:GetEnemy() ~= st.bullseye and IsValid(st.bullseye) then
			npc:SetEnemy(st.bullseye)
		end
		if npc:IsCurrentSchedule(act.sched) then
			act.overrides = 0
		elseif not letThrough(npc) then
			countOverride(npc, act, "engine_override")
		end
	end
end

-- Barks (§7.6), rate-limited per squad and key.
A.validBarks = nil

function A.ValidateBarks()
	A.validBarks = {}
	for setName, set in pairs(ETAI.Data.Barks) do
		local vs = {}
		for key, list in pairs(set) do
			local ok = { text = list.text }
			for _, path in ipairs(list) do
				if file.Exists("sound/" .. path, "GAME") then ok[#ok + 1] = path end -- [VERIFY] vpk lookup
			end
			vs[key] = ok
		end
		A.validBarks[setName] = vs
	end
end

function A.Bark(npc, st, key)
	local squad = st.squad
	local t = now()
	if squad then
		local last = squad.lastBark[key]
		if last and t - last < ETAI.Config.T.BARK_COOLDOWN then return false end
		squad.lastBark[key] = t
	end
	local set = A.validBarks and A.validBarks[st.profile.barks]
	local entry = set and set[key]
	local path
	if entry and #entry > 0 then
		path = entry[math.random(#entry)]
	elseif set and set.fallback and #set.fallback > 0 then
		path = set.fallback[1]
	end
	if path then npc:EmitSound(path, 80, 100, 1, CHAN_VOICE) end
	st.lastBarkText = (entry and entry.text) or key
	st.lastBarkT = t
	ETAI.Debug.Reason(npc, "bark:" .. key)
	return true
end

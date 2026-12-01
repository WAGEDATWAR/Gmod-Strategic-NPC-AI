-- Squads. Prototype forms squads by side and proximity (ignoring whatever
-- engine squad the spawner gave) and pushes the result into the engine
-- squad with Fire("SetSquad") so engine attack slots agree with ours.
local SQ = { list = {}, nextId = 1 }
ETAI.Squads = SQ

function SQ.New(side)
	local id = SQ.nextId
	SQ.nextId = id + 1
	local squad = {
		id = id,
		name = "etai_sq_" .. id,
		side = side,
		members = {},
		leader = nil,
		contacts = ETAI.Contacts.New(),
		play = nil,          -- play module
		ps = nil,            -- play state
		lastBark = {},
		reservations = {},
		flankCooldownUntil = 0,
		posture = "SAFE",
	}
	SQ.list[id] = squad
	return squad
end

function SQ.Alive(squad)
	local out = {}
	for _, npc in ipairs(squad.members) do
		if IsValid(npc) and npc.ETAI then out[#out + 1] = npc end
	end
	return out
end

function SQ.ElectLeader(squad)
	local alive = SQ.Alive(squad)
	squad.leader = alive[1]
end

function SQ.AddMember(squad, npc, st)
	squad.members[#squad.members + 1] = npc
	st.squad = squad
	npc:Fire("SetSquad", squad.name) -- [VERIFY] input name and that it takes effect at once
	if not IsValid(squad.leader) then squad.leader = npc end
end

function SQ.RemoveMember(squad, npc)
	for i = #squad.members, 1, -1 do
		if squad.members[i] == npc then table.remove(squad.members, i) end
	end
	if squad.leader == npc then SQ.ElectLeader(squad) end
	if #SQ.Alive(squad) == 0 then
		if squad.play and squad.play.Exit then squad.play.Exit(squad, "squad_empty") end
		SQ.list[squad.id] = nil
	end
end

function SQ.Assign(npc, st)
	local maxSize = ETAI.Config.Int("max_squad")
	local joinR = ETAI.Config.T.SQUAD_JOIN_RADIUS
	local pos = npc:GetPos()
	local best, bestD
	for _, squad in pairs(SQ.list) do
		if squad.side == st.side and IsValid(squad.leader) and #squad.members < maxSize then
			local d = (squad.leader:GetPos() - pos):Length()
			if d < joinR and (not bestD or d < bestD) then best, bestD = squad, d end
		end
	end
	SQ.AddMember(best or SQ.New(st.side), npc, st)
end

function SQ.Positions(members)
	local pts = {}
	for i, npc in ipairs(members) do pts[i] = npc:GetPos() end
	return pts
end

-- Sense pass (prototype stand-in for M2 accumulative sight): each member
-- reports enemies it actually has line of sight to into the squad book,
-- delayed by comms latency. Belief, not truth: occluded enemies are not
-- refreshed, so their contacts age.
function SQ.Sense(squad, now)
	local T = ETAI.Config.T
	local d01 = ETAI.Config.Difficulty01()
	for _, npc in ipairs(SQ.Alive(squad)) do
		local st = npc.ETAI
		local enemy = st.realEnemy or npc:GetEnemy()
		if IsValid(enemy) and enemy ~= st.bullseye and npc:Visible(enemy) then -- [VERIFY] NPC:Visible
			local latency = ETAI.Util.Lerp(d01, T.COMMS_LATENCY_MAX, T.COMMS_LATENCY_MIN)
			if st.profile.comms == "shout" and squad.leader and IsValid(squad.leader)
				and (squad.leader:GetPos() - npc:GetPos()):Length() > 1500 then
				latency = latency + 1.5   -- shouting factions relay slower over distance
			end
			local fresh = ETAI.Contacts.Count(squad.contacts) == 0
			ETAI.Contacts.Report(squad.contacts, enemy, enemy:GetPos(), now, 1.0, "sight", now + latency)
			if fresh then ETAI.Actuator.Bark(npc, st, "contact") end
		end
	end
	ETAI.Contacts.Update(squad.contacts, now)
	local best = ETAI.Contacts.Best(squad.contacts)
	if best and best.confidence >= T.CONTACT_MIN_CONF then
		squad.posture = "COMBAT"
	elseif best then
		squad.posture = "AWARE"
	else
		squad.posture = "SAFE"
	end
end

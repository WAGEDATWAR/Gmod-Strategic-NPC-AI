-- Managed NPC registry. Each managed NPC gets a state table at npc.ETAI.
local R = { npcs = {}, count = 0 }
ETAI.Registry = R

local classCache, classCacheStr = {}, nil

function R.ClassEnabled(class)
	local s = ETAI.Config.Str("classes")
	if s ~= classCacheStr then
		classCacheStr, classCache = s, {}
		for c in string.gmatch(s, "[^,%s]+") do classCache[c] = true end
	end
	return classCache[class] == true
end

-- Hands-off rules (§13). Cheap safety, not a compatibility promise.
function R.ShouldManage(npc)
	if not IsValid(npc) or not npc:IsNPC() then return false end
	local class = npc:GetClass()
	if not ETAI.Data.Classes[class] or not R.ClassEnabled(class) then return false end
	if R.count >= ETAI.Config.Int("max_managed") then return false end
	local state = npc:GetNPCState()
	if state == NPC_STATE_SCRIPT or state == NPC_STATE_DEAD then return false end
	if npc.IsVJBaseSNPC or npc.IsDrGNextbot then return false end -- D-012 opt-out
	if npc:GetSquad() == "player_squad" then return false end      -- player followers [VERIFY name]
	if hook.Run("ETAI_ShouldManage", npc) == false then return false end
	return true
end

function R.Add(npc)
	if npc.ETAI then return npc.ETAI end
	local profile = ETAI.Data.Classes[npc:GetClass()]
	local st = {
		npc = npc,
		class = npc:GetClass(),
		side = profile.side,
		profile = profile,
		suppression = 0,
		lastSuppressed = 0,
		role = nil,       -- set by the squad play
		order = nil,      -- current order from the play: {kind, pos, ent, seq}
		action = nil,     -- current chosen action id (mind)
		actionReason = nil,
		act = nil,        -- actuator state
		squad = nil,
	}
	npc.ETAI = st
	R.npcs[npc] = st
	R.count = R.count + 1
	ETAI.Squads.Assign(npc, st)
	return st
end

function R.Remove(npc)
	local st = R.npcs[npc]
	if not st then return end
	if ETAI.Actuator then ETAI.Actuator.Release(npc, st) end
	if st.squad then ETAI.Squads.RemoveMember(st.squad, npc) end
	R.npcs[npc] = nil
	R.count = R.count - 1
	if IsValid(npc) then npc.ETAI = nil end
end

function R.Get(npc)
	return R.npcs[npc]
end

function R.ReleaseAll()
	for npc in pairs(R.npcs) do R.Remove(npc) end
end

-- Periodic validation: drop invalid, dead and scripted NPCs; adopt new ones.
function R.Validate()
	for npc, st in pairs(R.npcs) do
		if not IsValid(npc) or npc:Health() <= 0 or npc:GetNPCState() == NPC_STATE_SCRIPT then
			R.Remove(npc)
		else
			st.health01 = ETAI.Util.Clamp(npc:Health() / math.max(1, npc:GetMaxHealth()), 0, 1)
		end
	end
end

function R.Scan()
	for _, ent in ipairs(ents.GetAll()) do
		if ent:IsNPC() and not R.npcs[ent] and R.ShouldManage(ent) then R.Add(ent) end
	end
end

function R.Install()
	hook.Add("OnEntityCreated", "ETAI_Registry", function(ent)
		if not ETAI.Active then return end
		-- Class keyvalues and squad are set after creation; look a tick later.
		timer.Simple(0.2, function()
			if ETAI.Active and IsValid(ent) and not R.npcs[ent] and R.ShouldManage(ent) then R.Add(ent) end
		end)
	end)
	hook.Add("EntityRemoved", "ETAI_Registry", function(ent)
		if R.npcs[ent] then R.Remove(ent) end
	end)
	hook.Add("OnNPCKilled", "ETAI_Registry", function(npc)
		if R.npcs[npc] then R.Remove(npc) end
	end)
end

function R.Uninstall()
	hook.Remove("OnEntityCreated", "ETAI_Registry")
	hook.Remove("EntityRemoved", "ETAI_Registry")
	hook.Remove("OnNPCKilled", "ETAI_Registry")
end

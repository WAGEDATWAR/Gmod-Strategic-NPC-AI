-- Suppression meter (§5.3). Near misses ("cracks") and hits raise it; it
-- drains over ~3 s. It lowers weapon proficiency and drives the mind toward
-- cover and hunkering, which is what makes suppressive fire work, both for
-- the player against NPCs and for NPC suppressors against each other.
local S = {}
ETAI.Suppression = S

-- Pure: gain from one bullet ray (src, unit dir, length) passing `point`.
function S.CrackGain(src, dir, len, point, radius, maxGain)
	local d, t = ETAI.Util.DistPointToSegment(src, src + dir * len, point)
	if t <= 0 or d > radius then return 0 end
	return maxGain * (1 - d / radius)
end

function S.Add(st, amount, now)
	local T = ETAI.Config.T
	st.suppression = math.min(T.SUPPRESSION_MAX, st.suppression + amount)
	st.lastSuppressed = now
end

function S.Decay(st, dt)
	st.suppression = math.max(0, st.suppression - ETAI.Config.T.SUPPRESSION_DECAY_PER_S * dt)
end

function S.Band(value)
	local T = ETAI.Config.T
	if value >= T.PINNED then return "pinned" end
	if value >= T.SUPPRESSED then return "suppressed" end
	return "clear"
end

-- Pure: weapon proficiency (0..4) from class base, suppression and difficulty.
function S.Proficiency(base, suppression, d01)
	local band = S.Band(suppression)
	local p = base + ETAI.Util.Round(d01 * 1.5) - 1   -- easy -1, normal 0, hard/veteran +1
	if band == "suppressed" then p = p - 1 elseif band == "pinned" then p = p - 2 end
	return ETAI.Util.Clamp(p, 0, 4)
end

local function hostile(npc, ent)
	if not IsValid(ent) then return false end
	if ent:IsPlayer() or ent:IsNPC() then
		return npc:Disposition(ent) == D_HT
	end
	return false
end
S.IsHostile = hostile

function S.Install()
	local T = ETAI.Config.T
	-- [VERIFY] EntityFireBullets runs for NPC-fired bullets as well as players',
	-- and whether `ent` is the shooter or its weapon.
	hook.Add("EntityFireBullets", "ETAI_Suppression", function(ent, data)
		if not ETAI.Active then return end
		local shooter = ent
		if IsValid(ent) and ent:IsWeapon() then shooter = ent:GetOwner() end
		local src, dir = data.Src, data.Dir
		if not src or not dir then return end
		local len = math.min(data.Distance or 8192, 8192)
		local now = ETAI.Util.Now()
		local mult = math.sqrt(math.max(1, data.Num or 1))
		for npc, st in pairs(ETAI.Registry.npcs) do
			if npc ~= shooter and IsValid(npc) and hostile(npc, shooter) then
				local gain = S.CrackGain(src, dir, len, npc:WorldSpaceCenter(), T.CRACK_RADIUS, T.CRACK_MAX_GAIN)
				if gain > 0 then
					S.Add(st, gain * mult, now)
					st.lastCrackFrom = src
					if st.squad then
						ETAI.Contacts.Report(st.squad.contacts, shooter, shooter:GetPos(), now, 0.45, "crack", now + 0.3)
					end
				end
			end
		end
		-- returning nothing leaves the bullets unchanged
	end)
	hook.Add("EntityTakeDamage", "ETAI_Suppression", function(target, dmg)
		if not ETAI.Active then return end
		local st = ETAI.Registry.npcs[target]
		if not st then return end
		local now = ETAI.Util.Now()
		S.Add(st, T.HIT_GAIN * math.max(0.25, dmg:GetDamage() / 25), now)
		local attacker = dmg:GetAttacker()
		if st.squad and hostile(target, attacker) then
			ETAI.Contacts.Report(st.squad.contacts, attacker, attacker:GetPos(), now, 0.6, "hit", now + 0.2)
		end
	end)
end

function S.Uninstall()
	hook.Remove("EntityFireBullets", "ETAI_Suppression")
	hook.Remove("EntityTakeDamage", "ETAI_Suppression")
end

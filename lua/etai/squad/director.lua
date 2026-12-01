-- Squad director (§7.2): scores plays from squad belief and switches with
-- the same hysteresis + interrupt margin as individual arbitration.
local D = {}
ETAI.Director = D

-- Pure. ctx = { alive, minSquad, contactConf, entrenched, onCooldown,
--               difficulty01, flankRunning, flankFinished }
function D.PlayCandidates(ctx)
	local out = {}
	local hold = { id = "hold_and_engage", score = 30, reasons = { { "default", 30 } } }
	out[#out + 1] = hold

	if ctx.flankRunning and not ctx.flankFinished then
		-- A running play keeps its claim until it finishes or aborts.
		out[#out + 1] = { id = "suppress_and_flank", score = 100, reasons = { { "in_progress", 100 } } }
		return out
	end
	if ctx.alive >= ctx.minSquad and ctx.contactConf >= 0.5 and not ctx.onCooldown then
		local s, r = 20, { { "base", 20 } }
		local function add(code, v) s = s + v; r[#r + 1] = { code, v } end
		if ctx.entrenched then add("target_entrenched", 30) end
		add("ambition", ctx.difficulty01 * 15)
		add("confidence", (ctx.contactConf - 0.5) * 20)
		add("numbers", math.min(ctx.alive - ctx.minSquad, 3) * 3)
		out[#out + 1] = { id = "suppress_and_flank", score = s, reasons = r }
	end
	return out
end

local function switchPlay(squad, id, now, contact)
	if squad.play and squad.play.Exit then squad.play.Exit(squad) end
	squad.play = ETAI.Plays[id]
	squad.play.Enter(squad, now, contact)
	ETAI.Debug.SquadReason(squad, "play:" .. id)
	hook.Run("ETAI_PlayChosen", squad, id)
end

function D.Think(squad, now)
	local T = ETAI.Config.T
	ETAI.Squads.Sense(squad, now)
	local alive = ETAI.Squads.Alive(squad)
	if #alive == 0 then return end
	if not IsValid(squad.leader) then ETAI.Squads.ElectLeader(squad) end

	local contact = ETAI.Contacts.Best(squad.contacts)
	local curId = squad.play and squad.play.id
	local ctx = {
		alive = #alive,
		minSquad = ETAI.Config.Int("flank_min_squad"),
		contactConf = contact and contact.confidence or 0,
		entrenched = ETAI.Contacts.IsEntrenched(contact, now),
		onCooldown = now < squad.flankCooldownUntil,
		difficulty01 = ETAI.Config.Difficulty01(),
		flankRunning = curId == "suppress_and_flank",
		flankFinished = curId == "suppress_and_flank" and squad.ps and squad.ps.finished,
	}
	local cands = D.PlayCandidates(ctx)
	local choice = ETAI.Arbitrate.Choose(cands, (not ctx.flankFinished) and curId or nil, T.HYSTERESIS, T.PLAY_INTERRUPT_MARGIN)
	squad.lastPlayCands = cands
	if choice and choice.id ~= curId or ctx.flankFinished then
		switchPlay(squad, choice.id, now, contact)
	end
	if squad.play and squad.play.Think then squad.play.Think(squad, now) end
end

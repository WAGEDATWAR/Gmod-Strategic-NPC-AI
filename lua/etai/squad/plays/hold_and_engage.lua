-- hold_and_engage (§7.2): the default play. Everyone is a shooter; the
-- engine fights, the individual mind still takes cover and hunkers.
local P = { id = "hold_and_engage" }
ETAI.Plays = ETAI.Plays or {}
ETAI.Plays.hold_and_engage = P

function P.Enter(squad, now)
	squad.ps = { started = now, phase = "hold" }
	for _, npc in ipairs(ETAI.Squads.Alive(squad)) do
		local st = npc.ETAI
		st.role, st.order = "shooter", nil
	end
end

function P.Think(squad)
	for _, npc in ipairs(ETAI.Squads.Alive(squad)) do
		npc.ETAI.role = npc.ETAI.role or "shooter"
	end
end

function P.Exit(squad)
	squad.ps = nil
end

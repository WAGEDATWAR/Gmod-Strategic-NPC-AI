-- Debug overlay and reason log, prototype cut of the thought inspector (§12).
-- etai_debug 1 draws squads, roles, actions, suppression, contacts and flank
-- routes with debugoverlay (visible on a listen server with 'developer 1').
-- etai_debug 2 also prints every reason to the console.
local D = { ring = {}, ringSize = 400, ringPos = 0 }
ETAI.Debug = D

local function push(entry)
	D.ringPos = (D.ringPos % D.ringSize) + 1
	D.ring[D.ringPos] = entry
end

function D.Reason(npc, text)
	local t = ETAI.Util.Now()
	local id = IsValid(npc) and npc:EntIndex() or -1
	local st = IsValid(npc) and npc.ETAI
	if st then st.lastReason = text end
	push({ t = t, who = "npc#" .. id, text = text })
	if ETAI.Config.Int("debug") >= 2 then ETAI.Util.Log("%.1f npc#%d %s", t, id, text) end
end

function D.SquadReason(squad, text)
	local t = ETAI.Util.Now()
	squad.lastReason = text
	push({ t = t, who = squad.name, text = text })
	if ETAI.Config.Int("debug") >= 2 then ETAI.Util.Log("%.1f %s %s", t, squad.name, text) end
end

-- Recent entries, newest last.
function D.Recent(n)
	local out = {}
	for i = 0, D.ringSize - 1 do
		local idx = ((D.ringPos - i - 1) % D.ringSize) + 1
		local e = D.ring[idx]
		if not e or #out >= n then break end
		table.insert(out, 1, e)
	end
	return out
end

local SIDE_COLOR = {
	combine = Color and Color(80, 160, 255) or nil,
	rebel = Color and Color(255, 170, 60) or nil,
}

function D.Draw(dur)
	if ETAI.Config.Int("debug") < 1 or not debugoverlay then return end
	local up = Vector(0, 0, 90)
	for _, squad in pairs(ETAI.Squads.list) do
		local col = SIDE_COLOR[squad.side] or Color(255, 255, 255)
		if IsValid(squad.leader) then
			local phase = squad.ps and squad.ps.phase or "-"
			debugoverlay.Text(squad.leader:GetPos() + up + Vector(0, 0, 14),
				string.format("%s %s [%s/%s]", squad.name, squad.posture, squad.play and squad.play.id or "none", phase), dur, false)
		end
		for _, c in pairs(squad.contacts.list) do
			debugoverlay.Cross(c.pos, 16, dur, col, true)
			debugoverlay.Text(c.pos + Vector(0, 0, 20), string.format("contact %.2f %s", c.confidence, c.source or ""), dur, false)
		end
		local ps = squad.ps
		if ps and ps.flankers then
			for npc, f in pairs(ps.flankers) do
				local prev = IsValid(npc) and npc:GetPos() or nil
				for i = f.wp, #f.route.waypoints do
					local p = f.route.waypoints[i]
					if prev then debugoverlay.Line(prev + Vector(0, 0, 8), p + Vector(0, 0, 8), dur, col, true) end
					debugoverlay.Box(p, Vector(-6, -6, 0), Vector(6, 6, 12), dur, Color(col.r, col.g, col.b, 40))
					prev = p
				end
			end
		end
		for _, npc in ipairs(ETAI.Squads.Alive(squad)) do
			local st = npc.ETAI
			local bark = (st.lastBarkT and ETAI.Util.Now() - st.lastBarkT < 2) and ("  \"" .. st.lastBarkText .. "\"") or ""
			debugoverlay.Text(npc:GetPos() + up,
				string.format("%s | %s | sup %d %s%s", st.role or "-", st.action or "-", st.suppression,
					ETAI.Suppression.Band(st.suppression), bark), dur, false)
			if st.act and st.act.kind == "suppress" and st.act.point then
				debugoverlay.Line(npc:EyePos(), st.act.point, dur, Color(255, 60, 60), true)
			end
		end
	end
end

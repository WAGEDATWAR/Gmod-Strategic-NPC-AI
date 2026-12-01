-- Console commands. Admin-only when run by a player.
local Cmd = {}
ETAI.Commands = Cmd

local function allowed(ply)
	return not IsValid(ply) or ply:IsAdmin()
end

local function out(ply, fmt, ...)
	local msg = string.format(fmt, ...)
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end

function Cmd.Install()
	concommand.Add("etai_status", function(ply)
		if not allowed(ply) then return end
		out(ply, "ETAI %s active=%s map=%s (%s) managed=%d", ETAI.VERSION, tostring(ETAI.Active),
			game.GetMap(), tostring(ETAI.MapCheck.reason), ETAI.Registry.count)
		for _, squad in pairs(ETAI.Squads.list) do
			local alive = ETAI.Squads.Alive(squad)
			out(ply, "  %s side=%s posture=%s play=%s phase=%s members=%d contacts=%d last=%s",
				squad.name, squad.side, squad.posture, squad.play and squad.play.id or "none",
				squad.ps and squad.ps.phase or "-", #alive, ETAI.Contacts.Count(squad.contacts),
				tostring(squad.lastReason))
			for _, npc in ipairs(alive) do
				local st = npc.ETAI
				out(ply, "    #%d %s role=%s action=%s sup=%d act=%s/%s last=%s", npc:EntIndex(), st.class,
					tostring(st.role), tostring(st.action), st.suppression,
					st.act and st.act.kind or "-", st.act and st.act.status or "-", tostring(st.lastReason))
			end
		end
	end)

	concommand.Add("etai_perf", function(ply)
		if not allowed(ply) then return end
		out(ply, "ETAI scheduler (avg ms per run, deferrals=%d)", ETAI.Scheduler.deferred)
		for _, name in ipairs(ETAI.Scheduler.order) do
			local t = ETAI.Scheduler.tasks[name]
			out(ply, "  %-10s every %.2fs  %.3f ms  runs=%d", name, t.interval, t.avgMs, t.runs)
		end
	end)

	concommand.Add("etai_log", function(ply, _, args)
		if not allowed(ply) then return end
		for _, e in ipairs(ETAI.Debug.Recent(tonumber(args[1]) or 30)) do
			out(ply, "%.1f %s %s", e.t, e.who, e.text)
		end
	end)

	concommand.Add("etai_rescan", function(ply)
		if not allowed(ply) then return end
		ETAI.Restart()
	end)
end

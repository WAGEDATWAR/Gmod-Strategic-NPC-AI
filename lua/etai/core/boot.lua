-- Engine wiring: map check, hooks, scheduler tasks.
ETAI.Active = false

local function installTasks()
	local S = ETAI.Scheduler
	S.Clear()
	S.Add("registry", 1.0, function()
		ETAI.Registry.Validate()
	end)
	S.Add("suppress", 0.1, function(_, dt)
		for _, st in pairs(ETAI.Registry.npcs) do ETAI.Suppression.Decay(st, dt) end
	end)
	S.Add("squads", 0.5, function(now)
		for _, squad in pairs(ETAI.Squads.list) do ETAI.Director.Think(squad, now) end
	end)
	S.Add("mind", 0.25, function(now)
		for npc, st in pairs(ETAI.Registry.npcs) do
			if IsValid(npc) then ETAI.Mind.Think(npc, st, now) end
		end
	end)
	S.Add("actuator", 0.1, function()
		for npc, st in pairs(ETAI.Registry.npcs) do
			if IsValid(npc) then ETAI.Actuator.Tick(npc, st) end
		end
	end)
	S.Add("debug", 0.1, function()
		ETAI.Debug.Draw(0.12)
	end)
end

function ETAI.Start()
	if not ETAI.Config.Bool("enable") then
		ETAI.Util.Log("disabled (etai_enable 0)")
		return
	end
	if not ETAI.MapCheck.Run() then return end
	ETAI.Actuator.ValidateBarks()
	ETAI.Registry.Install()
	ETAI.Suppression.Install()
	installTasks()
	hook.Add("Think", "ETAI_Scheduler", function()
		ETAI.Scheduler.Tick(CurTime(), SysTime, ETAI.Config.Num("budget_ms"))
	end)
	ETAI.Active = true
	ETAI.Registry.Scan()
end

function ETAI.Stop()
	ETAI.Active = false
	hook.Remove("Think", "ETAI_Scheduler")
	ETAI.Registry.ReleaseAll()
	ETAI.Registry.Uninstall()
	ETAI.Suppression.Uninstall()
	ETAI.Scheduler.Clear()
	ETAI.Squads.list = {}
end

function ETAI.Restart()
	ETAI.Stop()
	ETAI.Start()
end

function ETAI.Boot()
	ETAI.Commands.Install()
	cvars.AddChangeCallback("etai_enable", function(_, _, new)
		if tonumber(new) == 1 then ETAI.Restart() else ETAI.Stop() end
	end, "ETAI_Enable")
	-- Navmesh loads with the map; give it a moment after entities spawn.
	hook.Add("InitPostEntity", "ETAI_Boot", function()
		timer.Simple(1, ETAI.Restart)
	end)
	-- Lua refresh / late load: entities already exist.
	if GAMEMODE then timer.Simple(0, ETAI.Restart) end
end

-- Central scheduler (§11.2). No module owns its own Think: every periodic job
-- is a task here. Tasks run round-robin; once the per-tick budget is spent the
-- remaining due tasks are deferred to the next tick, never dropped. At least
-- one due task runs per tick so nothing starves.
local S = { tasks = {}, order = {}, cursor = 1, deferred = 0 }
ETAI.Scheduler = S

function S.Add(name, interval, fn)
	if not S.tasks[name] then
		S.order[#S.order + 1] = name
	end
	S.tasks[name] = { name = name, interval = interval, fn = fn, nextRun = 0, lastRun = nil, avgMs = 0, runs = 0 }
end

function S.Remove(name)
	S.tasks[name] = nil
	for i = #S.order, 1, -1 do
		if S.order[i] == name then table.remove(S.order, i) end
	end
	S.cursor = 1
end

function S.Clear()
	S.tasks, S.order, S.cursor, S.deferred = {}, {}, 1, 0
end

-- now: game time in seconds; clock: wall clock in seconds (SysTime).
function S.Tick(now, clock, budgetMs)
	local n = #S.order
	if n == 0 then return 0 end
	local t0 = clock()
	local ran = 0
	for i = 0, n - 1 do
		local idx = ((S.cursor - 1 + i) % n) + 1
		local task = S.tasks[S.order[idx]]
		if task and now >= task.nextRun then
			if ran > 0 and (clock() - t0) * 1000 >= budgetMs then
				S.cursor = idx
				S.deferred = S.deferred + 1
				return ran
			end
			local s = clock()
			local dt = task.lastRun and (now - task.lastRun) or task.interval
			local ok, err = pcall(task.fn, now, dt)
			if not ok then
				ETAI.Util.Log("task '%s' failed: %s", task.name, tostring(err))
			end
			local ms = (clock() - s) * 1000
			task.avgMs = task.avgMs * 0.9 + ms * 0.1
			task.runs = task.runs + 1
			task.lastRun = now
			task.nextRun = now + task.interval
			ran = ran + 1
		end
	end
	S.cursor = (S.cursor % n) + 1
	return ran
end

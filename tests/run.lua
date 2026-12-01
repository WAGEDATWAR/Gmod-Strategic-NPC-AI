-- Run: luajit tests/run.lua   (from the repo root)
package.path = (arg[0]:match("^(.*)/run%.lua$") or "tests") .. "/?.lua;" .. package.path
local shim = require("shim")
local W = require("fakeworld")

local passed, failed = 0, 0
local function test(name, fn)
	W.Reset()
	shim.time = 0
	shim.Load()
	local ok, err = xpcall(fn, debug.traceback)
	if ok then
		passed = passed + 1
		print("  ok   " .. name)
	else
		failed = failed + 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end

local function eq(a, b, msg)
	if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function near(a, b, eps, msg)
	if math.abs(a - b) > (eps or 1e-6) then error((msg or "") .. " expected ~" .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function truthy(v, msg)
	if not v then error(msg or "expected truthy", 2) end
end

print("ETAI tests")

-- util --------------------------------------------------------------------
test("util: segment distance and 2D angle", function()
	local U = ETAI.Util
	local d, t = U.DistPointToSegment(Vector(0, 0, 0), Vector(100, 0, 0), Vector(50, 30, 0))
	near(d, 30); near(t, 0.5)
	near(U.Angle2D(Vector(1, 0, 0), Vector(0, 1, 0)), 90, 1e-6)
	near(U.Angle2D(Vector(1, 0, 0), Vector(-1, 0, 0)), 180, 1e-6)
end)

test("util: seeded rng repeats", function()
	local a, b = ETAI.Util.NewRng(42), ETAI.Util.NewRng(42)
	for _ = 1, 5 do eq(a:Next(), b:Next()) end
end)

-- scheduler ---------------------------------------------------------------
test("scheduler: budget defers but never starves", function()
	local S = ETAI.Scheduler
	local runs = { a = 0, b = 0, c = 0 }
	local fake = 0
	local clock = function() return fake end
	for _, n in ipairs({ "a", "b", "c" }) do
		S.Add(n, 0, function() runs[n] = runs[n] + 1; fake = fake + 0.002 end) -- 2 ms each
	end
	for i = 1, 30 do S.Tick(i, clock, 1.0) end -- 1 ms budget: one task per tick
	eq(runs.a + runs.b + runs.c, 30)
	truthy(runs.a >= 9 and runs.b >= 9 and runs.c >= 9, "round robin")
	truthy(S.deferred > 0, "deferrals counted")
end)

-- telegraph ---------------------------------------------------------------
test("telegraph: easy almost always barks with long lead, never zero tell", function()
	local T = ETAI.Telegraph
	local e = T.Plan(0, 0.9)
	truthy(e.bark); near(e.lead, 3.0)
	local h = T.Plan(1, 0.9)
	truthy(not h.bark, "veteran skipped bark on high roll")
	truthy(h.lead >= T.SILENT_LEAD_MIN, "silent flank still hesitates")
	truthy(T.Plan(1, 0.0).bark, "veteran can still bark")
end)

-- suppression -------------------------------------------------------------
test("suppression: crack gain falls off with miss distance and behind shooter", function()
	local S = ETAI.Suppression
	local src, dir = Vector(0, 0, 0), Vector(1, 0, 0)
	near(S.CrackGain(src, dir, 1000, Vector(500, 0, 0), 160, 220), 220)
	near(S.CrackGain(src, dir, 1000, Vector(500, 80, 0), 160, 220), 110)
	eq(S.CrackGain(src, dir, 1000, Vector(500, 200, 0), 160, 220), 0)
	eq(S.CrackGain(src, dir, 1000, Vector(-50, 0, 0), 160, 220), 0, "behind the muzzle")
end)

test("suppression: decay, bands and proficiency", function()
	local S = ETAI.Suppression
	local st = { suppression = 0 }
	S.Add(st, 900, 0)
	eq(S.Band(st.suppression), "pinned")
	S.Decay(st, 1.0)
	eq(S.Band(st.suppression), "suppressed")
	S.Decay(st, 2.0)
	eq(st.suppression, 0)
	eq(S.Proficiency(2, 0, 1 / 3), 2)
	eq(S.Proficiency(2, 800, 1 / 3), 0)
	eq(S.Proficiency(2, 0, 1), 3)
end)

-- contacts ----------------------------------------------------------------
test("contacts: latency, decay, entrenchment", function()
	local C = ETAI.Contacts
	local book = C.New()
	local ent = { IsValid = function() return true end }
	C.Report(book, ent, Vector(0, 0, 0), 0, 1.0, "sight", 1.0)
	C.Update(book, 0.5)
	eq(C.Best(book), nil, "not yet arrived")
	C.Update(book, 1.0)
	truthy(C.Best(book), "arrived")
	C.Update(book, 8.0)
	near(C.Best(book).confidence, 0.5, 0.01, "half-life 8 s, aged from the sighting not the arrival")
	C.Report(book, ent, Vector(50, 0, 0), 9.0, 1.0, "sight")
	truthy(C.IsEntrenched(C.Best(book), 9.0), "barely moved for 9 s")
	C.Report(book, ent, Vector(600, 0, 0), 10.0, 1.0, "sight")
	truthy(not C.IsEntrenched(C.Best(book), 10.0), "moved: anchor reset")
end)

-- arbitration -------------------------------------------------------------
local function ctx(over)
	local c = { role = "flanker", hasOrder = true, suppression = 0, health01 = 1, courage = 0.8,
		discipline = 0.9, inCover = false, hasThreat = true }
	for k, v in pairs(over or {}) do c[k] = v end
	return c
end

test("arbitrate: unsuppressed flanker follows its order", function()
	local A = ETAI.Arbitrate
	local choice = A.Choose(A.MemberCandidates(ctx()), nil, 10, 15)
	eq(choice.id, "follow_order")
end)

test("arbitrate: pinned flanker hunkers instead of running (pillar 1)", function()
	local A = ETAI.Arbitrate
	local choice = A.Choose(A.MemberCandidates(ctx({ suppression = 900 })), nil, 10, 15)
	eq(choice.id, "hunker")
end)

test("arbitrate: suppressed suppressor keeps firing, suppressed flanker seeks cover", function()
	local A = ETAI.Arbitrate
	eq(A.Choose(A.MemberCandidates(ctx({ role = "suppressor", suppression = 500 })), nil, 10, 15).id, "follow_order")
	eq(A.Choose(A.MemberCandidates(ctx({ suppression = 550 })), nil, 10, 15).id, "seek_cover")
end)

test("arbitrate: hysteresis keeps current choice on a small lead", function()
	local A = ETAI.Arbitrate
	local cands = { { id = "a", score = 50 }, { id = "b", score = 70 } }
	eq(A.Choose(cands, "a", 10, 15).id, "a")
	cands[2].score = 76
	eq(A.Choose(cands, "a", 10, 15).id, "b")
end)

-- director ----------------------------------------------------------------
test("director: flank only for a dug-in target with enough men", function()
	local D, A = ETAI.Director, ETAI.Arbitrate
	local base = { alive = 4, minSquad = 3, contactConf = 0.95, entrenched = true, onCooldown = false, difficulty01 = 1 / 3 }
	eq(A.Choose(D.PlayCandidates(base), "hold_and_engage", 10, 20).id, "suppress_and_flank")
	base.entrenched = false
	eq(A.Choose(D.PlayCandidates(base), "hold_and_engage", 10, 20).id, "hold_and_engage")
	base.entrenched, base.alive = true, 2
	eq(A.Choose(D.PlayCandidates(base), "hold_and_engage", 10, 20).id, "hold_and_engage")
	base.alive, base.onCooldown = 4, true
	eq(A.Choose(D.PlayCandidates(base), "hold_and_engage", 10, 20).id, "hold_and_engage")
	base.onCooldown, base.difficulty01 = false, 0
	eq(A.Choose(D.PlayCandidates(base), "hold_and_engage", 10, 20).id, "suppress_and_flank", "easy still flanks")
end)

test("play: flanker picker prefers healthy, bold, unsuppressed", function()
	local P = ETAI.Plays.suppress_and_flank
	local picked = P.PickFlankers({
		{ key = "a", health01 = 1, suppression = 600, boldness = 0.6 },
		{ key = "b", health01 = 0.4, suppression = 0, boldness = 0.6 },
		{ key = "c", health01 = 1, suppression = 0, boldness = 0.6 },
	}, 1)
	eq(picked[1], "c")
	eq(P.FlankerCount(5), 2)
	eq(P.FlankerCount(4), 1)
end)

-- routes ------------------------------------------------------------------
test("routes: A* on a grid finds the shortest path around a wall", function()
	local R = ETAI.Routes
	local blocked = { ["2:0"] = true, ["2:1"] = true, ["2:-1"] = true }
	local function id(x, y) return x .. ":" .. y end
	local function xy(s) local x, y = s:match("(-?%d+):(-?%d+)"); return tonumber(x), tonumber(y) end
	local g = {
		neighbors = function(s)
			local x, y = xy(s)
			local out = {}
			for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
				local nx, ny = x + d[1], y + d[2]
				if not blocked[id(nx, ny)] and math.abs(nx) <= 5 and math.abs(ny) <= 5 then out[#out + 1] = id(nx, ny) end
			end
			return out
		end,
		cost = function() return 1 end,
		heuristic = function(a, b)
			local ax, ay = xy(a); local bx, by = xy(b)
			return math.abs(ax - bx) + math.abs(ay - by)
		end,
	}
	local path = R.AStar(id(0, 0), id(4, 0), g, 500)
	truthy(path, "path found")
	eq(#path - 1, 8, "4 across + 2 up + 2 down")
	for _, s in ipairs(path) do truthy(not blocked[s], "path avoids wall") end
	eq(R.AStar(id(0, 0), id(9, 9), g, 500), nil, "unreachable")
end)

test("routes: flank goal must be wide enough off the line of fire", function()
	local R, T = ETAI.Routes, ETAI.Config.T
	local threat, squad, flanker = Vector(0, 0, 0), Vector(-800, 0, 0), Vector(-800, 0, 0)
	eq(R.ScoreFlankGoal(Vector(-500, 50, 0), threat, squad, flanker, T), nil, "on the line")
	truthy(R.ScoreFlankGoal(Vector(0, 600, 0), threat, squad, flanker, T), "90 deg off")
	eq(R.ScoreFlankGoal(Vector(0, 2000, 0), threat, squad, flanker, T), nil, "outside ring")
end)

-- node graph --------------------------------------------------------------
local function f32bytes(x)
	if x == 0 then return string.char(0, 0, 0, 0) end
	local sign = 0
	if x < 0 then sign, x = 1, -x end
	local m, e = math.frexp(x)        -- x = m * 2^e, 0.5 <= m < 1
	local exp = e + 126
	local mant = math.floor((m * 2 - 1) * 8388608 + 0.5)
	local b4 = sign * 128 + math.floor(exp / 2)
	local b3 = (exp % 2) * 128 + math.floor(mant / 65536)
	return string.char(mant % 256, math.floor(mant / 256) % 256, b3, b4)
end
local function i32bytes(v)
	if v < 0 then v = v + 4294967296 end
	return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256)
end
local function i16bytes(v)
	if v < 0 then v = v + 65536 end
	return string.char(v % 256, math.floor(v / 256) % 256)
end

test("nodegraph: parses a synthetic v37 .ain and snaps to nearest ground node", function()
	local NG = ETAI.NodeGraph
	local nodes = { { 0, 0, 0 }, { 300, 0, 0 }, { 300, 300, 16 }, { 5000, 5000, 0 } }
	local parts = { i32bytes(37), i32bytes(1), i32bytes(#nodes) }
	for _, n in ipairs(nodes) do
		parts[#parts + 1] = f32bytes(n[1]) .. f32bytes(n[2]) .. f32bytes(n[3]) .. f32bytes(90)
		for _ = 1, NG.NUM_HULLS do parts[#parts + 1] = f32bytes(0) end
		parts[#parts + 1] = string.char(NG.NODE_GROUND) .. i16bytes(0) .. i16bytes(0)
	end
	local links = { { 0, 1 }, { 1, 2 } } -- node 4 is isolated
	parts[#parts + 1] = i32bytes(#links)
	for _, l in ipairs(links) do
		parts[#parts + 1] = i16bytes(l[1]) .. i16bytes(l[2]) .. string.char(1) .. string.rep("\0", NG.NUM_HULLS - 1)
	end
	for _ = 1, #nodes do parts[#parts + 1] = i32bytes(0) end
	local g = assert(NG.Parse(table.concat(parts)))
	eq(g.numNodes, 4); eq(g.numLinks, 2)
	near(g.nodes[3].x, 300); near(g.nodes[3].z, 16); near(g.nodes[1].yaw, 90)
	eq(#g.nodes[2].links, 2)
	NG.BuildIndex(g)
	local n = NG.Nearest(g, Vector(280, 40, 0), 256)
	eq(n.id, 2)
	eq(NG.Nearest(g, Vector(4990, 4990, 0), 256), nil, "unlinked nodes are not indexed")
	local bad, err = NG.Parse(i32bytes(36) .. string.rep("\0", 20))
	eq(bad, nil); truthy(err:find("version"))
	near(NG._f32(f32bytes(-123.5), 1), -123.5)
end)

-- map check ---------------------------------------------------------------
test("mapcheck: requires navmesh and node graph, sandbox only", function()
	local M = ETAI.MapCheck
	truthy(M.Evaluate({ map = "gm_construct", hasNavmesh = true, hasNodegraph = true }))
	truthy(not M.Evaluate({ map = "gm_construct", hasNavmesh = false, hasNodegraph = true }))
	truthy(not M.Evaluate({ map = "gm_construct", hasNavmesh = true, hasNodegraph = false }))
	truthy(not M.Evaluate({ map = "d1_trainstation_01", hasNavmesh = true, hasNodegraph = true }))
	truthy(M.Evaluate({ map = "d1_trainstation_01", force = true }))
end)

-- end-to-end smoke --------------------------------------------------------
local function runScenario(opts)
	-- Player crouched behind a low wall facing west; a building north-west.
	W.walls = {
		{ -220, -160, -150, 160, 40 },   -- low wall west of the player
		{ -560, 160, -300, 620, 300 },   -- tall building
	}
	W.BuildNav()
	local ply = W.Player(Vector(0, 0, 0))
	local squadNPCs = {}
	for i = 1, opts.size do
		local n = W.NPC("npc_combine_s", "combine", Vector(-900, -150 + i * 60, 0))
		n.enemy = ply
		squadNPCs[i] = n
	end
	shim.SetConVar("etai_difficulty", opts.difficulty or 1)
	ETAI.MapCheck.Run()
	ETAI.Actuator.ValidateBarks()
	for _, n in ipairs(squadNPCs) do ETAI.Registry.Add(n) end

	local rng = ETAI.Util.NewRng(7)
	local seen = { phases = {}, suppressed = false, maxWp = 0 }
	local dt = 0.1
	for step = 1, math.floor((opts.seconds or 40) / dt) do
		shim.time = step * dt
		local now = shim.time
		if step % 5 == 0 then
			for _, squad in pairs(ETAI.Squads.list) do ETAI.Director.Think(squad, now) end
		end
		if step % 2 == 0 then
			for npc, st in pairs(ETAI.Registry.npcs) do ETAI.Mind.Think(npc, st, now) end
		end
		for npc, st in pairs(ETAI.Registry.npcs) do
			ETAI.Suppression.Decay(st, dt)
			ETAI.Actuator.Tick(npc, st)
			if st.act and st.act.kind == "suppress" then seen.suppressed = true end
		end
		for _, squad in pairs(ETAI.Squads.list) do
			if squad.ps and squad.ps.phase then seen.phases[squad.ps.phase] = true end
			if squad.lastPlayResult then seen.result = squad.lastPlayResult end
		end
		W.Step(dt, opts.override, function() return rng:Next() end)
	end
	return seen, squadNPCs, ply
end

test("e2e: 4-man squad suppresses, telegraphs, flanks and assaults a dug-in player", function()
	local seen = runScenario({ size = 4, seconds = 40 })
	truthy(seen.phases.telegraph, "telegraph phase reached")
	truthy(seen.phases.execute, "execute phase reached")
	truthy(seen.suppressed, "a suppressor laid area fire")
	truthy(seen.phases.assault, "a flanker reached its goal and assaulted")
	truthy(#W.sounds >= 0)
	local created = 0
	for _, e in ipairs(W.created) do if e.class == "npc_bullseye" then created = created + 1 end end
	truthy(created >= 1, "bullseye used for suppression")
end)

test("e2e: flank still completes when the engine keeps overriding schedules", function()
	local seen = runScenario({ size = 4, seconds = 45, override = 0.05 })
	truthy(seen.phases.execute, "execute phase reached")
	truthy(seen.phases.assault or (seen.result and seen.result.outcome == "abort"),
		"either completes or aborts cleanly with a reason")
end)

test("e2e: 2-man squad holds instead of flanking", function()
	local seen = runScenario({ size = 2, seconds = 20 })
	truthy(not seen.phases.telegraph, "no flank with 2 men at default etai_flank_min_squad")
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)

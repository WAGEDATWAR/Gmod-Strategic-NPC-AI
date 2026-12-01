-- A tiny fake world for an end-to-end smoke test of the squad loop:
-- a grid navmesh, box walls for traces, fake NPCs that walk straight toward
-- SetLastPosition while a forced-go schedule is active, and an optional
-- "engine" that sometimes overwrites our schedules.
local W = {}

W.CELL = 128
W.HALF = 12          -- grid spans -HALF..HALF-1 cells on each axis
W.walls = {}         -- { minx, miny, maxx, maxy, h }
W.npcs = {}
W.nextIndex = 1

local function inWall(x, y)
	for _, w in ipairs(W.walls) do
		if x >= w[1] and x <= w[3] and y >= w[2] and y <= w[4] then return w end
	end
end

-- Segment vs boxes in 2D with a height check at the entry point.
local function trace(a, b)
	local best
	for _, w in ipairs(W.walls) do
		local tmin, tmax = 0, 1
		local d = { b.x - a.x, b.y - a.y }
		local o = { a.x, a.y }
		local lo, hi = { w[1], w[2] }, { w[3], w[4] }
		local ok = true
		for k = 1, 2 do
			if math.abs(d[k]) < 1e-9 then
				if o[k] < lo[k] or o[k] > hi[k] then ok = false end
			else
				local t1, t2 = (lo[k] - o[k]) / d[k], (hi[k] - o[k]) / d[k]
				if t1 > t2 then t1, t2 = t2, t1 end
				tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
				if tmin > tmax then ok = false end
			end
		end
		if ok then
			local z = a.z + (b.z - a.z) * tmin
			if z <= w[5] and (not best or tmin < best) then best = tmin end
		end
	end
	if best then
		return { Hit = true, Fraction = best, HitPos = a + (b - a) * best }
	end
	return { Hit = false, Fraction = 1, HitPos = b }
end
W.trace = trace

-- Navmesh ---------------------------------------------------------------
local Area = {}
Area.__index = Area
function Area:IsValid() return true end
function Area:GetID() return self.id end
function Area:GetCenter() return Vector(self.cx, self.cy, 0) end
function Area:GetHidingSpots() return self.spots end
function Area:GetAdjacentAreas() return self.adj end

function W.BuildNav()
	W.areas, W.grid = {}, {}
	local id = 0
	for i = -W.HALF, W.HALF - 1 do
		for j = -W.HALF, W.HALF - 1 do
			local cx, cy = (i + 0.5) * W.CELL, (j + 0.5) * W.CELL
			local w = inWall(cx, cy)
			if not (w and w[5] > 70) then -- tall walls remove the area, low walls don't
				id = id + 1
				local a = setmetatable({ id = id, i = i, j = j, cx = cx, cy = cy, spots = {}, adj = {} }, Area)
				W.areas[id] = a
				W.grid[i .. ":" .. j] = a
			end
		end
	end
	for _, a in pairs(W.areas) do
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local b = W.grid[(a.i + d[1]) .. ":" .. (a.j + d[2])]
			if b then a.adj[#a.adj + 1] = b end
		end
	end
end

navmesh = {}
function navmesh.IsLoaded() return true end
function navmesh.GetNavAreaCount() local n = 0 for _ in pairs(W.areas) do n = n + 1 end return n end
function navmesh.GetNearestNavArea(pos)
	local best, bd
	for _, a in pairs(W.areas) do
		local d = (a:GetCenter() - Vector(pos.x, pos.y, 0)):Length()
		if not bd or d < bd then best, bd = a, d end
	end
	return best
end
function navmesh.Find(pos, radius)
	local out = {}
	for _, a in pairs(W.areas) do
		if (a:GetCenter() - Vector(pos.x, pos.y, 0)):Length2D() <= radius then out[#out + 1] = a end
	end
	table.sort(out, function(x, y) return x.id < y.id end)
	return out
end

util = {}
function util.TraceLine(t) return trace(t.start, t.endpos) end

file = {}
function file.Exists() return false end
function file.Read() return nil end
game = { GetMap = function() return "gm_fake" end }

-- Entities --------------------------------------------------------------
local Ent = {}
Ent.__index = Ent
function Ent:IsValid() return not self.removed end
function Ent:IsNPC() return self.isNPC == true end
function Ent:IsPlayer() return self.isPlayer == true end
function Ent:IsWeapon() return false end
function Ent:Alive() return self.hp > 0 end
function Ent:Health() return self.hp end
function Ent:GetMaxHealth() return 100 end
function Ent:GetPos() return self.pos end
function Ent:SetPos(p) self.pos = p end
function Ent:EyePos() return self.pos + Vector(0, 0, 64) end
function Ent:WorldSpaceCenter() return self.pos + Vector(0, 0, 36) end
function Ent:EntIndex() return self.index end
function Ent:GetClass() return self.class end
function Ent:Remove() self.removed = true end
function Ent:SetKeyValue() end
function Ent:Spawn() end
function Ent:Activate() end
function Ent:SetNoDraw() end
function Ent:EmitSound(s) W.sounds[#W.sounds + 1] = s end

-- NPC methods
function Ent:GetNPCState() return self.state or NPC_STATE_COMBAT end
function Ent:GetSquad() return self.squad end
function Ent:Fire(input, value) if input == "SetSquad" then self.squad = value end end
function Ent:SetLastPosition(p) self.lastPos = p end
function Ent:SetSchedule(s) self.sched = s; W.schedCalls = W.schedCalls + 1 end
function Ent:IsCurrentSchedule(s) return self.sched == s end
function Ent:SetEnemy(e) self.enemy = e end
function Ent:GetEnemy() return self.enemy end
function Ent:UpdateEnemyMemory() end
function Ent:AddEntityRelationship(e, d) self.rel = self.rel or {}; self.rel[e] = d end
function Ent:Disposition(e) return (e.side ~= self.side) and D_HT or D_LI end
function Ent:Visible(e)
	return not trace(self:EyePos(), e:EyePos()).Hit
end
function Ent:SetCurrentWeaponProficiency(p) self.prof = p end

local function newEnt(t)
	t.index = W.nextIndex
	W.nextIndex = W.nextIndex + 1
	return setmetatable(t, Ent)
end

ents = {}
function ents.Create(class)
	local e = newEnt({ class = class, pos = Vector(0, 0, 0), hp = 1 })
	W.created[#W.created + 1] = e
	return e
end
function ents.GetAll()
	local out = {}
	for _, n in ipairs(W.npcs) do out[#out + 1] = n end
	return out
end

function W.Reset()
	W.walls, W.npcs, W.created, W.sounds, W.schedCalls, W.nextIndex = {}, {}, {}, {}, 0, 1
end

function W.Player(pos)
	return newEnt({ isPlayer = true, side = "player", pos = pos, hp = 100 })
end

function W.NPC(class, side, pos)
	local n = newEnt({ isNPC = true, class = class, side = side, pos = pos, hp = 100 })
	W.npcs[#W.npcs + 1] = n
	return n
end

-- Advance the fake engine: walk forced-go NPCs, and optionally let the
-- "engine" overwrite a schedule (overrideChance per NPC per step).
function W.Step(dt, overrideChance, rng)
	for _, n in ipairs(W.npcs) do
		if n:IsValid() and (n.sched == SCHED_FORCED_GO_RUN or n.sched == SCHED_FORCED_GO) and n.lastPos then
			local d = n.lastPos - n.pos
			local l = d:Length2D()
			local step = 220 * dt
			if l <= step then
				n.pos = Vector(n.lastPos.x, n.lastPos.y, n.pos.z)
				n.sched = 0 -- schedule finished
			else
				n.pos = n.pos + Vector(d.x, d.y, 0) * (step / l)
			end
		end
		if overrideChance and rng() < overrideChance then n.sched = 99 end
	end
end

return W

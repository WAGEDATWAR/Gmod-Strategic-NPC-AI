-- Cover search (§10.2), prototype cut: no cache, no paired fire positions.
-- Seeds are navmesh hiding spots plus nearby area centres; a seed is cover
-- if a trace from the threat's eye to crouch height at the seed is blocked.
-- Quality is judged against the threat, not a flag [CONTACT §10.4].
local C = {}
ETAI.Cover = C

C.SEARCH_RADIUS = 700
C.MAX_TRACES = 10
C.RESERVE_TIME = 10

-- Pure scoring. f = { dist, threatDist, prefRange, reserved, towardThreat }
function C.Score(f)
	if f.reserved then return nil end
	return 100
		- f.dist * 0.08
		- math.abs(f.threatDist - f.prefRange) * 0.03
		- (f.towardThreat and 25 or 0)
end

local CROUCH = Vector(0, 0, 36)
local EYE = Vector(0, 0, 60)

function C.Reserve(squad, pos, npc, now)
	squad.reservations[#squad.reservations + 1] = { pos = pos, npc = npc, untilT = now + C.RESERVE_TIME }
end

local function isReserved(squad, pos, npc, now)
	if not squad then return false end
	for i = #squad.reservations, 1, -1 do
		local r = squad.reservations[i]
		if r.untilT < now or not IsValid(r.npc) then
			table.remove(squad.reservations, i)
		elseif r.npc ~= npc and (r.pos - pos):Length() < 64 then
			return true
		end
	end
	return false
end

function C.Find(npc, threatPos, squad, now)
	local myPos = npc:GetPos()
	local seeds = {}
	for _, area in ipairs(navmesh.Find(myPos, C.SEARCH_RADIUS, 128, 128)) do -- [VERIFY signature]
		for _, spot in ipairs(area:GetHidingSpots() or {}) do -- [VERIFY returns Vectors]
			seeds[#seeds + 1] = spot
		end
		seeds[#seeds + 1] = area:GetCenter()
	end
	local myThreatDist = (myPos - threatPos):Length()
	local scored = {}
	for _, p in ipairs(seeds) do
		local threatDist = (p - threatPos):Length()
		local s = C.Score({
			dist = (p - myPos):Length(),
			threatDist = threatDist,
			prefRange = 700,
			reserved = isReserved(squad, p, npc, now),
			towardThreat = threatDist < myThreatDist - 150,
		})
		if s and threatDist > 200 then scored[#scored + 1] = { pos = p, score = s } end
	end
	table.sort(scored, function(a, b) return a.score > b.score end)
	for i = 1, math.min(#scored, C.MAX_TRACES) do
		local p = scored[i].pos
		local tr = util.TraceLine({ start = threatPos + EYE, endpos = p + CROUCH, mask = MASK_SOLID_BRUSHONLY })
		if tr.Hit then
			if squad then C.Reserve(squad, p, npc, now) end
			return ETAI.NodeGraph.Snap(p, 128)
		end
	end
	return nil
end

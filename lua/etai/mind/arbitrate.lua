-- Utility arbitration (§6.5, D-004): summed considerations, hysteresis for
-- the current choice, and an interrupt margin before switching. Each
-- consideration returns a value and a reason code for the inspector.
local A = {}
ETAI.Arbitrate = A

-- candidates: array of { id, score, reasons = { {code, value}... } }
-- current: id of current choice or nil. Returns chosen candidate, switched(bool).
function A.Choose(candidates, current, hysteresis, margin)
	local best, cur
	for _, c in ipairs(candidates) do
		if c.score ~= nil then
			if not best or c.score > best.score then best = c end
			if c.id == current then cur = c end
		end
	end
	if not best then return nil, false end
	if cur and cur ~= best then
		if best.score <= cur.score + hysteresis + margin then
			return cur, false
		end
	end
	return best, best.id ~= current
end

local function cand(id)
	return { id = id, score = 0, reasons = {} }
end

local function add(c, code, value)
	c.score = c.score + value
	c.reasons[#c.reasons + 1] = { code, value }
end

-- Member candidates. ctx = {
--   role = "flanker"|"suppressor"|"shooter"|nil, hasOrder = bool,
--   suppression = 0..1000, health01, courage, discipline,
--   inCover = bool, hasThreat = bool }
-- Pure, so the "a pinned flanker hunkers instead of running" rule is testable.
function A.MemberCandidates(ctx)
	local T = ETAI.Config.T
	local out = {}
	local s = ctx.suppression

	local engage = cand("engage")
	add(engage, "default_fight", 30)
	out[#out + 1] = engage

	if ctx.hasOrder then
		local follow = cand("follow_order")
		add(follow, "order", 40)
		add(follow, "discipline", ctx.discipline * 20)
		if ctx.role == "flanker" then
			add(follow, "flanker_exposed", -s * 0.08)   -- moving under fire is hard
		elseif ctx.role == "suppressor" then
			add(follow, "suppressor_under_fire", -s * 0.04)
		end
		out[#out + 1] = follow
	end

	if ctx.hasThreat then
		local cover = cand("seek_cover")
		add(cover, "base", 5)
		add(cover, "suppression", s * 0.05)
		add(cover, "wounded", (1 - ctx.health01) * 30)
		if ctx.inCover then add(cover, "already_in_cover", -30) end
		out[#out + 1] = cover
	end

	if s >= T.PINNED then
		local hunker = cand("hunker")
		add(hunker, "pinned", 30 + (s - T.PINNED) * 0.15)
		add(hunker, "low_courage", (1 - ctx.courage) * 30)
		out[#out + 1] = hunker
	end

	return out
end

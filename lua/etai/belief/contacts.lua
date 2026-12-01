-- Squad belief (§5.2, §5.4), prototype cut: one shared contact book per
-- squad. Members report what they can actually see; reports reach the squad
-- after a comms latency; confidence decays with age. The play reads only this
-- book, never the enemy's true position. Accumulative per-NPC sight is M2.
local C = {}
ETAI.Contacts = C

function C.New()
	return { list = {}, pending = {} }
end

local function apply(book, r)
	local T = ETAI.Config.T
	local e = book.list[r.ent]
	if not e then
		e = { ent = r.ent, confidence = 0, anchorPos = r.pos, anchorSince = r.time }
		book.list[r.ent] = e
	end
	e.pos = r.pos
	e.lastSeen = r.time
	e.source = r.source
	e.baseConfidence = math.max(r.confidence, C.Confidence(e, r.time))
	e.confidence = e.baseConfidence
	e.confTime = r.time
	-- Entrenchment: how long the target has stayed within a small radius.
	if (r.pos - e.anchorPos):Length() > T.ENTRENCHED_MAX_MOVE then
		e.anchorPos, e.anchorSince = r.pos, r.time
	end
end

-- Report a sighting. arriveAt > now models comms latency.
function C.Report(book, ent, pos, now, confidence, source, arriveAt)
	local r = { ent = ent, pos = pos, time = now, confidence = confidence, source = source }
	if arriveAt and arriveAt > now then
		r.arriveAt = arriveAt
		book.pending[#book.pending + 1] = r
	else
		apply(book, r)
	end
end

function C.Confidence(e, now)
	if not e.confTime then return 0 end
	local age = now - e.confTime
	return e.baseConfidence * 0.5 ^ (age / ETAI.Config.T.CONTACT_HALF_LIFE)
end

-- isValid(ent) lets tests run without entities.
function C.Update(book, now, isValid)
	isValid = isValid or IsValid
	for i = #book.pending, 1, -1 do
		local r = book.pending[i]
		if r.arriveAt <= now then
			table.remove(book.pending, i)
			if isValid(r.ent) then apply(book, r) end
		end
	end
	for ent, e in pairs(book.list) do
		e.confidence = C.Confidence(e, now)
		if not isValid(ent) or e.confidence < ETAI.Config.T.CONTACT_PRUNE_CONF then
			book.list[ent] = nil
		end
	end
end

function C.Best(book)
	local best
	for _, e in pairs(book.list) do
		if not best or e.confidence > best.confidence then best = e end
	end
	return best
end

function C.IsEntrenched(e, now)
	return e ~= nil and (now - e.anchorSince) >= ETAI.Config.T.ENTRENCHED_TIME
end

function C.Count(book)
	local n = 0
	for _ in pairs(book.list) do n = n + 1 end
	return n
end

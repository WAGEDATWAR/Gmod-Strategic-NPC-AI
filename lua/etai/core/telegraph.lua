-- Telegraphing (D-016, §9.1). Difficulty sets how likely a squad is to
-- announce a flank and how long it hesitates before moving. It never reaches
-- zero: without a bark the squad still pauses, and suppressors always open
-- fire before flankers move, which is itself a readable tell.
local T = {}
ETAI.Telegraph = T

T.CHANCE_EASY, T.CHANCE_HARD = 0.95, 0.35  -- [GUESS] curves
T.LEAD_EASY, T.LEAD_HARD = 3.0, 0.8
T.SILENT_LEAD_MIN = 0.5

-- d01: difficulty 0..1, roll: 0..1 random.
function T.Plan(d01, roll)
	local lerp = ETAI.Util.Lerp
	local chance = lerp(d01, T.CHANCE_EASY, T.CHANCE_HARD)
	local lead = lerp(d01, T.LEAD_EASY, T.LEAD_HARD)
	local bark = roll < chance
	if not bark then
		lead = math.max(T.SILENT_LEAD_MIN, lead * 0.5)
	end
	return { bark = bark, lead = lead, chance = chance }
end

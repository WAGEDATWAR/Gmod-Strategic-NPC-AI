-- Class profiles (§9, D-009). Data, not code.
-- proficiency: 0 poor, 1 average, 2 good, 3 very good, 4 perfect
-- (WEAPON_PROFICIENCY_* values).
ETAI.Data = ETAI.Data or {}

ETAI.Data.Classes = {
	npc_combine_s = {
		side = "combine",
		comms = "radio",
		barks = "combine",
		proficiency = 2,
		courage = 0.8,      -- resists hunkering
		discipline = 0.9,   -- follows play roles
		boldness = 0.6,     -- flanker selection
	},
	npc_metropolice = {
		side = "combine",
		comms = "shout",
		barks = "metropolice",
		proficiency = 1,
		courage = 0.5,
		discipline = 0.6,
		boldness = 0.7,
	},
	npc_citizen = {
		side = "rebel",
		comms = "shout",
		barks = "citizen",
		proficiency = 1,
		courage = 0.45,
		discipline = 0.5,
		boldness = 0.5,
	},
}

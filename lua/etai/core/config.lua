-- ConVars (all server-admin configurable, D-010) and tuning constants.
-- Every number in C.T is a [GUESS] to be balanced in-game (DEF-010).
local C = {}
ETAI.Config = C

local FLAGS = bit.bor(FCVAR_ARCHIVE, FCVAR_NOTIFY)
C.cvars = {}

local function def(name, default, help, lo, hi)
	C.cvars[name] = CreateConVar("etai_" .. name, tostring(default), FLAGS, help, lo, hi)
end

def("enable", 1, "Enable Enhanced Tactical AI", 0, 1)
def("force_enable", 0, "Run even on known campaign maps or without navmesh/node graph checks passing", 0, 1)
def("max_managed", 30, "Maximum NPCs ETAI manages at once", 0, 200)
def("classes", "npc_combine_s,npc_metropolice,npc_citizen", "Comma-separated NPC classes ETAI manages")
def("difficulty", 1, "0 easy, 1 normal, 2 hard, 3 veteran. Higher = fewer and shorter telegraphs, sharper aim", 0, 3)
def("debug", 0, "0 off, 1 overlay (needs 'developer 1'), 2 overlay + console reasons", 0, 2)
def("budget_ms", 1.0, "Per-tick CPU budget for ETAI work in milliseconds", 0.1, 10)
def("flank_min_squad", 3, "Minimum alive squad size before a squad will suppress and flank", 2, 8)
def("max_squad", 6, "Largest squad ETAI forms by proximity", 2, 12)

function C.Num(name)
	return C.cvars[name]:GetFloat()
end

function C.Int(name)
	return C.cvars[name]:GetInt()
end

function C.Bool(name)
	return C.cvars[name]:GetBool()
end

function C.Str(name)
	return C.cvars[name]:GetString()
end

-- Difficulty mapped to 0..1 for curves (§9.1).
function C.Difficulty01()
	return ETAI.Util.Clamp(C.Int("difficulty") / 3, 0, 1)
end

C.T = {
	-- Suppression (§5.3)
	SUPPRESSION_MAX = 1000,
	CRACK_RADIUS = 160,          -- units from the bullet ray that still counts as a near miss
	CRACK_MAX_GAIN = 220,        -- gain for a ray passing straight through the NPC
	HIT_GAIN = 300,              -- gain per 25 damage taken
	SUPPRESSION_DECAY_PER_S = 330, -- full meter drains in ~3 s
	SUPPRESSED = 400,
	PINNED = 700,

	-- Belief (§5.2, §5.4)
	CONTACT_HALF_LIFE = 8,       -- seconds for confidence to halve without refresh
	CONTACT_MIN_CONF = 0.25,     -- below this a contact is a search area, not a target
	CONTACT_PRUNE_CONF = 0.05,
	COMMS_LATENCY_MIN = 0.5,
	COMMS_LATENCY_MAX = 1.5,
	ENTRENCHED_MAX_MOVE = 200,   -- a target that stays inside this radius...
	ENTRENCHED_TIME = 4,         -- ...for this long counts as dug in

	-- Flanking (§10.3)
	FLANK_MIN_ANGLE = 60,        -- degrees off the squad's main line of fire, measured at the threat
	FLANK_RING_MIN = 250,
	FLANK_RING_MAX = 1100,
	FLANK_EXPOSURE_COST = 4.0,   -- extra cost multiplier for areas the threat can see
	FLANK_NEAR_THREAT = 250,     -- areas closer than this to the threat cost extra
	FLANK_MAX_EXPANSIONS = 800,
	FLANK_MAX_TRACES = 120,      -- trace cap per plan (perf, §11.1)
	FLANK_GOAL_TRACES = 8,       -- LOS checks on the best goal candidates
	FLANK_WAYPOINT_SPACING = 320,
	FLANK_TIMEOUT = 45,
	FLANK_COOLDOWN = 20,         -- after an aborted flank
	ASSAULT_TIME = 8,
	CHECK_FIRE_RADIUS = 180,     -- suppressors hold fire if a flanker is this close to their lane

	-- Actuator (§8.2)
	REASSERT_INTERVAL = 0.5,
	MAX_OVERRIDES = 3,
	ARRIVE_DIST = 72,
	STUCK_TIME = 4,
	STUCK_DIST = 24,
	SUPPRESS_BURST = 4,          -- seconds per suppress order before it is renewed
	SUPPRESS_MIN_LANE = 0.35,    -- fraction of the way to the target the fire lane must reach

	-- Arbitration (§6.5)
	INTERRUPT_MARGIN = 15,
	HYSTERESIS = 10,
	PLAY_INTERRUPT_MARGIN = 20,

	-- Squads
	SQUAD_JOIN_RADIUS = 900,
	BARK_COOLDOWN = 4,
}

-- ETAI load order. Modules only define functions and data when included;
-- engine wiring (hooks, timers, scheduler tasks) happens in ETAI.Boot()
-- so the pure-Lua tests can load the same files without GMod.
ETAI = ETAI or {}
ETAI.VERSION = "0.1.0-proto"

ETAI.FILES = {
	"etai/core/util.lua",
	"etai/core/config.lua",
	"etai/core/scheduler.lua",
	"etai/core/telegraph.lua",
	"etai_data/classes.lua",
	"etai_data/barks.lua",
	"etai/core/registry.lua",
	"etai/world/nodegraph.lua",
	"etai/world/mapcheck.lua",
	"etai/world/routes.lua",
	"etai/world/cover.lua",
	"etai/senses/suppression.lua",
	"etai/belief/contacts.lua",
	"etai/mind/arbitrate.lua",
	"etai/actuator/engine_npc.lua",
	"etai/squad/squad.lua",
	"etai/squad/plays/hold_and_engage.lua",
	"etai/squad/plays/suppress_and_flank.lua",
	"etai/squad/director.lua",
	"etai/mind/mind.lua",
	"etai/debug/overlay.lua",
	"etai/debug/commands.lua",
	"etai/core/boot.lua",
}

for _, path in ipairs(ETAI.FILES) do
	include(path)
end

if not ETAI_NO_BOOT and ETAI.Boot then
	ETAI.Boot()
end

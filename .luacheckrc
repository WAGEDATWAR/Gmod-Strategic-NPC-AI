-- luacheck config for GMod Lua (LuaJIT 5.1 + GMod globals).
files["tests/fakeworld.lua"] = { unused_args = false }
std = "luajit"
max_line_length = 140
codes = true

globals = { "ETAI", "ETAI_NO_BOOT" }

read_globals = {
	-- GMod libraries and functions used by ETAI
	"include", "AddCSLuaFile", "CreateConVar", "cvars", "concommand", "hook", "timer",
	"navmesh", "util", "ents", "file", "game", "debugoverlay", "bit",
	"Vector", "Color", "IsValid", "CurTime", "SysTime", "PrintMessage", "GAMEMODE",
	-- enums
	"FCVAR_ARCHIVE", "FCVAR_NOTIFY", "NPC_STATE_SCRIPT", "NPC_STATE_DEAD",
	"D_HT", "D_NU", "MASK_SOLID_BRUSHONLY", "MASK_SHOT", "CHAN_VOICE",
	"HUD_PRINTCONSOLE", "HUD_PRINTTALK",
	"SCHED_FORCED_GO", "SCHED_FORCED_GO_RUN", "SCHED_RANGE_ATTACK1", "SCHED_RELOAD",
	"SCHED_HIDE_AND_RELOAD", "SCHED_TAKE_COVER_FROM_ENEMY",
}

files["tests/"] = {
	-- the shim defines the GMod globals it stubs
	globals = {
		"Vector", "Color", "bit", "CurTime", "SysTime", "CreateConVar", "IsValid", "hook", "include",
		"navmesh", "util", "file", "game", "ents", "print",
		"FCVAR_ARCHIVE", "FCVAR_NOTIFY", "NPC_STATE_IDLE", "NPC_STATE_COMBAT", "NPC_STATE_SCRIPT", "NPC_STATE_DEAD",
		"D_HT", "D_NU", "D_LI", "MASK_SOLID_BRUSHONLY", "MASK_SHOT", "CHAN_VOICE", "HUD_PRINTCONSOLE", "HUD_PRINTTALK",
		"SCHED_FORCED_GO", "SCHED_FORCED_GO_RUN", "SCHED_RANGE_ATTACK1", "SCHED_RELOAD", "SCHED_HIDE_AND_RELOAD",
		"SCHED_TAKE_COVER_FROM_ENEMY",
	},
}

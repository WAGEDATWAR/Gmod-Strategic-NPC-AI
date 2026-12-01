-- Minimal GMod shim so ETAI modules load and run under plain LuaJIT.
-- Only what ETAI uses is stubbed. This is NOT a GMod emulator: passing
-- tests means the logic is consistent, not that engine calls behave as
-- assumed (those are on the [VERIFY] list in docs/PROTOTYPE.md).
local shim = {}

-- Vector ------------------------------------------------------------------
local V = {}
V.__index = V
function Vector(x, y, z)
	return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V)
end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return Vector(a.x * b, a.y * b, a.z * b)
end
V.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
V.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
V.__tostring = function(a) return string.format("Vector(%.1f, %.1f, %.1f)", a.x, a.y, a.z) end
function V:Dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
function V:Length() return math.sqrt(self:Dot(self)) end
function V:Length2D() return math.sqrt(self.x * self.x + self.y * self.y) end
function V:LengthSqr() return self:Dot(self) end
function V:Distance(b) return (self - b):Length() end
function V:DistToSqr(b) return (self - b):LengthSqr() end
function V:GetNormalized()
	local l = self:Length()
	if l == 0 then return Vector(0, 0, 0) end
	return self * (1 / l)
end

function Color(r, g, b, a) return { r = r, g = g, b = b, a = a or 255 } end

-- Globals -----------------------------------------------------------------
bit = bit or require("bit")
FCVAR_ARCHIVE, FCVAR_NOTIFY = 128, 256
NPC_STATE_IDLE, NPC_STATE_COMBAT, NPC_STATE_SCRIPT, NPC_STATE_DEAD = 1, 3, 4, 7
D_HT, D_NU, D_LI = 1, 4, 3
MASK_SOLID_BRUSHONLY, MASK_SHOT = 16395, 1174421507
CHAN_VOICE = 2
HUD_PRINTCONSOLE, HUD_PRINTTALK = 2, 3
SCHED_FORCED_GO, SCHED_FORCED_GO_RUN = 71, 72
SCHED_RANGE_ATTACK1, SCHED_RELOAD, SCHED_HIDE_AND_RELOAD = 43, 50, 51
SCHED_TAKE_COVER_FROM_ENEMY = 27

shim.time = 0
function CurTime() return shim.time end
function SysTime() return os.clock() end

shim.cvars = {}
function CreateConVar(name, default)
	local cv = { name = name, value = tostring(default) }
	function cv:GetFloat() return tonumber(self.value) or 0 end
	function cv:GetInt() return math.floor(tonumber(self.value) or 0) end
	function cv:GetBool() return (tonumber(self.value) or 0) ~= 0 end
	function cv:GetString() return self.value end
	shim.cvars[name] = cv
	return cv
end
function shim.SetConVar(name, v) shim.cvars[name].value = tostring(v) end

function IsValid(e)
	if e == nil then return false end
	if type(e) == "table" and e.IsValid then return e:IsValid() end
	return false
end

hook = { hooks = {} }
function hook.Add(ev, id, fn) hook.hooks[ev] = hook.hooks[ev] or {}; hook.hooks[ev][id] = fn end
function hook.Remove(ev, id) if hook.hooks[ev] then hook.hooks[ev][id] = nil end end
function hook.Run(ev, ...)
	for _, fn in pairs(hook.hooks[ev] or {}) do
		local r = fn(...)
		if r ~= nil then return r end
	end
end

shim.logs = {}
local realPrint = print
function shim.Quiet(on)
	if on then print = function(s) shim.logs[#shim.logs + 1] = s end else print = realPrint end -- luacheck: ignore
end

-- include() resolves relative to lua/ like GMod.
shim.root = (arg and arg[0] and arg[0]:match("^(.*)/tests/") or ".") .. "/lua/"
function include(path) return dofile(shim.root .. path) end

function shim.Load()
	ETAI_NO_BOOT = true
	ETAI = nil
	include("etai/init.lua")
	ETAI.Util.Now = function() return shim.time end
	ETAI.Util.Log = function(fmt, ...) shim.logs[#shim.logs + 1] = string.format(fmt, ...) end
	return ETAI
end

return shim

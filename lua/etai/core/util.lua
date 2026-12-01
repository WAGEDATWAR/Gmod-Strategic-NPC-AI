-- Small pure helpers. No engine calls except ETAI.Util.Now / Log, which
-- tests override.
local U = {}
ETAI.Util = U

local floor, sqrt, acos, deg = math.floor, math.sqrt, math.acos, math.deg

function U.Clamp(x, lo, hi)
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

-- Lerp(t, a, b): t in 0..1. Same argument order as GMod's Lerp.
function U.Lerp(t, a, b)
	return a + (b - a) * t
end

function U.Approach(cur, target, step)
	if cur < target then
		cur = cur + step
		if cur > target then cur = target end
	elseif cur > target then
		cur = cur - step
		if cur < target then cur = target end
	end
	return cur
end

function U.Round(x)
	return floor(x + 0.5)
end

-- Closest point on segment a..b to p. Returns point, t (0..1).
function U.ClosestOnSegment(a, b, p)
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 <= 0 then return a, 0 end
	local t = U.Clamp((p - a):Dot(ab) / len2, 0, 1)
	return a + ab * t, t
end

function U.DistPointToSegment(a, b, p)
	local c, t = U.ClosestOnSegment(a, b, p)
	return (p - c):Length(), t
end

-- Angle in degrees between two vectors, ignoring z.
function U.Angle2D(v1, v2)
	local l1 = sqrt(v1.x * v1.x + v1.y * v1.y)
	local l2 = sqrt(v2.x * v2.x + v2.y * v2.y)
	if l1 <= 0 or l2 <= 0 then return 0 end
	local c = (v1.x * v2.x + v1.y * v2.y) / (l1 * l2)
	return deg(acos(U.Clamp(c, -1, 1)))
end

-- Signed side of p relative to the directed line a->b in 2D (+ left, - right).
function U.Side2D(a, b, p)
	return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
end

function U.Centroid(points)
	local n = #points
	if n == 0 then return nil end
	local x, y, z = 0, 0, 0
	for i = 1, n do
		local p = points[i]
		x, y, z = x + p.x, y + p.y, z + p.z
	end
	return Vector(x / n, y / n, z / n)
end

-- Seeded LCG so personalities and tie-breaks can be repeated with etai_seed.
local Rng = {}
Rng.__index = Rng
function U.NewRng(seed)
	return setmetatable({ s = (seed or 1) % 2147483647 }, Rng)
end
function Rng:Next()
	self.s = (self.s * 48271) % 2147483647
	return self.s / 2147483647
end
function Rng:Range(a, b)
	return a + (b - a) * self:Next()
end

function U.Now()
	return CurTime()
end

function U.Log(fmt, ...)
	print("[ETAI] " .. string.format(fmt, ...))
end

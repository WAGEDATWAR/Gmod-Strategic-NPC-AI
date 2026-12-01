-- Node graph (.ain) reader (§10.1). Lua has no API for the engine's node
-- graph, so we parse maps/graphs/<map>.ain ourselves to snap ordered
-- positions onto ground nodes the engine can path to.
--
-- Format [VERIFY against a real HL2/GMod .ain]: little-endian, no padding.
--   int version (37), int mapVersion, int numNodes
--   numNodes x { float x,y,z; float yaw; float hullOffsets[NUM_HULLS];
--                byte nodeType; uint16 nodeInfo; int16 zone }
--   int numLinks
--   numLinks x { int16 src; int16 dest; byte moves[NUM_HULLS] }
--   int lookup[numNodes]
local NG = {}
ETAI.NodeGraph = NG

NG.VERSION = 37
NG.NUM_HULLS = 10
NG.HULL_HUMAN = 1          -- 1-based index into moves[] (HULL_HUMAN = 0)
NG.NODE_GROUND = 2
NG.CAP_MOVE_GROUND = 1
NG.NODE_SIZE = 4 * 3 + 4 + 4 * NG.NUM_HULLS + 1 + 2 + 2
NG.LINK_SIZE = 2 + 2 + NG.NUM_HULLS
NG.CELL = 256

local byte, floor = string.byte, math.floor

local function u16(s, i)
	local a, b = byte(s, i, i + 1)
	return a + b * 256
end

local function i16(s, i)
	local v = u16(s, i)
	if v >= 32768 then v = v - 65536 end
	return v
end

local function i32(s, i)
	local a, b, c, d = byte(s, i, i + 3)
	local v = a + b * 256 + c * 65536 + d * 16777216
	if v >= 2147483648 then v = v - 4294967296 end
	return v
end

local function f32(s, i)
	local b1, b2, b3, b4 = byte(s, i, i + 3)
	local sign = b4 >= 128 and -1 or 1
	local exp = (b4 % 128) * 2 + floor(b3 / 128)
	local mant = (b3 % 128) * 65536 + b2 * 256 + b1
	if exp == 0 then
		if mant == 0 then return 0 end
		return sign * mant * 2 ^ -149
	end
	if exp == 255 then
		if mant == 0 then return sign * math.huge end
		return 0 / 0
	end
	return sign * (1 + mant / 8388608) * 2 ^ (exp - 127)
end
NG._f32, NG._i32, NG._i16 = f32, i32, i16

function NG.Parse(data)
	if type(data) ~= "string" or #data < 16 then return nil, "file too small" end
	local version = i32(data, 1)
	if version ~= NG.VERSION then return nil, "unsupported .ain version " .. version end
	local mapVersion = i32(data, 5)
	local numNodes = i32(data, 9)
	local p = 13
	if numNodes < 0 or p + numNodes * NG.NODE_SIZE + 4 - 1 > #data then
		return nil, "truncated node table"
	end
	local nodes = {}
	for i = 1, numNodes do
		local x, y, z = f32(data, p), f32(data, p + 4), f32(data, p + 8)
		local yaw = f32(data, p + 12)
		local q = p + 16 + 4 * NG.NUM_HULLS
		nodes[i] = {
			id = i, x = x, y = y, z = z, yaw = yaw,
			type = byte(data, q),
			info = u16(data, q + 1),
			zone = i16(data, q + 3),
			links = {},
		}
		p = p + NG.NODE_SIZE
	end
	local numLinks = i32(data, p)
	p = p + 4
	if numLinks < 0 or p + numLinks * NG.LINK_SIZE - 1 > #data then
		return nil, "truncated link table"
	end
	for _ = 1, numLinks do
		local src, dst = i16(data, p) + 1, i16(data, p + 2) + 1
		local human = byte(data, p + 4 + NG.HULL_HUMAN - 1)
		local a, b = nodes[src], nodes[dst]
		if a and b and human % 2 == NG.CAP_MOVE_GROUND then
			a.links[#a.links + 1] = dst
			b.links[#b.links + 1] = src
		end
		p = p + NG.LINK_SIZE
	end
	return { version = version, mapVersion = mapVersion, nodes = nodes, numNodes = numNodes, numLinks = numLinks }
end

local function key(cx, cy)
	return cx * 100003 + cy
end

-- Spatial hash of ground nodes that have at least one human-hull link.
function NG.BuildIndex(graph)
	local cells = {}
	for _, n in ipairs(graph.nodes) do
		if n.type == NG.NODE_GROUND and #n.links > 0 then
			local k = key(floor(n.x / NG.CELL), floor(n.y / NG.CELL))
			local c = cells[k]
			if not c then c = {}; cells[k] = c end
			c[#c + 1] = n
		end
	end
	graph.cells = cells
	return graph
end

-- Nearest indexed ground node to pos within maxDist. Returns node, dist.
function NG.Nearest(graph, pos, maxDist)
	if not graph or not graph.cells then return nil end
	local r = math.ceil(maxDist / NG.CELL)
	local cx, cy = floor(pos.x / NG.CELL), floor(pos.y / NG.CELL)
	local best, bestD2 = nil, maxDist * maxDist
	for dx = -r, r do
		for dy = -r, r do
			local c = graph.cells[key(cx + dx, cy + dy)]
			if c then
				for i = 1, #c do
					local n = c[i]
					local ddx, ddy, ddz = n.x - pos.x, n.y - pos.y, (n.z - pos.z) * 2 -- vertical counts double
					local d2 = ddx * ddx + ddy * ddy + ddz * ddz
					if d2 < bestD2 then best, bestD2 = n, d2 end
				end
			end
		end
	end
	return best, best and math.sqrt(bestD2) or nil
end

-- Snap a position to the nearest ground node, or return it unchanged.
function NG.Snap(pos, maxDist)
	local n = NG.Nearest(NG.graph, pos, maxDist or 256)
	if n then return Vector(n.x, n.y, n.z), n end
	return pos, nil
end

function NG.PathFor(map)
	return "maps/graphs/" .. map .. ".ain"
end

function NG.Load(map)
	local data = file.Read(NG.PathFor(map), "GAME")
	if not data then return nil, "no node graph file" end
	local graph, err = NG.Parse(data)
	if not graph then return nil, err end
	NG.graph = NG.BuildIndex(graph)
	return NG.graph
end

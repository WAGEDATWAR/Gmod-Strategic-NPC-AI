-- Map readiness (D-013, D-015): ETAI needs both a navmesh and a node graph,
-- and stays off on known campaign maps unless etai_force_enable is set.
local M = {}
ETAI.MapCheck = M

M.CAMPAIGN_PREFIXES = { "d1_", "d2_", "d3_", "ep1_", "ep2_" }

function M.IsCampaignMap(map)
	for _, p in ipairs(M.CAMPAIGN_PREFIXES) do
		if string.sub(map, 1, #p) == p then return true end
	end
	return false
end

-- Pure decision. info = { map, hasNavmesh, hasNodegraph, force }
function M.Evaluate(info)
	if info.force then return true, "forced" end
	if M.IsCampaignMap(info.map) then
		return false, "campaign map (sandbox only, D-015); set etai_force_enable 1 to override"
	end
	if not info.hasNodegraph then
		return false, "map has no node graph (maps/graphs/" .. info.map .. ".ain)"
	end
	if not info.hasNavmesh then
		return false, "map has no navmesh; run 'nav_generate' on a listen server and reload"
	end
	return true, "ok"
end

function M.Run()
	local map = game.GetMap()
	local info = {
		map = map,
		force = ETAI.Config.Bool("force_enable"),
		hasNavmesh = navmesh.IsLoaded() and navmesh.GetNavAreaCount() > 0, -- [VERIFY]
		hasNodegraph = file.Exists(ETAI.NodeGraph.PathFor(map), "GAME"),
	}
	local ok, reason = M.Evaluate(info)
	if ok and info.hasNodegraph then
		local graph, err = ETAI.NodeGraph.Load(map)
		if not graph then
			ETAI.Util.Log("node graph could not be read (%s); positions will not be snapped to nodes", err)
		else
			ETAI.Util.Log("node graph: %d nodes, %d links", graph.numNodes, graph.numLinks)
		end
	end
	M.info, M.ok, M.reason = info, ok, reason
	if ok then
		ETAI.Util.Log("active on %s (%s)", map, reason)
	else
		ETAI.Util.Log("staying off on %s: %s. NPCs use stock AI.", map, reason)
		if PrintMessage and HUD_PRINTTALK then
			PrintMessage(HUD_PRINTTALK, "[ETAI] off on this map: " .. reason)
		end
	end
	return ok, reason
end

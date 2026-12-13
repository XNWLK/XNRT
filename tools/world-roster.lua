-- Additions to the stand-in world (tools/world.lua): raid groups that behave like the game's.
-- Test tool only - never part of the addon.
--
-- How the game keeps a raid (worked out from a raid group addon known to work in the game; see the private notes):
--   * every player has a raid index (raid1 .. raid40, the order of GetRaidRosterInfo). The order of the players
--     INSIDE a group is the order of their raid indexes - nothing else.
--   * SetRaidSubgroup(index, group) changes only the player's group; the raid index stays. So a player who enters a
--     group does NOT go to its end - they land wherever their raid index puts them.
--   * SwapRaidSubgroup(a, b) exchanges the two players' places completely: group AND raid index.
--   * the indexes passed to both functions are read from the raid list this client knows - the one of the last
--     GROUP_ROSTER_UPDATE - so several moves sent in a row all mean the players of that list.
--   * the client refuses to swap two players it sees in the same group.
-- W.rosterModel changes the stand-in for tests of a game that behaves differently:
--   nil          the above
--   "groupsOnly" SwapRaidSubgroup exchanges only the groups, never raid indexes (the order inside a group can never change)
--   "frozen"     the game ignores every move
--   "endFirst"   the old guess: a player who enters a group goes to its end (raid indexes sorted by group, then by
--                when each player entered it); swaps send both players to the end of their new group

-- [[ raid index order ]] W.group.list is the server's raid list: raid index i = W.group.list[i]
local oldMembers = W.members
function W.members()
	if not W.group then return {} end
	if W.rosterModel == "endFirst" then return oldMembers() end
	return W.group.list
end

-- "a b c | d e": the players of each group in raid index order, groups separated by "|"
function W.layout()
	local out = {}
	for g = 1, 8 do
		local names = {}
		for _, n in ipairs(W.members()) do if W.group.sub[n] == g then names[#names + 1] = W.short(n) end end
		if #names > 0 then
			if #out > 0 then out[#out + 1] = "|" end
			out[#out + 1] = table.concat(names, " ")
		end
	end
	return table.concat(out, " ")
end
-- the groups as lists of names in raid index order: {[1..8] = {names}}
function W.groups()
	local out = {}
	for g = 1, 8 do out[g] = {} end
	for _, n in ipairs(W.members()) do local g = W.group.sub[n] if g then out[g][#out[g] + 1] = n end end
	return out
end
-- the classes of one group in order: "WARLOCK WARLOCK MAGE MAGE SHAMAN"
function W.groupClasses(g)
	local out = {}
	for _, n in ipairs(W.groups()[g]) do out[#out + 1] = W.players[n] and W.players[n].class or "?" end
	return table.concat(out, " ")
end

-- [[ what the client knows ]] a copy of the raid list taken when GROUP_ROSTER_UPDATE goes out
local snap
local function takeSnap()
	if not W.group then snap = nil return end
	local list, sub = {}, {}
	for i, n in ipairs(W.members()) do list[i] = n sub[n] = W.group.sub[n] end
	snap = {group = W.group, list = list, sub = sub}
end
local oldFireGroup = W.fireGroup
function W.fireGroup(event, ...)
	if event == "GROUP_ROSTER_UPDATE" then takeSnap() end
	return oldFireGroup(event, ...)
end
-- the list the client knows (the live one before the first update)
local function known()
	if snap and snap.group == W.group then return snap.list, snap.sub end
	return W.members(), W.group.sub
end
local oldMakeGroup = W.makeGroup
function W.makeGroup(...)
	W.rosterModel = nil
	snap = nil
	return oldMakeGroup(...)
end

local function count(g) local n = 0 for _, m in ipairs(W.group.list) do if W.group.sub[m] == g then n = n + 1 end end return n end

-- [[ the two moves ]] installed into every player's client
local function install(p)
	local env = p.env
	local function canMove() return W.group and (W.group.leader == p.name or W.group.assist[p.name]) and W.inGroup(p.name) end
	env.SetRaidSubgroup = function(i, g)
		if not W.group or not canMove() then return end
		local list = known()
		local n = list[i]
		if not n or not W.inGroup(n) then return end
		W.commands = (W.commands or 0) + 1
		if W.rosterModel == "frozen" then return end
		if W.group.sub[n] == g or count(g) >= 5 then return end
		W.group.sub[n] = g
		W.seq = W.seq + 1
		W.group.seq[n] = W.seq
		W.moves = (W.moves or 0) + 1
		W.rosterChanged()
	end
	env.SwapRaidSubgroup = function(i, j)
		if not W.group or not canMove() then return end
		local list, sub = known()
		local a, b = list[i], list[j]
		if not a or not b or a == b then return end
		-- the client refuses two players it sees in the same group
		if sub[a] == sub[b] then return end
		if not W.inGroup(a) or not W.inGroup(b) then return end
		W.commands = (W.commands or 0) + 1
		if W.rosterModel == "frozen" then return end
		local g = W.group
		g.sub[a], g.sub[b] = g.sub[b], g.sub[a]
		if W.rosterModel == "endFirst" then
			W.seq = W.seq + 1 g.seq[a] = W.seq
			W.seq = W.seq + 1 g.seq[b] = W.seq
		elseif W.rosterModel ~= "groupsOnly" then
			-- the two exchange their raid indexes too
			local ia, ib = X_CONTAINS(g.list, a), X_CONTAINS(g.list, b)
			g.list[ia], g.list[ib] = b, a
		end
		W.moves = (W.moves or 0) + 1
		W.rosterChanged()
	end
end
local oldNewPlayer = W.newPlayer
function W.newPlayer(...)
	local p = oldNewPlayer(...)
	install(p)
	return p
end

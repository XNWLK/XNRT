-- The raid as it is, the class order, saved group layouts, splitting a raid in two, and moving players into place.
-- Everything here is stored on this computer only: XNRTDB.classOrder = {"WARLOCK", ...} (nil = the default order),
-- XNRTDB.layouts = {[name] = {groups = {[1..8] = {names in order}}, t = when saved, split = {lead2, first2 = first
-- group of raid 2, summary} or nil}}.
-- Classes and roles of players come from Store.lua (X.ClassOf, X.RoleOf, X.SetRole).
local ADDON, X = ...

-- [[ the raid now ]] list of {name, class, group, rank, online, zone, role, index}, in raid index order
function X.Raid()
	local out = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local name, rank, subgroup, level, _, class, zone, online, dead, role, isML, combatRole = GetRaidRosterInfo(i)
			name = X.Full(name)
			if name then
				out[#out + 1] = {name = name, class = X.Plain(class), group = X.Plain(subgroup), rank = X.Plain(rank), online = X.Plain(online),
					zone = X.Plain(zone), level = X.Plain(level), isML = X.Plain(isML), role = X.Plain(combatRole), index = i}
			end
		end
	elseif IsInGroup() then
		local units = {"player", "party1", "party2", "party3", "party4"}
		for i, unit in ipairs(units) do
			local name = X.UnitFull(unit)
			if name then
				local _, class = UnitClass(unit)
				out[#out + 1] = {name = name, class = X.Plain(class), group = 1, rank = X.Plain(UnitIsGroupLeader(unit)) and 2 or 0,
					online = X.Plain(UnitIsConnected(unit)), level = X.Plain(UnitLevel(unit)), index = i, unit = unit}
			end
		end
	end
	return out
end
function X.RaidByName()
	local out = {}
	for _, m in ipairs(X.Raid()) do out[m.name] = m end
	return out
end
-- a typed name -> the player it means: exact (any case), else the only one whose name starts with it ("john" -> "John
-- Hank"); `names` = the players to choose from. Returns nil when nobody or several match.
function X.ResolveName(text, names)
	text = X.Trim(text or ""):lower()
	if text == "" then return nil end
	local found
	for _, n in ipairs(names) do
		if n:lower() == text or X.Short(n):lower() == text then return n end
	end
	for _, n in ipairs(names) do
		if n:lower():sub(1, #text) == text then
			if found then return nil end
			found = n
		end
	end
	return found
end

-- can I move players and mark? (raid leader or assistant)
function X.HasRaidPower()
	return X.Plain(UnitIsGroupLeader("player")) == true or X.Plain(UnitIsGroupAssistant("player")) == true
end

-- a player's class: what the raid says now, else what was learned before
local function classOf(name, raid)
	local m = (raid or X.RaidByName())[name]
	return (m and m.class) or X.ClassOf(name)
end
X.RaidClassOf = classOf

-- [[ class order ]]
X.DEFAULT_CLASS_ORDER = {"WARRIOR", "PALADIN", "ROGUE", "HUNTER", "SHAMAN", "DRUID", "WARLOCK", "MAGE", "PRIEST"}
function X.ClassOrder()
	local order = {}
	for _, c in ipairs(XNRTDB.classOrder or X.DEFAULT_CLASS_ORDER) do
		if X.CLASS_NAMES[c] and not X.Contains(order, c) then order[#order + 1] = c end
	end
	for _, c in ipairs(X.CLASSES) do if not X.Contains(order, c) then order[#order + 1] = c end end
	return order
end
function X.SetClassOrder(order)
	XNRTDB.classOrder = order and X.Copy(order) or nil
	X.Fire("XNRT_LAYOUTS")
end
-- sorts names by class order, then by name
function X.SortByClass(names, classOfName)
	local rank = {}
	for i, c in ipairs(X.ClassOrder()) do rank[c] = i end
	local raid = X.RaidByName()
	classOfName = classOfName or function(n) return classOf(n, raid) end
	local out = {}
	for _, n in ipairs(names) do out[#out + 1] = n end
	table.sort(out, function(a, b)
		local ra, rb = rank[classOfName(a) or ""] or 99, rank[classOfName(b) or ""] or 99
		if ra ~= rb then return ra < rb end
		return a < b
	end)
	return out
end

-- [[ layouts ]]
local function emptyGroups()
	local groups = {}
	for g = 1, 8 do groups[g] = {} end
	return groups
end
-- every saved layout, by name: {{name, groups, t, split}}
function X.Layouts()
	local out = {}
	for name, l in pairs(XNRTDB.layouts) do
		out[#out + 1] = {name = name, groups = l.groups, t = l.t, split = l.split}
	end
	table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
	return out
end
function X.GetLayout(name)
	local l = name and XNRTDB.layouts[name]
	if not l then return nil end
	return {name = name, groups = l.groups, t = l.t, split = l.split}
end
-- "Layout 3": the first number no layout has yet
function X.FreeLayoutName()
	local n = 1
	while XNRTDB.layouts["Layout " .. n] do n = n + 1 end
	return "Layout " .. n
end
-- saves (or overwrites) a layout; groups = {[1..8] = {names}}, at most 5 per group; split only for a split raid
function X.SaveLayout(name, groups, split)
	name = X.Trim(name or "")
	if name == "" then return nil end
	local clean = emptyGroups()
	for g = 1, 8 do
		for _, n in ipairs(groups and groups[g] or {}) do
			if #clean[g] < 5 then clean[g][#clean[g] + 1] = n end
		end
	end
	XNRTDB.layouts[name] = {groups = clean, t = X.Now(), split = split}
	X.Fire("XNRT_LAYOUTS")
	return name
end
function X.DeleteLayout(name)
	if not name or not XNRTDB.layouts[name] then return false end
	XNRTDB.layouts[name] = nil
	X.Fire("XNRT_LAYOUTS")
	return true
end

-- the raid's groups now: {[1..8] = {names in the order the game shows them}}
function X.CurrentGroups()
	local groups = emptyGroups()
	for _, m in ipairs(X.Raid()) do
		local g = m.group or 1
		if groups[g] then groups[g][#groups[g] + 1] = m.name end
	end
	return groups
end
-- the same groups, each sorted by class order
function X.SortedGroups(groups)
	local out = {}
	for g = 1, 8 do out[g] = X.SortByClass(groups[g] or {}) end
	return out
end
-- a layout made from a list of names: by class order, five per group
function X.AutoLayout(names)
	local groups = emptyGroups()
	local g = 1
	for _, n in ipairs(X.SortByClass(names)) do
		while #groups[g] >= 5 do g = g + 1 if g > 8 then return groups end end
		groups[g][#groups[g] + 1] = n
	end
	return groups
end

-- [[ roles for the split ]] "tank" / "healer" / "damage": what the player set here (X.SetRole), else what the game
-- says, else a guess from the class (priests heal, everyone else deals damage)
X.ROLE_NAMES = {tank = "Tank", healer = "Healer", damage = "Damage"}
function X.SplitRole(name, raid)
	local role = X.RoleOf(name)
	if role then return role end
	local m = (raid or X.RaidByName())[name]
	if m and m.role == "TANK" then return "tank" end
	if m and m.role == "HEALER" then return "healer" end
	if classOf(name, raid) == "PRIEST" then return "healer" end
	return "damage"
end

-- a player's strength for balancing: their average damage + healing per second in the fight reports of my logs
-- (the last 10 that have them), or nil when there are none
function X.PlayerStrength(name)
	local total, n = 0, 0
	for _, log in ipairs(X.Logs()) do
		local reps = log.reps or {}
		for i = #reps, 1, -1 do
			local rep = reps[i]
			local p = rep.players and rep.players[name]
			if p and rep.dur and rep.dur > 0 then
				total = total + ((p.d or 0) + (p.h or 0)) / rep.dur
				n = n + 1
				if n >= 10 then return total / n end
			end
		end
	end
	return n > 0 and total / n or nil
end

-- strength of each player; without a fight report: the average of the others. Returns {[name] = number}, measured
local function strengths(names)
	local out, sum, count = {}, 0, 0
	for _, n in ipairs(names) do
		local s = X.PlayerStrength(n)
		out[n] = s
		if s then sum = sum + s count = count + 1 end
	end
	for _, n in ipairs(names) do out[n] = out[n] or (count > 0 and sum / count or 100) end
	return out, count > 0
end
-- what the two halves of a split are made of; raid 2 begins at group `first2`
local function splitSummary(groups, first2)
	local names = {}
	for g = 1, 8 do for _, n in ipairs(groups[g] or {}) do names[#names + 1] = n end end
	local raid = X.RaidByName()
	local power, measured = strengths(names)
	local out = {}
	for side = 1, 2 do out[side] = {players = 0, tank = 0, healer = 0, damage = 0, power = 0, measured = measured, groups = {}} end
	for g = 1, 8 do
		local s = out[g < first2 and 1 or 2]
		for _, n in ipairs(groups[g] or {}) do
			local role = X.SplitRole(n, raid)
			s.players, s[role], s.power = s.players + 1, s[role] + 1, s.power + power[n]
		end
		if groups[g] and #groups[g] > 0 then s.groups[#s.groups + 1] = g end
	end
	for side = 1, 2 do out[side].power = math.floor(out[side].power + 0.5) end
	return out
end
-- the split of a layout whose groups were changed by hand, worked out again (nil for a layout that is no split)
function X.UpdatedSplit(split, groups)
	if not split then return nil end
	local first2 = split.first2 or 3
	local lead2
	for g = first2, 8 do if X.Contains(groups[g], split.lead2) then lead2 = split.lead2 end end
	return {lead2 = lead2, first2 = first2, summary = splitSummary(groups, first2)}
end

-- [[ splitting the raid ]] two raids of equal strength: tanks, healers and damage dealers spread evenly, classes spread
-- so both get the class buffs, strength (from the fight reports) balanced. I stay in raid 1 (from group 1 on), `lead2`
-- goes to raid 2 (from group 3 on, later when raid 1 needs more groups). Returns the groups, a summary per raid and the
-- first group of raid 2.
function X.SplitRaid(names, lead2, me)
	me = me or X.Me()
	local raid = X.RaidByName()
	local power = strengths(names)
	local ROLE_ORDER = {tank = 1, healer = 2, damage = 3}
	local people = {}
	for _, n in ipairs(names) do
		people[#people + 1] = {name = n, role = X.SplitRole(n, raid), class = classOf(n, raid) or "?", power = power[n]}
	end
	table.sort(people, function(a, b)
		if ROLE_ORDER[a.role] ~= ROLE_ORDER[b.role] then return ROLE_ORDER[a.role] < ROLE_ORDER[b.role] end
		if a.power ~= b.power then return a.power > b.power end
		return a.name < b.name
	end)
	local half = math.ceil(#people / 2)
	local sides = {{list = {}, roles = {}, classes = {}, power = 0}, {list = {}, roles = {}, classes = {}, power = 0}}
	local function put(p, side)
		local s = sides[side]
		s.list[#s.list + 1] = p
		s.roles[p.role] = (s.roles[p.role] or 0) + 1
		s.classes[p.class] = (s.classes[p.class] or 0) + 1
		s.power = s.power + p.power
		p.placed = true
	end
	for _, p in ipairs(people) do
		if p.name == me then put(p, 1) elseif lead2 and p.name == lead2 then put(p, 2) end
	end
	for _, p in ipairs(people) do
		if not p.placed then
			local a, b = sides[1], sides[2]
			local pick
			if #a.list >= half then pick = 2
			elseif #b.list >= half then pick = 1
			elseif (a.roles[p.role] or 0) ~= (b.roles[p.role] or 0) then pick = (a.roles[p.role] or 0) < (b.roles[p.role] or 0) and 1 or 2
			elseif (a.classes[p.class] or 0) ~= (b.classes[p.class] or 0) then pick = (a.classes[p.class] or 0) < (b.classes[p.class] or 0) and 1 or 2
			else pick = a.power <= b.power and 1 or 2 end
			put(p, pick)
		end
	end
	local groups = emptyGroups()
	local first2 = math.max(3, math.ceil(#sides[1].list / 5) + 1)
	for side = 1, 2 do
		local list = {}
		for _, p in ipairs(sides[side].list) do list[#list + 1] = p.name end
		list = X.SortByClass(list, function(n) return classOf(n, raid) end)
		local first = side == 1 and 1 or first2
		for i, n in ipairs(list) do
			local g = first + math.floor((i - 1) / 5)
			if g > 8 then break end
			table.insert(groups[g], n)
		end
	end
	return groups, splitSummary(groups, first2), first2
end
-- the split of the raid now, saved as a layout ("Split 01-15 20:30")
function X.SaveSplit(lead2)
	local names = {}
	for _, m in ipairs(X.Raid()) do names[#names + 1] = m.name end
	local groups, summary, first2 = X.SplitRaid(names, lead2)
	local name = X.SaveLayout("Split " .. date("%m-%d %H:%M", X.Now()), groups, {lead2 = lead2, first2 = first2, summary = summary})
	return name, summary
end
-- {1, 2, 3} -> "groups 1-3"
local function groupsText(list)
	if #list == 0 then return "no group" end
	if #list == 1 then return "group " .. list[1] end
	if list[#list] - list[1] == #list - 1 then return "groups " .. list[1] .. "-" .. list[#list] end
	return "groups " .. table.concat(list, ", ")
end
function X.SplitText(split)
	if not split or not split.summary then return "" end
	local parts = {}
	for side = 1, 2 do
		local s = split.summary[side]
		local damage = s.damage or s.dps or 0
		parts[#parts + 1] = "Raid " .. side
			.. " (" .. groupsText(s.groups or (side == 1 and {1, 2} or {3, 4})) .. "): " .. s.players .. " players, " ..
			s.tank .. " tank" .. (s.tank == 1 and "" or "s") .. ", " .. s.healer .. " healer" .. (s.healer == 1 and "" or "s") .. ", " .. damage .. " damage" ..
			(s.measured and (", about " .. X.Num(s.power) .. " damage+healing per second") or "")
	end
	return table.concat(parts, "\n") .. (split.lead2 and ("\nRaid 2 is led by " .. X.Short(split.lead2)) or "")
end

-- [[ moving players ]]
-- How the game orders a raid: every player has a raid index (GetRaidRosterInfo order) and the order of the players
-- inside a group is simply the order of their raid indexes. SetRaidSubgroup changes only a player's group (the index
-- stays, so a player entering a group does not go to its end). SwapRaidSubgroup exchanges two players of different
-- groups. The indexes given to both are read from the last raid list the game sent, so moves sent together all mean
-- the players of that list.
-- The mover works in rounds. Each round reads the raid, sends a batch of moves and waits for the game's next raid list
-- (GROUP_ROSTER_UPDATE, then a short pause):
--   1. players who are in the wrong group go into their group if it has room (SetRaidSubgroup);
--   2. else they swap with somebody in their group who does not belong there (SwapRaidSubgroup);
--   3. when everyone is in their group, the order inside each group: a player who is not on their place swaps places
--      with the one who is, through a "bridge" player of another group - swap(player, bridge), swap(bridge, other),
--      swap(player, bridge): the player and the other one exchange their raid indexes, the bridge ends where it was.
--      That player is then locked: they are never moved for the order again.
-- The player at raid index 1 always stays first in their group, so they are never moved for the order.
-- While somebody fights it waits (COMBAT_WAIT at most) and then goes on by itself.
-- It always stops: when a fight takes too long, without raid leader / assist, when the game moved nobody in two rounds,
-- and after at most MAX_ROUNDS rounds - with a plain message saying why.
local MAX_ROUNDS = 40
local MAX_MOVES = 10   -- group moves in one round
local MAX_ORDER = 4    -- order fixes (three swaps each) in one round
local PAUSE = 0.5      -- seconds after the game's last raid list before the next round
local NO_ANSWER = 4    -- seconds to wait for a raid list at most
local COMBAT_WAIT = 2 -- minutes to wait for a fight to end
local mover = nil
local lastRounds = 0 -- rounds of the last run (for the info line and tests)
X.MOVER_MAX_ROUNDS = MAX_ROUNDS

-- the raid as the game sends it: players by name (index, group, place in group), the groups in index order
local function readRoster()
	local r = {byName = {}, groups = {}, first = nil, key = {}}
	for g = 1, 8 do r.groups[g] = {} end
	for i = 1, GetNumGroupMembers() do
		local name, _, sub = GetRaidRosterInfo(i)
		name, sub = X.Full(name), X.Plain(sub)
		if name and sub and r.groups[sub] then
			local list = r.groups[sub]
			list[#list + 1] = name
			r.byName[name] = {index = i, group = sub, pos = #list}
			if not r.first then r.first = name end
			r.key[#r.key + 1] = name .. "@" .. sub
		end
	end
	r.key = table.concat(r.key, ",")
	return r
end

-- who is fighting? (names, or nil)
local function fighting()
	if X.Plain(InCombatLockdown()) then return X.Me() or "you" end
	local out = {}
	for i = 1, GetNumGroupMembers() do
		if X.Plain(UnitAffectingCombat("raid" .. i)) == true then
			out[#out + 1] = X.Short(X.UnitFull("raid" .. i) or "?")
			if #out >= 3 then break end
		end
	end
	return #out > 0 and table.concat(out, ", ") or nil
end

-- the wanted order of group g now: the player at raid index 1 first (if in g), then the target's players who are in
-- g, then everybody else in g in their current order
local function wantedOrder(r, g)
	local out = {}
	if r.first and r.byName[r.first].group == g then out[1] = r.first end
	for _, n in ipairs(mover.target[g]) do
		if r.byName[n] and r.byName[n].group == g and n ~= r.first then out[#out + 1] = n end
	end
	local fixed = #out
	for _, n in ipairs(r.groups[g]) do if not X.Contains(out, n) then out[#out + 1] = n end end
	return out, fixed
end

-- players not where the target wants them (names)
local function outOfPlace(r)
	local out = {}
	for g = 1, 8 do
		for _, n in ipairs(mover.target[g]) do
			local at = r.byName[n]
			if at and at.group ~= g then out[#out + 1] = n end
		end
		local order, fixed = wantedOrder(r, g)
		for p = 1, fixed do
			local n = order[p]
			if r.byName[n].pos ~= p and not X.Contains(out, n) then out[#out + 1] = n end
		end
	end
	return out
end

local function stopMover(text)
	if not mover then return end
	lastRounds = mover.round
	mover = nil
	if text then X.Print(text) end
	X.Fire("XNRT_MOVER")
end

-- step 1 and 2: everyone into their group. Returns the number of moves sent.
local function groupMoves(r)
	local size, sent, used = {}, 0, {}
	for g = 1, 8 do size[g] = #r.groups[g] end
	local wrong = {}
	for g = 1, 8 do
		for _, n in ipairs(mover.target[g]) do
			local at = r.byName[n]
			if at and at.group ~= g then wrong[#wrong + 1] = n end
		end
	end
	if #wrong == 0 then return 0, 0 end
	-- 1. into a group with room
	for _, n in ipairs(wrong) do
		local at, g = r.byName[n], mover.want[n]
		if sent < MAX_MOVES and size[g] < 5 then
			SetRaidSubgroup(at.index, g)
			size[g], size[at.group] = size[g] + 1, size[at.group] - 1
			sent = sent + 1
			used[n] = true
		end
	end
	if sent > 0 then return sent, #wrong end
	-- 2. swap with somebody in that group who belongs elsewhere (best: somebody who belongs where this player is now)
	for _, n in ipairs(wrong) do
		local at, g = r.byName[n], mover.want[n]
		if sent < MAX_MOVES and not used[n] then
			local pick
			for _, o in ipairs(r.groups[g]) do
				if not used[o] and mover.want[o] ~= g then
					if mover.want[o] == at.group then pick = o break end
					pick = pick or o
				end
			end
			if pick then
				SwapRaidSubgroup(at.index, r.byName[pick].index)
				used[n], used[pick] = true, true
				sent = sent + 1
			end
		end
	end
	return sent, #wrong
end

-- step 3: the order inside the groups. Returns the number of moves sent.
-- With nobody in any other group (a raid of five) there is no bridge: the player goes into an empty group first and
-- swaps with the other one in the next round (the game refuses swaps inside one group); step 1 then brings the other
-- one back. Its raid index stays, so it ends on the player's old place.
local function orderMoves(r)
	local sent, fixes, used = 0, 0, {}
	if r.first then used[r.first] = true end
	local function bridgeFor(g)
		local any = false
		for h = 8, 1, -1 do
			if h ~= g then
				for _, n in ipairs(r.groups[h]) do
					any = true
					if not used[n] then return n end
				end
			end
		end
		return nil, any
	end
	for g = 1, 8 do
		local order, fixed = wantedOrder(r, g)
		for p = 1, fixed do
			local n = order[p]
			local at = r.byName[n]
			local other = r.groups[g][p]
			if fixes < MAX_ORDER and at.pos ~= p and not mover.locked[n] and not used[n] and other and not used[other] then
				local bridge, anybody = bridgeFor(g)
				if not bridge and (anybody or sent > 0) then return sent end
				if not bridge then
					-- no other group in use: park the player in an empty group (the swap follows next round)
					local empty
					for h = 8, 1, -1 do if #r.groups[h] == 0 then empty = h break end end
					if not empty then return sent end
					SetRaidSubgroup(at.index, empty)
					mover.parked = {name = n, other = other, g = g}
					mover.locked[n] = true
					return 1
				end
				local a, b, c = at.index, r.byName[bridge].index, r.byName[other].index
				SwapRaidSubgroup(a, b)
				SwapRaidSubgroup(b, c)
				SwapRaidSubgroup(a, b)
				mover.locked[n] = true
				used[n], used[other], used[bridge] = true, true, true
				sent, fixes = sent + 3, fixes + 1
			end
		end
	end
	return sent
end

-- the second half of parking: the parked player (now alone in another group) swaps with the other one
local function parkedMove(r)
	local pk = mover.parked
	mover.parked = nil
	local a, b = r.byName[pk.name], r.byName[pk.other]
	if a and b and a.group ~= pk.g and b.group == pk.g then
		SwapRaidSubgroup(a.index, b.index)
		return 1
	end
	return 0
end

local function finish(r)
	local left = outOfPlace(r)
	local rounds = mover.round - 1
	if #left == 0 and mover.moves == 0 then
		stopMover("the raid groups are already as wanted")
	elseif #left == 0 then
		stopMover("raid groups arranged (" .. rounds .. " round" .. (rounds == 1 and "" or "s") .. ")")
	else
		local names = {}
		for i = 1, math.min(5, #left) do names[i] = X.Short(left[i]) end
		stopMover("raid groups done as far as the game allowed: " .. #left .. " player" .. (#left == 1 and " is" or "s are") ..
			" not where you wanted (" .. table.concat(names, ", ") .. (#left > 5 and ", ..." or "") .. ")")
	end
end

local round
-- somebody fights: look again every second, give up after COMBAT_WAIT
local function waitForCombat(who)
	if not mover.combatSince then
		mover.combatSince = GetTime()
		X.Print("waiting with moving players: in combat: " .. who .. ". It goes on by itself after the fight (" .. COMBAT_WAIT ..
			" minutes at most, Stop moving cancels it).")
	elseif GetTime() - mover.combatSince >= COMBAT_WAIT * 60 then
		stopMover("stopped moving players: after " .. COMBAT_WAIT .. " minutes still in combat: " .. who .. ". Try again after the fight.")
		return
	end
	local changed = mover.fighters ~= who
	mover.fighters = who
	local token = {}
	mover.waiting = token
	X.After(1, function() if mover and mover.waiting == token then round() end end)
	if changed then X.Fire("XNRT_MOVER") end
end
-- waits for the game's next raid list (or a few seconds if none comes), then the next round
local function wait()
	local token = {}
	mover.waiting = token
	X.After(NO_ANSWER, function() if mover and mover.waiting == token then round() end end)
	X.Fire("XNRT_MOVER")
end

function round()
	if not mover then return end
	mover.waiting = nil
	if not IsInRaid() then stopMover("stopped moving players: you are not in a raid") return end
	if not X.CanLead() then stopMover("stopped moving players: you need to be raid leader or assistant") return end
	local who = fighting()
	if who then waitForCombat(who) return end
	mover.combatSince, mover.fighters = nil, nil
	local r = readRoster()
	-- nothing changed since the moves were sent: maybe the game is slow, so wait once more without sending anything;
	-- the second time the game is not moving anyone
	if mover.sentLast and r.key == mover.lastKey then
		mover.stalls = mover.stalls + 1
		if mover.stalls >= 2 then stopMover("stopped moving players: the game did not move anyone") return end
		wait()
		return
	end
	mover.stalls = 0
	if mover.round >= MAX_ROUNDS then
		local left = #outOfPlace(r)
		stopMover("stopped moving players after " .. MAX_ROUNDS .. " rounds" .. (left > 0 and (": " .. left .. " still not in place") or ""))
		return
	end
	mover.round = mover.round + 1
	mover.lastKey = r.key
	local sent = 0
	if mover.parked then sent = parkedMove(r) end
	if sent == 0 then sent = groupMoves(r) end
	if sent == 0 then sent = orderMoves(r) end
	mover.sentLast = sent > 0
	if sent == 0 then finish(r) return end
	mover.moves = mover.moves + sent
	wait()
end

X.On("GROUP_ROSTER_UPDATE", function()
	if mover and mover.waiting then X.Debounce("xnrt-mover", PAUSE, function() if mover and mover.waiting then round() end end) end
end)

-- arranges the raid like `target` ({[g] = {names in order}}); players not in the target stay where they are (unless
-- they must make room)
function X.ApplyGroups(target)
	if not IsInRaid() then X.Print("you are not in a raid") return false end
	if not X.CanLead() then X.Print("you need to be raid leader or assistant to move players") return false end
	local clean, want = emptyGroups(), {}
	for g = 1, 8 do
		for _, n in ipairs(target[g] or {}) do
			if not want[n] and #clean[g] < 5 then clean[g][#clean[g] + 1] = n want[n] = g end
		end
	end
	mover = {target = clean, want = want, locked = {}, round = 0, moves = 0, stalls = 0}
	round()
	return true
end
function X.MoverBusy() return mover ~= nil end
-- who the mover waits for (they are in combat), or nil
function X.MoverWaitsFor() return mover and mover.fighters end
-- the round now (or of the last run)
function X.MoverRound() return mover and mover.round or lastRounds end
function X.StopMover() stopMover("stopped moving players") end

-- sorts every raid group by the class order, nobody changes group
-- (while players are being moved: the groups they are on the way to)
function X.SortRaidGroups()
	return X.ApplyGroups(X.SortedGroups(mover and mover.target or X.CurrentGroups()))
end
-- two players change places, or (without b) a goes into group g. While players are being moved, the change goes into
-- the order the mover is working on.
function X.SwapInRaid(a, b, g)
	local r = readRoster()
	for _, n in ipairs({a, b}) do
		if not r.byName[n] then X.Print(X.Short(n) .. " is not in the raid any more") return false end
	end
	local groups = mover and mover.target or X.CurrentGroups()
	local function groupOf(n)
		if not mover or mover.want[n] then return mover and mover.want[n] or r.byName[n].group end
		-- joined after the mover started: they belong where they are
		local at = r.byName[n].group
		if #groups[at] >= 5 then return nil end
		table.insert(groups[at], n)
		mover.want[n] = at
		return at
	end
	local ga = groupOf(a)
	local gb = g
	if b then gb = groupOf(b) end
	if not ga or not gb or (not b and gb ~= ga and #groups[gb] >= 5) then
		X.Print("still moving players: try that change again when it is done")
		return false
	end
	if ga == gb and (a == r.first or b == r.first) then
		X.Print(X.Short(r.first) .. " is at the top of the raid list and always stays first in their group, so nobody was moved")
		return false
	end
	local ia = X.Contains(groups[ga], a)
	if b then
		local ib = X.Contains(groups[gb], b)
		groups[ga][ia], groups[gb][ib] = b, a
	else
		table.remove(groups[ga], ia)
		table.insert(groups[gb], a)
	end
	if not mover then return X.ApplyGroups(groups) end
	mover.want[a] = gb
	if b then mover.want[b] = ga end
	mover.locked = {} -- places changed: everyone may be moved for the order once more
	X.Print("still moving players: " .. (b and (X.Short(a) .. " and " .. X.Short(b) .. " change places") or (X.Short(a) .. " goes to group " .. gb)) .. " on the way")
	return true
end
-- puts everyone in a saved layout's groups, in its order (sorted by class order inside each group with sortInside)
function X.ApplyLayout(layout, sortInside)
	if type(layout) == "string" then layout = X.GetLayout(layout) end
	if not layout then return false end
	local target = emptyGroups()
	for g = 1, 8 do target[g] = layout.groups[g] or {} end
	if sortInside then target = X.SortedGroups(target) end
	return X.ApplyGroups(target)
end

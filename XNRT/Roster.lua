-- The raid as it is, the team's members (class, main / alt, note), saved group layouts, sorting raid groups by class
-- and moving players into place.
-- Documents: "members" {[name] = {class, main, note}}, "layouts" {list = {{name, groups = {[1..8] = {names}}}}},
-- "rules" {classOrder = {...}}.
local ADDON, X = ...

-- [[ the raid now ]] list of {name, class, group, rank, online, zone, role, index}
function X.Raid()
	local out = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local name, rank, subgroup, level, _, class, zone, online, dead, role, isML, combatRole = GetRaidRosterInfo(i)
			name = X.Full(name)
			if name then
				out[#out + 1] = {name = name, class = class, group = subgroup, rank = rank, online = online, zone = X.Plain(zone),
					level = level, isML = isML, role = combatRole, index = i}
			end
		end
	elseif IsInGroup() then
		local units = {"player", "party1", "party2", "party3", "party4"}
		for i, unit in ipairs(units) do
			local name = X.UnitFull(unit)
			if name then
				local _, class = UnitClass(unit)
				out[#out + 1] = {name = name, class = class, group = 1, rank = UnitIsGroupLeader(unit) and 2 or 0,
					online = UnitIsConnected(unit), level = UnitLevel(unit), index = i, unit = unit}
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
	return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end

-- [[ members ]]
function X.Members(team)
	return X.Doc(team or X.Team(), "members") or {}
end
function X.ClassOf(name, team)
	local m = X.Members(team)[name]
	if m and m.class then return m.class end
	local r = X.RaidByName()[name]
	if r then return r.class end
	return nil
end
-- the main of an alt (or the player itself)
function X.MainOf(name, team)
	local m = X.Members(team)[name]
	if m and m.main and m.main ~= name then return m.main end
	return name
end
function X.AltsOf(main, team)
	local out = {}
	for name, m in pairs(X.Members(team)) do
		if m.main == main and name ~= main then out[#out + 1] = name end
	end
	table.sort(out)
	return out
end
function X.SetMember(team, name, fields)
	return X.EditDoc(team, "members", function(d)
		d[name] = d[name] or {}
		for k, v in pairs(fields) do
			if v == "" or v == false then d[name][k] = nil else d[name][k] = v end
		end
	end)
end
function X.RemoveMember(team, name)
	return X.EditDoc(team, "members", function(d) d[name] = nil end)
end
-- leaders and officers add everyone they raid with (class known) to the members list
local function addRaidMembers()
	local team = X.Team()
	-- only the player recording the raid adds them (two writers at once would lose each other's changes)
	if not team or not X.IsLead(team) or (IsInGroup() and X.IsRecorder and not X.IsRecorder(team)) then return end
	local members = X.Members(team)
	local new = {}
	for _, m in ipairs(X.Raid()) do
		if m.class and not members[m.name] then new[#new + 1] = m end
	end
	if #new == 0 then return end
	X.EditDoc(team, "members", function(d)
		for _, m in ipairs(new) do d[m.name] = {class = m.class} end
	end)
end
X.On("GROUP_ROSTER_UPDATE", function() X.Debounce("members", 5, addRaidMembers) end)

-- [[ class order ]]
X.DEFAULT_CLASS_ORDER = {"WARRIOR", "PALADIN", "ROGUE", "HUNTER", "SHAMAN", "DRUID", "WARLOCK", "MAGE", "PRIEST"}
function X.ClassOrder(team)
	local d = X.Doc(team or X.Team(), "rules")
	local order = {}
	for _, c in ipairs((d and d.classOrder) or X.DEFAULT_CLASS_ORDER) do order[#order + 1] = c end
	for _, c in ipairs(X.CLASSES) do if not X.Contains(order, c) then order[#order + 1] = c end end
	return order
end
function X.SetClassOrder(team, order)
	return X.EditDoc(team, "rules", function(d) d.classOrder = order end)
end
-- sorts names by class order, then by name
function X.SortByClass(names, team, classOf)
	local rank = {}
	for i, c in ipairs(X.ClassOrder(team)) do rank[c] = i end
	classOf = classOf or function(n) return X.ClassOf(n, team) end
	local out = {}
	for _, n in ipairs(names) do out[#out + 1] = n end
	table.sort(out, function(a, b)
		local ra, rb = rank[classOf(a) or ""] or 99, rank[classOf(b) or ""] or 99
		if ra ~= rb then return ra < rb end
		return a < b
	end)
	return out
end

-- [[ layouts ]]
function X.Layouts(team)
	local d = X.Doc(team or X.Team(), "layouts")
	return (d and d.list) or {}
end
function X.SaveLayout(team, name, groups, split)
	return X.EditDoc(team, "layouts", function(d)
		d.list = d.list or {}
		for _, l in ipairs(d.list) do
			if l.name == name then l.groups = groups l.split = split or l.split return end
		end
		d.list[#d.list + 1] = {name = name, groups = groups, split = split}
	end)
end

-- [[ roles ]] "tank" / "healer" / "dps": set on the member (Roster tab, right-click), else what the game says, else
-- a guess from the class (priests heal, everyone else deals damage)
X.ROLE_NAMES = {tank = "Tank", healer = "Healer", dps = "Damage"}
function X.RoleOf(name, team)
	local m = X.Members(team)[name]
	if m and m.role then return m.role end
	local r = X.RaidByName()[name]
	if r and r.role == "TANK" then return "tank" end
	if r and r.role == "HEALER" then return "healer" end
	local class = (m and m.class) or (r and r.class)
	if class == "PRIEST" then return "healer" end
	return "dps"
end

-- a player's strength for balancing: their average damage + healing per second in the team's fight reports
-- (the last 10 that have them), or nil when there are none
function X.PlayerStrength(team, name)
	team = team or X.Team()
	local keys = X.DocKeys(team, "rep:")
	local total, n = 0, 0
	for i = #keys, 1, -1 do
		local rep = X.Doc(team, keys[i])
		local p = rep and rep.players and rep.players[name]
		if p and rep.dur and rep.dur > 0 then
			total = total + ((p.d or 0) + (p.h or 0)) / rep.dur
			n = n + 1
			if n >= 10 then break end
		end
	end
	return n > 0 and total / n or nil
end

-- [[ splitting the raid ]] two raids of equal strength: tanks, healers and damage dealers spread evenly, classes spread
-- so both get the class buffs, strength (from the fight reports) balanced. The leader stays in raid 1 (groups 1-2),
-- `lead2` goes to raid 2 (groups 3-4). Returns the groups and a summary per raid.
function X.SplitRaid(names, lead2, team, me)
	team = team or X.Team()
	me = me or X.Me()
	local known, sum = {}, 0
	for _, n in ipairs(names) do
		local s = X.PlayerStrength(team, n)
		known[n] = s
		if s then sum = sum + s end
	end
	local count = 0
	for _ in pairs(known) do count = count + 1 end
	local average = count > 0 and sum / count or 100
	local ROLE_ORDER = {tank = 1, healer = 2, dps = 3}
	local people = {}
	for _, n in ipairs(names) do
		people[#people + 1] = {name = n, role = X.RoleOf(n, team), class = X.ClassOf(n, team) or "?", power = known[n] or average}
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
	end
	for _, p in ipairs(people) do
		if p.name == me then put(p, 1) p.placed = true end
		if lead2 and p.name == lead2 then put(p, 2) p.placed = true end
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
	local groups = {}
	for g = 1, 8 do groups[g] = {} end
	local summary = {}
	for side = 1, 2 do
		local list = {}
		for _, p in ipairs(sides[side].list) do list[#list + 1] = p.name end
		list = X.SortByClass(list, team)
		local first = side == 1 and 1 or 3
		for i, n in ipairs(list) do
			local g = first + math.floor((i - 1) / 5)
			if g > 8 then break end
			table.insert(groups[g], n)
		end
		local s = sides[side]
		summary[side] = {players = #s.list, tank = s.roles.tank or 0, healer = s.roles.healer or 0, dps = s.roles.dps or 0,
			power = math.floor(s.power + 0.5), measured = count > 0}
	end
	return groups, summary
end
-- the split made into a saved layout ("Split 01-15")
function X.SaveSplit(team, lead2)
	local names = {}
	for _, m in ipairs(X.Raid()) do names[#names + 1] = m.name end
	local groups, summary = X.SplitRaid(names, lead2, team)
	local name = "Split " .. date("%m-%d %H:%M")
	X.SaveLayout(team, name, groups, {lead2 = lead2, summary = summary})
	return name, summary
end
function X.SplitText(split)
	if not split or not split.summary then return "" end
	local parts = {}
	for side = 1, 2 do
		local s = split.summary[side]
		parts[#parts + 1] = "Raid " .. side .. " (groups " .. (side == 1 and "1-2" or "3-4") .. "): " .. s.players .. " players, " ..
			s.tank .. " tank" .. (s.tank == 1 and "" or "s") .. ", " .. s.healer .. " healer" .. (s.healer == 1 and "" or "s") .. ", " .. s.dps .. " damage" ..
			(s.measured and (", about " .. X.Num(s.power) .. " damage+healing per second") or "")
	end
	return table.concat(parts, "\n") .. (split.lead2 and ("\nRaid 2 is led by " .. X.Short(split.lead2)) or "")
end
function X.DeleteLayout(team, name)
	return X.EditDoc(team, "layouts", function(d)
		for i, l in ipairs(d.list or {}) do if l.name == name then table.remove(d.list, i) return end end
		return false
	end)
end
-- the raid's groups now: {[1..8] = {names in the order the game shows them}}
function X.CurrentGroups()
	local groups = {}
	for g = 1, 8 do groups[g] = {} end
	for _, m in ipairs(X.Raid()) do
		local g = m.group or 1
		groups[g][#groups[g] + 1] = m.name
	end
	return groups
end
-- the same groups, each sorted by class order
function X.SortedGroups(groups, team)
	local out = {}
	for g = 1, 8 do out[g] = X.SortByClass(groups[g] or {}, team) end
	return out
end
-- a layout made from a list of names: tanks and healers spread, the rest by class order
-- (people: {name = class}; roles: {name = "TANK" / "HEALER"})
function X.AutoLayout(names, team, roles)
	roles = roles or {}
	local sorted = X.SortByClass(names, team)
	local groups = {}
	for g = 1, 8 do groups[g] = {} end
	local g = 1
	for _, n in ipairs(sorted) do
		while #groups[g] >= 5 do g = g + 1 if g > 8 then return groups end end
		groups[g][#groups[g] + 1] = n
	end
	return groups
end

-- [[ moving players ]] one move at a time; after each the game sends a new roster, then the next move is worked out.
-- Assumption (unverified in the game): a player who enters a raid group is shown at the end of it, so the order inside a
-- group is made by moving players out and back in, in the wanted order.
local mover = nil

local function rosterState()
	local groups, where, index = {}, {}, {}
	for g = 1, 8 do groups[g] = {} end
	for _, m in ipairs(X.Raid()) do
		groups[m.group][#groups[m.group] + 1] = m.name
		where[m.name] = m.group
		index[m.name] = m.index
	end
	return groups, where, index
end

-- the next move towards `target` ({[g] = {names}}), or nil when done
local function nextMove(target, step)
	local groups, where, index = rosterState()
	local want = {}
	for g = 1, 8 do for _, n in ipairs(target[g] or {}) do if where[n] then want[n] = g end end end
	-- 1. everyone into the right group
	for g = 1, 8 do
		for _, n in ipairs(target[g] or {}) do
			local from = where[n]
			if from and from ~= g then
				if #groups[g] < 5 then return {"move", index[n], g, n} end
				-- swap with somebody in g who belongs elsewhere (preferably in n's current group)
				local pick
				for _, o in ipairs(groups[g]) do
					if want[o] ~= g then
						if want[o] == from then pick = o break end
						pick = pick or o
					end
				end
				if pick then return {"swap", index[n], index[pick], n, pick} end
			end
		end
	end
	-- 2. the order inside each group: from the first player out of place on, everyone goes out and back in, in the
	-- wanted order (players not in the target come last, in their current order)
	for g = 1, 8 do
		local wanted = {}
		for _, n in ipairs(target[g] or {}) do if where[n] == g then wanted[#wanted + 1] = n end end
		for _, n in ipairs(groups[g]) do if not X.Contains(wanted, n) then wanted[#wanted + 1] = n end end
		local now = groups[g]
		local first
		for i, n in ipairs(wanted) do if now[i] ~= n then first = i break end end
		if first then
			local list = {}
			for i = first, #wanted do list[#list + 1] = wanted[i] end
			return {"cycle", g, list}
		end
	end
	return nil
end

-- one player out of group g and back in (two moves): through a free place, or by swapping with the last player of
-- another group and back (that group's order stays the same)
local function cycleOut(name, g)
	local groups, where, index = rosterState()
	if where[name] ~= g then return false end
	for h = 8, 1, -1 do
		if h ~= g and #groups[h] < 5 then
			SetRaidSubgroup(index[name], h)
			mover.phase2 = {"back", name, g}
			return true
		end
	end
	for h = 8, 1, -1 do
		local last = groups[h][#groups[h]]
		if h ~= g and last then
			SwapRaidSubgroup(index[name], index[last])
			mover.phase2 = {"swap", name, last}
			return true
		end
	end
	return false
end

local function stopMover(text)
	if mover then
		mover = nil
		if text then X.Print(text) end
		X.Fire("XNRT_MOVER")
	end
end

local function doStep()
	if not mover then return end
	if InCombatLockdown() then stopMover("stopped moving players: you are in combat") return end
	if not X.HasRaidPower() then stopMover("stopped moving players: you need to be raid leader or assistant") return end
	if mover.steps >= mover.max then stopMover("stopped moving players after " .. mover.steps .. " moves: the groups did not end up as wanted") return end
	if mover.phase2 then
		-- second half of a cycle / swap back
		local p = mover.phase2
		mover.phase2 = nil
		local _, _, index = rosterState()
		if p[1] == "back" then SetRaidSubgroup(index[p[2]], p[3])
		else SwapRaidSubgroup(index[p[2]], index[p[3]]) end
		mover.steps = mover.steps + 1
		mover.waiting = GetTime()
		return
	end
	-- players still to go out and back in, in order
	if mover.cycle and #mover.cycle.list > 0 then
		local name = table.remove(mover.cycle.list, 1)
		if cycleOut(name, mover.cycle.g) then
			mover.steps = mover.steps + 1
			mover.waiting = GetTime()
			return
		end
	end
	mover.cycle = nil
	local m = nextMove(mover.target, mover.steps)
	if not m then
		local moves = mover.steps
		stopMover()
		X.Print("raid groups arranged (" .. moves .. " moves)")
		return
	end
	if m[1] == "move" then SetRaidSubgroup(m[2], m[3])
	elseif m[1] == "swap" then SwapRaidSubgroup(m[2], m[3])
	elseif m[1] == "cycle" then
		mover.cycle = {g = m[2], list = m[3]}
		return doStep()
	end
	mover.steps = mover.steps + 1
	mover.waiting = GetTime()
end

X.On("GROUP_ROSTER_UPDATE", function()
	if mover and mover.waiting then
		mover.waiting = nil
		X.After(0.2, doStep)
	end
end)
-- a move the game ignored: try the next step after a second
C_Timer.NewTicker(1, function()
	if mover and mover.waiting and GetTime() - mover.waiting > 2 then
		mover.waiting = nil
		mover.stuck = (mover.stuck or 0) + 1
		if mover.stuck > 5 then stopMover("stopped moving players: the game did not move them") else doStep() end
	end
end)

-- arranges the raid like `target` ({[g] = {names in order}}); players not in the target stay where they are
function X.ApplyGroups(target)
	if not IsInRaid() then X.Print("you are not in a raid") return false end
	if not X.HasRaidPower() then X.Print("you need to be raid leader or assistant to move players") return false end
	if InCombatLockdown() then X.Print("not in combat") return false end
	mover = {target = target, steps = 0, max = 160}
	X.Fire("XNRT_MOVER")
	doStep()
	return true
end
function X.MoverBusy() return mover ~= nil end
function X.StopMover() stopMover("stopped moving players") end

-- sorts every raid group by the class order, nobody changes group
function X.SortRaidGroups()
	return X.ApplyGroups(X.SortedGroups(X.CurrentGroups()))
end
-- puts everyone in a saved layout's groups (sorted by class order inside each group)
function X.ApplyLayout(layout, sortInside)
	local target = {}
	for g = 1, 8 do target[g] = layout.groups[g] or {} end
	if sortInside then target = X.SortedGroups(target) end
	return X.ApplyGroups(target)
end

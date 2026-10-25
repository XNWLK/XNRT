-- Soft reserve: each raider reserves up to N items of a raid (document "sr:<raid>" = {max, locked, list = {[name] =
-- {{id, name}}}}). Leaders and officers change it directly; raiders send their wish ("SR") and the player recording
-- the raid (a leader, else an officer) writes it in, so everyone sees all reserves. When a reserved item drops, the
-- master looter gets a panel to give it to the reserver, or to pick one of several reservers at random.
local ADDON, X = ...

function X.ReserveKey(raidKey) return "sr:" .. raidKey end
function X.Reserves(team, raidKey)
	return X.Doc(team or X.Team(), X.ReserveKey(raidKey)) or {max = 2, locked = false, list = {}}
end
local function same(a, b) return (a.id and b.id and a.id == b.id) or (a.name and b.name and a.name == b.name) end
-- who reserved an item: {names}
function X.ReservedBy(team, raidKey, item)
	local out = {}
	for name, items in pairs(X.Reserves(team, raidKey).list or {}) do
		for _, it in ipairs(items) do if same(it, item) then out[#out + 1] = name break end end
	end
	table.sort(out)
	return out
end

-- the reserve list of one player is changed by someone allowed to write it (a check of the rules first)
local function applyReserve(team, raidKey, name, items)
	return X.EditDoc(team, X.ReserveKey(raidKey), function(d)
		d.max = d.max or 2
		d.list = d.list or {}
		if d.locked and not X.IsLead(team) then return false end
		local clean = {}
		for i = 1, math.min(#items, d.max) do
			local it = items[i]
			if type(it) == "table" and (type(it.id) == "number" or type(it.name) == "string") then
				clean[#clean + 1] = {id = tonumber(it.id), name = type(it.name) == "string" and it.name:sub(1, 80) or nil}
			end
		end
		if #clean == 0 then d.list[name] = nil else d.list[name] = clean end
	end)
end

-- my reserves for a raid: in a group they go to the player recording the raid, who writes everyone's in (two
-- writers at once would lose each other's); outside a group a leader or officer writes them directly
function X.SetMyReserves(team, raidKey, items)
	if X.IsRecorder(team) or (X.IsLead(team) and not X.GroupChannel()) then return applyReserve(team, raidKey, X.Me(), items) end
	if not X.GroupChannel() then X.Print("you can reserve when you are in a group with the raid leader or an officer") return false end
	local r = X.Reserves(team, raidKey)
	if r.locked then X.Print("the reserves for this raid are locked") return false end
	X.pendingReserve = {raid = raidKey, items = items, t = GetTime()}
	X.Send({k = "SR", tm = team.id, r = raidKey, items = items}, nil, 2)
	X.Fire("XNRT_RESERVES")
	return true
end
function X.ToggleReserve(team, raidKey, item)
	local mine = X.Copy(X.Reserves(team, raidKey).list[X.Me()] or {})
	if X.pendingReserve and X.pendingReserve.raid == raidKey and GetTime() - X.pendingReserve.t < 10 then mine = X.Copy(X.pendingReserve.items) end
	for i, it in ipairs(mine) do
		if same(it, item) then table.remove(mine, i) return X.SetMyReserves(team, raidKey, mine) end
	end
	local max = X.Reserves(team, raidKey).max or 2
	if #mine >= max then X.Print("you can reserve " .. max .. " item" .. (max == 1 and "" or "s") .. " - take one off first") return false end
	mine[#mine + 1] = {id = item.id, name = item.name}
	return X.SetMyReserves(team, raidKey, mine)
end
X.commHandlers.SR = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.r) ~= "string" or type(msg.items) ~= "table" then return end
	local team = X.GetTeam(msg.tm)
	if not team or not X.IsRecorder(team) then return end
	applyReserve(team, msg.r, sender, msg.items)
end
X.On("XNRT_DOC", function(_, key)
	if key:sub(1, 3) == "sr:" then
		if X.pendingReserve and key == X.ReserveKey(X.pendingReserve.raid) then X.pendingReserve = nil end
		X.Fire("XNRT_RESERVES")
	end
end)

-- leaders and officers: how many per player, lock, clear
function X.SetReserveRules(team, raidKey, fields)
	return X.EditDoc(team, X.ReserveKey(raidKey), function(d)
		d.list = d.list or {}
		d.max = d.max or 2
		if fields.max then d.max = fields.max end
		if fields.locked ~= nil then d.locked = fields.locked end
		if fields.clear then d.list = {} end
	end)
end

-- [[ the raid's loot ]] from the game's encounter journal, per boss, plus anything that dropped in the team's logs
local lootCache = {}
function X.RaidLoot(raidKey, team)
	team = team or X.Team()
	if lootCache[raidKey] and #lootCache[raidKey] > 0 then return lootCache[raidKey] end
	local out, seen = {}, {}
	local raid = X.FindRaid(raidKey, team)
	local function add(item)
		local k = item.id or item.name
		if k and not seen[k] then seen[k] = true out[#out + 1] = item end
	end
	if raid and raid.journalID and EJ_SelectInstance and C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex then
		X.Try(EJ_SelectInstance, raid.journalID)
		for _, b in ipairs(raid.bosses) do
			if b.jid then
				X.Try(EJ_SelectEncounter, b.jid)
				for i = 1, (X.Try(EJ_GetNumLoot) or 0) do
					local info = X.Try(C_EncounterJournal.GetLootInfoByIndex, i)
					if info and info.itemID then
						add({id = info.itemID, name = info.name, q = info.itemQuality, icon = info.icon, boss = b.name})
					end
				end
			end
		end
	end
	for _, e in ipairs(X.Logs(team)) do
		if e.log.raidKey == raidKey then
			for _, l in ipairs(e.log.loot or {}) do add({id = l.item, name = l.name, q = l.q, boss = l.boss}) end
		end
	end
	lootCache[raidKey] = out
	return out
end
function X.ForgetRaidLoot() lootCache = {} end

-- [[ in the loot window ]] reserved items of the open corpse, for the master looter
function X.ReservedInLoot(team)
	local out = {}
	local raidKey
	local name, kind = GetInstanceInfo()
	if kind == "raid" then raidKey = X.KeyOf(name) end
	local up = X.UpNext(team)
	raidKey = raidKey or (up and up.raid)
	if not raidKey then return out, nil end
	for slot = 1, (X.Try(GetNumLootItems) or 0) do
		local link = X.Try(GetLootSlotLink, slot)
		local _, itemName, _, _, quality = X.Try(GetLootSlotInfo, slot)
		local id = link and tonumber(link:match("item:(%d+)"))
		if id or itemName then
			local by = X.ReservedBy(team, raidKey, {id = id, name = itemName})
			if #by > 0 then out[#out + 1] = {slot = slot, id = id, name = itemName, q = quality, by = by} end
		end
	end
	return out, raidKey
end
-- one of several reservers at random (rolls 1-100, highest wins; everyone with XNRT sees the rolls)
function X.RollAmong(names, itemName)
	local rolls, best = {}, nil
	for _, n in ipairs(names) do
		local r = math.random(1, 100)
		rolls[#rolls + 1] = {name = n, roll = r}
		if not best or r > best.roll then best = rolls[#rolls] end
	end
	X.Send({k = "SRW", item = itemName, rolls = rolls, winner = best.name}, nil, 1)
	X.ShowRollResult(itemName, rolls, best.name)
	return best.name, rolls
end
function X.ShowRollResult(itemName, rolls, winner)
	local parts = {}
	for _, r in ipairs(rolls) do parts[#parts + 1] = X.Short(r.name) .. " " .. r.roll end
	X.Print("soft reserve roll for " .. tostring(itemName) .. ": " .. table.concat(parts, ", ") .. " - " .. X.Short(winner) .. " wins")
end
X.commHandlers.SRW = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.rolls) ~= "table" or type(msg.winner) ~= "string" then return end
	X.ShowRollResult(msg.item, msg.rolls, msg.winner)
end
-- gives a loot slot to a player (master loot)
function X.GiveSlotTo(slot, name)
	for i = 1, 40 do
		local cand = X.Try(GetMasterLootCandidate, slot, i)
		if cand and X.Full(cand) == name then GiveMasterLoot(slot, i) return true end
	end
	X.Print(X.Short(name) .. " can't receive that item (not in the raid, or not close enough)")
	return false
end

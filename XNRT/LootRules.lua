-- Loot rules: what happens to each rarity when you open a corpse - leave it (you hand it out yourself, or skip it),
-- give it to yourself, or give it to one player. Personal settings (X.S().lootRules = {enabled, raidOnly,
-- [quality] = {act = "leave" | "me" | "player", who = "Name"}}).
-- Master loot: items at or above the loot threshold can be given to anyone in the raid (GiveMasterLoot); items below
-- it can only be picked up by yourself (LootSlot). Without master loot, "give to me" picks the item up.
local ADDON, X = ...

X.QUALITY_NAMES = {[0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary"}
X.LOOT_ACTIONS = {leave = "Leave it (hand out or skip yourself)", me = "Give to me", player = "Give to a player"}

function X.LootRules() return X.S().lootRules end
function X.SetLootRule(quality, act, who)
	local r = X.S().lootRules
	r[quality] = {act = act, who = who}
end

local function masterLooterIsMe()
	if not IsInGroup() then return false end
	local method = X.Try(C_PartyInfo.GetLootMethod)
	if method ~= 2 then return false end
	return X.Try(IsMasterLooter) == true
end
X.MasterLooterIsMe = masterLooterIsMe

-- the candidate number of a player for one loot slot (master loot), or nil
local function candidateIndex(slot, name)
	for i = 1, 40 do
		local cand = X.Try(GetMasterLootCandidate, slot, i)
		if cand and X.Full(cand) == name then return i end
	end
	return nil
end

local said = {}
local function sayOnce(text)
	if said[text] then return end
	said[text] = true
	X.Print(text)
end

-- works through the open corpse
function X.ApplyLootRules()
	local rules = X.S().lootRules
	if not rules or not rules.enabled then return 0 end
	if rules.raidOnly then
		local _, kind = GetInstanceInfo()
		if kind ~= "raid" then return 0 end
	end
	local ml = masterLooterIsMe()
	local threshold = X.Try(GetLootThreshold) or 2
	local done = 0
	-- soft-reserved items are left for the reserve panel
	local reserved = {}
	local team = X.Team()
	if team and X.ReservedInLoot then
		for _, r in ipairs((X.ReservedInLoot(team))) do reserved[r.slot] = true end
	end
	for slot = 1, (X.Try(GetNumLootItems) or 0) do
		local kind = X.Try(GetLootSlotType, slot)
		local _, itemName, quantity, _, quality, locked = X.Try(GetLootSlotInfo, slot)
		local rule = quality and rules[quality]
		if kind == 1 and itemName and not locked and rule and rule.act ~= "leave" and not reserved[slot] then
			local target = rule.act == "me" and X.Me() or rule.who
			if ml and quality >= threshold then
				local idx = target and candidateIndex(slot, target)
				if idx then
					GiveMasterLoot(slot, idx)
					done = done + 1
				else
					sayOnce(tostring(itemName) .. " stays: " .. X.Short(target or "?") .. " can't receive it (not in the raid, or not close enough)")
				end
			elseif rule.act == "me" then
				LootSlot(slot)
				done = done + 1
			else
				sayOnce(tostring(itemName) .. " stays: giving an item to another player only works with master loot, for items of the loot threshold (" ..
					(X.QUALITY_NAMES[threshold] or "?") .. ") and better")
			end
		end
	end
	return done
end
X.On("LOOT_OPENED", function() X.After(0.1, X.ApplyLootRules) end)
X.On("LOOT_CLOSED", function() said = {} end)

-- [[ the group's loot method and threshold ]] (the group leader only, like the game's own menu)
X.LOOT_METHOD_NAMES = {[0] = "Free for all", [1] = "Round robin", [2] = "Master loot", [3] = "Group loot", [4] = "Need before greed", [5] = "Personal loot"}
-- the methods this client offers (the game's own list, else the classic five)
function X.LootMethods()
	local list = X.Try(C_PartyInfo.GetAvailableLootMethods)
	local out = {}
	for _, m in ipairs(type(list) == "table" and list or {}) do if X.LOOT_METHOD_NAMES[m] then out[#out + 1] = m end end
	if #out == 0 then out = {3, 4, 2, 0, 1} end
	return out
end
function X.CurrentLootMethod()
	return X.Try(C_PartyInfo.GetLootMethod)
end
-- method: a number from X.LOOT_METHOD_NAMES; master: who loots (master loot only; default: me)
function X.SetLootMethod(method, master)
	if not UnitIsGroupLeader("player") then X.Print("only the group leader can change the loot method") return false end
	if method == 2 then
		master = master or X.Me()
		C_PartyInfo.SetLootMethod(method, X.Short(master))
	else
		C_PartyInfo.SetLootMethod(method)
	end
	return true
end
-- any rarity, grey up: the game's menu stops at green, the game itself takes all of them
function X.SetThreshold(quality)
	if not UnitIsGroupLeader("player") then X.Print("only the group leader can change the loot threshold") return false end
	SetLootThreshold(quality)
	return true
end
-- who is master looter now (or nil)
function X.MasterLooterName()
	if X.CurrentLootMethod() ~= 2 then return nil end
	if X.Try(IsMasterLooter) then return X.Me() end
	for _, m in ipairs(X.Raid()) do if m.isML then return m.name end end
	return nil
end

-- the lowest rarity a rule gives to another player: the master loot threshold must be at most that
function X.LowestGivenQuality()
	local rules = X.S().lootRules
	for q = 0, 5 do
		local r = rules[q]
		if r and r.act == "player" then return q end
	end
	return nil
end

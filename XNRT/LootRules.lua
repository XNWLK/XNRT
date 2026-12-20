-- Loot rules: what happens to each rarity when you open a corpse - leave it (you hand it out yourself, or skip it),
-- give it to yourself, or give it to one player. Personal settings (X.S().lootRules = {enabled, raidOnly,
-- [quality] = {act = "leave" | "me" | "player", who = "First Last"}}).
--
-- How it works: while the loot window is open, XNRT looks at the corpse every 0.2 seconds (the game's list of players
-- who may get an item can come late, and items change while the window is open). Each look hands out at most one item.
-- - Master loot, an item of the loot threshold or better: only the master looter can hand it out, with GiveMasterLoot
--   to the player's number in the game's candidate list. XNRT never "loots" such an item itself (that would open the
--   game's own player list in the wrong place).
-- - An item below the threshold, or no master loot: only you can take it ("give to me").
-- - Legendary and better, coins and locked items are always left alone.
-- - Holding Shift pauses it; so does the game's own player list or a loot question being open.
-- - An item is tried again after about a second, at most 5 times; what went wrong is said once per player.
local ADDON, X = ...

X.LOOT_ACTIONS = {leave = "Leave it (hand out or skip yourself)", me = "Give to me", player = "Give to a player"}
X.LOOT_RULE_TOP = 4 -- the best rarity rules cover (epic); legendary and better are always left alone

function X.LootRules() return X.S().lootRules end
function X.SetLootRule(quality, act, who)
	local r = X.S().lootRules
	r[quality] = {act = act, who = who}
end

-- [[ names ]] two names are the same player: both made "First Last" (or "Name-Realm"), any case; a lone first name
-- matches a full name when exactly one group member has that first name
local function firstWord(n) return (n:match("^([^%s%-]+)")) end
local function soleWithFirst(first)
	local found
	for _, n in ipairs(X.GroupNames()) do
		local f = firstWord(n)
		if f and f:lower() == first then
			if found then return nil end
			found = n
		end
	end
	return found
end
function X.SameName(a, b)
	a, b = X.Full(a), X.Full(b)
	if not a or not b then return false end
	local la, lb = a:lower(), b:lower()
	if la == lb then return true end
	if not X.Regional() then return false end
	local aLone, bLone = not a:find(" ", 1, true), not b:find(" ", 1, true)
	if aLone == bLone then return false end
	local lone, whole = aLone and la or lb, aLone and b or a
	if firstWord(whole):lower() ~= lone then return false end
	local sole = soleWithFirst(lone)
	return sole ~= nil and sole:lower() == whole:lower()
end

-- the master loot candidate number of a player for one slot, or nil; also says whether the game gave any list yet
local function candidateIndex(slot, name)
	local any = false
	for i = 1, math.max(1, GetNumGroupMembers() or 0) do
		local cand = X.Plain(X.Try(GetMasterLootCandidate, slot, i))
		if cand and cand ~= "" then
			any = true
			if name and X.SameName(cand, name) then return i, true end
		end
	end
	return nil, any
end

-- [[ messages ]] each said once per loot window; the last ones are kept for the Tools tab
X.lootRuleNews = {}
local said = {}
local function say(key, text)
	if said[key] then return end
	said[key] = true
	X.Print(text)
	table.insert(X.lootRuleNews, 1, {t = X.Now(), text = text})
	while #X.lootRuleNews > 8 do table.remove(X.lootRuleNews) end
	X.Fire("XNRT_LOOTRULES")
end

-- [[ the pass ]]
local ticker, busy, open = nil, false, false
local actedAt = -1 -- the game takes one hand-out per frame: GetTime() is the same all through one frame
local slots = {}    -- [slot] = {link, tries, triedAt, done, who}
local pending = {}  -- hand-outs waiting for the game's answer: {slot, link, who, t}
X.lootRuleStats = {given = 0, looted = 0, passes = 0}

local function rulesOn()
	local rules = X.S().lootRules
	if not rules or not rules.enabled then return false end
	if rules.raidOnly then
		local _, kind = GetInstanceInfo()
		if X.Plain(kind) ~= "raid" then return false end
	end
	return true
end
-- Shift held, the game's player list or a loot question open: hands off
local function paused()
	if IsShiftKeyDown() then return true end
	local list = _G.MasterLooterFrame
	if list and list.IsShown and list:IsShown() then return true end
	if StaticPopup_Visible and (StaticPopup_Visible("CONFIRM_LOOT_DISTRIBUTION") or StaticPopup_Visible("LOOT_BIND")) then return true end
	return false
end
local function itemText(link, name) return link or ("[" .. tostring(name or "?") .. "]") end

local function memoryFor(slot, link)
	local m = slots[slot]
	if not m or m.link ~= link then
		m = {link = link, tries = 0, triedAt = -100}
		slots[slot] = m
	end
	return m
end

-- one try for one slot; returns true when it handed something out (one per pass)
local function trySlot(slot, rules, isML, threshold, inGroup, method)
	if LootSlotHasItem and not X.Try(LootSlotHasItem, slot) then return false end
	if X.Try(GetLootSlotType, slot) ~= 1 then return false end
	local link = X.Plain(X.Try(GetLootSlotLink, slot))
	local _, name, _, _, quality, locked = X.Try(GetLootSlotInfo, slot)
	quality = X.Plain(quality)
	if not link or not quality or X.Plain(locked) then return false end
	if quality > X.LOOT_RULE_TOP then return false end
	local rule = rules[quality]
	if not rule or rule.act == "leave" then return false end
	local target = rule.act == "me" and X.Me() or rule.who
	if not target then
		say("nowho" .. quality, itemText(link, name) .. " stays: the rule for " .. X.QUALITY_NAMES[quality] .. " items has no player picked yet")
		return false
	end
	local m = memoryFor(slot, link)
	if m.done then return false end
	local now = GetTime()
	if now - m.triedAt < 1 then return false end
	for _, p in ipairs(pending) do if p.slot == slot then return false end end
	if m.tries >= 5 then
		m.done = true
		say("gaveup" .. link .. slot, itemText(link, name) .. " stays: could not give it to " .. X.Short(target) ..
			(m.why and (" (" .. m.why .. ")") or "") .. " - hand it out yourself")
		return false
	end
	-- a master loot item: the game has a player list for it, or it is of the threshold or better in a group (with
	-- the threshold unknown: treated as one too - never "looted" by hand); free for all: anyone takes anything
	local idx, anyList = candidateIndex(slot, target)
	local masterItem = inGroup and (anyList or ((threshold == nil or quality >= threshold) and method ~= 0))
	if masterItem then
		if method ~= nil and method ~= 2 and not anyList then
			m.done = true
			say("rolled", "Loot rules: " .. itemText(link, name) .. " is rolled for (no master loot) - the rules leave it")
			return false
		end
		if not isML then
			m.done = true
			say("notml", "Loot rules: you are not the master looter, so XNRT hands nothing out (" .. itemText(link, name) .. " stays)")
			return false
		end
		-- the game's list of players often comes a moment later (UPDATE_MASTER_LOOT_LIST): wait up to 5 seconds
		if not anyList then
			m.waitSince = m.waitSince or now
			if now - m.waitSince > 5 then
				m.done = true
				say("nolist" .. link .. slot, itemText(link, name) .. " stays: the game gave no list of players for it - hand it out yourself")
			end
			return false
		end
		m.tries, m.triedAt = m.tries + 1, now
		if not idx then
			m.why = X.Short(target) .. " is not on the game's list for it (not in the raid, offline, or too far away)"
			return false
		end
		pending[#pending + 1] = {slot = slot, link = link, who = target, t = now}
		X.Debug("loot rules: " .. link .. " -> " .. target .. " (candidate " .. idx .. ")")
		GiveMasterLoot(slot, idx)
		return true
	end
	-- below the threshold or no master loot: only I can take it
	if rule.act ~= "me" and not X.SameName(target, X.Me()) then
		m.done = true
		say("onlyml" .. quality, itemText(link, name) .. " stays: giving an item to another player only works with master loot, for items of the loot threshold (" ..
			(X.QUALITY_NAMES[threshold or 2] or "?") .. ") and better")
		return false
	end
	m.tries, m.triedAt = m.tries + 1, now
	pending[#pending + 1] = {slot = slot, link = link, who = X.Me(), t = now, self = true}
	LootSlot(slot)
	return true
end

local function pass()
	if busy or not open or GetTime() == actedAt then return end
	if not rulesOn() then return end
	if paused() then return end
	busy = true
	local ok, err = pcall(function()
		X.lootRuleStats.passes = X.lootRuleStats.passes + 1
		local rules = X.S().lootRules
		local isML = X.Plain(X.Try(IsMasterLooter)) == true
		local threshold = X.Plain(X.Try(GetLootThreshold))
		local inGroup = IsInGroup() and true or false
		local method = X.CurrentLootMethod()
		-- slots last to first; at most one item per pass
		for slot = (X.Try(GetNumLootItems) or 0), 1, -1 do
			if trySlot(slot, rules, isML, threshold, inGroup, method) then actedAt = GetTime() break end
		end
	end)
	busy = false
	if not ok then X.OnError(err) end
end
X.LootRulesPass = pass

-- a hand-out that got no answer: after 1.5 seconds, still in the window = it failed quietly (tried again later)
local function sweep()
	local now = GetTime()
	for i = #pending, 1, -1 do
		local p = pending[i]
		if now - p.t >= 1.5 then
			table.remove(pending, i)
			local m = slots[p.slot]
			if m and not m.why then m.why = "the game did not hand it out" end
		end
	end
end

local function stop()
	if ticker then ticker:Cancel() ticker = nil end
	open = false
	slots, pending, said = {}, {}, {}
end
local function start()
	open = true
	if not rulesOn() then return end
	if not ticker then
		ticker = C_Timer.NewTicker(0.2, function()
			local ok, err = pcall(function() sweep() pass() end)
			if not ok then X.OnError(err) end
		end)
	end
	pass()
end
X.On("LOOT_READY", start)
X.On("LOOT_OPENED", start) -- a backup: some clients send only one of the two
X.On("LOOT_CLOSED", stop)
X.On("UPDATE_MASTER_LOOT_LIST", function() if open then pass() end end)
X.On("LOOT_SLOT_CHANGED", function() if open then pass() end end)

-- [[ results ]] LOOT_SLOT_CLEARED = it worked; UI_ERROR_MESSAGE = it did not (said once per player)
X.On("LOOT_SLOT_CLEARED", function(slot)
	for i, p in ipairs(pending) do
		if p.slot == slot then
			table.remove(pending, i)
			local m = slots[slot]
			if m then m.done = true end
			if p.self then X.lootRuleStats.looted = X.lootRuleStats.looted + 1 else X.lootRuleStats.given = X.lootRuleStats.given + 1 end
			X.Fire("XNRT_LOOTRULES")
			return
		end
	end
end)
local ERRORS = {
	{"ERR_LOOT_MASTER_INV_FULL", "bags", "That player's inventory is full", "their bags are full"},
	{"ERR_LOOT_MASTER_UNIQUE_ITEM", "unique", "Player has too many of that item already", "they already have that unique item"},
	{"ERR_LOOT_TOO_FAR", "far", "You are too far away to loot that corpse.", "too far away"},
	{"ERR_LOOT_PLAYER_NOT_FOUND", "notfound", "Player not found", "the game did not find them (not in the raid or not allowed to get it)"},
	{"ERR_LOOT_MASTER_OTHER", "other", "Can't assign item to that player", "the game would not give it to them"},
	{"ERR_INV_FULL", "bags", "Inventory is full.", "your own bags are full"},
}
X.On("UI_ERROR_MESSAGE", function(_, message)
	message = X.Plain(message)
	if type(message) ~= "string" or #pending == 0 then return end
	for _, e in ipairs(ERRORS) do
		local text = _G[e[1]] or e[3]
		if message == text or message == e[3] then
			-- the oldest hand-out waiting for an answer
			local p = table.remove(pending, 1)
			local m = slots[p.slot]
			if m then
				m.why = e[4]
				-- bags full or unique: trying again will not help
				if e[2] == "bags" or e[2] == "unique" then m.done = true end
			end
			say(e[2] .. ":" .. p.who, "Loot rules: could not give " .. p.link .. " to " .. X.Short(p.who) .. " - " .. e[4])
			return
		end
	end
end)

-- a bind-on-pickup item I take by my own rule: the game asks first; yes, but only for the slot the rule is looting
X.On("LOOT_BIND_CONFIRM", function(slot)
	if not open or not rulesOn() then return end
	for _, p in ipairs(pending) do
		if p.slot == slot and p.self then
			ConfirmLootSlot(slot)
			if StaticPopup_Hide then StaticPopup_Hide("LOOT_BIND") end
			return
		end
	end
end)

-- [[ /xnrt lootdebug ]] what the game says about the open corpse, to find out why nothing happens
function X.LootDebug()
	local rules = X.S().lootRules
	local _, kind = GetInstanceInfo()
	X.Print("loot debug: me = \"" .. tostring(X.Me()) .. "\", regional names = " .. tostring(X.Regional()) ..
		", IsMasterLooter = " .. tostring(X.Plain(X.Try(IsMasterLooter))) .. ", loot method = " .. tostring(X.CurrentLootMethod()) ..
		", threshold = " .. tostring(X.Plain(X.Try(GetLootThreshold))))
	X.Print("rules on = " .. tostring(rules.enabled) .. ", only in raids = " .. tostring(rules.raidOnly) .. ", instance kind = \"" ..
		tostring(X.Plain(kind)) .. "\", window open = " .. tostring(open) .. ", Shift held = " .. tostring(IsShiftKeyDown() and true or false))
	local n = X.Try(GetNumLootItems) or 0
	if n == 0 then X.Print("no loot window open - open a corpse and type /xnrt lootdebug again") return end
	for slot = 1, n do
		local _, name, _, _, quality, locked = X.Try(GetLootSlotInfo, slot)
		local cands = {}
		for i = 1, math.max(1, GetNumGroupMembers() or 0) do
			local c = X.Try(GetMasterLootCandidate, slot, i)
			if c ~= nil then cands[#cands + 1] = i .. "=\"" .. tostring(X.Plain(c) or "<secret>") .. "\"" end
		end
		local rule = quality and rules[X.Plain(quality)]
		local target = rule and (rule.act == "me" and X.Me() or rule.who)
		local idx = target and candidateIndex(slot, target)
		X.Print("slot " .. slot .. ": " .. tostring(X.Plain(X.Try(GetLootSlotLink, slot)) or name) .. ", type " .. tostring(X.Try(GetLootSlotType, slot)) ..
			", quality " .. tostring(X.Plain(quality)) .. (X.Plain(locked) and ", locked" or "") ..
			", rule " .. tostring(rule and rule.act or "-") .. (target and (" -> \"" .. target .. "\" = candidate " .. tostring(idx)) or "") ..
			", candidates: " .. (#cands > 0 and table.concat(cands, " ") or "none"))
	end
end

-- [[ the group's loot method and threshold ]] (the group leader only, like the game's own menu; never in combat)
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
	return X.Plain(X.Try(C_PartyInfo.GetLootMethod))
end
local function mayChange(what)
	if not UnitIsGroupLeader("player") then X.Print("only the group leader can change the " .. what) return false end
	if InCombatLockdown() then X.Print("the " .. what .. " can't be changed during combat") return false end
	return true
end

-- the threshold is set a moment after the loot method changed (setting both at once loses the threshold), then checked
local wantThreshold, thresholdTries = nil, 0
local function checkThreshold()
	if not wantThreshold then return end
	if X.Plain(X.Try(GetLootThreshold)) == wantThreshold then
		wantThreshold = nil
		X.Fire("XNRT_LOOTRULES")
		return
	end
	if thresholdTries >= 3 then
		X.Print("the game did not take the loot threshold " .. (X.QUALITY_NAMES[wantThreshold] or "?") .. " - try again, or set it in the game's menu")
		wantThreshold = nil
		return
	end
	if not UnitIsGroupLeader("player") or InCombatLockdown() then return end
	thresholdTries = thresholdTries + 1
	X.Try(SetLootThreshold, wantThreshold)
	X.After(1, checkThreshold)
end
X.On("PARTY_LOOT_METHOD_CHANGED", function()
	if wantThreshold then X.After(0.5, checkThreshold) end
end)
X.On("PLAYER_REGEN_ENABLED", function()
	if wantThreshold then X.After(0.5, checkThreshold) end
end)

-- method: a number from X.LOOT_METHOD_NAMES; master: who loots (master loot only; default: me); threshold: optional
function X.SetLootMethod(method, master, threshold)
	if not mayChange("loot method") then return false end
	if method == 2 then
		master = master or X.Me()
		C_PartyInfo.SetLootMethod(method, X.Short(master))
	else
		C_PartyInfo.SetLootMethod(method)
	end
	if threshold then wantThreshold, thresholdTries = threshold, 0 end
	return true
end
-- any rarity, grey up: the game's menu stops at green; grey and white were never tried in the game
function X.SetThreshold(quality)
	if not mayChange("loot threshold") then return false end
	wantThreshold, thresholdTries = quality, 0
	checkThreshold()
	return true
end
-- who is master looter now (or nil)
function X.MasterLooterName()
	if X.CurrentLootMethod() ~= 2 then return nil end
	if X.Plain(X.Try(IsMasterLooter)) == true then return X.Me() end
	for _, m in ipairs(X.Raid()) do if X.Plain(m.isML) then return m.name end end
	return nil
end
function X.MasterLooterIsMe()
	return IsInGroup() and X.Plain(X.Try(IsMasterLooter)) == true
end
-- is this player the master looter now? (master loot only) Asks every way the client offers: IsMasterLooter for me,
-- C_PartyInfo.GetLootMethod's master looter party / raid number, and the master loot flag of GetRaidRosterInfo
function X.IsMasterLooterName(name)
	if not name or not IsInGroup() then return false end
	local method, partyID, raidID = X.Try(C_PartyInfo.GetLootMethod)
	if X.Plain(method) ~= 2 then return false end
	if name == X.Me() and X.Plain(X.Try(IsMasterLooter)) == true then return true end
	partyID, raidID = X.Plain(partyID), X.Plain(raidID)
	if IsInRaid() then
		if type(raidID) == "number" and raidID > 0 and X.Full(X.Try(GetRaidRosterInfo, raidID)) == name then return true end
		for _, m in ipairs(X.Raid()) do
			if m.name == name then return m.isML == true end
		end
		return false
	end
	if type(partyID) == "number" then
		local unit = partyID == 0 and "player" or ("party" .. partyID)
		return X.UnitFull(unit) == name
	end
	return false
end

-- the lowest rarity a rule gives to another player: the master loot threshold must be at most that
function X.LowestGivenQuality()
	local rules = X.S().lootRules
	for q = 0, X.LOOT_RULE_TOP do
		local r = rules[q]
		if r and r.act == "player" then return q end
	end
	return nil
end

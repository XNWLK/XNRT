-- Master loot in the stand-in world, the way the game does it (what made the 0.2 loot rules fail in the game):
-- - LootSlot on a master loot item (master loot, an item of the threshold or better, in a group) does NOT loot it:
--   for the master looter it opens the game's player list (OPEN_MASTER_LOOT_LIST); W.lootSlotOnMaster counts it.
-- - the candidate list comes only for the master looter, ~0.3 s after the corpse opens (UPDATE_MASTER_LOOT_LIST;
--   W.listDelay), and names come back as "First-Last", "First" or "First Last" (W.candStyle = "dash" / "first" /
--   "space"; default "mixed": a different spelling per candidate).
-- - GiveMasterLoot hands out one item per frame (a second call in the same frame is dropped: W.gmlDropped) and
--   answers a moment later: LOOT_SLOT_CLEARED, or UI_ERROR_MESSAGE when the player's bags are full (p.bagsFull),
--   they are too far away (p.far) or they are not there.
-- - Changing the loot method sets the threshold back to Uncommon (like setting both at once in the game).
-- W.openLoot(p, {itemID or {id, bop = true}, ...}) opens a corpse for player p; W.closeLoot(p) closes it.
-- W.given = {{to, id, how = "master" / "self"}}.
W.STRINGS = {
	ERR_LOOT_MASTER_INV_FULL = "That player's inventory is full",
	ERR_LOOT_MASTER_OTHER = "Can't assign item to that player",
	ERR_LOOT_MASTER_UNIQUE_ITEM = "Player has too many of that item already",
	ERR_LOOT_PLAYER_NOT_FOUND = "Player not found",
	ERR_LOOT_TOO_FAR = "You are too far away to loot that corpse.",
	SLASH_CLEAR_WORLD_MARKER1 = "/cwm",
}

-- a candidate's name the way the game spells it
function W.candidateName(name, c)
	local first, last = name:match("^(%S+) (.+)$")
	if not first then return name end
	local style = W.candStyle or "mixed"
	if style == "mixed" then style = ({"dash", "first", "space"})[(c % 3) + 1] end
	if style == "dash" then return first .. "-" .. last end
	if style == "first" then return first end
	return name
end

local newPlayer = W.newPlayer
function W.newPlayer(name, class, opts)
	local p = newPlayer(name, class, opts)
	local env = p.env
	for k, v in pairs(W.STRINGS) do env[k] = v end
	p.popups = {}
	env.IsShiftKeyDown = function() return p.shift == true end
	env.MasterLooterFrame = p.New("Frame", "MasterLooterFrame")
	env.MasterLooterFrame:Hide()
	env.StaticPopup_Visible = function(which) return p.popups[which] and which or nil end
	env.StaticPopup_Hide = function(which) p.popups[which] = nil end

	local function slotOf(i) local s = p.loot and p.loot[i] if s and not s.taken then return s end end
	local function masterItem(s)
		return env.IsInGroup() and (W.lootMethod or 2) == 2 and W.items[s.id].q >= (W.lootThreshold or 2)
	end
	local function take(i, to, how)
		local s = slotOf(i)
		if not s then return end
		s.taken = true
		W.given = W.given or {}
		W.given[#W.given + 1] = {to = to, id = s.id, how = how}
		W.after(0.05, function() W.fire(p, "LOOT_SLOT_CLEARED", i) end, p)
	end
	env.LootSlotHasItem = function(i) return slotOf(i) ~= nil end
	env.LootSlot = function(i)
		local s = slotOf(i)
		if not s then return end
		if masterItem(s) then
			-- the game does not loot it: the master looter gets its player list instead
			W.lootSlotOnMaster = (W.lootSlotOnMaster or 0) + 1
			if W.masterLooter == p.name then
				env.MasterLooterFrame:Show()
				W.fire(p, "OPEN_MASTER_LOOT_LIST")
			end
			return
		end
		if s.bop and not s.confirmed then
			p.popups.LOOT_BIND = true
			W.fire(p, "LOOT_BIND_CONFIRM", i)
			return
		end
		take(i, p.name, "self")
	end
	env.ConfirmLootSlot = function(i)
		local s = slotOf(i)
		if not s or not p.popups.LOOT_BIND then return end
		p.popups.LOOT_BIND = nil
		s.confirmed = true
		take(i, p.name, "self")
	end
	env.GetMasterLootCandidate = function(i, c)
		local s = slotOf(i)
		if not s or not p.lootListReady or W.masterLooter ~= p.name or not masterItem(s) then return nil end
		local n = W.members()[c]
		return n and W.candidateName(n, c)
	end
	env.GiveMasterLoot = function(i, c)
		W.gmlCalls = (W.gmlCalls or 0) + 1
		if W.gmlAt == W.NOW then W.gmlDropped = (W.gmlDropped or 0) + 1 return end
		W.gmlAt = W.NOW
		local s = slotOf(i)
		W.after(0.05, function()
			if not s or s.taken or W.masterLooter ~= p.name or not masterItem(s) then return end
			local n = W.members()[c]
			local q = n and W.players[n]
			if not q then W.fire(p, "UI_ERROR_MESSAGE", 0, env.ERR_LOOT_PLAYER_NOT_FOUND) return end
			if q.bagsFull then W.fire(p, "UI_ERROR_MESSAGE", 0, env.ERR_LOOT_MASTER_INV_FULL) return end
			if q.far then W.fire(p, "UI_ERROR_MESSAGE", 0, env.ERR_LOOT_TOO_FAR) return end
			take(i, n, "master")
		end, p)
	end
	-- a new loot method sets the threshold back to Uncommon
	local setMethod = env.C_PartyInfo.SetLootMethod
	env.C_PartyInfo.SetLootMethod = function(m, master)
		if not (W.group and W.group.leader == p.name) then return end
		setMethod(m, master)
		W.lootThreshold = 2
	end
	local setThreshold = env.SetLootThreshold
	env.SetLootThreshold = function(q)
		W.thresholdCalls = (W.thresholdCalls or 0) + 1
		setThreshold(q)
	end
	return p
end

function W.openLoot(p, ids)
	p.loot = {}
	for i, x in ipairs(ids) do p.loot[i] = type(x) == "table" and x or {id = x} end
	p.lootListReady = false
	W.fire(p, "LOOT_READY", false)
	W.fire(p, "LOOT_OPENED", false)
	W.after(W.listDelay or 0.3, function()
		if not p.loot then return end
		p.lootListReady = true
		W.fire(p, "UPDATE_MASTER_LOOT_LIST")
	end, p)
end
function W.closeLoot(p)
	p.loot = nil
	p.env.MasterLooterFrame:Hide()
	W.fire(p, "LOOT_CLOSED")
end
-- what a player was given: {[itemID] = how}
function W.givenTo(name)
	local out = {}
	for _, g in ipairs(W.given or {}) do if g.to == name then out[g.id] = g.how end end
	return out
end
-- resets the loot bits of the world (each scene)
function W.resetLoot()
	W.given, W.lootSlotOnMaster, W.gmlCalls, W.gmlDropped, W.gmlAt, W.thresholdCalls = nil, nil, nil, nil, nil, nil
	W.lootMethod, W.masterLooter, W.lootThreshold, W.candStyle, W.listDelay = nil, nil, nil, nil, nil
end

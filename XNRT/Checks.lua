-- Before the pull: who is missing a flask, food or a class buff (read from everyone's buffs, outside combat), and what
-- consumables each XNRT user carries (each one counts their own bags and answers). Checks made while a log runs are
-- kept in that log (log.prep).
local ADDON, X = ...

-- a category is met when any buff name starts with one of its texts; `class` = only checked if that class is in the raid
X.BUFF_CHECKS = {
	{key = "flask", label = "Flask", any = {"Flask of", "Supreme Power", "Distilled Wisdom", "Titans", "Chromatic Resistance"}},
	{key = "food", label = "Food", any = {"Well Fed", "Increased Stamina", "Increased Intellect", "Mana Regeneration"}},
	{key = "fort", label = "Fortitude", class = "PRIEST", any = {"Power Word: Fortitude", "Prayer of Fortitude"}},
	{key = "int", label = "Intellect", class = "MAGE", any = {"Arcane Intellect", "Arcane Brilliance"}},
	{key = "mark", label = "Mark of the Wild", class = "DRUID", any = {"Mark of the Wild", "Gift of the Wild"}},
	{key = "spirit", label = "Spirit", class = "PRIEST", any = {"Divine Spirit", "Prayer of Spirit"}, optional = true},
	{key = "blessing", label = "Blessing", class = "PALADIN", any = {"Blessing of", "Greater Blessing of"}},
}

local function hasAny(buffs, list)
	for _, b in ipairs(buffs) do
		for _, start in ipairs(list) do
			if b:sub(1, #start) == start or b:find(start, 1, true) then return true end
		end
	end
	return false
end

local function buffsOf(unit)
	local out = {}
	for i = 1, 60 do
		local aura = X.Try(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
		if not aura then break end
		local name = X.Plain(aura.name)
		if name then out[#out + 1] = name else return nil end -- hidden (combat): unknown
	end
	return out
end

-- {{name, class, missing = {labels}, unknown = true when the buffs could not be read}}
function X.BuffCheck()
	local raid = X.Raid()
	local classes = {}
	for _, m in ipairs(raid) do classes[m.class or ""] = true end
	local out = {}
	for i, m in ipairs(raid) do
		local unit = m.unit or ("raid" .. m.index)
		local entry = {name = m.name, class = m.class, missing = {}}
		if not m.online then
			entry.offline = true
		else
			local buffs = buffsOf(unit)
			if not buffs then entry.unknown = true
			else
				for _, c in ipairs(X.BUFF_CHECKS) do
					if (not c.class or classes[c.class]) and not c.optional and not hasAny(buffs, c.any) then
						entry.missing[#entry.missing + 1] = c.label
					end
				end
			end
		end
		out[#out + 1] = entry
	end
	X.lastBuffCheck = {t = GetTime(), list = out}
	X.Fire("XNRT_BUFFCHECK")
	X.SavePrep("buffs", out)
	return out
end

-- [[ preparation history ]] buff and consumable checks made while a log runs go into that log (log.prep, the last
-- 12): {t, kind = "buffs" / "cons", missing = {[name] = "Flask, Food"}}
function X.SavePrep(kind, results)
	local log = X.ActiveLog()
	if not log then return end
	local missing = {}
	if kind == "buffs" then
		for _, e in ipairs(results) do
			if not e.offline and not e.unknown and #e.missing > 0 then missing[e.name] = table.concat(e.missing, ", ") end
		end
	else
		for name, c in pairs(results) do
			local none = {}
			for _, text in ipairs(X.ConsumableList()) do if (c.counts[text] or 0) == 0 then none[#none + 1] = text end end
			if #none > 0 then missing[name] = table.concat(none, ", ") end
		end
	end
	log.prep = log.prep or {}
	log.prep[#log.prep + 1] = {t = X.Now(), kind = kind, missing = missing}
	while #log.prep > 12 do table.remove(log.prep, 1) end
	X.Fire("XNRT_LOG")
end
-- a player's preparation over the last n logs they were in (logs of one team name; teamName nil = all logs):
-- {checks = number of buff checks, missed = {[label] = count}}
function X.PrepOf(teamName, name, n)
	local out = {checks = 0, missed = {}}
	local seen = 0
	for _, log in ipairs(X.Logs(teamName)) do
		if log.att and log.att[name] then
			seen = seen + 1
			if n and seen > n then break end
			for _, check in ipairs(log.prep or {}) do
				if check.kind == "buffs" then
					out.checks = out.checks + 1
					local m = check.missing and check.missing[name]
					if m then for label in m:gmatch("[^,]+") do label = X.Trim(label) out.missed[label] = (out.missed[label] or 0) + 1 end end
				end
			end
		end
	end
	return out
end
function X.BuffCheckLines()
	local byLabel = {}
	for _, e in ipairs((X.lastBuffCheck or {}).list or X.BuffCheck()) do
		for _, label in ipairs(e.missing) do
			byLabel[label] = byLabel[label] or {}
			table.insert(byLabel[label], X.Short(e.name))
		end
	end
	local lines = {}
	for _, c in ipairs(X.BUFF_CHECKS) do
		if byLabel[c.label] then lines[#lines + 1] = "Missing " .. c.label .. ": " .. table.concat(byLabel[c.label], ", ") end
	end
	if #lines == 0 then lines[1] = "Buff check: everyone has everything" end
	return lines
end
-- posts the buff check in raid (or party) chat; inside instances the game may not let addons post
function X.PostBuffCheck()
	if not IsInGroup() then X.Print("you are not in a group") return false end
	if C_ChatInfo.InChatMessagingLockdown and X.Try(C_ChatInfo.InChatMessagingLockdown) then
		X.Print("the game does not let addons post in chat here - read it in the XNRT window instead")
		return false
	end
	local channel = IsInRaid() and "RAID" or "PARTY"
	for i, line in ipairs(X.BuffCheckLines()) do
		X.After((i - 1) * 0.25, function() C_ChatInfo.SendChatMessage(line, channel) end)
	end
	return true
end
-- the raid leader and assists: a buff check on every ready check (setting buffCheckOnReady)
X.On("READY_CHECK", function()
	if X.S().buffCheckOnReady and X.CanLead() and IsInRaid() and not InCombatLockdown() then
		X.BuffCheck()
		local lines = X.BuffCheckLines()
		for _, l in ipairs(lines) do X.Print(l) end
	end
end)

-- [[ consumables ]] the items to count: my own list (setting consumables), else the default list
X.DEFAULT_CONSUMABLES = {"Major Mana Potion", "Major Healing Potion", "Greater Fire Protection Potion", "Flask of",
	"Elixir of", "Healthstone", "Soul Shard", "Free Action Potion", "Limited Invulnerability Potion"}
function X.ConsumableList()
	local list = X.S().consumables
	return (type(list) == "table" and #list > 0) and list or X.DEFAULT_CONSUMABLES
end
function X.SetConsumableList(list)
	X.S().consumables = (type(list) == "table" and #list > 0) and list or nil
	X.Fire("XNRT_CONSUMABLES")
end
-- my own bags: {[text] = count}, {[text] = icon of the first item found}
function X.CountMine(list)
	local counts, icons = {}, {}
	for _, text in ipairs(list) do counts[text] = 0 end
	for bag = 0, 4 do
		for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
			local info = X.Try(C_Container.GetContainerItemInfo, bag, slot)
			local name = info and info.hyperlink and info.hyperlink:match("%[(.-)%]")
			if name then
				for _, text in ipairs(list) do
					if name:find(text, 1, true) then
						counts[text] = counts[text] + (info.stackCount or 1)
						if not icons[text] and info.iconFileID then icons[text] = info.iconFileID end
					end
				end
			end
		end
	end
	return counts, icons
end
X.consumables = {}     -- [name] = {t, counts}
X.consumableIcons = {} -- [text] = icon (from anyone's bags, or the game's item cache)
local function learnIcons(icons)
	for text, icon in pairs(icons or {}) do
		if type(icon) == "number" or type(icon) == "string" then X.consumableIcons[text] = X.consumableIcons[text] or icon end
	end
end
-- the icon for a consumable: seen in someone's bags, else asked from the game by name (works once the item is known)
function X.ConsumableIcon(text)
	local icon = X.consumableIcons[text]
	if not icon and C_Item.GetItemInfo then
		local info = {X.Try(C_Item.GetItemInfo, text)}
		icon = info[10]
		if icon then X.consumableIcons[text] = icon end
	end
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
function X.AskConsumables()
	local list = X.ConsumableList()
	local counts, icons = X.CountMine(list)
	learnIcons(icons)
	X.consumables = {[X.Me()] = {t = GetTime(), counts = counts}}
	X.Send({k = "CQ", items = list}, nil, 1)
	X.Fire("XNRT_CONSUMABLES")
	-- alone (or nobody answers): my own counts still go into the running log
	X.Debounce("savecons", 6, function() X.SavePrep("cons", X.consumables) end)
end
X.commHandlers.CQ = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.items) ~= "table" then return end
	local list = {}
	for i = 1, math.min(#msg.items, 20) do if type(msg.items[i]) == "string" then list[#list + 1] = msg.items[i] end end
	local counts, icons = X.CountMine(list)
	X.Send({k = "CR", counts = counts, icons = icons}, sender, 2)
end
X.commHandlers.CR = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.counts) ~= "table" then return end
	X.consumables[sender] = {t = GetTime(), counts = msg.counts}
	if type(msg.icons) == "table" then learnIcons(msg.icons) end
	X.Fire("XNRT_CONSUMABLES")
	-- once the answers are in, the check goes into the running log
	X.Debounce("savecons", 6, function() X.SavePrep("cons", X.consumables) end)
end

-- Before the pull: who is missing a flask, food or a class buff (read from everyone's buffs, outside combat), and what
-- consumables each XNRT user carries (each one counts their own bags and answers). Checks made while a log runs are
-- kept in that log (log.prep). A player who is offline or whose buffs cannot be read is "not checked", never "ready".
local ADDON, X = ...

-- a category is met when any buff name starts with one of its texts; `class` = only checked if that class is in the raid;
-- `seen` = only checked while somebody in the raid has the buff (Spirit is a talent, not every priest can give it);
-- `only` = only these classes need it
X.BUFF_CHECKS = {
	{key = "flask", label = "Flask", any = {"Flask of", "Supreme Power", "Distilled Wisdom", "Titans", "Chromatic Resistance"}},
	{key = "food", label = "Food", any = {"Well Fed", "Increased Stamina", "Increased Intellect", "Mana Regeneration"}},
	{key = "fort", label = "Fortitude", class = "PRIEST", any = {"Power Word: Fortitude", "Prayer of Fortitude"}},
	{key = "int", label = "Intellect", class = "MAGE", any = {"Arcane Intellect", "Arcane Brilliance"}},
	{key = "mark", label = "Mark of the Wild", class = "DRUID", any = {"Mark of the Wild", "Gift of the Wild"}},
	{key = "spirit", label = "Spirit", class = "PRIEST", any = {"Divine Spirit", "Prayer of Spirit"}, seen = true,
		only = {PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true}},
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
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
		if not ok or X.IsSecret(aura) then return nil end
		if not aura then break end
		local name = X.Plain(aura.name)
		if name then out[#out + 1] = name else return nil end -- hidden (combat): unknown
	end
	-- too far away the game shows no buffs at all
	if #out == 0 and not UnitIsVisible(unit) then return nil end
	return out
end

-- {{name, class, missing = {labels}, unknown = true when the buffs could not be read}}
function X.BuffCheck()
	local raid = X.Raid()
	local classes = {}
	for _, m in ipairs(raid) do classes[m.class or ""] = true end
	local out, buffs = {}, {}
	for i, m in ipairs(raid) do
		local entry = {name = m.name, class = m.class, missing = {}}
		if not m.online then entry.offline = true
		else
			buffs[i] = buffsOf(m.unit or ("raid" .. m.index))
			if not buffs[i] then entry.unknown = true end
		end
		out[i] = entry
	end
	for _, c in ipairs(X.BUFF_CHECKS) do
		local wanted = not c.class or classes[c.class]
		if wanted and c.seen then
			wanted = false
			for _, list in pairs(buffs) do if hasAny(list, c.any) then wanted = true break end end
		end
		for i, entry in ipairs(out) do
			if wanted and buffs[i] and (not c.only or c.only[entry.class or ""]) and not hasAny(buffs[i], c.any) then
				entry.missing[#entry.missing + 1] = c.label
			end
		end
	end
	X.lastBuffCheck = {t = GetTime(), list = out}
	X.Fire("XNRT_BUFFCHECK")
	X.SavePrep("buffs", out)
	return out
end

-- [[ preparation history ]] buff and consumable checks made while a log runs go into that log (log.prep, the last
-- 12): {t, kind = "buffs" / "cons", missing = {[name] = "Flask, Food"}, checked = {[name] = true}}. checked (buffs only,
-- since 0.3.8): whose buffs were read; a check that could read nobody is not kept
function X.SavePrep(kind, results)
	local log = X.ActiveLog()
	if not log then return end
	local missing, checked = {}, nil
	if kind == "buffs" then
		checked = {}
		for _, e in ipairs(results) do
			if not e.offline and not e.unknown then
				checked[e.name] = true
				if #e.missing > 0 then missing[e.name] = table.concat(e.missing, ", ") end
			end
		end
		if not next(checked) then return end
	else
		for name, c in pairs(results) do
			local none = {}
			for _, text in ipairs(X.ConsumableList()) do if (c.counts[text] or 0) == 0 then none[#none + 1] = text end end
			if #none > 0 then missing[name] = table.concat(none, ", ") end
		end
	end
	log.prep = log.prep or {}
	log.prep[#log.prep + 1] = {t = X.Now(), kind = kind, missing = missing, checked = checked}
	while #log.prep > 12 do table.remove(log.prep, 1) end
	X.Fire("XNRT_LOG")
end
-- a player's preparation over the last n logs they were in (logs of one team name; teamName nil = all logs):
-- {checks = number of buff checks they were in, missed = {[label] = count}}. Older logs do not say who was checked: there
-- every check counts
function X.PrepOf(teamName, name, n)
	local out = {checks = 0, missed = {}}
	local seen = 0
	for _, log in ipairs(X.Logs(teamName)) do
		if log.att and log.att[name] then
			seen = seen + 1
			if n and seen > n then break end
			for _, check in ipairs(log.prep or {}) do
				if check.kind == "buffs" and (type(check.checked) ~= "table" or check.checked[name]) then
					out.checks = out.checks + 1
					local m = check.missing and check.missing[name]
					if m then for label in m:gmatch("[^,]+") do label = X.Trim(label) out.missed[label] = (out.missed[label] or 0) + 1 end end
				end
			end
		end
	end
	return out
end
-- the last check in numbers: {ready, checked, offline = {names}, unknown = {names}}
function X.BuffCheckCounts(list)
	local out = {ready = 0, checked = 0, offline = {}, unknown = {}}
	for _, e in ipairs(list) do
		if e.offline then table.insert(out.offline, X.Short(e.name))
		elseif e.unknown then table.insert(out.unknown, X.Short(e.name))
		else
			out.checked = out.checked + 1
			if #e.missing == 0 then out.ready = out.ready + 1 end
		end
	end
	return out
end
-- "head: Ann, Bob, ..." as one or more chat lines (the game takes at most 255 bytes a line)
local MAX_LINE = 250
local function addNames(lines, head, names)
	local line
	for _, n in ipairs(names) do
		if line and #line + 2 + #n > MAX_LINE then lines[#lines + 1] = line line = nil end
		line = line and (line .. ", " .. n) or (head .. ": " .. n)
	end
	if line then lines[#lines + 1] = line end
end
function X.BuffCheckLines()
	local list = (X.lastBuffCheck or {}).list or X.BuffCheck()
	if #list == 0 then return {"Buff check: you are not in a group"} end
	local byLabel = {}
	for _, e in ipairs(list) do
		for _, label in ipairs(e.missing) do
			byLabel[label] = byLabel[label] or {}
			table.insert(byLabel[label], X.Short(e.name))
		end
	end
	local count = X.BuffCheckCounts(list)
	local lines = {}
	for _, c in ipairs(X.BUFF_CHECKS) do
		if byLabel[c.label] then addNames(lines, "Missing " .. c.label, byLabel[c.label]) end
	end
	if #lines == 0 then
		lines[1] = (count.checked == #list and "Buff check: everyone has everything") or
			(count.checked == 0 and "Buff check: nobody could be checked") or
			("Buff check: the " .. count.checked .. " checked have everything")
	end
	if #count.offline > 0 then addNames(lines, "Not checked, offline (" .. #count.offline .. ")", count.offline) end
	if #count.unknown > 0 then addNames(lines, "Not checked, buffs not readable (" .. #count.unknown .. ")", count.unknown) end
	return lines
end
-- posts the buff check in raid (or party) chat; inside instances the game may not let addons post. A check older than
-- POST_FRESH seconds is made again first, so nobody is named for a buff they have by now
local POST_FRESH = 20
function X.PostBuffCheck()
	if not IsInGroup() then X.Print("you are not in a group") return false end
	if C_ChatInfo.InChatMessagingLockdown and X.Try(C_ChatInfo.InChatMessagingLockdown) then
		X.Print("the game does not let addons post in chat here - read it in the XNRT window instead")
		return false
	end
	if not X.lastBuffCheck or GetTime() - X.lastBuffCheck.t > POST_FRESH then
		-- in combat the game hides the buffs: keep the last check instead of one that knows nothing
		if InCombatLockdown() then X.Print("the last buff check is old and buffs cannot be read in combat - post it after the fight") return false end
		X.BuffCheck()
	end
	if X.BuffCheckCounts(X.lastBuffCheck.list).checked == 0 then
		X.Print("nobody's buffs could be read - nothing posted")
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

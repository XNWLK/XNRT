-- Before the pull: who is missing a flask, food or a class buff (read from everyone's buffs, outside combat), and what
-- consumables each XNRT user carries (each one counts their own bags and answers).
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

-- [[ preparation history ]] buff and consumable checks made during a raid go into its log (log.prep, the last 12):
-- {t, kind = "buffs" / "cons", missing = {[name] = "Flask, Food"}}
function X.SavePrep(kind, results)
	local team = X.Team()
	if not team or not X.CurrentLog then return end
	local log, key = X.CurrentLog(team)
	if not log or not key or not X.CanEdit(team, key) then return end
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
	X.EditDoc(team, key, function(l)
		l.prep = l.prep or {}
		l.prep[#l.prep + 1] = {t = X.Now(), kind = kind, missing = missing}
		while #l.prep > 12 do table.remove(l.prep, 1) end
	end)
end
-- a player's preparation over the team's last n raids: {checks = n, missed = {[label] = count}}
function X.PrepOf(team, main, n)
	team = team or X.Team()
	local names = {[main] = true}
	for _, alt in ipairs(X.AltsOf(main, team)) do names[alt] = true end
	local out = {checks = 0, missed = {}}
	for i, e in ipairs(X.Logs(team)) do
		if n and i > n then break end
		local present = false
		for name in pairs(names) do if e.log.att and e.log.att[name] then present = true end end
		if present then
			for _, check in ipairs(e.log.prep or {}) do
				if check.kind == "buffs" then
					out.checks = out.checks + 1
					for name in pairs(names) do
						local m = check.missing and check.missing[name]
						if m then for label in m:gmatch("[^,]+") do label = X.Trim(label) out.missed[label] = (out.missed[label] or 0) + 1 end end
					end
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
X.On("READY_CHECK", function()
	local team = X.Team()
	if X.S().buffCheckOnReady and team and X.IsLead(team) and IsInRaid() and not InCombatLockdown() then
		X.BuffCheck()
		local lines = X.BuffCheckLines()
		for _, l in ipairs(lines) do X.Print(l) end
	end
end)

-- [[ consumables ]] document "cons" = {items = {"Major Mana Potion", ...}} (leaders and officers edit the list)
X.DEFAULT_CONSUMABLES = {"Major Mana Potion", "Major Healing Potion", "Greater Fire Protection Potion", "Flask of",
	"Elixir of", "Healthstone", "Soul Shard", "Free Action Potion", "Limited Invulnerability Potion"}
function X.ConsumableList(team)
	local d = X.Doc(team or X.Team(), "cons")
	return (d and d.items) or X.DEFAULT_CONSUMABLES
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
	-- once the answers are in, the check goes into the raid log
	X.Debounce("savecons", 6, function() X.SavePrep("cons", X.consumables) end)
end

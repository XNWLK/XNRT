-- "Only show loot I can use" (setting lootUsableOnly, on by default; Loot.lua uses it for the loot popup): can my
-- character use an item? Decided from the item's type (C_Item.GetItemInfoInstant: class, subclass, slot - read from the
-- game's own item data, known even before the item is cached) and the "Classes: ..." line of its tooltip (tier tokens,
-- class sets). X.CanUseItem(id) returns true, false, or nil when it cannot tell - and then the popup shows (never hide an
-- item we are unsure about). Its second value (X.UsableInfo) also says whether the item's data and tooltip are loaded
-- yet: an item this client has never seen has no "Classes:" line until the game sent it, and Loot.lua waits for that
-- (at most 3 s) before it decides. /xnrt usable <item> prints all of it.
local ADDON, X = ...

-- the game's numbers (Enum.ItemClass / ItemArmorSubclass / ItemWeaponSubclass, the same since classic); Enum when the
-- client has it, else the number
local function enum(group, key, n)
	local t = Enum and Enum[group]
	return (t and tonumber(t[key])) or n
end
local WEAPON, ARMOR = enum("ItemClass", "Weapon", 2), enum("ItemClass", "Armor", 4)
local A = {
	cloth = enum("ItemArmorSubclass", "Cloth", 1), leather = enum("ItemArmorSubclass", "Leather", 2),
	mail = enum("ItemArmorSubclass", "Mail", 3), plate = enum("ItemArmorSubclass", "Plate", 4),
	shield = enum("ItemArmorSubclass", "Shield", 6), libram = enum("ItemArmorSubclass", "Libram", 7),
	idol = enum("ItemArmorSubclass", "Idol", 8), totem = enum("ItemArmorSubclass", "Totem", 9),
}
local W = {
	axe1 = enum("ItemWeaponSubclass", "Axe1H", 0), axe2 = enum("ItemWeaponSubclass", "Axe2H", 1),
	bow = enum("ItemWeaponSubclass", "Bows", 2), gun = enum("ItemWeaponSubclass", "Guns", 3),
	mace1 = enum("ItemWeaponSubclass", "Mace1H", 4), mace2 = enum("ItemWeaponSubclass", "Mace2H", 5),
	polearm = enum("ItemWeaponSubclass", "Polearm", 6), sword1 = enum("ItemWeaponSubclass", "Sword1H", 7),
	sword2 = enum("ItemWeaponSubclass", "Sword2H", 8), staff = enum("ItemWeaponSubclass", "Staff", 10),
	fist = enum("ItemWeaponSubclass", "Unarmed", 13), dagger = enum("ItemWeaponSubclass", "Dagger", 15),
	thrown = enum("ItemWeaponSubclass", "Thrown", 16), crossbow = enum("ItemWeaponSubclass", "Crossbow", 18),
	wand = enum("ItemWeaponSubclass", "Wand", 19),
}

-- [[ armor ]] every armor type a class can wear (Xn: "classes should be able to see all the items they could wear, so
-- warriors would also be able to see leather, rogue cloth etc"):
--   cloth   everyone
--   leather rogue, druid, hunter, shaman, warrior, paladin
--   mail    warrior, paladin (all levels); hunter, shaman from level 40
--   plate   warrior, paladin from level 40
-- Only for the body slots below. Back (cloaks), neck, finger, trinket, shirt, tabard and "held in off hand" items are for
-- everyone.
local BODY = {INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true, INVTYPE_ROBE = true, INVTYPE_WAIST = true,
	INVTYPE_LEGS = true, INVTYPE_FEET = true, INVTYPE_WRIST = true, INVTYPE_HAND = true}
local LEATHER = {ROGUE = true, DRUID = true, HUNTER = true, SHAMAN = true, WARRIOR = true, PALADIN = true}
local function wears(class, level, sub)
	if sub == A.cloth then return true end
	if sub == A.leather then return LEATHER[class] == true end
	if sub == A.mail then
		if class == "WARRIOR" or class == "PALADIN" then return true end
		return (class == "HUNTER" or class == "SHAMAN") and level >= 40
	end
	if sub == A.plate then return (class == "WARRIOR" or class == "PALADIN") and level >= 40 end
	return nil
end
-- shields and relics (librams, idols, totems)
local OFFHAND = {
	[A.shield] = {WARRIOR = true, PALADIN = true, SHAMAN = true},
	[A.libram] = {PALADIN = true}, [A.idol] = {DRUID = true}, [A.totem] = {SHAMAN = true},
}

-- [[ weapons ]] what each class can learn on Forever (as in classic, but rogues also learn one-handed axes, druids
-- polearms, and shamans need no talent for two-handed axes and maces; checked 2026-12-27):
--   warrior  axes, maces, swords (one- and two-handed), polearms, staves, daggers, fist weapons, bows, crossbows, guns, thrown
--   paladin  axes, maces, swords (one- and two-handed), polearms
--   hunter   axes, swords (one- and two-handed), polearms, staves, daggers, fist weapons, bows, crossbows, guns, thrown
--   rogue    daggers, fist weapons, one-handed axes, swords and maces, bows, crossbows, guns, thrown
--   priest   one-handed maces, staves, daggers, wands
--   shaman   axes, maces (one- and two-handed), staves, daggers, fist weapons
--   mage     one-handed swords, staves, daggers, wands
--   warlock  one-handed swords, staves, daggers, wands
--   druid    maces (one- and two-handed), polearms, staves, daggers, fist weapons
-- Other weapon types (miscellaneous, fishing poles, ...) are for everyone.
local function set(...)
	local t = {}
	for i = 1, select("#", ...) do t[select(i, ...)] = true end
	return t
end
local WEAPONS = {
	WARRIOR = set(W.axe1, W.axe2, W.mace1, W.mace2, W.sword1, W.sword2, W.polearm, W.staff, W.dagger, W.fist, W.bow, W.crossbow, W.gun, W.thrown),
	PALADIN = set(W.axe1, W.axe2, W.mace1, W.mace2, W.sword1, W.sword2, W.polearm),
	HUNTER = set(W.axe1, W.axe2, W.sword1, W.sword2, W.polearm, W.staff, W.dagger, W.fist, W.bow, W.crossbow, W.gun, W.thrown),
	ROGUE = set(W.dagger, W.fist, W.axe1, W.sword1, W.mace1, W.bow, W.crossbow, W.gun, W.thrown),
	PRIEST = set(W.mace1, W.staff, W.dagger, W.wand),
	SHAMAN = set(W.axe1, W.axe2, W.mace1, W.mace2, W.staff, W.dagger, W.fist),
	MAGE = set(W.sword1, W.staff, W.dagger, W.wand),
	WARLOCK = set(W.sword1, W.staff, W.dagger, W.wand),
	DRUID = set(W.mace1, W.mace2, W.polearm, W.staff, W.dagger, W.fist),
}
local KNOWN_WEAPONS = set(W.axe1, W.axe2, W.mace1, W.mace2, W.sword1, W.sword2, W.polearm, W.staff, W.dagger, W.fist,
	W.bow, W.crossbow, W.gun, W.thrown, W.wand)

-- the item's type: class, subclass, slot (nil when the game does not know the item)
local function itemType(id)
	if C_Item.GetItemInfoInstant then
		local _, _, _, loc, _, classID, sub = X.Try(C_Item.GetItemInfoInstant, id)
		classID = tonumber(X.Plain(classID))
		if classID then return classID, tonumber(X.Plain(sub)), X.Plain(loc) end
	end
	-- the full item info (cached items only): slot 9th, class 12th, subclass 13th
	local ok, _, _, _, _, _, _, _, _, loc, _, _, classID, sub = pcall(C_Item.GetItemInfo, id)
	classID = ok and tonumber(X.Plain(classID)) or nil
	if classID then return classID, tonumber(X.Plain(sub)), X.Plain(loc) end
	return nil
end
-- true / false by the type alone; nil = the type says nothing (unknown class or subclass)
local function typeUsable(class, level, classID, sub, loc)
	if classID == ARMOR then
		if OFFHAND[sub] then return OFFHAND[sub][class] == true end
		if BODY[loc] then return wears(class, level, sub) end
		return true
	end
	if classID == WEAPON then
		if not KNOWN_WEAPONS[sub] then return true end
		if not WEAPONS[class] then return nil end
		return WEAPONS[class][sub] == true
	end
	return true
end

-- [[ "Classes: Mage, Paladin, Warrior" ]] the tooltip line of class-restricted items (the game's ITEM_CLASSES_ALLOWED)
local classesPattern
local function plainText(s)
	return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
-- the tooltip's class list: list (or nil), state = "ok" (read), "loading" (the tooltip is not ready: no lines, or
-- "Retrieving item information") or "none" (the client cannot give tooltips as data)
local function allowedList(id)
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil, "none" end
	local data = X.Plain(X.Try(C_TooltipInfo.GetItemByID, id))
	if type(data) ~= "table" or type(data.lines) ~= "table" or #data.lines == 0 then return nil, "loading" end
	if not classesPattern then
		local fmt = type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"
		classesPattern = "^" .. fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
	end
	local retrieving = type(RETRIEVING_ITEM_INFO) == "string" and RETRIEVING_ITEM_INFO or "Retrieving item information"
	for _, line in ipairs(data.lines) do
		local text = type(line) == "table" and X.Plain(line.leftText)
		if type(text) == "string" then
			text = X.Trim(plainText(text))
			if text == retrieving then return nil, "loading" end
			local list = text:match(classesPattern)
			if list then return X.Trim(list), "ok" end
		end
	end
	return nil, "ok"
end
-- true = my class is on the list, false = it is not, nil = no list
local function onList(list, name, file)
	if not list then return nil end
	name, file = name and name:lower(), file and file:lower()
	for part in list:gmatch("[^,]+") do
		local c = X.Trim(part):lower()
		if c == name or c == file then return true end
	end
	return false
end
-- is the item's data in this client's cache? (an item the client has never seen is loaded from the server first)
local function isCached(id)
	if C_Item.IsItemDataCachedByID and X.Plain(X.Try(C_Item.IsItemDataCachedByID, id)) == true then return true end
	return X.Plain(X.Try(C_Item.GetItemInfo, id)) ~= nil
end

-- [[ what XNRT sees for item id on my character ]] a table: id, name, file (class), level, classID, sub, loc,
-- cached, tip ("ok" / "loading" / "none"), list (the "Classes:" names or nil), byType, byClass, verdict (true / false /
-- nil) and ready (false = the item's data or tooltip is still loading: waiting may change the verdict)
function X.UsableInfo(id)
	id = tonumber(id)
	if not id then return nil end
	local info = {id = id}
	local name, file = X.Try(UnitClass, "player")
	info.name, info.file = X.Plain(name), X.Plain(file)
	info.level = tonumber(X.Plain(X.Try(UnitLevel, "player"))) or 0
	info.cached = isCached(id)
	-- not cached yet: ask the game (ITEM_DATA_LOAD_RESULT / GET_ITEM_INFO_RECEIVED say when it is there)
	if not info.cached and C_Item.RequestLoadItemDataByID then X.Try(C_Item.RequestLoadItemDataByID, id) end
	info.classID, info.sub, info.loc = itemType(id)
	info.list, info.tip = allowedList(id)
	if not info.file then info.ready = true return info end
	info.byType = info.classID and typeUsable(info.file, info.level, info.classID, info.sub, info.loc)
	info.byClass = onList(info.list, info.name, info.file)
	if info.byType == false then info.verdict = false
	elseif info.byClass ~= nil then info.verdict = info.byClass
	elseif info.byType == true then info.verdict = true end
	-- a "no" by the type is final; otherwise the "Classes:" line counts, and it can only be read once the item is loaded
	info.ready = info.verdict == false or (info.cached and info.tip ~= "loading")
	return info
end
-- [[ may my character use item id? ]] true / false / nil (cannot tell: show it); second value: X.UsableInfo's table
function X.CanUseItem(id)
	local info = X.UsableInfo(id)
	if not info then return nil end
	return info.verdict, info
end

-- [[ /xnrt usable <item link or id> ]] what XNRT sees for that item on this character (to check it in the game)
local function nameOfSub(classID, sub)
	local t = (classID == ARMOR and A) or (classID == WEAPON and W) or nil
	for k, v in pairs(t or {}) do if v == sub then return k end end
	return nil
end
function X.UsableLines(arg)
	arg = arg or ""
	local id = tonumber(arg:match("item:(%d+)")) or tonumber(arg:match("^%s*(%d+)%s*$"))
	if not id and X.Trim(arg) ~= "" then
		local _, link = X.Try(C_Item.GetItemInfo, X.Trim(arg))
		id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
	end
	if not id then return {"usage: /xnrt usable <item link or item id> - what XNRT sees for that item on this character"} end
	local info = X.UsableInfo(id)
	local itemName, link = X.Try(C_Item.GetItemInfo, id)
	local out = {}
	out[#out + 1] = "usable: " .. (X.Plain(link) or X.Plain(itemName) or ("item " .. id)) .. " (id " .. id .. ")"
	out[#out + 1] = "  you: " .. tostring(info.name or "?") .. " (" .. tostring(info.file or "?") .. "), level " .. info.level
	local kind = (info.classID == ARMOR and "armor") or (info.classID == WEAPON and "weapon") or (info.classID and "other") or nil
	if kind then
		local subName = nameOfSub(info.classID, info.sub)
		out[#out + 1] = "  item: " .. kind .. " (class " .. info.classID .. "), subclass " .. tostring(info.sub)
			.. (subName and (" " .. subName) or "") .. ", slot " .. ((info.loc and info.loc ~= "") and info.loc or "-")
	else
		out[#out + 1] = "  item: type unknown (the game does not know this item)"
	end
	out[#out + 1] = "  data: " .. (info.cached and "loaded" or "not loaded yet (asked the game for it)")
	local line
	if info.list then line = info.list
	elseif info.tip == "loading" then line = "not loaded"
	elseif info.tip == "none" then line = "cannot read tooltips"
	else line = "none" end
	out[#out + 1] = "  Classes line: " .. line
	local verdict = (info.verdict == true and "can use") or (info.verdict == false and "cannot use") or "cannot tell"
	-- (not loaded yet: a "can use" by the type alone may still turn into "cannot use" with the "Classes:" line)
	if not info.ready then verdict = "cannot tell yet (still loading - type it again in a moment)" end
	out[#out + 1] = "  verdict: " .. verdict
		.. (X.S().lootUsableOnly == true and "" or "   (\"Only show loot I can use\" is off)")
	return out
end
function X.UsableReport(arg)
	for _, l in ipairs(X.UsableLines(arg)) do X.Print(l) end
end

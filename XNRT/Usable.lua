-- "Only show loot I can use" (setting lootUsableOnly, on by default; Loot.lua uses it for the loot popup): can my
-- character use an item? Decided from the item's type (C_Item.GetItemInfoInstant: class, subclass, slot - read from the
-- game's own item data, known even before the item is cached) and the "Classes: ..." line of its tooltip (tier tokens,
-- class sets). X.CanUseItem(id) returns true, false, or nil when it cannot tell - and then the popup shows (never hide an
-- item we are unsure about).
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

-- [[ weapons ]] what each class can learn in classic (trainers, plus the shaman talent for two-handed axes and maces):
--   warrior  axes, maces, swords (one- and two-handed), polearms, staves, daggers, fist weapons, bows, crossbows, guns, thrown
--   paladin  axes, maces, swords (one- and two-handed), polearms
--   hunter   axes, swords (one- and two-handed), polearms, staves, daggers, fist weapons, bows, crossbows, guns, thrown
--   rogue    daggers, fist weapons, one-handed swords and maces, bows, crossbows, guns, thrown
--   priest   one-handed maces, staves, daggers, wands
--   shaman   axes, maces (one- and two-handed), staves, daggers, fist weapons
--   mage     one-handed swords, staves, daggers, wands
--   warlock  one-handed swords, staves, daggers, wands
--   druid    maces (one- and two-handed), staves, daggers, fist weapons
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
	ROGUE = set(W.dagger, W.fist, W.sword1, W.mace1, W.bow, W.crossbow, W.gun, W.thrown),
	PRIEST = set(W.mace1, W.staff, W.dagger, W.wand),
	SHAMAN = set(W.axe1, W.axe2, W.mace1, W.mace2, W.staff, W.dagger, W.fist),
	MAGE = set(W.sword1, W.staff, W.dagger, W.wand),
	WARLOCK = set(W.sword1, W.staff, W.dagger, W.wand),
	DRUID = set(W.mace1, W.mace2, W.staff, W.dagger, W.fist),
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
-- the list of class names on the item's tooltip, or nil (no such line, or the tooltip could not be read)
local function allowedList(id)
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
	local data = X.Plain(X.Try(C_TooltipInfo.GetItemByID, id))
	if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
	if not classesPattern then
		local fmt = type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"
		classesPattern = "^" .. fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
	end
	for _, line in ipairs(data.lines) do
		local text = type(line) == "table" and X.Plain(line.leftText)
		if type(text) == "string" then
			local list = X.Trim(plainText(text)):match(classesPattern)
			if list then return list end
		end
	end
	return nil
end
-- true = my class is on the list, false = it is not, nil = no list
local function classAllowed(id, name, file)
	local list = allowedList(id)
	if not list then return nil end
	name, file = name and name:lower(), file and file:lower()
	for part in list:gmatch("[^,]+") do
		local c = X.Trim(part):lower()
		if c == name or c == file then return true end
	end
	return false
end

-- [[ may my character use item id? ]] true / false / nil (cannot tell: show it)
function X.CanUseItem(id)
	id = tonumber(id)
	if not id then return nil end
	local name, file = X.Try(UnitClass, "player")
	name, file = X.Plain(name), X.Plain(file)
	if not file then return nil end
	local level = tonumber(X.Plain(X.Try(UnitLevel, "player"))) or 0
	-- not cached yet: ask the game, so the next look at this item has its tooltip
	if not X.Try(C_Item.GetItemInfo, id) and C_Item.RequestLoadItemDataByID then X.Try(C_Item.RequestLoadItemDataByID, id) end
	local classID, sub, loc = itemType(id)
	local byType = classID and typeUsable(file, level, classID, sub, loc)
	if byType == false then return false end
	local byClass = classAllowed(id, name, file)
	if byClass ~= nil then return byClass end
	if byType == true then return true end
	return nil
end

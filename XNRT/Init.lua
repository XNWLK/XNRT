-- XNRT: raid leading for WoW Forever. Shared helpers: events, timers, names, colours, safe reads.
local ADDON, X = ...
XNRT = X -- one global, for /dump and the key bindings

X.NAME = "XNRT"
X.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"
X.modules = {}

-- [[ secret values ]] in combat and inside instances the client hides some values from addons
function X.IsSecret(v)
	return issecretvalue ~= nil and issecretvalue(v) == true
end
function X.Plain(v)
	if X.IsSecret(v) then return nil end
	return v
end
-- calls f(...) and returns its results; on an error returns nil (errors about secret values are expected and dropped)
function X.Try(f, ...)
	local ok, a, b, c, d, e, f2, g, h, i, j, k, l = pcall(f, ...)
	if ok then return a, b, c, d, e, f2, g, h, i, j, k, l end
	if not tostring(a):find("secret") then X.Debug("error: " .. tostring(a)) end
	return nil
end

-- [[ output ]]
function X.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff8f6cffXNRT|r " .. tostring(msg))
end
function X.Debug(msg)
	if XNRTDB and XNRTDB.settings and XNRTDB.settings.debug then X.Print("|cff999999" .. tostring(msg) .. "|r") end
end

-- [[ events ]] X.On("EVENT", fn) - every handler runs in its own protected call, so one error never stops the others
local eventFrame = CreateFrame("Frame")
local handlers = {}
local shownErrors = {}
local function onError(err)
	err = tostring(err)
	if err:find("secret") then return end
	if not shownErrors[err] then
		shownErrors[err] = true
		X.Print("|cffff5555error|r " .. err)
	end
end
X.OnError = onError
function X.On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		if not event:find("^XNRT_") then eventFrame:RegisterEvent(event) end
	end
	table.insert(handlers[event], fn)
end
function X.Fire(event, ...)
	local list = handlers[event]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then onError(err) end
	end
end
eventFrame:SetScript("OnEvent", function(_, event, ...) X.Fire(event, ...) end)

-- [[ timers ]]
function X.After(seconds, fn)
	C_Timer.After(seconds, function()
		local ok, err = pcall(fn)
		if not ok then onError(err) end
	end)
end
-- runs fn once, `seconds` after the last call with the same key
local debounce = {}
function X.Debounce(key, seconds, fn)
	local token = {}
	debounce[key] = token
	X.After(seconds, function()
		if debounce[key] == token then
			debounce[key] = nil
			fn()
		end
	end)
end
function X.Now()
	return GetServerTime()
end

-- [[ names ]]
-- WoW: Forever uses region-wide unique names: a character is "First Last" (first name + surname, a space between),
-- with no realm. There UnitName(unit) returns the first name and the SURNAME (on other clients: the name and the realm),
-- and addon message senders, whispers and links use the "link" spelling: "John-Hank", often with the server label
-- added: "John-Hank-ServerLabel" (seen in the game, 2026-12-13). XNRT keeps every player as:
--   regional names on: "John Hank" (or "John" without a surname) - dashes become a space, the server label is dropped
--   regional names off: "Name-Realm" (the old way)
local myRealm
function X.Realm()
	if not myRealm then myRealm = (GetNormalizedRealmName and GetNormalizedRealmName()) or "" end
	return myRealm
end
local regional
function X.Regional()
	if regional == nil then
		regional = RegionalUniqueNamesEnabled ~= nil and X.Try(RegionalUniqueNamesEnabled) == true
	end
	return regional
end
function X.Full(name)
	name = X.Plain(name)
	if not name or name == "" then return nil end
	name = X.Trim(name)
	if X.Regional() then
		-- "John Hank", "John-Hank", "John-Hank-ServerLabel", "John Hank-ServerLabel" and "John-ServerLabel" -> the
		-- first name + surname; a last part that is my server label is dropped, anything after the surname too
		local words = {}
		for w in name:gmatch("[^%s%-]+") do words[#words + 1] = w end
		if #words == 0 then return nil end
		local label = X.Realm():gsub("[%s%-]", ""):lower()
		if #words > 1 and label ~= "" and words[#words]:lower() == label then words[#words] = nil end
		if #words == 1 then return words[1] end
		return words[1] .. " " .. words[2]
	end
	if name:find("-", 1, true) then return name end
	local realm = X.Realm()
	if realm == "" then return name end
	return name .. "-" .. realm
end
function X.Short(full)
	if not full then return "?" end
	if X.Regional() then return full end
	local name, realm = full:match("^([^-]+)-(.+)$")
	if not name then return full end
	if realm == X.Realm() then return name end
	return full
end
-- "John Hank" from a unit
function X.UnitFull(unit)
	local name, second = UnitName(unit)
	name, second = X.Plain(name), X.Plain(second)
	if not name or name == "" then return nil end
	if X.Regional() then
		-- the second value is the surname (unless the name already holds both)
		if second and second ~= "" and not name:find(" ", 1, true) then name = name .. " " .. second end
		return X.Full(name)
	end
	if second and second ~= "" then return name .. "-" .. second end
	return X.Full(name)
end
function X.Me()
	if not X.me then X.me = X.UnitFull("player") end
	return X.me
end

-- [[ classes ]]
X.CLASSES = {"WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "SHAMAN", "PALADIN"}
X.CLASS_NAMES = {WARRIOR = "Warrior", ROGUE = "Rogue", HUNTER = "Hunter", MAGE = "Mage", WARLOCK = "Warlock",
	PRIEST = "Priest", DRUID = "Druid", SHAMAN = "Shaman", PALADIN = "Paladin"}
local CLASS_HEX = {WARRIOR = "c69b6d", ROGUE = "fff468", HUNTER = "aad372", MAGE = "3fc7eb", WARLOCK = "8788ee",
	PRIEST = "ffffff", DRUID = "ff7c0a", SHAMAN = "0070dd", PALADIN = "f48cba"}
function X.ClassHex(class)
	return CLASS_HEX[class or ""] or "aaaaaa"
end
function X.ClassRGB(class)
	local hex = X.ClassHex(class)
	return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
-- "Name" in its class colour
function X.ColorName(full, class)
	return "|cff" .. X.ClassHex(class) .. X.Short(full) .. "|r"
end
-- [[ icons ]] the game's class icons, a symbol per role, item icons
local CLASS_FILE = {WARRIOR = "Warrior", ROGUE = "Rogue", HUNTER = "Hunter", MAGE = "Mage", WARLOCK = "Warlock",
	PRIEST = "Priest", DRUID = "Druid", SHAMAN = "Shaman", PALADIN = "Paladin"}
function X.ClassIcon(class, size)
	if not class or not CLASS_FILE[class] then return "" end
	size = size or 14
	return "|TInterface\\Icons\\ClassIcon_" .. CLASS_FILE[class] .. ":" .. size .. ":" .. size .. "|t"
end
local ROLE_ICON = {tank = "Ability_Warrior_DefensiveStance", healer = "Spell_Holy_FlashHeal", dps = "Ability_DualWield", damage = "Ability_DualWield"}
function X.RoleIcon(role, size)
	if not role or not ROLE_ICON[role] then return "" end
	size = size or 12
	return "|TInterface\\Icons\\" .. ROLE_ICON[role] .. ":" .. size .. ":" .. size .. "|t"
end
-- class icon + the name in its class colour
function X.IconName(full, class)
	return X.ClassIcon(class) .. " " .. X.ColorName(full, class)
end
-- an item's icon (the game knows it once the item has been seen)
function X.ItemIcon(id, size)
	size = size or 16
	local icon = id and C_Item and C_Item.GetItemIconByID and X.Try(C_Item.GetItemIconByID, id)
	return "|T" .. (icon or "Interface\\Icons\\INV_Misc_QuestionMark") .. ":" .. size .. ":" .. size .. "|t"
end

-- guesses a class from text like "warlock", "Lock", "mage"
local CLASS_WORDS = {warrior = "WARRIOR", warr = "WARRIOR", rogue = "ROGUE", hunter = "HUNTER", hunt = "HUNTER",
	mage = "MAGE", warlock = "WARLOCK", lock = "WARLOCK", priest = "PRIEST", druid = "DRUID", shaman = "SHAMAN",
	shammy = "SHAMAN", sham = "SHAMAN", paladin = "PALADIN", pala = "PALADIN", pally = "PALADIN"}
function X.ClassFromWord(word)
	return CLASS_WORDS[(word or ""):lower()]
end

-- [[ item quality colours ]]
X.QUALITY_HEX = {[0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff"}
X.QUALITY_NAMES = {[0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary"}
function X.ItemText(entry)
	if not entry then return "?" end
	return "|cff" .. (X.QUALITY_HEX[entry.q or 1] or "ffffff") .. "[" .. (entry.name or ("item " .. tostring(entry.item))) .. "]|r"
end

-- [[ raid target icons ]] 1 star, 2 circle, 3 diamond, 4 triangle, 5 moon, 6 square, 7 cross, 8 skull
X.MARK_NAMES = {"Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull"}
function X.MarkIcon(i, size)
	if not i or i < 1 or i > 8 then return "" end
	return "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i .. ":" .. (size or 14) .. "|t"
end

-- [[ time ]]
function X.Clock(seconds)
	if not seconds then return "-" end
	seconds = math.floor(seconds + 0.5)
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	local s = seconds % 60
	if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
	return string.format("%d:%02d", m, s)
end
function X.Date(t)
	if not t then return "-" end
	return date("%Y-%m-%d %H:%M", t)
end
function X.Num(n)
	n = math.floor((n or 0) + 0.5)
	local s = tostring(n)
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""):gsub("^%-,", "-"))
end

-- [[ tables ]]
function X.Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = X.Copy(v) end
	return out
end
function X.Keys(t)
	local out = {}
	for k in pairs(t or {}) do out[#out + 1] = k end
	table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
	return out
end
function X.Contains(list, value)
	for i = 1, #(list or {}) do if list[i] == value then return i end end
	return nil
end
function X.Trim(s)
	return ((s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

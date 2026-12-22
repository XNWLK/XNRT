-- A stand-in for the WoW: Forever client and server, for testing XNRT outside the game.
-- Several players each run their own copy of the addon (own globals, own saved data) in one Lua state; the "server"
-- below keeps the group, routes addon messages (255 bytes at most, blocked during boss fights), moves players between
-- raid groups, fires boss and loot events and runs timers. Test tool only - never part of the addon.
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
W = {NOW = 1000, timers = {}, players = {}, order = {}, group = nil, errors = {}, sent = 0, seq = 0, log = {}}
SECRET = setmetatable({}, {__tostring = function() return "<secret>" end})
local REALM = "Stormreach"
W.REALM = REALM

-- W.regional = true: WoW Forever names - "First Last", unique in the region, no realm (set before making players)
local function full(name)
	if W.regional then
		-- the game sends "First-Last-ServerLabel"; players are "First Last"
		local w = {}
		for x in name:gmatch("[^%s%-]+") do w[#w + 1] = x end
		if #w > 1 and w[#w] == REALM then w[#w] = nil end
		return #w > 1 and (w[1] .. " " .. w[2]) or w[1]
	end
	if name:find("-", 1, true) then return name end
	return name .. "-" .. REALM
end
local function short(name)
	if W.regional then return name end
	return (name:gsub("%-" .. REALM .. "$", ""))
end
W.full, W.short = full, short

-- timers stay sorted by time (then by order of creation)
function W.after(delay, fn, who)
	W.seq = W.seq + 1
	local item = {t = W.NOW + math.max(0, delay), fn = fn, who = who, seq = W.seq}
	local list = W.timers
	local lo, hi = 1, #list + 1
	while lo < hi do
		local mid = math.floor((lo + hi) / 2)
		if list[mid].t <= item.t then lo = mid + 1 else hi = mid end
	end
	table.insert(list, lo, item)
end
local function err(who, e) W.errors[#W.errors + 1] = (who and who.name or "world") .. ": " .. tostring(e) end
W.err = err

function W.advance(dt)
	local stop = W.NOW + dt
	while true do
		local x = W.timers[1]
		if not x or x.t > stop then break end
		table.remove(W.timers, 1)
		W.NOW = x.t
		if not x.who or W.players[x.who.name] and x.who.online then
			local ok, e = pcall(x.fn)
			if not ok then err(x.who, e) end
		end
	end
	W.NOW = stop
	-- OnUpdate scripts
	for _, p in pairs(W.players) do
		if p.online then
			for _, f in ipairs(p.frames) do
				local s = f.scripts.OnUpdate
				if s and f.shown then local ok, e = pcall(s, f, dt) if not ok then err(p, e) end end
			end
		end
	end
end

function W.fire(p, event, ...)
	if not p.online then return end
	local list = p.events[event]
	if not list then return end
	local frames = {}
	for f in pairs(list) do frames[#frames + 1] = f end
	table.sort(frames, function(a, b) return a.id < b.id end)
	for _, f in ipairs(frames) do
		local s = f.scripts.OnEvent
		if s then local ok, e = pcall(s, f, event, ...) if not ok then err(p, e) end end
	end
end
function W.fireAll(event, ...)
	for _, name in ipairs(W.order) do W.fire(W.players[name], event, ...) end
end
function W.fireGroup(event, ...)
	for _, name in ipairs(W.members()) do W.fire(W.players[name], event, ...) end
end

-- [[ the group ]] W.group = {raid = bool, list = {names}, sub = {[name] = g}, seq = {[name] = n}, leader = name, assist = {}}
local membersCache, membersKey
function W.members()
	if not W.group then return {} end
	-- the order only changes with a move or a join: cached on a fingerprint of groups and entry order
	local parts = {}
	for _, n in ipairs(W.group.list) do parts[#parts + 1] = n .. (W.group.sub[n] or 0) .. ":" .. (W.group.seq[n] or 0) end
	local key = table.concat(parts, ",") .. tostring(W.group.raid)
	if membersCache and membersKey == key and W.group == W.cachedGroup then return membersCache end
	local list = {}
	for _, n in ipairs(W.group.list) do list[#list + 1] = n end
	if W.group.raid then
		table.sort(list, function(a, b)
			local ga, gb = W.group.sub[a], W.group.sub[b]
			if ga ~= gb then return ga < gb end
			return W.group.seq[a] < W.group.seq[b]
		end)
	end
	membersCache, membersKey, W.cachedGroup = list, key, W.group
	return list
end
function W.inGroup(name) return W.group and X_CONTAINS(W.group.list, name) end
function X_CONTAINS(list, v) for i = 1, #list do if list[i] == v then return i end end end
local function rosterChanged() W.after(0.05, function() W.fireGroup("GROUP_ROSTER_UPDATE") end) end
W.rosterChanged = rosterChanged
local function groupCount(g) local n = 0 for _, m in ipairs(W.group.list) do if W.group.sub[m] == g then n = n + 1 end end return n end

function W.makeGroup(names, raid)
	W.group = {raid = raid ~= false, list = {}, sub = {}, seq = {}, leader = full(names[1]), assist = {}}
	for _, n in ipairs(names) do W.join(n, true) end
	rosterChanged()
end
function W.join(name, quiet)
	name = full(name)
	local g = W.group
	if X_CONTAINS(g.list, name) then return end
	g.list[#g.list + 1] = name
	local sub = 1
	while g.raid and groupCount(sub) >= 5 do sub = sub + 1 end
	g.sub[name] = sub
	W.seq = W.seq + 1
	g.seq[name] = W.seq
	if not quiet then rosterChanged() end
end
function W.leave(name)
	name = full(name)
	local g = W.group
	local i = X_CONTAINS(g.list, name)
	if i then table.remove(g.list, i) end
	g.sub[name] = nil
	W.fire(W.players[name], "GROUP_ROSTER_UPDATE")
	rosterChanged()
end
function W.groupOf(name) return W.group and W.group.sub[full(name)] end
-- "a b c | d e" = the order of the players inside each raid group
function W.layout()
	local out, last = {}, nil
	for _, n in ipairs(W.members()) do
		local g = W.group.sub[n]
		if last and g ~= last then out[#out + 1] = "|" end
		out[#out + 1] = short(n)
		last = g
	end
	return table.concat(out, " ")
end

-- [[ messages ]]
local function deliver(from, prefix, text, chatType, target)
	local to = {}
	if chatType == "WHISPER" then
		to[1] = full(target)
	else
		to = W.members()
	end
	for _, n in ipairs(to) do
		local p = W.players[n]
		if p and p.online then
			W.after(0.05, function() W.fire(p, "CHAT_MSG_ADDON", prefix, text, chatType, W.regional and (from.name:gsub(" ", "-") .. "-" .. REALM) or from.name, n) end, p)
		end
	end
end

-- [[ items, auras, encounters ]]
W.items = {} -- [id] = {name, q}
function W.link(id)
	local it = W.items[id]
	local hex = ({[2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000"})[it.q] or "ffffff"
	return "|cff" .. hex .. "|Hitem:" .. id .. "::::::::60:::::|h[" .. it.name .. "]|h|r"
end

-- [[ one player = one copy of the addon ]]
local ADDON_FILES
function W.addonFiles(list) ADDON_FILES = list end
local SOURCES = {}
function W.source(file, text) SOURCES[file] = text end

local Frame = {}
W.Frame = Frame -- tools/render.lua (the browser preview) adds drawing to the frames
local function noop() end
local frameId = 0

function W.newPlayer(name, class, opts)
	opts = opts or {}
	name = full(name)
	local p = {name = name, short = short(name), class = class or "WARLOCK", online = true, frames = {}, events = {},
		zone = "Orgrimmar", combat = false, auras = {}, bags = {}, guild = opts.guild ~= false, chat = {}, level = 60}
	W.players[name] = p
	W.order[#W.order + 1] = name
	local env = setmetatable({}, {__index = _G})
	p.env = env
	env._G = env

	-- frames
	-- every method (a capitalised name) exists; other missing fields are nil like on a real frame
	local meta = {__index = function(t, k) return Frame[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end}
	local function New(kind, fname, parent)
		frameId = frameId + 1
		local f = setmetatable({kind = kind, name = fname, parent = parent, scripts = {}, shown = true, id = frameId, owner = p,
			w = 100, h = 20, children = {}, points = {}}, meta)
		p.frames[#p.frames + 1] = f
		if parent and type(parent) == "table" and parent.children then parent.children[#parent.children + 1] = f end
		if fname then env[fname] = f end
		return f
	end
	p.New = New
	env.CreateFrame = function(kind, fname, parent, template)
		local f = New(kind, fname, parent)
		f.template = template
		if template and template:find("ScrollFrame") then f.ScrollBar = New("Slider", nil, f) end
		return f
	end
	env.UIParent = New("Frame", "UIParent")
	env.Minimap = New("Frame", "Minimap")
	env.GameTooltip = New("GameTooltip", "GameTooltip")
	env.RaidWarningFrame = New("Frame", "RaidWarningFrame")
	env.PaperDollFrame = New("Frame", "PaperDollFrame")
	env.UISpecialFrames = {}
	env.SlashCmdList = {}
	env.DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) p.chat[#p.chat + 1] = tostring(m) end}
	env.GameFontNormal, env.GameFontHighlight, env.GameFontHighlightSmall = "GameFontNormal", "GameFontHighlight", "GameFontHighlightSmall"
	env.GameFontNormalLarge, env.GameFontDisableSmall, env.ChatFontNormal = "GameFontNormalLarge", "GameFontDisableSmall", "ChatFontNormal"
	env.GameFontNormalSmall = "GameFontNormalSmall"

	-- basics
	env.issecretvalue = function(v) return v == SECRET end
	env.GetTime = function() return W.NOW end
	env.GetServerTime = function() return 1800000000 + math.floor(W.NOW) end
	env.date = function(fmt, t) return os.date(fmt, t) end
	env.time = os.time
	env.C_Timer = {
		After = function(d, fn) W.after(d, fn, p) end,
		NewTicker = function(d, fn)
			local ticker = {cancelled = false}
			local function tick() if ticker.cancelled then return end fn(ticker) W.after(d, tick, p) end
			W.after(d, tick, p)
			function ticker:Cancel() self.cancelled = true end
			return ticker
		end,
	}
	env.C_AddOns = {GetAddOnMetadata = function(a, k) if k == "Version" then return "0.1.0" end end}
	env.GetNormalizedRealmName = function() return REALM end
	env.UnitFullName = function(u) if u == "player" then return p.short, REALM end end
	env.RegionalUniqueNamesEnabled = function() return W.regional == true end
	env.InCombatLockdown = function() return p.combat end
	env.PlaySound = noop
	env.strsplit = function(sep, s) local out = {} for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end return unpack(out) end
	env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	env.tinsert, env.tremove, env.wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
	env.GetCursorPosition = function() return 0, 0 end
	env.IsAltKeyDown, env.IsControlKeyDown, env.IsShiftKeyDown = function() return p.alt end, function() return p.ctrl end, function() return false end
	env.hooksecurefunc = noop
	env.GetBindingKey = noop
	env.Ambiguate = function(n) return short(n) end

	-- units
	local function unitName(u)
		if u == "player" then return p.name end
		local i = u:match("^raid(%d+)$")
		if i then return W.members()[tonumber(i)] end
		i = u:match("^party(%d+)$")
		if i then
			local others = {}
			for _, n in ipairs(W.members()) do if n ~= p.name then others[#others + 1] = n end end
			return others[tonumber(i)]
		end
		if u == "mouseover" then return p.mouseover end
		if u == "target" then return p.target end
	end
	p.unitName = unitName
	local function unitPlayer(u) local n = unitName(u) return n and W.players[n] end
	env.UnitName = function(u)
		local n = unitName(u)
		if not n then return nil end
		if W.npcs and W.npcs[n] then return n end
		if W.regional then
			-- Forever: the first name and the surname
			local first, surname = n:match("^(%S+) (.+)$")
			if first then return first, surname end
			return n
		end
		local s, r = n:match("^(.-)%-(.+)$")
		if r == REALM then return s end
		return s, r
	end
	env.UnitExists = function(u) return unitName(u) ~= nil end
	env.UnitClass = function(u) local q = unitPlayer(u) if q then return q.class, q.class end end
	env.UnitClassBase = env.UnitClass
	env.UnitLevel = function(u) local q = unitPlayer(u) return q and q.level or 0 end
	env.UnitIsVisible = function(u) local q = unitPlayer(u) return q ~= nil and not q.farAway end
	env.UnitIsConnected = function(u) local q = unitPlayer(u) return q and q.online end
	env.UnitAffectingCombat = function(u) local q = unitPlayer(u) return q and q.combat or false end
	env.UnitIsDeadOrGhost = function(u) local n = unitName(u) return W.npcs and W.npcs[n] and W.npcs[n].dead or false end
	env.UnitCanAttack = function(a, u) local n = unitName(u) return W.npcs and W.npcs[n] ~= nil end
	env.UnitGUID = function(u) local n = unitName(u) if W.npcs and W.npcs[n] then return W.npcs[n].guid end return n and ("Player-" .. n) end
	env.UnitIsUnit = function(a, b) return unitName(a) == unitName(b) end
	env.UnitInRaid = function(u) local n = unitName(u) or full(u) if W.group and W.group.raid then return X_CONTAINS(W.members(), n) end end
	env.UnitInParty = function(u) local n = unitName(u) or full(u) return W.group and X_CONTAINS(W.group.list, n) ~= nil end
	env.UnitIsGroupLeader = function(u) local n = unitName(u) or full(u) return W.group and W.group.leader == n end
	env.UnitIsGroupAssistant = function(u) local n = unitName(u) or full(u) return W.group and W.group.assist[n] or false end
	env.IsInRaid = function() return W.group ~= nil and W.group.raid and W.inGroup(p.name) ~= nil end
	env.IsInGroup = function() return W.group ~= nil and W.inGroup(p.name) ~= nil end
	env.GetNumGroupMembers = function() if not env.IsInGroup() then return 0 end return #W.group.list end
	env.GetRaidRosterInfo = function(i)
		if not env.IsInRaid() then return nil end
		local n = W.members()[i]
		if not n then return nil end
		local q = W.players[n]
		local rank = (W.group.leader == n and 2) or (W.group.assist[n] and 1) or 0
		return short(n), rank, W.group.sub[n], q and q.level or 60, q and q.class, q and q.class, q and q.zone or "Offline",
			q and q.online, false, nil, W.masterLooter == n, q and q.combatRole or "DAMAGER"
	end
	local function canMove() return W.group and (W.group.leader == p.name or W.group.assist[p.name]) end
	env.SetRaidSubgroup = function(i, g)
		local n = W.members()[i]
		if not n or not canMove() then return end
		if W.group.sub[n] == g or groupCount(g) >= 5 then return end
		W.group.sub[n] = g
		W.seq = W.seq + 1
		W.group.seq[n] = W.seq
		W.moves = (W.moves or 0) + 1
		rosterChanged()
	end
	env.SwapRaidSubgroup = function(i, j)
		local list = W.members()
		local a, b = list[i], list[j]
		if not a or not b or not canMove() then return end
		local ga, gb = W.group.sub[a], W.group.sub[b]
		if ga == gb then return end
		W.group.sub[a], W.group.sub[b] = gb, ga
		W.seq = W.seq + 1 W.group.seq[a] = W.seq
		W.seq = W.seq + 1 W.group.seq[b] = W.seq
		W.moves = (W.moves or 0) + 1
		rosterChanged()
	end
	env.SetRaidTarget = function(u, i) local n = unitName(u) if W.npcs and W.npcs[n] then W.npcs[n].mark = i end end
	env.GetRaidTargetIndex = function(u) local n = unitName(u) if W.npcs and W.npcs[n] then if W.secretMarks then return SECRET end return W.npcs[n].mark end end
	env.CanBeRaidTarget = function(u) return env.UnitExists(u) end
	env.GetInstanceInfo = function()
		if p.instance then return p.instance.name, "raid", 9, "", p.instance.size, 0, false, p.instance.id, p.instance.size end
		return p.zone, "none", 0, "", 0, 0, false, 1, 0
	end
	env.IsInInstance = function() return p.instance ~= nil, p.instance and "raid" or "none" end
	env.C_Map = {GetBestMapForUnit = function() return p.instance and p.instance.map or 85 end}
	env.IsInGuild = function() return p.guild end
	-- lockouts: p.saved = {{name, reset seconds, done, total}}
	env.GetNumSavedInstances = function() return p.saved and #p.saved or 0 end
	env.GetSavedInstanceInfo = function(i)
		local l = p.saved and p.saved[i]
		if l then return l[1], i, l[2], 9, true, false, 0, true, 20, "Normal", l[4], l[3] end
	end
	env.RequestRaidInfo = function() W.after(0.1, function() W.fire(p, "UPDATE_INSTANCE_INFO") end, p) end
	env.C_GuildInfo = {MemberExistsByName = function(n) local q = W.players[full(n)] return q ~= nil and q.guild end, GuildRoster = noop}
	env.GetNumGuildMembers = function() return 0 end

	-- encounter journal: W.journal = {{name, map, bosses = {{name, enc}}}}
	local ejInstance
	env.EJ_GetNumTiers = function() return 1 end
	env.EJ_SelectTier = noop
	env.EJ_GetCurrentTier = function() return 1 end
	env.EJ_GetInstanceByIndex = function(i, raid) local r = W.journal and W.journal[i] if raid and r then return 1000 + i, r.name end end
	env.EJ_SelectInstance = function(id) ejInstance = id end
	env.EJ_GetEncounterInfoByIndex = function(i, id)
		local r = W.journal and W.journal[(id or ejInstance) - 1000]
		local b = r and r.bosses[i]
		if b then return b.name, "", 2000 + b.enc, 0, "", id, b.enc end
	end
	env.EJ_GetInstanceForMap = function(map) for i, r in ipairs(W.journal or {}) do if r.map == map then return 1000 + i end end return 0 end
	-- a boss's picture (b.portrait = "onyxia" -> Interface\EncounterJournal\UI-EJ-BOSS-onyxia) and loot (b.loot = {itemIDs})
	local function bossByJid(jid)
		for _, r in ipairs(W.journal or {}) do for _, b in ipairs(r.bosses) do if 2000 + b.enc == jid then return b end end end
	end
	env.EJ_GetCreatureInfo = function(i, jid)
		local b = bossByJid(jid)
		if b and i == 1 then return 1, b.name, "", 0, b.portrait and ("Interface\\EncounterJournal\\UI-EJ-BOSS-" .. b.portrait) or nil end
	end
	local ejBoss
	env.EJ_SelectEncounter = function(jid) ejBoss = bossByJid(jid) end
	env.EJ_GetNumLoot = function() return ejBoss and ejBoss.loot and #ejBoss.loot or 0 end
	env.C_EncounterJournal = {GetLootInfoByIndex = function(i)
		local id = ejBoss and ejBoss.loot and ejBoss.loot[i]
		local it = id and W.items[id]
		if it then return {itemID = id, name = it.name, itemQuality = it.q, icon = it.icon and ("Interface\\Icons\\" .. it.icon)} end
	end}

	-- chat
	env.C_ChatInfo = {
		RegisterAddonMessagePrefix = function() return 0 end,
		AreOutgoingAddonChatMessagesRestricted = function() return true end, -- like Forever: about chat text, always true
		InChatMessagingLockdown = function() return p.instance ~= nil end,
		SendAddonMessage = function(prefix, text, chatType, target)
			if type(text) ~= "string" or #text > 255 then err(p, "addon message longer than 255 bytes (" .. #tostring(text) .. ")") return 2 end
			if text:find("\0", 1, true) then err(p, "addon message with a zero byte") return 2 end
			if W.encounter then return 11 end
			if chatType ~= "WHISPER" and not env.IsInGroup() then return 5 end
			W.sent = W.sent + 1
			W.bytes = (W.bytes or 0) + #text
			deliver(p, prefix, text, chatType, target)
			return 0
		end,
		SendChatMessage = function(msg, chatType) p.said = p.said or {} p.said[#p.said + 1] = chatType .. ": " .. msg end,
	}
	-- party
	env.C_PartyInfo = {
		InviteUnit = function(n) W.invites = W.invites or {} W.invites[#W.invites + 1] = n end,
		ConvertToRaid = function() if W.group then W.group.raid = true rosterChanged() end end,
		DoReadyCheck = function() p.readyChecks = (p.readyChecks or 0) + 1 end,
		DoCountdown = function(s) p.countdown = s end,
		-- like the game: method, the master looter's party number (0 = me, n = partyN; parties only) and raid number
		GetLootMethod = function()
			local m = W.lootMethod or 2
			if m ~= 2 or not W.masterLooter or not env.IsInGroup() then return m end
			local list = W.members()
			if env.IsInRaid() then return m, nil, X_CONTAINS(list, W.masterLooter) end
			if W.masterLooter == p.name then return m, 0, nil end
			local others = {}
			for _, n in ipairs(list) do if n ~= p.name then others[#others + 1] = n end end
			return m, X_CONTAINS(others, W.masterLooter), nil
		end,
		GetAvailableLootMethods = function() return {0, 1, 2, 3, 4} end,
		SetLootMethod = function(m, master)
			if not (W.group and W.group.leader == p.name) then return end
			W.lootMethod = m
			W.masterLooter = (m == 2) and full(master or p.short) or nil
			W.after(0.05, function() W.fireGroup("PARTY_LOOT_METHOD_CHANGED") end)
		end,
		PromoteToAssistant = function(n) if W.group then W.group.assist[full(n)] = true rosterChanged() end end,
	}
	-- auras of group members: W.players[n].auras = {"Arcane Intellect", ...}
	env.C_UnitAuras = {
		GetAuraDataByIndex = function(u, i, filter)
			local q = unitPlayer(u)
			if not q then return nil end
			local a = q.auras[i]
			if not a then return nil end
			if q.combat then return {name = SECRET, spellId = SECRET} end
			return {name = a, spellId = 1, icon = 1}
		end,
	}
	-- bags: W.players[n].bags = {{id = 13444, count = 5}}
	env.C_Container = {
		GetContainerNumSlots = function(bag) if bag == 0 then return #p.bags end return 0 end,
		GetContainerItemInfo = function(bag, slot)
			local b = bag == 0 and p.bags[slot]
			if b then local it = W.items[b.id] return {itemID = b.id, stackCount = b.count, hyperlink = W.link(b.id), iconFileID = it and it.icon and ("Interface\\Icons\\" .. it.icon)} end
		end,
	}
	-- [[ item data in this client's cache ]] W.items[id].uncached = true: this client has not seen the item yet (no
	-- GetItemInfo, the tooltip says "Retrieving item information"); with loadAfter = seconds the data arrives that long
	-- after the first ask (RequestLoadItemDataByID, GetItemInfo or the tooltip) and ITEM_DATA_LOAD_RESULT (id, true) +
	-- GET_ITEM_INFO_RECEIVED (id, true) fire; without loadAfter it never arrives. p.loaded[id] = true: this client has it
	-- already. An id the game does not know: RequestLoadItemDataByID answers ITEM_DATA_LOAD_RESULT (id, false).
	-- tooltipLate = seconds: the info is there, but the tooltip is not ready until that long after its first read
	-- ("Retrieving item information"; with tooltipPartial = true: the name only, no "Classes:" line yet).
	p.loaded, p.asked, p.tipAt, p.loadAsks = {}, {}, {}, 0
	local function cached(id)
		local it = W.items[id]
		return it ~= nil and (not it.uncached or p.loaded[id] == true)
	end
	local function request(id, byApi)
		local it = W.items[id]
		if byApi then p.loadAsks = p.loadAsks + 1 end
		if not it then
			if byApi and not p.asked[id] then
				p.asked[id] = true
				W.after(0.1, function() p.asked[id] = nil W.fire(p, "ITEM_DATA_LOAD_RESULT", id, false) end, p)
			end
			return
		end
		if cached(id) or p.asked[id] or not it.loadAfter then return end
		p.asked[id] = true
		W.after(it.loadAfter, function()
			p.loaded[id], p.asked[id] = true, nil
			W.fire(p, "ITEM_DATA_LOAD_RESULT", id, true)
			W.fire(p, "GET_ITEM_INFO_RECEIVED", id, true)
		end, p)
	end
	env.C_Item = {
		GetItemInfo = function(x)
			local id = type(x) == "number" and x or tonumber(tostring(x):match("item:(%d+)"))
			if not id then for i, v in pairs(W.items) do if v.name == x and cached(i) then id = i end end end -- by name, like a cached item
			local it = id and W.items[id]
			if it and cached(id) then return it.name, W.link(id), it.q, 60, 0, "", "", 1, it.loc or "", it.icon and ("Interface\\Icons\\" .. it.icon), 0, it.class, it.sub end
			if id then request(id) end
		end,
		IsItemDataCachedByID = function(id) return cached(tonumber(id)) end,
		RequestLoadItemDataByID = function(id) request(tonumber(id), true) end,
		-- the type from the client's own item data (known even when not cached): W.items[id] = {..., class, sub, loc}
		GetItemInfoInstant = function(x)
			local id = tonumber(x)
			local it = id and W.items[id]
			if it and it.class then return id, "", "", it.loc or "", 0, it.class, it.sub end
		end,
		GetItemQualityByID = function(id) local it = W.items[id] return it and it.q end,
		GetItemIconByID = function(id) local it = W.items[id] return it and it.icon and ("Interface\\Icons\\" .. it.icon) end,
		GetItemCount = function(id) local n = 0 for _, b in ipairs(p.bags) do if b.id == id then n = n + b.count end end return n end,
	}
	-- an item's tooltip as data: its name, and "Classes: ..." when W.items[id].classes = "Mage, Paladin, Warrior"
	-- (not cached yet, see above: "Retrieving item information")
	env.ITEM_CLASSES_ALLOWED = "Classes: %s"
	env.RETRIEVING_ITEM_INFO = "Retrieving item information"
	env.C_TooltipInfo = {
		GetItemByID = function(id)
			local it = W.items[id]
			if not it then return nil end
			local retrieving = {id = id, lines = {{leftText = "Retrieving item information"}}}
			if not cached(id) then request(id) return retrieving end
			local lines = {{leftText = "|cffa335ee" .. it.name .. "|r"}}
			if it.tooltipLate then
				p.tipAt[id] = p.tipAt[id] or (W.NOW + it.tooltipLate)
				if W.NOW < p.tipAt[id] then
					if it.tooltipPartial then return {id = id, lines = lines} end
					return retrieving
				end
			end
			if it.classes then lines[#lines + 1] = {leftText = "Classes: " .. it.classes} end
			return {id = id, lines = lines}
		end,
	}
	-- damage meter: W.meter = {sessions = {{id, name, dur, [type] = {{name, class, total, ps}}}}}
	env.C_DamageMeter = {
		IsDamageMeterAvailable = function() return W.meter ~= nil, "" end,
		-- a session a scene adds before the pull is the coming fight's: it is not in the list until that fight is over
		GetAvailableCombatSessions = function()
			local out = {}
			for _, s in ipairs(W.meter and W.meter.sessions or {}) do
				if not W.encounter then s.over = true end
				if s.over then out[#out + 1] = {sessionID = s.id, name = s.name, durationSeconds = s.dur} end
			end
			return out
		end,
		GetCombatSessionFromID = function(id, kind)
			if p.combat then return {combatSources = {}, totalAmount = SECRET} end
			for _, s in ipairs(W.meter and W.meter.sessions or {}) do
				if s.id == id then
					local src = {}
					for _, r in ipairs(s[kind] or {}) do src[#src + 1] = {name = r[1], classFilename = r[2], totalAmount = r[3], amountPerSecond = r[4] or 0, deathTimeSeconds = r[5] or 0, isLocalPlayer = false} end
					return {combatSources = src, totalAmount = 0, durationSeconds = s.dur}
				end
			end
		end,
	}
	env.Enum = {DamageMeterType = {DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9},
		LootMethod = {Freeforall = 0, Roundrobin = 1, Masterlooter = 2, Group = 3, Needbeforegreed = 4, Personal = 5},
		CalendarStatus = {Invited = 0, Available = 1, Declined = 2, Confirmed = 3, Out = 4, Standby = 5, Signedup = 6, NotSignedup = 7, Tentative = 8}}
	-- calendar: W.calendar = {{title, day, hour, invites = {{name, class, status}}}}
	local openEvent
	env.C_Calendar = {
		OpenCalendar = noop,
		GetMonthInfo = function(o) return {numDays = 30, month = 11, year = 2026} end,
		GetNumDayEvents = function(o, d) local n = 0 for _, e in ipairs(W.calendar or {}) do if o == 0 and e.day == d then n = n + 1 end end return n end,
		GetDayEvent = function(o, d, i) local n = 0 for _, e in ipairs(W.calendar or {}) do if o == 0 and e.day == d then n = n + 1 if n == i then return {title = e.title, calendarType = "GUILD_EVENT", startTime = {year = 2026, month = 11, monthDay = d, hour = e.hour or 20, minute = 0}} end end end end,
		OpenEvent = function(o, d, i) local n = 0 for _, e in ipairs(W.calendar or {}) do if e.day == d then n = n + 1 if n == i then openEvent = e end end end W.after(0.1, function() W.fire(p, "CALENDAR_OPEN_EVENT", "GUILD_EVENT") end, p) return true end,
		GetNumInvites = function() return openEvent and #openEvent.invites or 0 end,
		EventGetInvite = function(i) local v = openEvent.invites[i] return {name = v[1], level = 60, className = v[2], classFilename = v[2], inviteStatus = v[3]} end,
		GetEventInfo = function() return openEvent and {title = openEvent.title} end,
	}
	env.C_DateAndTime = {GetCurrentCalendarTime = function() return {year = 2026, month = 11, monthDay = 1, weekday = 1, hour = 12, minute = 0} end}
	-- the combat log (/combatlog) and settings
	p.cvars = {}
	env.LoggingCombat = function(state) if state ~= nil then p.combatLogging = state and true or false end return p.combatLogging == true end
	env.C_ChatInfo.IsLoggingCombat = function() return p.combatLogging == true end
	env.C_CVar = {SetCVar = function(k, v) p.cvars[k] = v end, GetCVar = function(k) return p.cvars[k] end}
	-- an open corpse: p.loot = {{id = itemID, count = 1}, ...}; W.given = {{to = name, id = itemID, how = "master" / "self"}}
	env.GetNumLootItems = function() return p.loot and #p.loot or 0 end
	env.GetLootSlotType = function(i) local s = p.loot and p.loot[i] return (s and not s.taken) and 1 or 0 end
	env.GetLootSlotInfo = function(i)
		local s = p.loot and p.loot[i]
		if not s or s.taken then return nil end
		local it = W.items[s.id]
		return "icon", it.name, s.count or 1, nil, it.q, false
	end
	env.GetLootSlotLink = function(i) local s = p.loot and p.loot[i] return s and W.link(s.id) end
	env.LootSlot = function(i)
		local s = p.loot and p.loot[i]
		if s and not s.taken then s.taken = true W.given = W.given or {} W.given[#W.given + 1] = {to = p.name, id = s.id, how = "self"} end
	end
	env.IsMasterLooter = function() return W.masterLooter == p.name end
	env.GetLootThreshold = function() return W.lootThreshold or 2 end
	env.SetLootThreshold = function(q) if W.group and W.group.leader == p.name then W.lootThreshold = q end end
	env.GetMasterLootCandidate = function(i, c) local n = W.members()[c] return n and short(n) end
	env.GiveMasterLoot = function(i, c)
		local s = p.loot and p.loot[i]
		local n = W.members()[c]
		if s and not s.taken and n and W.masterLooter == p.name and W.items[s.id].q >= (W.lootThreshold or 2) then
			s.taken = true
			W.given = W.given or {}
			W.given[#W.given + 1] = {to = n, id = s.id, how = "master"}
		end
	end

	-- load the addon (players without XNRT only exist on the server side)
	local X = {}
	p.X = X
	if opts.noAddon then return p end
	if opts.db then env.XNRTDB = opts.db end -- W.reload (tools/world-frames.lua): the saved data stays
	for _, file in ipairs(ADDON_FILES) do
		local fn, e = load(SOURCES[file], "@" .. file, "t", env)
		if not fn then err(p, e) else
			local ok, e2 = pcall(fn, "XNRT", X)
			if not ok then err(p, e2) end
		end
	end
	W.fire(p, "ADDON_LOADED", "XNRT")
	W.fire(p, "PLAYER_LOGIN")
	W.fire(p, "PLAYER_ENTERING_WORLD", true, false)
	return p
end

-- frame methods that keep state (everything else exists and does nothing)
function Frame:SetScript(k, f) self.scripts[k] = f end
function Frame:GetScript(k) return self.scripts[k] end
function Frame:HookScript(k, f) local old = self.scripts[k] self.scripts[k] = function(...) if old then old(...) end f(...) end end
function Frame:RegisterEvent(e) local p = self.owner p.events[e] = p.events[e] or {} p.events[e][self] = true end
function Frame:RegisterUnitEvent(e) self:RegisterEvent(e) end
function Frame:UnregisterEvent(e) local p = self.owner if p.events[e] then p.events[e][self] = nil end end
function Frame:UnregisterAllEvents() for _, l in pairs(self.owner.events) do l[self] = nil end end
function Frame:CreateTexture(n) return self.owner.New("Texture", n, self) end
function Frame:CreateFontString(n) return self.owner.New("FontString", n, self) end
function Frame:CreateMaskTexture(n) return self.owner.New("MaskTexture", n, self) end
function Frame:SetText(t) self.text = t end
function Frame:GetText() return self.text end
function Frame:SetFormattedText(f, ...) self.text = string.format(f, ...) end
function Frame:SetTexture(t) self.texture = t end
function Frame:Show() self.shown = true local s = self.scripts.OnShow if s then s(self) end end
function Frame:Hide() self.shown = false local s = self.scripts.OnHide if s then s(self) end end
function Frame:SetShown(s) if s then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible()
	local f = self
	while f do
		if type(f) ~= "table" then error("frame " .. tostring(self.kind) .. " " .. tostring(self.name) .. " has a parent of type " .. type(f) .. " (text: " .. tostring(self.text) .. ")") end
		if not f.shown then return false end
		f = f.parent
	end
	return true
end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetScale() return 1 end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetWidth(w) self.w = w end
function Frame:SetHeight(h) self.h = h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetSize() return self.w, self.h end
function Frame:GetCenter() return 0, 0 end
function Frame:GetLeft() return 0 end
function Frame:GetTop() return 0 end
function Frame:GetName() return self.name end
function Frame:GetParent() return self.parent end
function Frame:SetParent(p) self.parent = p end
function Frame:GetChildren() return unpack(self.children) end
function Frame:SetChecked(v) self.checked = v and true or false end
function Frame:GetChecked() return self.checked or false end
function Frame:SetValue(v) self.value = v local s = self.scripts.OnValueChanged if s then s(self, v) end end
function Frame:GetValue() return self.value or 0 end
function Frame:SetMinMaxValues(a, b) self.min, self.max = a, b end
function Frame:GetMinMaxValues() return self.min or 0, self.max or 0 end
function Frame:Enable() self.disabled = false end
function Frame:Disable() self.disabled = true end
function Frame:SetEnabled(v) self.disabled = not v end
function Frame:IsEnabled() return not self.disabled end
function Frame:GetStringWidth() return #(self.text or "") * 6 end
function Frame:GetStringHeight() return 12 end
function Frame:GetNumLines() return 1 end
function Frame:IsMouseOver() return false end
function Frame:GetVerticalScroll() return 0 end
function Frame:GetVerticalScrollRange() return 0 end
function Frame:HasFocus() return false end
function Frame:GetObjectType() return self.kind end
function Frame:GetFrameLevel() return 1 end
function Frame:SetAttribute(k, v) self.attr = self.attr or {} self.attr[k] = v end
function Frame:GetAttribute(k) return self.attr and self.attr[k] end
function Frame:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Frame:GetNumPoints() return 1 end
-- clicks like a mouse would
function Frame:Click(button)
	if self.disabled then return end
	local s = self.scripts.PreClick if s then s(self, button or "LeftButton") end
	s = self.scripts.OnClick if s then s(self, button or "LeftButton", false) end
	if self.kind == "CheckButton" then end
end

-- finds a player's frame whose text (or a child font string's text) matches
function W.findButton(p, text)
	for _, f in ipairs(p.frames) do
		if (f.kind == "Button" or f.kind == "CheckButton") and f.scripts.OnClick then
			local t = f.text
			-- all its shown texts (a list row has one per column)
			if not t then
				local parts = {}
				for _, c in ipairs(f.children) do if c.kind == "FontString" and c.text and c.text ~= "" and c.shown then parts[#parts + 1] = tostring(c.text) end end
				t = table.concat(parts, " ")
			end
			if t and tostring(t):find(text, 1, true) and f:IsVisible() then return f end
		end
	end
end
function W.click(p, text)
	local f = W.findButton(p, text)
	if not f then error("no visible button '" .. text .. "' for " .. p.short) end
	f:Click()
end
-- every visible font string's text of a player's frames (for "is X shown?")
function W.screen(p, root)
	local out = {}
	local function walk(f)
		if not f.shown then return end
		if f.kind == "FontString" and f.text and f.text ~= "" then out[#out + 1] = tostring(f.text) end
		if (f.kind == "EditBox") and f.text then out[#out + 1] = tostring(f.text) end
		for _, c in ipairs(f.children) do walk(c) end
	end
	walk(root)
	return table.concat(out, "\n")
end

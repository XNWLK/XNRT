-- Saved data and settings, the group, team names and who may lead.
-- Everything is stored on this computer only: there are no shared teams or roles. A "team" is just a name the player
-- types and attaches to a raid log ("Xn raid", "PUG"); names can change. Leading (sorting groups, timers, markers) is
-- for whoever is raid leader or raid assist in the game; who may give out loot is decided in Loot.lua (X.CanGiveLoot).
local ADDON, X = ...

local DEFAULTS = {
	debug = false,
	minimap = {angle = 200, hide = false},
	lootQuality = 4,          -- loot of this quality and better goes into a running log (4 = epic)
	buffCheckOnReady = true,  -- raid leader / assist: run the buff check on every ready check
	announceAssign = true,    -- Assign says "[Item] has been assigned to Name for BiS" in raid / party chat
	lootAssists = false,      -- raid leader: assists may give out, assign and close loot too (Loot tab tick box; sent to the raid)
	lootHideAssigned = false, -- Loot tab: rows with a winner are hidden
	lootUsableOnly = true,    -- loot popup: items my character cannot use open no popup (an automatic pass "can't use")
	lootPopupPos = nil,     -- the loot popup's top-left corner {left, top} after a drag (UIParent units); nil = top middle
	markOrder = {8, 7, 6, 5, 4, 3, 2, 1},
	markModifier = "NONE",    -- NONE (key binding only), ALT, CTRL, SHIFT
	shareLockouts = true,     -- send my characters' raid lockouts to the group
	combatLog = true,         -- Start log also turns the game's combat log on (Warcraft Logs), Stop log turns it off
	advancedLog = true,       -- and turns on Advanced Combat Logging for it
	remindLog = true,         -- one chat line when a raid begins (first pull) and no log is running
	lootRules = {enabled = false, raidOnly = true, [0] = {act = "leave"}, [1] = {act = "leave"}, [2] = {act = "leave"},
		[3] = {act = "leave"}, [4] = {act = "leave"}, [5] = {act = "leave"}},
}

local function fillDefaults(t, d)
	for k, v in pairs(d) do
		if t[k] == nil then t[k] = X.Copy(v)
		elseif type(v) == "table" and type(t[k]) == "table" and #v == 0 then fillDefaults(t[k], v) end
	end
end

X.On("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	XNRTDB = XNRTDB or {}
	local db = XNRTDB
	-- 0.2 kept everything in shared team documents; 0.3 keeps only the settings and lockouts of it
	if (db.version or 1) < 3 then
		local old = db
		db = {settings = old.settings, chars = old.chars, lockouts = old.lockouts}
		if db.settings then
			for _, k in ipairs({"reminder", "invite", "historyRecent", "assignmentCheck", "pullFlash", "tab"}) do db.settings[k] = nil end
		end
		XNRTDB = db
	end
	db.version = 3
	db.settings = db.settings or {}
	fillDefaults(db.settings, DEFAULTS)
	db.logs = db.logs or {}
	db.teamNames = db.teamNames or {}
	db.teamNotes = db.teamNotes or {}
	db.classes = db.classes or {}
	db.roles = db.roles or {}
	db.layouts = db.layouts or {}
	db.chars = db.chars or {}
	X.db = db
	X.Fire("XNRT_LOADED")
end)

function X.S() return XNRTDB.settings end

-- [[ group ]]
local groupCache, groupCacheAt = nil, -1
function X.GroupNames()
	local now = GetTime()
	if groupCache and groupCacheAt == now then return groupCache end
	local out = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local name = X.Full(GetRaidRosterInfo(i))
			if name then out[#out + 1] = name end
		end
	elseif IsInGroup() then
		out[1] = X.Me()
		for i = 1, 4 do
			local n = X.UnitFull("party" .. i)
			if n then out[#out + 1] = n end
		end
	end
	groupCache, groupCacheAt = out, now
	return out
end
function X.InMyGroup(name)
	if not name then return false end
	return X.Contains(X.GroupNames(), name) ~= nil
end
X.On("GROUP_ROSTER_UPDATE", function() groupCache = nil end)

-- the unit token of a group member ("raid5", "party2", "player")
function X.UnitOf(name)
	if not name then return nil end
	if name == X.Me() then return "player" end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			if X.Full(GetRaidRosterInfo(i)) == name then return "raid" .. i end
		end
	elseif IsInGroup() then
		for i = 1, 4 do
			if X.UnitFull("party" .. i) == name then return "party" .. i end
		end
	end
	return nil
end

-- [[ who may lead ]] raid leader or raid assist in the game (in a party: the party leader)
function X.IsLeadName(name)
	if not name or not IsInGroup() then return false end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local n, rank = GetRaidRosterInfo(i)
			if X.Full(n) == name then return (X.Plain(rank) or 0) >= 1 end
		end
		return false
	end
	local unit = X.UnitOf(name)
	return unit ~= nil and X.Plain(UnitIsGroupLeader(unit)) == true
end
function X.CanLead()
	return X.IsLeadName(X.Me())
end
-- the raid leader (rank 2), in a party the party leader; nil when not in a group or not known
function X.GroupLeaderName()
	if not IsInGroup() then return nil end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local n, rank = GetRaidRosterInfo(i)
			if X.Plain(rank) == 2 then return X.Full(n) end
		end
		return nil
	end
	if X.Plain(UnitIsGroupLeader("player")) == true then return X.Me() end
	for i = 1, 4 do
		if X.Plain(UnitIsGroupLeader("party" .. i)) == true then return X.UnitFull("party" .. i) end
	end
	return nil
end

-- [[ classes and roles of players ]] classes are learned from the group; roles (tank / healer / damage) are set by
-- the player here and used to split a raid
function X.ClassOf(name)
	return name and XNRTDB.classes[name] or nil
end
function X.LearnClass(name, class)
	if name and class and class ~= "" then XNRTDB.classes[name] = class end
end
local function learnGroup()
	if not XNRTDB then return end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local n, _, _, _, _, class = GetRaidRosterInfo(i)
			X.LearnClass(X.Full(n), X.Plain(class))
		end
	end
	local _, myClass = UnitClass("player")
	X.LearnClass(X.Me(), X.Plain(myClass))
	if not IsInRaid() and IsInGroup() then
		for i = 1, 4 do
			local n = X.UnitFull("party" .. i)
			if n then local _, c = UnitClass("party" .. i) X.LearnClass(n, X.Plain(c)) end
		end
	end
end
X.On("GROUP_ROSTER_UPDATE", function() X.Debounce("learnclasses", 1, learnGroup) end)
X.On("PLAYER_LOGIN", function() X.After(2, learnGroup) end)

X.ROLES = {"tank", "healer", "damage"}
function X.RoleOf(name)
	return name and XNRTDB.roles[name] or nil
end
function X.SetRole(name, role)
	if not name then return end
	XNRTDB.roles[name] = role
	X.Fire("XNRT_ROLES")
end

-- [[ team names ]] typed by the player; every name a log uses counts too.
-- Every change of the list leaves a note, XNRTDB.teamNotes[name] = {t = when, gone = true, to = the new name of a renamed
-- team} (added: without gone). The account sync (tools/sync-accounts.lua) needs it: the newest note says whether a name
-- that is on one account only was added there or removed on the other.
local function teamNote(name, gone, to)
	XNRTDB.teamNotes = XNRTDB.teamNotes or {}
	XNRTDB.teamNotes[name] = {t = X.Now(), gone = gone or nil, to = to}
end
function X.TeamNames()
	local set, out = {}, {}
	for _, n in ipairs(XNRTDB.teamNames) do if not set[n] then set[n] = true out[#out + 1] = n end end
	for _, log in pairs(XNRTDB.logs) do
		if log.team and not set[log.team] then set[log.team] = true out[#out + 1] = log.team end
	end
	table.sort(out, function(a, b) return a:lower() < b:lower() end)
	return out
end
function X.AddTeamName(name)
	name = X.Trim(name or "")
	if name == "" then return nil end
	local new = not X.Contains(XNRTDB.teamNames, name)
	if new then XNRTDB.teamNames[#XNRTDB.teamNames + 1] = name end
	local note = (XNRTDB.teamNotes or {})[name]
	if new or (note and note.gone) then teamNote(name) end
	X.Fire("XNRT_TEAMS")
	return name
end
-- renames the team everywhere, its logs included
function X.RenameTeam(old, new)
	new = X.Trim(new or "")
	if not old or new == "" or old == new then return false end
	for i, n in ipairs(XNRTDB.teamNames) do if n == old then XNRTDB.teamNames[i] = new end end
	for _, log in pairs(XNRTDB.logs) do if log.team == old then log.team = new end end
	teamNote(old, true, new)
	X.AddTeamName(new)
	X.Fire("XNRT_LOG")
	return true
end
-- removes the name from the list; logs keep it unless `fromLogs`
function X.RemoveTeamName(name, fromLogs)
	for i = #XNRTDB.teamNames, 1, -1 do if XNRTDB.teamNames[i] == name then table.remove(XNRTDB.teamNames, i) end end
	teamNote(name, true)
	if fromLogs then
		for _, log in pairs(XNRTDB.logs) do if log.team == name then log.team = nil end end
		X.Fire("XNRT_LOG")
	end
	X.Fire("XNRT_TEAMS")
end

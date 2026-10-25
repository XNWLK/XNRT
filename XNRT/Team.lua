-- Saved data, raid teams, roles and shared documents.
-- A team is created by its raid leader. Everything the team shares is a "document" (roles, members, group layouts,
-- assignments, raid logs ...), each with a revision number: a newer revision replaces an older one everywhere.
-- Roles: "leader" (the team's creator and whoever a leader promotes), "officer" (edits assignments, layouts, notes,
-- logs), everyone else "raider" (sees everything, edits nothing).
local ADDON, X = ...

local DEFAULTS = {
	debug = false,
	minimap = {angle = 200, hide = false},
	lootQuality = 4,          -- loot of this quality and better is logged (4 = epic)
	buffCheckOnReady = true,  -- leaders and officers: run the buff check on every ready check
	reminder = {shown = true, locked = false},
	invite = {keyword = "inv", enabled = false, who = "guild"},
	markOrder = {8, 7, 6, 5, 4, 3, 2, 1},
	markModifier = "NONE",    -- NONE (key binding only), ALT, CTRL, SHIFT
	historyRecent = 15,       -- raid logs every raid member receives automatically
	shareLockouts = true,     -- send my characters' raid lockouts to the group
	assignmentCheck = true,   -- leaders: raiders confirm their assignments with "Got it"; everyone: show that button
	pullFlash = true,         -- show my assignment big on screen when a boss is pulled
	combatLog = true,         -- leaders and officers: write the game's combat log while a raid log runs (Warcraft Logs)
	advancedLog = true,       -- and turn on Advanced Combat Logging for it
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
	XNRTDB.version = 1
	XNRTDB.settings = XNRTDB.settings or {}
	fillDefaults(XNRTDB.settings, DEFAULTS)
	XNRTDB.teams = XNRTDB.teams or {}
	XNRTDB.chars = XNRTDB.chars or {}
	X.db = XNRTDB
	X.Fire("XNRT_LOADED")
end)

function X.S() return XNRTDB.settings end

-- [[ teams ]]
function X.Teams()
	local list = {}
	for _, team in pairs(XNRTDB.teams) do list[#list + 1] = team end
	table.sort(list, function(a, b) return (a.created or 0) < (b.created or 0) end)
	return list
end
function X.GetTeam(id)
	return id and XNRTDB.teams[id]
end
function X.TeamName(team)
	local d = team and X.Doc(team, "team")
	return (d and d.name) or "Raid team"
end

-- the team in use: the one picked last (Team tab, "Switch team") while one of its leaders or officers - you included -
-- is in the group; otherwise the team whose leaders / officers are in the group
function X.Team()
	local active = X.GetTeam(XNRTDB.active)
	if not IsInGroup() then return active end
	if active and X.Doc(active, "team") then
		for _, m in ipairs(X.GroupNames()) do
			local role = X.Role(active, m)
			if role == "leader" or role == "officer" then return active end
		end
	end
	local best, bestScore
	do
		for _, team in pairs(XNRTDB.teams) do
			local score = 0
			local d = X.Doc(team, "team")
			if d then
				for _, m in ipairs(X.GroupNames()) do
					local role = X.Role(team, m)
					if role == "leader" then score = score + 100 elseif role == "officer" then score = score + 10 end
				end
			end
			if team.id == XNRTDB.active then score = score + 1 end
			if score > 1 and (not bestScore or score > bestScore) then best, bestScore = team, score end
		end
	end
	return best or X.GetTeam(XNRTDB.active)
end
function X.SetActiveTeam(id)
	XNRTDB.active = id
	X.Fire("XNRT_TEAM")
end

function X.CreateTeam(name)
	local me = X.Me()
	local id = me .. "#" .. X.Now()
	local team = {id = id, created = X.Now(), docs = {}}
	XNRTDB.teams[id] = team
	team.docs.team = {rev = 1, by = me, t = X.Now(), data = {name = name or "Raid team", owner = me, roles = {}}}
	XNRTDB.active = id
	X.Fire("XNRT_TEAM")
	X.Fire("XNRT_DOC", id, "team")
	-- in a group already: the raid gets the new team at once
	if X.ShareDoc then X.ShareDoc(team, "team") end
	return team
end

function X.DeleteTeam(id)
	XNRTDB.teams[id] = nil
	if XNRTDB.active == id then XNRTDB.active = nil end
	X.Fire("XNRT_TEAM")
end

-- [[ roles ]]
X.ROLE_RANK = {leader = 3, officer = 2, raider = 1}
function X.Role(team, name)
	local d = team and X.Doc(team, "team")
	if not d or not name then return "raider" end
	if name == d.owner then return "leader" end
	return (d.roles and d.roles[name]) or "raider"
end
function X.MyRole(team)
	return X.Role(team or X.Team(), X.Me())
end
-- who may change a document
function X.CanEdit(team, key, name)
	local role = X.Role(team, name or X.Me())
	if key == "team" then return role == "leader" end
	return role == "leader" or role == "officer"
end
function X.IsLead(team)
	local r = X.MyRole(team)
	return r == "leader" or r == "officer"
end

-- only a leader changes roles; the team's creator always stays a leader
function X.SetRole(team, name, role)
	if not X.CanEdit(team, "team") then return false end
	local d = X.Doc(team, "team")
	if name == d.owner then return false end
	return X.EditDoc(team, "team", function(data)
		data.roles = data.roles or {}
		if role == "raider" then data.roles[name] = nil else data.roles[name] = role end
	end)
end

-- [[ documents ]]
function X.Doc(team, key)
	local doc = team and team.docs[key]
	if doc and doc.data ~= false then return doc.data end
	return nil
end
function X.DocRev(team, key)
	local doc = team and team.docs[key]
	return doc and doc.rev or 0
end
-- changes a document: fn(data) edits a copy, which becomes the next revision and is sent to the group
function X.EditDoc(team, key, fn, quiet)
	if not team or not X.CanEdit(team, key) then return false end
	local old = team.docs[key]
	local data = X.Copy(old and old.data or {})
	if data == false then data = {} end
	local result = fn(data)
	if result == false then return false end
	team.docs[key] = {rev = (old and old.rev or 0) + 1, by = X.Me(), t = X.Now(), data = data}
	X.Fire("XNRT_DOC", team.id, key)
	if X.ShareDoc and not quiet then X.ShareDoc(team, key) end
	return true
end
function X.RemoveDoc(team, key)
	if not team or not X.CanEdit(team, key) or not team.docs[key] then return false end
	local old = team.docs[key]
	team.docs[key] = {rev = old.rev + 1, by = X.Me(), t = X.Now(), data = false}
	X.Fire("XNRT_DOC", team.id, key)
	if X.ShareDoc then X.ShareDoc(team, key) end
	return true
end
-- the documents of a kind: X.DocKeys(team, "log:") -> {"log:...", ...}
function X.DocKeys(team, prefix)
	local out = {}
	for key, doc in pairs(team and team.docs or {}) do
		if key:sub(1, #prefix) == prefix and doc.data ~= false then out[#out + 1] = key end
	end
	table.sort(out)
	return out
end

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

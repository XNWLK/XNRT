-- Assignments and boss notes, per raid and boss, like the old spreadsheet: "Main tank -> Skull: Gorak",
-- "Raid heals: Ann, Bea", "Curse of Elements: Xn". Document "a:<raid>:<boss>" = {rows = {{mark, task, who = {names}}}, note}.
-- Raids and bosses come from the game's encounter journal, plus every boss XNRT saw in a raid, plus custom ones
-- (document "raids" = {custom = {{key, name, bosses = {{key, name}}}}}).
-- "Up next": a leader or officer picks the next boss; every XNRT user sees their own assignments and the note for it.
local ADDON, X = ...

X.GENERAL = "general" -- the page for the whole raid (buffs, curses, soulstones ...)
X.TRASH = "trash"

local function keyOf(name)
	return ((name or "?"):lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", ""))
end
X.KeyOf = keyOf

-- [[ raids and bosses ]]
local journal -- {{key, name, map, bosses = {{key, name, enc}}}}
local function readJournal()
	journal = {}
	if not EJ_GetInstanceByIndex then return end
	local tiers = X.Try(EJ_GetNumTiers) or 1
	for tier = 1, tiers do
		X.Try(EJ_SelectTier, tier)
		local i = 1
		while i < 60 do
			local id, name = X.Try(EJ_GetInstanceByIndex, i, true)
			if not id then break end
			X.Try(EJ_SelectInstance, id)
			local raid = {key = keyOf(name), name = name, journalID = id, bosses = {}}
			local b = 1
			while b < 40 do
				local bname, _, _, _, _, _, encID = X.Try(EJ_GetEncounterInfoByIndex, b, id)
				if not bname then break end
				raid.bosses[#raid.bosses + 1] = {key = keyOf(bname), name = bname, enc = encID}
				b = b + 1
			end
			journal[#journal + 1] = raid
			i = i + 1
		end
	end
end

-- every raid: journal raids, then raids only known from logs or added by hand
function X.RaidList(team)
	team = team or X.Team()
	if not journal then readJournal() end
	local out, byKey = {}, {}
	local function add(r)
		local have = byKey[r.key]
		if not have then
			have = {key = r.key, name = r.name, bosses = {}, journalID = r.journalID}
			byKey[r.key] = have
			out[#out + 1] = have
		end
		for _, b in ipairs(r.bosses or {}) do
			local found = false
			for _, hb in ipairs(have.bosses) do
				if hb.key == b.key or (b.enc and hb.enc == b.enc) then found = true if b.enc then hb.enc = b.enc end end
			end
			if not found then have.bosses[#have.bosses + 1] = {key = b.key, name = b.name, enc = b.enc} end
		end
	end
	for _, r in ipairs(journal) do add(r) end
	local d = team and X.Doc(team, "raids")
	for _, r in ipairs(d and d.custom or {}) do add(r) end
	-- bosses seen in the team's logs
	for _, key in ipairs(team and X.DocKeys(team, "log:") or {}) do
		local log = X.Doc(team, key)
		if type(log) == "table" and log.raid then
			local r = {key = keyOf(log.raid), name = log.raid, bosses = {}}
			for _, b in ipairs(log.bosses or {}) do r.bosses[#r.bosses + 1] = {key = keyOf(b.name), name = b.name, enc = b.id} end
			add(r)
		end
	end
	return out
end
function X.FindRaid(raidKey, team)
	for _, r in ipairs(X.RaidList(team)) do if r.key == raidKey then return r end end
end
-- the raid for the instance the player is in
function X.RaidForInstance(name)
	local key = keyOf(name)
	for _, r in ipairs(X.RaidList()) do if r.key == key then return r end end
end
function X.BossByEncounter(encID, raidKey)
	for _, r in ipairs(X.RaidList()) do
		if not raidKey or r.key == raidKey then
			for _, b in ipairs(r.bosses) do if b.enc and b.enc == encID then return r, b end end
		end
	end
end
-- leaders / officers: a raid or boss of their own
function X.AddCustomRaid(team, name)
	return X.EditDoc(team, "raids", function(d)
		d.custom = d.custom or {}
		for _, r in ipairs(d.custom) do if r.key == keyOf(name) then return false end end
		d.custom[#d.custom + 1] = {key = keyOf(name), name = name, bosses = {}}
	end)
end
function X.AddCustomBoss(team, raidKey, raidName, bossName)
	return X.EditDoc(team, "raids", function(d)
		d.custom = d.custom or {}
		local raid
		for _, r in ipairs(d.custom) do if r.key == raidKey then raid = r end end
		if not raid then raid = {key = raidKey, name = raidName, bosses = {}} d.custom[#d.custom + 1] = raid end
		for _, b in ipairs(raid.bosses) do if b.key == keyOf(bossName) then return false end end
		raid.bosses[#raid.bosses + 1] = {key = keyOf(bossName), name = bossName}
	end)
end

-- [[ assignments ]]
function X.AssignKey(raidKey, bossKey) return "a:" .. raidKey .. ":" .. bossKey end
function X.Assignment(team, raidKey, bossKey)
	return X.Doc(team or X.Team(), X.AssignKey(raidKey, bossKey)) or {rows = {}, note = ""}
end
function X.EditAssignment(team, raidKey, bossKey, fn)
	return X.EditDoc(team, X.AssignKey(raidKey, bossKey), function(d)
		d.rows = d.rows or {}
		d.note = d.note or ""
		return fn(d)
	end)
end
function X.AddRow(team, raidKey, bossKey, task, mark, who)
	return X.EditAssignment(team, raidKey, bossKey, function(d)
		d.rows[#d.rows + 1] = {task = task or "", mark = mark or 0, who = who or {}}
	end)
end
function X.CopyAssignment(team, fromRaid, fromBoss, toRaid, toBoss)
	local src = X.Assignment(team, fromRaid, fromBoss)
	return X.EditAssignment(team, toRaid, toBoss, function(d)
		d.rows = X.Copy(src.rows or {})
		d.note = src.note or ""
	end)
end

-- ready-made assignments for the "add row" list
X.ROW_PRESETS = {
	{task = "Main tank", mark = 8}, {task = "Off tank", mark = 7}, {task = "Off tank", mark = 6},
	{task = "Main tank heals"}, {task = "Off tank heals"}, {task = "Raid heals"}, {task = "Group 1-2 heals"}, {task = "Group 3-4 heals"},
	{task = "Interrupts"}, {task = "Decurse"}, {task = "Dispel magic"}, {task = "Cure poison / disease"},
	{task = "Curse of Recklessness"}, {task = "Curse of the Elements"}, {task = "Curse of Shadow"}, {task = "Curse of Tongues"},
	{task = "Soulstone"}, {task = "Summons"}, {task = "Healthstones"}, {task = "Fear Ward"}, {task = "Banish / Crowd control"},
	{task = "Kite"}, {task = "Pull"}, {task = "Tranquilizing Shot"}, {task = "Battle resurrection"},
	{task = "Kill", mark = 8}, {task = "Sheep / Sap", mark = 5},
}

-- the assignments of one player for a boss: rows naming the player, plus the whole-raid page
function X.MyAssignments(team, raidKey, bossKey, name)
	name = name or X.Me()
	local out = {}
	local function scan(bk, label)
		local a = X.Assignment(team, raidKey, bk)
		for _, row in ipairs(a.rows or {}) do
			for _, n in ipairs(row.who or {}) do
				if n == name or n == "*" then out[#out + 1] = {task = row.task, mark = row.mark, page = label, with = row.who} break end
			end
		end
	end
	scan(bossKey)
	if bossKey ~= X.GENERAL then scan(X.GENERAL, "whole raid") end
	return out
end

-- [[ up next ]] document "next" = {raid, boss}
function X.UpNext(team)
	return X.Doc(team or X.Team(), "next")
end
function X.SetUpNext(team, raidKey, bossKey)
	return X.EditDoc(team, "next", function(d) d.raid = raidKey d.boss = bossKey d.t = X.Now() end)
end
-- after a kill, the next boss of the raid that is not dead yet becomes "up next" (leaders' and officers' clients do it)
X.On("XNRT_BOSS_KILLED", function(raidKey, bossKey)
	local team = X.Team()
	if not team or not X.IsLead(team) then return end
	local raid = X.FindRaid(raidKey, team)
	if not raid then return end
	local log = X.CurrentLog and X.CurrentLog()
	local killed = {}
	for _, b in ipairs(log and log.bosses or {}) do if b.killed then killed[keyOf(b.name)] = true end end
	for _, b in ipairs(raid.bosses) do
		if not killed[b.key] and b.key ~= bossKey then
			local cur = X.UpNext(team)
			if not cur or cur.boss ~= b.key then X.SetUpNext(team, raidKey, b.key) end
			return
		end
	end
end)

-- [[ posting to raid chat ]] (inside instances the game may block addons from talking: then it says so)
function X.PostLines(lines, channel)
	channel = channel or (IsInRaid() and "RAID" or "PARTY")
	if C_ChatInfo.InChatMessagingLockdown and X.Try(C_ChatInfo.InChatMessagingLockdown) then
		X.Print("the game does not let addons post in chat here - read it in the XNRT window instead")
		return false
	end
	for i, line in ipairs(lines) do
		X.After((i - 1) * 0.25, function() C_ChatInfo.SendChatMessage(line, channel) end)
	end
	return true
end
local function plainNames(list)
	local out = {}
	for _, n in ipairs(list or {}) do out[#out + 1] = X.Short(n) end
	return table.concat(out, ", ")
end
function X.AssignmentLines(team, raidKey, bossKey)
	local raid = X.FindRaid(raidKey, team)
	local bossName = bossKey == X.GENERAL and "Whole raid" or bossKey == X.TRASH and "Trash" or bossKey
	for _, b in ipairs(raid and raid.bosses or {}) do if b.key == bossKey then bossName = b.name end end
	local a = X.Assignment(team, raidKey, bossKey)
	local lines = {"XNRT - " .. bossName .. ":"}
	for _, row in ipairs(a.rows or {}) do
		local mark = (row.mark and row.mark > 0) and ("{rt" .. row.mark .. "} ") or ""
		lines[#lines + 1] = mark .. (row.task or "") .. ": " .. plainNames(row.who)
	end
	if a.note and a.note ~= "" then
		for l in a.note:gmatch("[^\n]+") do lines[#lines + 1] = l end
	end
	return lines
end

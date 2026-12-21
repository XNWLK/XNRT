-- Merges the XNRT saved data (XNRTDB) of several WoW accounts on this PC, so every account shows every raid log in the
-- Raid and History tabs (run by tools/sync-accounts.js through fengari, and by the scene in tools/tests-8-sync.lua;
-- never part of the addon).
--
-- RULES
--   Logs: every account gets every log of every account.
--     - The same log is the same RAID, not the same id (an imported log may have another id): a log made from a Warcraft
--       Logs report is the same log as another one with the same report code (log.wcl); any other log is the same as
--       one with the same start time and the same recorder (started + by). These are the rules of a log code import
--       (XNRT/Tools.lua, sameLog).
--     - A log still RUNNING (no stop time; XNRTDB.active) is left alone: it is not copied to the other accounts and
--       nothing replaces or removes it on its own account. It syncs at the first sync after Stop log.
--     - Several accounts with the same log: the copy CHANGED SINCE THE LAST SYNC wins, whole (team, loot, everything).
--       Each account remembers a fingerprint of every log as the last sync left it (XNRTDB.sync.logs; the addon does
--       not use it), so a loot item removed or a team assigned on one account goes to all. A log an account has not
--       synced before counts as changed there. When several copies changed (or on the first sync): the one that
--       stopped later wins (a copy of a log that was still running when its code was made ends earlier), then the
--       more complete one (more attempts, fight reports, loot, attendance, buff checks), then the account's own
--       recording over an imported copy. If the winner has no team and another changed copy has one, that team is
--       kept (a team set on one side wins over none).
--     - On each account the log keeps its own id there (what XNRTDB.active or anything else points at stays valid);
--       a log new to an account takes the id it has elsewhere (+ "s" if that id is taken by another log there).
--   Deleted logs: XNRT (after 0.3.0, X.DeleteLog in XNRT/Log.lua) notes every deleted log in XNRTDB.deletedLogs[id] = {t = when, started, by, wcl}. The
--     sync gives every account every such note and removes those logs everywhere (never a running one), so a deleted
--     log does not come back. A copy imported again AFTER it was deleted (log.imported later than the note) stays,
--     and then the note is dropped everywhere: that log lives again.
--   Team names: the list of the account with the most names first, then every other name not in it yet. A name removed
--     or renamed leaves a dated note (XNRTDB.teamNotes[name] = {t = when, gone = true, to = the new name}), a name added
--     by hand one without `gone` (XNRT/Store.lua); for each name the newest note of all accounts counts. A gone name
--     leaves every list, and logs that still have the old name of a renamed team get the new one.
--   Characters (XNRTDB.chars, "my characters", with their raid lockouts) and lockouts: by character, the newest
--     reading wins (chars[name].t; for lockouts, a character of yours goes by its chars record, others by lockouts.t), so
--     every account sees the lockouts of all your alts. Classes and roles: union; when two accounts disagree the
--     account keeps its own.
--   Untouched, per account: settings, active, lootSession, layouts, classOrder and anything else.
--   An account whose file is still from XNRT 0.2 (version < 3) gets what the addon itself does at its next login
--     (XNRT/Store.lua: only settings, chars and lockouts are kept) plus the synced data; otherwise the addon would
--     throw the synced logs away. An account without an XNRT.lua gets a new one with the synced data.
--
-- In:  ACCTS = {{label = "ASCFIGHTER", db = XNRTDB table or nil}, ...}, NOW = seconds
-- Out: SYNC.out[i] = the text of ACCTS[i]'s new XNRT.lua; SYNC.dbs[i] = that table; SYNC.report = lines
SYNC = {out = {}, dbs = {}, report = {}}
local function say(s) SYNC.report[#SYNC.report + 1] = s end

-- copies one level only: logs are big, so every account's new data shares them; nothing below changes a shared table
local function shallow(t)
	local o = {}
	for k, v in pairs(t) do o[k] = v end
	return o
end
local function count(t) local n = 0 for _ in pairs(type(t) == "table" and t or {}) do n = n + 1 end return n end
local function sortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, function(x, y)
		if type(x) ~= type(y) then return type(x) == "number" end
		return x < y
	end)
	return keys
end

-- [[ which log is which ]]
local function logKey(log, id)
	if type(log.wcl) == "string" and log.wcl ~= "" then return "wcl:" .. log.wcl end
	if type(log.started) == "number" then return "game:" .. string.format("%.0f", log.started) .. "|" .. tostring(log.by or "") end
	return "id:" .. tostring(log.id or id)
end
local function running(log) return log.stopped == nil end

-- a fingerprint of a log (without its id, which may differ per account): numbers rounded so that the game writing the
-- file again does not count as a change. tools/sync-accounts.js brings a faster HOST_FINGERPRINT that must give exactly the
-- same text (tools/check-sync.js compares them); the ones saved in XNRTDB.sync stay valid only while this never changes
local function fingerprint(log)
	if HOST_FINGERPRINT then return HOST_FINGERPRINT(log) end
	local out = {}
	local function walk(v)
		local t = type(v)
		if t == "table" then
			out[#out + 1] = "{"
			for _, k in ipairs(sortedKeys(v)) do
				if not (v == log and k == "id") then
					walk(k) out[#out + 1] = "=" walk(v[k]) out[#out + 1] = ","
				end
			end
			out[#out + 1] = "}"
		elseif t == "number" then out[#out + 1] = string.format("%.10g", v)
		else out[#out + 1] = t:sub(1, 1) .. tostring(v) end
	end
	walk(log)
	local s = table.concat(out)
	local a, b = 0, 0
	for i = 1, #s do
		local c = s:byte(i)
		a = (a * 31 + c) % 16777213
		b = (b * 131 + c + i) % 16777199
	end
	return string.format("%x-%x-%d", a, b, #s)
end
-- how much a copy holds
local function score(log)
	local n = 0
	for _, b in ipairs(type(log.bosses) == "table" and log.bosses or {}) do
		n = n + 1 + (type(b.tries) == "table" and #b.tries or 0)
	end
	n = n + (type(log.reps) == "table" and #log.reps or 0) + (type(log.loot) == "table" and #log.loot or 0)
	n = n + count(log.att) + (type(log.prep) == "table" and #log.prep or 0)
	return n
end
local function better(x, y) -- x, y = copies; true when x should win
	local sx, sy = x.log.stopped or 0, y.log.stopped or 0
	if sx ~= sy then return sx > sy end
	local cx, cy = score(x.log), score(y.log)
	if cx ~= cy then return cx > cy end
	if (x.log.imported == nil) ~= (y.log.imported == nil) then return x.log.imported == nil end
	return x.acct < y.acct
end

-- [[ 1. read every account ]]
local accts = {}
for i, a in ipairs(ACCTS) do
	local db = type(a.db) == "table" and shallow(a.db) or nil
	local note
	if not db then
		db = {version = 3}
		note = "new XNRT.lua"
	elseif (db.version or 1) < 3 then
		-- as XNRT/Store.lua does at the next login: 0.2 data goes, settings / chars / lockouts stay
		local old = db
		db = {settings = old.settings, chars = old.chars, lockouts = old.lockouts}
		if type(db.settings) == "table" then
			db.settings = shallow(db.settings)
			for _, k in ipairs({"reminder", "invite", "historyRecent", "assignmentCheck", "pullFlash", "tab"}) do db.settings[k] = nil end
		end
		db.version = 3
		note = "XNRT 0.2 data turned into 0.3 data (as the addon does at the next login)"
	end
	for _, k in ipairs({"logs", "teamNames", "classes", "roles", "chars", "lockouts", "deletedLogs", "teamNotes"}) do
		db[k] = type(db[k]) == "table" and shallow(db[k]) or {}
	end
	accts[i] = {label = a.label, db = db, had = type(a.db) == "table", note = note,
		last = type(db.sync) == "table" and type(db.sync.logs) == "table" and db.sync.logs or {}}
end

-- [[ 2. deleted logs ]] key -> the newest note
local tombs = {}
for _, a in ipairs(accts) do
	for id, d in pairs(a.db.deletedLogs) do
		if type(d) == "number" then d = {t = d} end -- a bare time: matched by id only
		if type(d) == "table" and type(d.t) == "number" then
			local key = d.started and logKey(d, id) or ("id:" .. tostring(id))
			local have = tombs[key]
			if not have or d.t > have.d.t then tombs[key] = {id = id, d = d} end
		end
	end
end

-- [[ 3. every copy of every log ]]
local copies = {}   -- [key] = {{acct, id, log, print, changed}}
local order = {}    -- keys in a fixed order
local runningOn = {} -- [acct index] = {[key] = id}
for ai, a in ipairs(accts) do
	runningOn[ai] = {}
	for _, id in ipairs(sortedKeys(a.db.logs)) do
		local log = a.db.logs[id]
		if type(log) == "table" then
			local key = logKey(log, id)
			if running(log) then
				runningOn[ai][key] = id
			else
				if not copies[key] then copies[key] = {} order[#order + 1] = key end
				local list = copies[key]
				local mine = false
				for _, c in ipairs(list) do if c.acct == ai then mine = true end end
				if not mine then -- (the same log twice on one account: the first one by id counts, the other stays as it is)
					local print = fingerprint(log)
					list[#list + 1] = {acct = ai, id = id, log = log, print = print, changed = a.last[key] ~= print}
				end
			end
		end
	end
end
-- a log imported again after it was deleted lives again: its note goes
for key, tomb in pairs(tombs) do
	for _, c in ipairs(copies[key] or {}) do
		if type(c.log.imported) == "number" and c.log.imported > tomb.d.t then tombs[key] = nil break end
	end
end
local function idTomb(id) return tombs["id:" .. tostring(id)] end

-- [[ 4. the winner of each log ]]
-- the newest note of each team name; on the same second "added" counts
local teamNotes = {}
for _, a in ipairs(accts) do
	for name, note in pairs(a.db.teamNotes) do
		if type(name) == "string" and type(note) == "table" and type(note.t) == "number" then
			local have = teamNotes[name]
			if not have or note.t > have.t or (note.t == have.t and have.gone and not note.gone) then teamNotes[name] = note end
		end
	end
end
local function teamGone(name) return teamNotes[name] ~= nil and teamNotes[name].gone == true end
-- a renamed team's name today (renamed twice: the last one)
local function teamToday(name)
	for _ = 1, 20 do
		if not (teamGone(name) and type(teamNotes[name].to) == "string") then break end
		name = teamNotes[name].to
	end
	return name
end
local winners = {} -- [key] = {log, print}
for _, key in ipairs(order) do
	if not tombs[key] then
		local list = copies[key]
		local pool = {}
		for _, c in ipairs(list) do if c.changed then pool[#pool + 1] = c end end
		if #pool == 0 then pool = list end
		local best = pool[1]
		for i = 2, #pool do if better(pool[i], best) then best = pool[i] end end
		local team = best.log.team
		if team == nil then
			for _, c in ipairs(pool) do
				local t = c.log.team
				if type(t) == "string" and t ~= "" and (not teamGone(t) or teamToday(t) ~= t) then team = t break end
			end
		end
		if type(team) == "string" then team = teamToday(team) end
		local w, print = best.log, best.print
		if team ~= w.team then
			w = shallow(w)
			w.team = team
			print = fingerprint(w)
		end
		winners[key] = {log = w, print = print}
	end
end

-- [[ 5. names, classes, roles, characters, lockouts ]]
local teamOrder = {}
for i, a in ipairs(accts) do teamOrder[i] = a end
table.sort(teamOrder, function(x, y)
	if #x.db.teamNames ~= #y.db.teamNames then return #x.db.teamNames > #y.db.teamNames end
	return x.label < y.label
end)
local teamNames, seenTeam = {}, {}
for _, a in ipairs(teamOrder) do
	for _, n in ipairs(a.db.teamNames) do
		if type(n) == "string" and not seenTeam[n] and not teamGone(n) then seenTeam[n] = true teamNames[#teamNames + 1] = n end
	end
end
local classes, roles, chars, lockouts = {}, {}, {}, {}
for _, a in ipairs(accts) do
	for n, c in pairs(a.db.classes) do if classes[n] == nil then classes[n] = c end end
	for n, r in pairs(a.db.roles) do if roles[n] == nil then roles[n] = r end end
	for n, c in pairs(a.db.chars) do
		if type(c) == "table" and (not chars[n] or (c.t or 0) > (chars[n].t or 0)) then chars[n] = c end
	end
	for n, e in pairs(a.db.lockouts) do
		if type(e) == "table" and (not lockouts[n] or (e.t or 0) > (lockouts[n].t or 0)) then lockouts[n] = e end
	end
end
-- your own characters: what the character itself last read is the truth (an account re-dates the lockouts of all its
-- characters at every login, also old copies of other accounts' characters)
for n, c in pairs(chars) do
	if type(c.locks) == "table" then lockouts[n] = {t = c.t, locks = c.locks, from = lockouts[n] and lockouts[n].from} end
end

-- [[ 6. each account's new data ]]
local labels = {}
for _, a in ipairs(accts) do labels[#labels + 1] = a.label end
local tombList = {} -- the notes every account keeps
for key, tomb in pairs(tombs) do tombList[#tombList + 1] = {key = key, id = tomb.id, d = tomb.d} end
table.sort(tombList, function(x, y) return x.key < y.key end)
local goneTeams = {} -- and the notes of the team names that are gone (an added name is on every list now)
for name, note in pairs(teamNotes) do if note.gone then goneTeams[name] = note end end
for ai, a in ipairs(accts) do
	local db = a.db
	local before = count(db.logs)
	local added, updated, removed, kept = 0, 0, 0, 0
	-- where each log is on this account
	local here = {} -- [key] = id
	for _, id in ipairs(sortedKeys(db.logs)) do
		local log = db.logs[id]
		if type(log) == "table" then
			local key = logKey(log, id)
			if not here[key] then here[key] = id end
		end
	end
	-- deleted ones go (never the running log)
	for _, id in ipairs(sortedKeys(db.logs)) do
		local log = db.logs[id]
		if type(log) == "table" and not running(log) then
			local key = logKey(log, id)
			if tombs[key] or idTomb(id) then db.logs[id] = nil removed = removed + 1 end
		end
	end
	-- every other log as it won
	local prints = {}
	for _, key in ipairs(order) do
		local w = winners[key] and winners[key].log
		if w and not runningOn[ai][key] then
			local id = here[key]
			if id and db.logs[id] then
				for _, c in ipairs(copies[key]) do
					if c.acct == ai and c.print ~= winners[key].print then updated = updated + 1 end
				end
			else
				id = w.id or key
				while db.logs[id] do id = id .. "s" end
				added = added + 1
			end
			local log = w
			if log.id ~= id then
				log = shallow(w)
				log.id = id
			end
			db.logs[id] = log
			prints[key] = winners[key].print -- (the id is not part of it)
		end
	end
	for key in pairs(runningOn[ai]) do kept = kept + 1 end
	-- the other lists
	db.teamNames = teamNames
	db.teamNotes = next(goneTeams) and goneTeams or nil
	local newChars, newLocks = 0, 0
	for n, c in pairs(chars) do if not db.chars[n] then newChars = newChars + 1 end db.chars[n] = c end
	for n, e in pairs(lockouts) do if not db.lockouts[n] then newLocks = newLocks + 1 end db.lockouts[n] = e end
	for n, c in pairs(classes) do if db.classes[n] == nil then db.classes[n] = c end end
	for n, r in pairs(roles) do if db.roles[n] == nil then db.roles[n] = r end end
	local dl = {}
	for _, t in ipairs(tombList) do
		local id = t.id
		while dl[id] do id = id .. "d" end
		dl[id] = t.d
	end
	db.deletedLogs = dl
	db.sync = {at = NOW, label = a.label, accounts = labels, logs = prints}
	say(a.label .. ": " .. (a.had and "" or "(no XNRT data yet) ") .. before .. " logs -> " .. count(db.logs) .. " (" .. added ..
		" new from other accounts, " .. updated .. " updated, " .. removed .. " removed as deleted" ..
		(kept > 0 and (", " .. kept .. " running log left as it is: it syncs after Stop log") or "") .. "); " ..
		#db.teamNames .. " team names, " .. count(db.chars) .. " characters (" .. newChars .. " new), " ..
		count(db.lockouts) .. " lockout entries (" .. newLocks .. " new)" .. (a.note and ("; " .. a.note) or ""))
	SYNC.dbs[ai] = db
end
if #tombList > 0 then say(#tombList .. " deleted log(s) noted: kept deleted on every account") end

-- [[ 7. writing ]] the form the game writes (numbers that are not whole: 17 digits, so they read back exactly)
local function key(k)
	if type(k) == "number" then return "[" .. string.format("%.17g", k) .. "]" end
	return "[" .. string.format("%q", k) .. "]"
end
local function value(v, indent, out)
	local t = type(v)
	if t == "table" then
		if next(v) == nil then out[#out + 1] = "{\n" .. indent .. "}" return end
		-- a list part (1, 2, 3 ...) as values only, as the game writes it; the other keys after it
		local n = 0
		while v[n + 1] ~= nil do n = n + 1 end
		local keys = {}
		for k in pairs(v) do
			if not (type(k) == "number" and k >= 1 and k <= n and k == math.floor(k)) then keys[#keys + 1] = k end
		end
		table.sort(keys, function(x, y)
			if type(x) ~= type(y) then return type(x) == "number" end
			return x < y
		end)
		out[#out + 1] = "{\n"
		for i = 1, n do
			out[#out + 1] = indent .. "\t"
			value(v[i], indent .. "\t", out)
			out[#out + 1] = ",\n"
		end
		for _, k in ipairs(keys) do
			out[#out + 1] = indent .. "\t" .. key(k) .. " = "
			value(v[k], indent .. "\t", out)
			out[#out + 1] = ",\n"
		end
		out[#out + 1] = indent .. "}"
	elseif t == "string" then out[#out + 1] = (string.format("%q", v):gsub("\\\n", "\\n"))
	elseif t == "number" then
		if v ~= v then out[#out + 1] = "0"
		elseif v == math.huge then out[#out + 1] = "1e309"
		elseif v == -math.huge then out[#out + 1] = "-1e309"
		elseif v == math.floor(v) and math.abs(v) < 1e15 then out[#out + 1] = string.format("%.0f", v)
		else out[#out + 1] = string.format("%.17g", v) end
	elseif t == "boolean" then out[#out + 1] = tostring(v)
	else out[#out + 1] = "nil" end
end
local logTexts = {} -- [log] = its text: the accounts share most logs, each is written out once
local function logValue(log)
	if not logTexts[log] then
		local out = {}
		value(log, "\t\t", out)
		logTexts[log] = table.concat(out)
	end
	return logTexts[log]
end
for i, db in ipairs(SYNC.dbs) do
	local out = {"\nXNRTDB = {\n"}
	for _, k in ipairs(sortedKeys(db)) do
		out[#out + 1] = "\t" .. key(k) .. " = "
		if k == "logs" then
			out[#out + 1] = "{\n"
			for _, id in ipairs(sortedKeys(db.logs)) do
				local log = db.logs[id]
				out[#out + 1] = "\t\t" .. key(id) .. " = "
				if type(log) == "table" then out[#out + 1] = logValue(log) else value(log, "\t\t", out) end
				out[#out + 1] = ",\n"
			end
			out[#out + 1] = "\t}"
		else
			value(db[k], "\t", out)
		end
		out[#out + 1] = ",\n"
	end
	out[#out + 1] = "}"
	out[#out + 1] = "\n"
	SYNC.out[i] = table.concat(out)
end

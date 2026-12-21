-- Raid logs, kept on this computer only. A log runs from "Start log" to "Stop log" - nothing starts or ends one by
-- itself. While it runs it records the bosses (every attempt, a fight report from the game's damage meter), the loot
-- of the log's quality and better, and who was in the raid for how long. "Assign log" attaches a team name to it.
-- Start log also turns the game's combat log on (for Warcraft Logs); it stays on until Stop log, also after leaving the
-- raid or logging out and in again.
--   log = {id, team, started, stopped, zone, by, bosses, reps, loot, att, kills, prep}   (see private notes / below)
local ADDON, X = ...

-- [[ logs ]]
function X.GetLog(id)
	return id and XNRTDB.logs[id] or nil
end
function X.ActiveLog()
	local log = X.GetLog(XNRTDB and XNRTDB.active)
	if log and not log.stopped then return log end
	return nil
end
-- every log, newest first; with `team` only that team's
function X.Logs(team)
	local out = {}
	for _, log in pairs(XNRTDB.logs) do
		if not team or log.team == team then out[#out + 1] = log end
	end
	table.sort(out, function(a, b)
		if (a.started or 0) ~= (b.started or 0) then return (a.started or 0) > (b.started or 0) end
		return a.id > b.id
	end)
	return out
end
function X.LogDuration(log)
	if not log or not log.started then return 0 end
	return (log.stopped or X.Now()) - log.started
end
-- "Hyjal Summit, Thu 12.12." - the name a log shows in lists
function X.LogTitle(log)
	if not log then return "?" end
	return (log.zone or "Raid") .. ", " .. date("%a %d.%m.", log.started or 0)
end

local function changed()
	X.Fire("XNRT_LOG")
end
X.LootChanged = changed

-- [[ attendance ]] who is in the group: on start, every minute and on every kill
local function snapshot(log, kill)
	log.att = log.att or {}
	local now = X.Now()
	for _, m in ipairs(X.Raid()) do
		local a = log.att[m.name]
		if not a then a = {c = m.class, j = now, m = 0, k = 0} log.att[m.name] = a end
		a.c = a.c or m.class
		a.l = now
		if kill and m.online then a.k = (a.k or 0) + 1 end
	end
end
local function minuteTick(log)
	for _, m in ipairs(X.Raid()) do
		local a = log.att[m.name]
		if not a then a = {c = m.class, j = X.Now(), m = 0, k = 0} log.att[m.name] = a end
		a.l = X.Now()
		if m.online then a.m = (a.m or 0) + 1 end
	end
end

-- [[ the game's combat log ]]
local function isLogging()
	if C_ChatInfo.IsLoggingCombat then return X.Try(C_ChatInfo.IsLoggingCombat) == true end
	return X.Try(LoggingCombat) == true
end
X.IsCombatLogging = isLogging
local function combatLogOn(log)
	if not X.S().combatLog or isLogging() then return end
	if X.S().advancedLog and C_CVar and C_CVar.SetCVar then X.Try(C_CVar.SetCVar, "advancedCombatLogging", "1") end
	X.Try(LoggingCombat, true)
	if isLogging() then
		log.combatLog = true
		X.Print("combat log on: the game writes it to Logs\\WoWCombatLog*.txt - upload that with the Warcraft Logs uploader")
	end
end
local function combatLogOff(log)
	if log.combatLog and isLogging() then
		X.Try(LoggingCombat, false)
		X.Print("combat log off")
	end
end
-- after logging in (or a /reload) with a log still running: the game has turned its combat log off
X.On("PLAYER_ENTERING_WORLD", function()
	X.After(3, function()
		local log = X.ActiveLog()
		if log and log.combatLog and not isLogging() then
			log.combatLog = nil
			combatLogOn(log)
		end
	end)
end)

local function zoneNow()
	local name, kind = GetInstanceInfo()
	name = X.Plain(name)
	return name, kind
end

-- [[ start / stop / assign ]]
function X.StartLog()
	if X.ActiveLog() then return X.ActiveLog() end
	local now = X.Now()
	local id = date("%Y%m%d-%H%M%S", now)
	while XNRTDB.logs[id] do id = id .. "x" end
	local zone, kind = zoneNow()
	local log = {id = id, started = now, by = X.Me(), zone = (kind == "raid" or kind == "party") and zone or nil,
		bosses = {}, reps = {}, loot = {}, att = {}, kills = 0}
	XNRTDB.logs[id] = log
	XNRTDB.active = id
	snapshot(log)
	combatLogOn(log)
	X.Print("log started" .. (log.zone and (": " .. log.zone) or ""))
	changed()
	return log
end
function X.StopLog()
	local log = X.ActiveLog()
	if not log then return false end
	snapshot(log)
	log.stopped = X.Now()
	XNRTDB.active = nil
	combatLogOff(log)
	X.Print("log stopped after " .. X.Clock(X.LogDuration(log)))
	changed()
	return true
end
-- attaches a team name to a log (the running one by default); nil takes it off
function X.AssignLog(team, log)
	log = log or X.ActiveLog()
	if not log then return false end
	if team then team = X.AddTeamName(team) end
	log.team = team
	if team then X.Print("log assigned to |cffffd100" .. team .. "|r") end
	changed()
	return true
end
-- a deleted log leaves a small note (XNRTDB.deletedLogs[id] = {t, started, by, wcl}): the account sync
-- (tools/sync-accounts.js) removes the same log on your other accounts with it instead of bringing it back
function X.DeleteLog(id)
	local gone = X.GetLog(id)
	if gone then
		XNRTDB.deletedLogs = XNRTDB.deletedLogs or {}
		XNRTDB.deletedLogs[id] = {t = X.Now(), started = gone.started, by = gone.by, wcl = gone.wcl}
	end
	if XNRTDB.active == id then
		local log = X.GetLog(id)
		if log then combatLogOff(log) end
		XNRTDB.active = nil
	end
	XNRTDB.logs[id] = nil
	changed()
end

-- the raid a log is in: the instance entered while it runs
local function noteZone()
	local log = X.ActiveLog()
	if not log then return end
	local zone, kind = zoneNow()
	if kind == "raid" and zone and zone ~= log.zone then
		log.zone = zone
		changed()
	end
end
X.On("ZONE_CHANGED_NEW_AREA", function() X.After(2, noteZone) end)
X.On("PLAYER_ENTERING_WORLD", function() X.After(3, noteZone) end)

local tick = 0
C_Timer.NewTicker(60, function()
	local log = X.ActiveLog()
	if not log or not IsInGroup() then return end
	minuteTick(log)
	tick = tick + 1
	if tick % 5 == 0 then changed() end
end)

-- [[ bosses ]]
local encounter = nil
local function bossEntry(log, id, name)
	for _, b in ipairs(log.bosses) do
		if (id and b.id == id) or b.name == name then return b end
	end
	local b = {name = name, id = id, pulls = 0, wipes = 0}
	log.bosses[#log.bosses + 1] = b
	return b
end
-- the boss killed last (within 30 minutes): loot after it counts for it, else "Trash"
function X.LootBoss(log, t)
	local last
	t = t or X.Now()
	for _, b in ipairs(log and log.bosses or {}) do if b.killed and b.killed <= t and (not last or b.killed > last.killed) then last = b end end
	if last and t - last.killed < 30 * 60 then return last.name end
	return "Trash"
end

X.On("ENCOUNTER_START", function(id, name)
	id, name = X.Plain(id), X.Plain(name)
	encounter = {id = id, name = name, start = X.Now()}
	local log = X.ActiveLog()
	if not log or not name then return end
	local b = bossEntry(log, id, name)
	b.pulls = (b.pulls or 0) + 1
	b.lastPull = X.Now()
	changed()
end)

local readReport -- below

X.On("ENCOUNTER_END", function(id, name, difficulty, size, success)
	id, name, success = X.Plain(id), X.Plain(name), X.Plain(success)
	local start = encounter and encounter.start or X.Now()
	encounter = nil
	local log = X.ActiveLog()
	if not log or not name then return end
	local killed = success == 1 or success == true
	local b = bossEntry(log, id, name)
	b.tries = b.tries or {}
	b.tries[#b.tries + 1] = {s = start, e = X.Now(), k = killed or nil}
	if killed then
		b.killed = X.Now()
		b.dur = X.Now() - start
		log.kills = (log.kills or 0) + 1
		snapshot(log, true)
		X.Print(name .. " killed")
	else
		b.wipes = (b.wipes or 0) + 1
	end
	changed()
	-- a fight report for every attempt, wipes too
	readReport(log, id, name, X.Now() - start, killed)
end)

-- [[ fight reports ]] from the game's damage meter, read once combat is over (its numbers are hidden in combat)
local METRICS = {{"d", "DamageDone"}, {"h", "HealingDone"}, {"i", "Interrupts"}, {"di", "Dispels"}, {"av", "AvoidableDamageTaken"},
	{"dt", "DamageTaken"}, {"x", "Deaths"}}
X.REPORT_METRICS = METRICS
local reportWaiting = nil
local function doReadReport()
	local r = reportWaiting
	if not r or InCombatLockdown() then return end
	reportWaiting = nil
	if not C_DamageMeter or not C_DamageMeter.IsDamageMeterAvailable or not X.Try(C_DamageMeter.IsDamageMeterAvailable) then
		X.Debug("no fight report: the damage meter is not available")
		return
	end
	local sessions = X.Try(C_DamageMeter.GetAvailableCombatSessions) or {}
	local pick
	for _, s in ipairs(sessions) do
		if not pick or (s.name == r.name and (pick.name ~= r.name or s.sessionID > pick.sessionID)) or (pick.name ~= r.name and s.sessionID > pick.sessionID) then pick = s end
	end
	if not pick then return end
	local raidNames = {}
	local firstCount = {}
	for _, m in ipairs(X.Raid()) do
		raidNames[X.Short(m.name)] = m.name
		raidNames[m.name] = m.name
		-- Forever: the meter may show only the first name; it counts if only one raid member has it
		local first = m.name:match("^(%S+) ")
		if first then firstCount[first] = (firstCount[first] or 0) + 1 raidNames["first:" .. first] = m.name end
	end
	for first, n in pairs(firstCount) do if n > 1 then raidNames["first:" .. first] = nil end end
	local players, dur = {}, pick.durationSeconds
	for _, metric in ipairs(METRICS) do
		local kind = Enum.DamageMeterType and Enum.DamageMeterType[metric[2]]
		local session = kind and X.Try(C_DamageMeter.GetCombatSessionFromID, pick.sessionID, kind)
		for _, src in ipairs(session and session.combatSources or {}) do
			local name = X.Plain(src.name)
			local full = name and (raidNames[name] or raidNames[X.Full(name)] or raidNames["first:" .. name])
			local amount = X.Plain(src.totalAmount)
			if full and amount then
				players[full] = players[full] or {c = src.classFilename}
				players[full][metric[1]] = math.floor(amount + 0.5)
				-- when in the fight they died (deaths only)
				local died = metric[1] == "x" and X.Plain(src.deathTimeSeconds)
				if died and died > 0 and amount > 0 then players[full].dt2 = math.floor(died + 0.5) end
			end
		end
		dur = dur or (session and X.Plain(session.durationSeconds))
	end
	if not next(players) then return end
	local log = r.log
	-- who died first
	local first, firstT
	for name, p in pairs(players) do
		if p.dt2 and (not firstT or p.dt2 < firstT) then first, firstT = name, p.dt2 end
	end
	log.reps = log.reps or {}
	log.reps[#log.reps + 1] = {boss = r.name, id = r.id, dur = dur or r.dur, t = X.Now(), kill = r.killed and true or false,
		first = first and {name = first, t = firstT} or nil, players = players}
	local n = #log.reps
	for _, b in ipairs(log.bosses or {}) do
		if b.name == r.name then b.reps = b.reps or {} b.reps[#b.reps + 1] = n end
	end
	changed()
end
readReport = function(log, id, name, dur, killed)
	reportWaiting = {log = log, id = id, name = name, dur = dur, killed = killed}
	if not InCombatLockdown() then X.After(2, doReadReport) end
end
X.On("PLAYER_REGEN_ENABLED", function() if reportWaiting then X.After(2, doReadReport) end end)

-- [[ loot ]] "Name receives loot: [Item]." - master loot, free for all and won rolls all end in this message
local MAX_COPIES = 10 -- "[Item]x25" of an epic is no real drop: at most this many entries from one line
local patterns
local function buildPatterns()
	patterns = {}
	local function add(fmt, self)
		if type(fmt) ~= "string" then return end
		local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
		patterns[#patterns + 1] = {p = "^" .. p, self = self, multi = fmt:find("%%d") ~= nil}
	end
	-- the ones with a count first
	add(LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d", true)
	add(LOOT_ITEM_MULTIPLE or "%s receives loot: %sx%d.", false)
	add(LOOT_ITEM_SELF or "You receive loot: %s", true)
	add(LOOT_ITEM or "%s receives loot: %s.", false)
end
function X.ParseLoot(text)
	if not patterns then buildPatterns() end
	for _, p in ipairs(patterns) do
		local a, b, c = text:match(p.p)
		if a then
			local who, link, count
			if p.self then who, link, count = X.Me(), a, b else who, link, count = X.Full(a), b, c end
			link = link:gsub("%.$", "")
			return who, link, tonumber(count) or 1
		end
	end
	return nil
end
-- item id, name and quality of an item link
function X.ItemFromLink(link)
	if type(link) ~= "string" then return nil end
	local id = tonumber(link:match("item:(%d+)"))
	local name = link:match("%[(.-)%]")
	local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
	local q
	for i, h in pairs(X.QUALITY_HEX) do if hex and h == hex:lower() then q = i end end
	if not q and id then q = X.Try(C_Item.GetItemQualityByID, id) end
	return id, name, q
end

-- adds a loot entry to a log: entry = {item, name, q, link, who, ...}; t and boss are filled in
function X.AddLoot(log, entry)
	if not log then return nil end
	log.loot = log.loot or {}
	entry.t = entry.t or X.Now()
	entry.boss = entry.boss or X.LootBoss(log, entry.t)
	log.loot[#log.loot + 1] = entry
	changed()
	return entry
end
function X.FindLoot(log, u)
	if not log or not u then return nil end
	for _, e in ipairs(log.loot or {}) do if e.u == u then return e end end
	return nil
end
-- who has the item now: the player it was assigned to, else who looted it; nil when it went to nobody (disenchant / bank)
function X.LootOwner(entry)
	if not entry or entry.nobody then return nil end
	return entry.winner or entry.who
end

X.On("CHAT_MSG_LOOT", function(text)
	if X.IsSecret(text) then return end
	local log = X.ActiveLog()
	if not log then return end
	local who, link, count = X.ParseLoot(text)
	if not who then return end
	local id, name, q = X.ItemFromLink(link)
	if not id or (q or 0) < (X.S().lootQuality or 4) then return end
	-- every loot line is a real item (each log is local since 0.3): two identical drops are two entries, and a line
	-- with a count ("[Item]x2") is that many entries, so each copy can be given out, assigned, traded or removed alone
	local now = X.Now()
	for _ = 1, math.max(1, math.min(count or 1, MAX_COPIES)) do
		-- (an item added by hand before it was looted has its entry already)
		if not X.LootLine(log, id, name, link, who) then
			X.AddLoot(log, {item = id, name = name, q = q, link = link, who = who, t = now})
		end
	end
end)

-- [[ history numbers ]] over the logs of a team (nil = every log)
-- attendance of a player: raids attended, raids, boss kills present for, kills, minutes present
function X.Attendance(team, name)
	local raids, attended, kills, present, minutes = 0, 0, 0, 0, 0
	for _, log in ipairs(X.Logs(team)) do
		raids = raids + 1
		kills = kills + (log.kills or 0)
		local a = log.att and log.att[name]
		if a then
			attended = attended + 1
			present = present + (a.k or 0)
			minutes = minutes + (a.m or 0)
		end
	end
	return attended, raids, present, kills, minutes
end
-- every item a player ended up with: {{log, entry}}, newest first
function X.LootOf(team, name)
	local out = {}
	for _, log in ipairs(X.Logs(team)) do
		for _, e in ipairs(log.loot or {}) do
			if X.LootOwner(e) == name and not e.test then out[#out + 1] = {log = log, entry = e} end
		end
	end
	return out
end
-- every player in the logs (attendance or loot)
function X.HistoryPlayers(team)
	local set = {}
	for _, log in ipairs(X.Logs(team)) do
		for name in pairs(log.att or {}) do set[name] = true end
		for _, e in ipairs(log.loot or {}) do if X.LootOwner(e) and not e.test then set[X.LootOwner(e)] = true end end
	end
	local out = X.Keys(set)
	table.sort(out)
	return out
end

-- [[ performance trends ]] a player's damage and healing per second in each kill's fight report, oldest first:
-- {{t, boss, dps, hps}}
function X.PlayerTrend(name, team)
	local out = {}
	for _, log in ipairs(X.Logs(team)) do
		for _, rep in ipairs(log.reps or {}) do
			local p = rep.players and rep.players[name]
			if p and rep.dur and rep.dur > 0 and rep.kill ~= false then
				out[#out + 1] = {t = rep.t or 0, boss = rep.boss, dps = (p.d or 0) / rep.dur, hps = (p.h or 0) / rep.dur}
			end
		end
	end
	table.sort(out, function(a, b) return a.t < b.t end)
	return out
end
-- who got better: the last three kills against the three before (damage + healing per second), best first
function X.MostImproved(team)
	local names = {}
	for _, log in ipairs(X.Logs(team)) do
		for _, rep in ipairs(log.reps or {}) do
			for n in pairs(rep.players or {}) do names[n] = true end
		end
	end
	local out = {}
	for n in pairs(names) do
		local trend = X.PlayerTrend(n, team)
		if #trend >= 6 then
			local function avg(from, to) local s = 0 for i = from, to do s = s + trend[i].dps + trend[i].hps end return s / (to - from + 1) end
			local before, after = avg(#trend - 5, #trend - 3), avg(#trend - 2, #trend)
			if before > 0 then out[#out + 1] = {name = n, change = (after - before) / before, now = after} end
		end
	end
	table.sort(out, function(a, b) return a.change > b.change end)
	return out
end

-- Raid logs, kept on this computer only. A log runs from "Start log" to "Stop log" - nothing starts or ends one by
-- itself. While it runs it records the bosses (every attempt, a fight report from the game's damage meter), the loot
-- of the log's quality and better, and who was in the raid for how long. "Assign log" attaches a team name to it.
-- Start log also turns the game's combat log on (for Warcraft Logs); it stays on until Stop log, also after leaving the
-- raid or logging out and in again.
--   log = {id, team, started, stopped, zone, by, bosses, reps, loot, att, kills, prep}   (see private notes / below)
--   while it runs also: raid = it has been in a raid group, wantCombat = keep the combat log on, combatLog = XNRT turned it
--   on, kept = when "Keep running" was answered, pull = the boss fight going on (it survives a /reload)
local ADDON, X = ...
local loadedAt = GetTime() -- the last login or /reload: the game saved everything then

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

local function zoneNow()
	local name, kind = GetInstanceInfo()
	return X.Plain(name), X.Plain(kind)
end

-- [[ what belongs to the raid ]] a log that was forgotten runs on for days: once it has been in a raid group, a dungeon
-- party or a battleground is no part of it any more
local function hasRaid(log)
	if log.raid then return true end
	local n = 0
	for _ in pairs(log.att or {}) do n = n + 1 end
	return n > 5
end
function X.InRaidOf(log)
	local _, kind = zoneNow()
	if kind == "pvp" or kind == "arena" then return false end
	return IsInRaid() or not hasRaid(log)
end

-- [[ attendance ]] who is in the group: on start, every minute and on every kill
local function present(log)
	if not X.InRaidOf(log) then return {} end
	if IsInRaid() then log.raid = true end
	log.att = log.att or {}
	local raid = X.Raid()
	for _, m in ipairs(raid) do
		local a = log.att[m.name]
		if not a then a = {c = m.class, j = X.Now(), m = 0, k = 0} log.att[m.name] = a end
		a.c = a.c or m.class
		a.l = X.Now()
	end
	return raid
end
local function snapshot(log, kill)
	for _, m in ipairs(present(log)) do
		local a = log.att[m.name]
		if kill and m.online then a.k = (a.k or 0) + 1 end
	end
end
local function minuteTick(log)
	for _, m in ipairs(present(log)) do
		local a = log.att[m.name]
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
	if not X.S().combatLog then return end
	log.wantCombat = true
	if isLogging() then return end
	if X.S().advancedLog and C_CVar and C_CVar.SetCVar then X.Try(C_CVar.SetCVar, "advancedCombatLogging", "1") end
	X.Try(LoggingCombat, true)
	if isLogging() then
		log.combatLog = true
		X.Print("combat log on: the game writes it to Logs\\WoWCombatLog*.txt - upload that with the Warcraft Logs uploader")
	end
end
-- a combat log that was on before Start log stays on
local function combatLogOff(log)
	if log.combatLog and isLogging() then
		X.Try(LoggingCombat, false)
		X.Print("combat log off")
	end
	log.combatLog, log.wantCombat = nil, nil
end
-- after logging in (or a /reload) with a log still running: the game has turned its combat log off
X.On("PLAYER_ENTERING_WORLD", function()
	X.After(3, function()
		local log = X.ActiveLog()
		if log and (log.wantCombat or log.combatLog) and not isLogging() then
			log.combatLog = nil
			combatLogOn(log)
		end
	end)
end)

-- [[ start / stop / assign ]]
local noReminderNow -- below, at the reminders
-- with `team` the log is put on that team at once
function X.StartLog(team)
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
	if team then X.AssignLog(team, log) end
	changed()
	return log
end
local function finish(log, t)
	log.stopped = t
	log.pull, log.kept = nil, nil
	XNRTDB.active = nil
	combatLogOff(log)
end
function X.StopLog()
	local log = X.ActiveLog()
	if not log then return false end
	local old = X.ForgottenLog() ~= nil -- (last week's log, stopped today: the raid to come may be reminded)
	snapshot(log)
	finish(log, X.Now())
	noReminderNow(not old and log.zone or nil)
	X.Print("log stopped after " .. X.Clock(X.LogDuration(log)) .. " (by mistake? Raid tab > Continue this log)")
	changed()
	return true
end

-- [[ stopped by mistake ]] the newest log recorded in the game, if it ended less than 12 hours ago, can go on
local CONTINUE_WITHIN = 12 * 3600
function X.ContinuableLog()
	if X.ActiveLog() then return nil end
	for _, log in ipairs(X.Logs()) do
		if not log.imported and not log.wcl then
			return X.Now() - (log.stopped or X.LastRaidActivity(log)) < CONTINUE_WITHIN and log or nil
		end
	end
	return nil
end
function X.ContinueLog()
	local log = X.ContinuableLog()
	if not log then return nil end
	log.stopped = nil
	XNRTDB.active = log.id
	snapshot(log)
	combatLogOn(log)
	X.Print("log continued: " .. X.LogTitle(log) .. (log.team and (", " .. log.team) or ""))
	changed()
	return log
end

-- [[ a forgotten log ]] still running hours after the raid: asked at login and when joining a group (UILog.lua shows the
-- question), never stopped by itself
local FORGOTTEN_AFTER = 4 * 3600
-- the last moment the raid did something: someone was in it, a boss was pulled or killed. An item counts when it was
-- looted within a minute of that (attendance is counted once a minute); a later one is not the raid's.
function X.LastRaidActivity(log)
	local t = log.started or 0
	local function see(x) if type(x) == "number" and x > t then t = x end end
	for _, a in pairs(log.att or {}) do see(a.l) end
	for _, b in ipairs(log.bosses or {}) do
		see(b.killed)
		see(b.lastPull)
		for _, tr in ipairs(type(b.tries) == "table" and b.tries or {}) do see(tr.e) end
	end
	local last = t
	for _, e in ipairs(log.loot or {}) do if type(e.t) == "number" and e.t <= last + 60 then see(e.t) end end
	return t
end
function X.ForgottenLog()
	local log = X.ActiveLog()
	if not log then return nil end
	local last = X.LastRaidActivity(log)
	if X.Now() - math.max(last, log.kept or 0) < FORGOTTEN_AFTER then return nil end
	return log, last
end
function X.KeepLog(log)
	log.kept = X.Now()
	changed()
end
-- stops a log at an earlier moment: what was logged after it is taken out. `att` = the attendance as it was when the
-- question came up (minutes counted since then cannot be told apart later)
function X.StopLogAt(log, t, att)
	if not log or X.ActiveLog() ~= log then return false end
	log.att = att or log.att or {}
	for name, a in pairs(log.att) do
		if (a.j or 0) > t then log.att[name] = nil
		elseif (a.l or 0) > t then a.l = t end
	end
	for i = #(log.loot or {}), 1, -1 do if (log.loot[i].t or 0) > t then table.remove(log.loot, i) end end
	for i = #(log.prep or {}), 1, -1 do if (log.prep[i].t or 0) > t then table.remove(log.prep, i) end end
	-- reports of later fights go; the bosses point at the others by number
	local reps, moved = {}, {}
	for i, rep in ipairs(log.reps or {}) do
		if (rep.t or 0) - (rep.dur or 0) <= t then reps[#reps + 1] = rep moved[i] = #reps end
	end
	log.reps = reps
	local bosses, kills = {}, 0
	for _, b in ipairs(log.bosses or {}) do
		local tries, cut = {}, 0
		for _, tr in ipairs(b.tries or {}) do if (tr.e or 0) <= t then tries[#tries + 1] = tr else cut = cut + 1 end end
		local list = {}
		for _, n in ipairs(b.reps or {}) do if moved[n] then list[#list + 1] = moved[n] end end
		b.reps = b.reps and list
		if cut > 0 or (b.lastPull or 0) > t then
			b.tries, b.pulls, b.wipes, b.killed, b.dur, b.lastPull = tries, #tries, 0, nil, nil, nil
			for _, tr in ipairs(tries) do
				b.lastPull = tr.s
				if tr.k then b.killed, b.dur = tr.e, tr.s and tr.s < tr.e and (tr.e - tr.s) or nil else b.wipes = b.wipes + 1 end
			end
		end
		for _, tr in ipairs(tries) do if tr.k then kills = kills + 1 end end
		if not b.tries and b.killed then kills = kills + 1 end
		if (b.pulls or 0) > 0 or #tries > 0 then bosses[#bosses + 1] = b end
	end
	log.bosses, log.kills = bosses, kills
	for _, a in pairs(log.att) do a.k = math.min(a.k or 0, kills) end
	finish(log, t)
	X.Print("log stopped at " .. date("%H:%M", t) .. ", after " .. X.Clock(X.LogDuration(log)))
	changed()
	return true
end
-- looked at right away (the next minute already counts for the new group), asked a moment later and not in combat
local function askIfForgotten(delay)
	local log, last = X.ForgottenLog()
	if not log then return end
	local att = X.Copy(log.att or {})
	local function ask()
		if X.ActiveLog() ~= log then return end
		if InCombatLockdown() then X.After(30, ask) return end
		X.Fire("XNRT_LOG_FORGOTTEN", log, last, att)
	end
	X.After(delay, ask)
end
local wasInGroup
X.On("PLAYER_ENTERING_WORLD", function(login, reload)
	if login or reload then
		wasInGroup = IsInGroup()
		askIfForgotten(6)
	end
end)
X.On("GROUP_ROSTER_UPDATE", function()
	local now = IsInGroup()
	if now and wasInGroup == false then askIfForgotten(2) end
	wasInGroup = now
end)

-- [[ short reminders in chat ]]
-- the game writes saved data only at a /reload or logout: a crash would lose the running log
local savedHint = -math.huge
local function remindReload(after)
	if not X.ActiveLog() or GetTime() - math.max(loadedAt, savedHint) < after then return end
	savedHint = GetTime()
	X.Print("a good moment to type |cffffd100/reload|r: it saves the raid log (a game crash would lose what came since the last one)")
end
X.On("XNRT_BREAK", function() if X.breakEnds then remindReload(10 * 60) end end)

-- no log runs and the raid begins: said once per raid visit and character (XNRTDB.logReminder = {who, zone, t}), not
-- after Stop log in the same visit
local VISIT = 12 * 3600
noReminderNow = function(logZone)
	local zone, kind = zoneNow()
	zone = kind == "raid" and zone or logZone
	if zone then XNRTDB.logReminder = {who = X.Me(), zone = zone, t = X.Now()} end
end
local function remindStart()
	if not X.S().remindLog or X.ActiveLog() or not IsInRaid() then return end
	local zone, kind = zoneNow()
	if kind ~= "raid" or not zone then return end
	local r = XNRTDB.logReminder
	if r and r.who == X.Me() and r.zone == zone and X.Now() - (r.t or 0) < VISIT then return end
	noReminderNow()
	X.Print("no raid log is running - press |cffffd100Start log|r in the XNRT window (Team or Raid tab)")
end
X.On("PLAYER_REGEN_DISABLED", remindStart)
X.On("ENCOUNTER_START", remindStart)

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
		if log then
			combatLogOff(log)
			noReminderNow(log.zone)
		end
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
	if kind == "raid" and zone and zone ~= log.zone and X.InRaidOf(log) then
		log.zone = zone
		changed()
	end
end
X.On("ZONE_CHANGED_NEW_AREA", function() X.After(2, noteZone) end)
X.On("PLAYER_ENTERING_WORLD", function() X.After(3, noteZone) end)

local tick = 0
C_Timer.NewTicker(60, function()
	local log = X.ActiveLog()
	if not log or not IsInGroup() or not X.InRaidOf(log) then return end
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

-- the newest session of the damage meter: its number and how long it is so far (nil = the game does not tell, 0 = none)
local function newestSession()
	local id, dur = nil, nil
	local list = C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions and X.Try(C_DamageMeter.GetAvailableCombatSessions)
	if type(list) ~= "table" then return nil end
	for _, s in ipairs(list) do
		local n = X.Plain(s.sessionID)
		if not n then return nil end
		if not id or n > id then id, dur = n, X.Plain(s.durationSeconds) end
	end
	return id or 0, dur
end
local waiting = {} -- fights whose report is not read yet, oldest first
-- one fight going on, also across a /reload
local function samePull(p, id, name)
	return type(p) == "table" and ((id and p.id == id) or p.name == name) and X.Now() - (p.t or 0) < 30 * 60
end

X.On("ENCOUNTER_START", function(id, name)
	id, name = X.Plain(id), X.Plain(name)
	local log = X.ActiveLog()
	-- right after a /reload the game may announce the fight going on once more: still the same pull
	if not encounter and log and GetTime() - loadedAt < 15 and samePull(log.pull, id, name) then
		encounter = log.pull
		return
	end
	local newest, dur = newestSession()
	encounter = {id = id, name = name, t = X.Now(), meter = newest, meterDur = dur}
	for _, r in ipairs(waiting) do r.upto = r.upto or newest end
	if not log or not name or not X.InRaidOf(log) then return end
	log.pull = encounter
	local b = bossEntry(log, id, name)
	b.pulls = (b.pulls or 0) + 1
	b.lastPull = X.Now()
	changed()
end)

local readReport -- below

X.On("ENCOUNTER_END", function(id, name, difficulty, size, success)
	id, name, success = X.Plain(id), X.Plain(name), X.Plain(success)
	local log = X.ActiveLog()
	local pull = encounter or (log and log.pull)
	encounter = nil
	if log then log.pull = nil end
	if not log or not name or not X.InRaidOf(log) then return end
	if not samePull(pull, id, name) then pull = nil end -- (its start was not seen, for example after a disconnect)
	local now = X.Now()
	local killed = success == 1 or success == true
	local b = bossEntry(log, id, name)
	b.tries = b.tries or {}
	b.tries[#b.tries + 1] = {s = pull and pull.t or now, e = now, k = killed or nil}
	b.pulls = math.max(b.pulls or 0, #b.tries)
	if killed then
		b.killed = now
		b.dur = pull and (now - pull.t) or nil
		log.kills = (log.kills or 0) + 1
		snapshot(log, true)
		X.Print(name .. " killed")
		X.After(5, function() remindReload(3600) end)
	else
		b.wipes = (b.wipes or 0) + 1
	end
	changed()
	-- a fight report for every attempt, wipes too
	readReport({log = log, boss = b, id = id, name = name, t = now, dur = pull and (now - pull.t) or nil, killed = killed,
		meter = pull and pull.meter, meterDur = pull and pull.meterDur, tries = 0})
end)

-- [[ fight reports ]] from the game's damage meter, read once combat is over (its numbers are hidden in combat)
local METRICS = {{"d", "DamageDone"}, {"h", "HealingDone"}, {"i", "Interrupts"}, {"di", "Dispels"}, {"av", "AvoidableDamageTaken"},
	{"dt", "DamageTaken"}, {"x", "Deaths"}}
X.REPORT_METRICS = METRICS
local READ_TRIES = 5
local usedSessions = {} -- [session number] = true: already in a report
X.On("DAMAGE_METER_RESET", function()
	usedSessions = {}
	if encounter then encounter.meter, encounter.meterDur = 0, nil end
	waiting = {} -- (the numbers of the fights before are gone)
end)

-- the meter's session of a fight: one that began after the pull (or was still growing at it) and is in no report yet.
-- With `last` (no more waiting) one with another name will do, the first after the pull that is about as long; never when
-- the pull was not seen.
local function sessionOf(r, last)
	local list, newest = {}, 0
	for _, s in ipairs(X.Try(C_DamageMeter.GetAvailableCombatSessions) or {}) do
		local id = X.Plain(s.sessionID)
		if id then
			list[#list + 1] = {id = id, name = X.Plain(s.name), dur = X.Plain(s.durationSeconds)}
			newest = math.max(newest, id)
		end
	end
	local from = r.meter
	if from and newest < from then -- the meter was reset, its numbers start over
		r.meter, r.meterDur, r.upto, from, usedSessions = 0, nil, nil, 0, {}
	end
	local named, first
	for _, s in ipairs(list) do
		-- the newest one at the pull can be the fight itself, a moment old: it has grown since then
		local own = from and s.id == from
		if own and r.meterDur then own = s.dur and s.dur > r.meterDur + 1 elseif own then own = s.name == r.name end
		if not usedSessions[s.id] and (not from or s.id > from or own) and not (r.upto and s.id > r.upto) then
			-- the newest; with another pull since then the oldest
			if s.name == r.name and (not named or (s.id > named.id) == (r.upto == nil)) then named = s end
			local alike = not s.dur or not r.dur or math.abs(s.dur - r.dur) <= math.max(15, r.dur / 4)
			if from and alike and (not first or s.id < first.id) then first = s end
		end
	end
	return named or (last and first) or nil
end
-- the same fight twice (after a /reload the numbers used before are not known): the same boss, everybody's same damage
local function alreadyReported(log, rep)
	for _, old in ipairs(log.reps or {}) do
		if old.boss == rep.boss and type(old.players) == "table" then
			local same, some = true, false
			for name, p in pairs(rep.players) do
				local o = old.players[name]
				if not o or o.d ~= p.d or o.h ~= p.h or o.dt ~= p.dt then same = false break end
				some = some or (p.d or 0) > 0
			end
			if same and some then return true end
		end
	end
	return false
end
-- reads one fight's report; true = done with it (also when there is nothing to read)
local function readOne(r)
	r.tries = r.tries + 1
	local last = r.tries >= READ_TRIES
	local pick = sessionOf(r, last)
	if not pick then
		if last then X.Debug("no fight report for " .. r.name .. ": the damage meter has none") end
		return last
	end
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
	local players, dur = {}, pick.dur
	local deaths = {}
	for _, metric in ipairs(METRICS) do
		local kind = Enum.DamageMeterType and Enum.DamageMeterType[metric[2]]
		local session = kind and X.Try(C_DamageMeter.GetCombatSessionFromID, pick.id, kind)
		for _, src in ipairs(session and session.combatSources or {}) do
			local name = X.Plain(src.name)
			local full = name and (raidNames[name] or raidNames[X.Full(name)] or raidNames["first:" .. name])
			local amount = X.Plain(src.totalAmount)
			if full and metric[1] == "x" then
				-- one row per death; its amount is always 0
				players[full] = players[full] or {c = src.classFilename}
				players[full].x = (players[full].x or 0) + 1
				deaths[#deaths + 1] = {name = full, t = X.Plain(src.deathTimeSeconds)}
			elseif full and amount then
				players[full] = players[full] or {c = src.classFilename}
				players[full][metric[1]] = math.floor(amount + 0.5)
			end
		end
		dur = dur or (session and X.Plain(session.durationSeconds))
	end
	if not next(players) then return last end
	dur = dur or r.dur
	-- who died first: only when every death has a time within the fight (what the game's number means is not known for sure)
	local first
	for _, d in ipairs(deaths) do
		if type(d.t) ~= "number" or d.t <= 0 or d.t > math.max(dur or 0, r.dur or 0) + 1 then first = nil break end
		if not first or d.t < first.t then first = d end
	end
	if first then
		for _, d in ipairs(deaths) do
			local p, t = players[d.name], math.floor(d.t + 0.5)
			p.dt2 = math.min(p.dt2 or t, t)
		end
	end
	local log = r.log
	local rep = {boss = r.name, id = r.id, dur = dur, t = r.t, kill = r.killed and true or false,
		first = first and {name = first.name, t = math.floor(first.t + 0.5)} or nil, players = players}
	usedSessions[pick.id] = true
	if alreadyReported(log, rep) then return last end
	log.reps = log.reps or {}
	log.reps[#log.reps + 1] = rep
	r.boss.reps = r.boss.reps or {}
	r.boss.reps[#r.boss.reps + 1] = #log.reps
	if r.killed and r.boss.killed == r.t and not r.boss.dur then r.boss.dur = dur and math.floor(dur + 0.5) end
	changed()
	return true
end
local readTimer = false
local function readSoon(seconds)
	if readTimer or #waiting == 0 then return end
	readTimer = true
	X.After(seconds, function()
		readTimer = false
		if InCombatLockdown() then return end -- (goes on when combat ends)
		if not C_DamageMeter or not C_DamageMeter.IsDamageMeterAvailable or not X.Try(C_DamageMeter.IsDamageMeterAvailable) then
			X.Debug("no fight report: the damage meter is not available")
			waiting = {}
			return
		end
		local later = {}
		for _, r in ipairs(waiting) do if not readOne(r) then later[#later + 1] = r end end
		waiting = later
		readSoon(3)
	end)
end
readReport = function(r)
	waiting[#waiting + 1] = r
	if not InCombatLockdown() then readSoon(2) end
end
X.On("PLAYER_REGEN_ENABLED", function() readSoon(2) end)

-- how often a player died in a fight report. Reports saved before 0.3.8 have 0 for the players who died (the game gives no
-- number); a report from Warcraft Logs has the real one
function X.DeathsIn(log, rep, name)
	local p = rep and rep.players and rep.players[name]
	if not p or not p.x then return 0 end
	return (p.x == 0 and not (log and log.wcl)) and 1 or p.x
end
-- every attempt at a boss, oldest first: {{s, e, k, rep}} - rep is missing when the damage meter had none. A report
-- belongs to the last attempt that was over when it was made.
function X.Attempts(log, boss)
	local out, rest = {}, {}
	for _, tr in ipairs(type(boss.tries) == "table" and boss.tries or {}) do out[#out + 1] = {s = tr.s, e = tr.e, k = tr.k} end
	for _, n in ipairs(boss.reps or {}) do
		local rep = log.reps and log.reps[n]
		if type(rep) == "table" then
			local at
			for _, a in ipairs(out) do
				if not a.rep and (a.e or 0) <= (rep.t or 0) and (a.k == true) == (rep.kill ~= false) then at = a end
			end
			if at then at.rep = rep else rest[#rest + 1] = {e = rep.t, k = rep.kill ~= false or nil, rep = rep} end
		end
	end
	for _, a in ipairs(rest) do out[#out + 1] = a end
	table.sort(out, function(a, b) return (a.e or 0) < (b.e or 0) end)
	return out
end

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
	local q = tonumber(link:match("|cnIQ(%d)")) -- the quality by number, as Forever writes it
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
-- the same as text: an item can also end up with nobody (disenchanted, guild bank)
X.NOBODY_TEXT = "Nobody (disenchant / bank)"
function X.LootOwnerText(entry)
	if entry and entry.nobody then return X.NOBODY_TEXT end
	return X.Short(X.LootOwner(entry))
end

X.On("CHAT_MSG_LOOT", function(text)
	if X.IsSecret(text) then return end
	local log = X.ActiveLog()
	if not log or not X.InRaidOf(log) then return end -- (a dungeon days later is no part of a forgotten raid log)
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

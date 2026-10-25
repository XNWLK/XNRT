-- The raid log. One XNRT user records - the raid leader (a team leader), or with none in the raid the first officer
-- by name - and everyone else receives the log. Document "log:<id>":
--   {id, raid, raidKey, size, started, firstPull, lastKill, ended, cleared, total, recorder,
--    bosses = {{name, id, pulls, wipes, killed, dur, reps = {report keys}}},
--    loot = {{t, item, name, q, who, boss, how}}, att = {[name] = {c, j, l, k, s}}, snaps, kills, bench = {names}}
-- att: c class, j joined, l last seen, k boss kills present for, s 5-minute checks present for.
-- Fight reports ("rep:<id>:<n>") are read from the game's damage meter after each kill.
local ADDON, X = ...

local current = nil       -- {team, key}
local encounter = nil     -- {id, name, start}
local lastLeftInstance = nil

-- [[ who records ]]
local function presentWithAddon(team)
	local out = {}
	for _, name in ipairs(X.GroupNames()) do
		if name == X.Me() or (X.peers[name] and GetTime() - X.peers[name].t < 900) then out[#out + 1] = name end
	end
	return out
end
function X.Recorder(team)
	team = team or X.Team()
	if not team or not IsInGroup() then return nil end
	local best, bestScore
	for _, name in ipairs(presentWithAddon(team)) do
		local role = X.Role(team, name)
		local score = (role == "leader" and 200) or (role == "officer" and 100) or 0
		if score > 0 then
			if UnitIsGroupLeader(X.Short(name)) then score = score + 50 end
			if not bestScore or score > bestScore or (score == bestScore and name < best) then best, bestScore = name, score end
		end
	end
	return best
end
function X.IsRecorder(team)
	return X.Recorder(team) == X.Me()
end

-- [[ logs ]]
function X.Logs(team)
	team = team or X.Team()
	local out = {}
	for _, key in ipairs(X.DocKeys(team, "log:")) do
		local log = X.Doc(team, key)
		if type(log) == "table" then out[#out + 1] = {key = key, log = log} end
	end
	table.sort(out, function(a, b) return (a.log.started or 0) > (b.log.started or 0) end)
	return out
end
-- the log of the raid going on (or nil)
function X.CurrentLogKey(team)
	team = team or X.Team()
	if not team then return nil end
	for _, e in ipairs(X.Logs(team)) do
		if not e.log.ended then return e.key end
	end
	return nil
end
function X.CurrentLog(team)
	team = team or X.Team()
	local key = X.CurrentLogKey(team)
	return key and X.Doc(team, key), key
end

local function editLog(fn)
	if not current then return end
	X.EditDoc(current.team, current.key, fn)
end

local function snapshot(log, kill)
	log.att = log.att or {}
	local now = X.Now()
	for _, m in ipairs(X.Raid()) do
		local a = log.att[m.name]
		if not a then a = {c = m.class, j = now, k = 0, s = 0} log.att[m.name] = a end
		a.l = now
		if m.online then
			if kill then a.k = (a.k or 0) + 1 else a.s = (a.s or 0) + 1 end
		end
	end
	if kill then log.kills = (log.kills or 0) + 1 else log.snaps = (log.snaps or 0) + 1 end
end

local function startLog(team, raidName, size)
	local raid = X.RaidForInstance(raidName)
	local now = X.Now()
	local id = date("%Y%m%d-%H%M", now) .. "-" .. X.KeyOf(raidName)
	local key = "log:" .. id
	if team.docs[key] then key = key .. "-" .. (now % 1000) id = key:sub(5) end
	current = {team = team, key = key}
	X.EditDoc(team, key, function(log)
		log.id = id
		log.raid = raidName
		log.raidKey = X.KeyOf(raidName)
		log.size = size
		log.started = now
		log.recorder = X.Me()
		log.bosses = {}
		log.loot = {}
		log.bench = {}
		log.total = raid and #raid.bosses or nil
		snapshot(log)
	end)
	-- the list of every log, so raiders can ask for older ones
	X.EditDoc(team, "logindex", function(d)
		d.list = d.list or {}
		table.insert(d.list, 1, {key = key, raid = raidName, started = now})
	end)
	X.Print("raid log started: " .. raidName)
	X.Fire("XNRT_LOG")
end

function X.EndRaid(reason)
	local team = X.Team()
	local key = X.CurrentLogKey(team)
	if not key or not X.CanEdit(team, key) then return false end
	X.EditDoc(team, key, function(log)
		log.ended = X.Now()
		snapshot(log)
	end)
	if current and current.key == key then current = nil end
	X.Print("raid log ended" .. (reason and (" (" .. reason .. ")") or ""))
	X.Fire("XNRT_LOG")
	return true
end

-- called when the zone changes or the recorder changes
local function checkInstance()
	local team = X.Team()
	if not team or not IsInRaid() then return end
	local name, kind, _, _, maxPlayers = GetInstanceInfo()
	if kind ~= "raid" then
		if current then lastLeftInstance = lastLeftInstance or GetTime() end
		return
	end
	lastLeftInstance = nil
	if not X.IsRecorder(team) then current = nil return end
	-- resume an unfinished log of this raid, end one of another raid
	local log, key = X.CurrentLog(team)
	if log then
		if log.raid == name and X.Now() - (log.lastKill or log.firstPull or log.started or 0) < 6 * 3600 then
			current = {team = team, key = key}
			if log.recorder ~= X.Me() then X.EditDoc(team, key, function(l) l.recorder = X.Me() end) end
			return
		end
		current = {team = team, key = key}
		editLog(function(l) l.ended = l.lastKill or X.Now() end)
		current = nil
	end
	-- a log of this raid from the last 12 hours (cleared or ended by hand): no new one by itself
	for _, e in ipairs(X.Logs(team)) do
		if e.log.raid == name and X.Now() - (e.log.started or 0) < 12 * 3600 then return end
	end
	startLog(team, name, maxPlayers)
end
X.On("PLAYER_ENTERING_WORLD", function() X.After(3, checkInstance) end)
X.On("ZONE_CHANGED_NEW_AREA", function() X.After(2, checkInstance) end)
X.On("RAID_INSTANCE_WELCOME", function() X.After(2, checkInstance) end)
X.On("GROUP_ROSTER_UPDATE", function() X.Debounce("logcheck", 3, checkInstance) end)
X.On("XNRT_PEERS", function() X.Debounce("logcheck", 3, checkInstance) end)
X.On("XNRT_DOC", function(teamId, key) if key == "team" then X.Debounce("logcheck", 3, checkInstance) end end)

-- start a log by hand (outside a raid instance too)
function X.StartLogHere()
	local team = X.Team()
	if not team or not X.IsLead(team) then X.Print("only leaders and officers can start a log") return false end
	if X.CurrentLogKey(team) then X.EndRaid("a new log was started") end
	local name, _, _, _, maxPlayers = GetInstanceInfo()
	startLog(team, name or "Raid", maxPlayers or GetNumGroupMembers())
	local key = X.CurrentLogKey(team)
	if key then X.EditDoc(team, key, function(l) l.manual = true end) end
	X.UpdateCombatLog()
	return true
end

-- [[ first pull ]] the first time anyone in the raid is in combat inside the instance
local function anyoneInCombat()
	if UnitAffectingCombat("player") then return true end
	for i = 1, GetNumGroupMembers() do
		if X.Plain(UnitAffectingCombat("raid" .. i)) then return true end
	end
	return false
end
local function notePull()
	if not current then return end
	local log = X.Doc(current.team, current.key)
	if log and not log.firstPull then
		editLog(function(l) l.firstPull = X.Now() end)
		X.Fire("XNRT_LOG")
	end
end
X.On("PLAYER_REGEN_DISABLED", notePull)

-- every second: first pull; every 5 minutes: attendance; leaving the instance for 30 minutes ends the log
local tick = 0
C_Timer.NewTicker(1, function()
	if not current then return end
	tick = tick + 1
	local log = X.Doc(current.team, current.key)
	if not log then current = nil return end
	-- after a clear, loot handed out later is still logged for 30 minutes
	if log.ended then
		if X.Now() - log.ended > 1800 then current = nil end
		return
	end
	if not log.firstPull and anyoneInCombat() then notePull() end
	if tick % 300 == 0 and not encounter then editLog(function(l) snapshot(l) end) end
	if lastLeftInstance and GetTime() - lastLeftInstance > 1800 then X.EndRaid("left the raid for 30 minutes") end
	if not IsInRaid() then X.EndRaid("left the raid group") end
end)

-- [[ bosses ]]
local function bossEntry(log, id, name)
	for _, b in ipairs(log.bosses) do
		if (id and b.id == id) or b.name == name then return b end
	end
	local b = {name = name, id = id, pulls = 0, wipes = 0}
	log.bosses[#log.bosses + 1] = b
	return b
end

X.On("ENCOUNTER_START", function(id, name, difficulty, size)
	id, name = X.Plain(id), X.Plain(name)
	encounter = {id = id, name = name, start = X.Now()}
	if not current then checkInstance() end
	if not current then return end
	editLog(function(log)
		local b = bossEntry(log, id, name)
		b.pulls = (b.pulls or 0) + 1
		b.lastPull = X.Now()
		if not log.firstPull then log.firstPull = X.Now() end
	end)
end)

local readReport -- below

X.On("ENCOUNTER_END", function(id, name, difficulty, size, success)
	id, name, success = X.Plain(id), X.Plain(name), X.Plain(success)
	local start = encounter and encounter.start or X.Now()
	encounter = nil
	if not current then return end
	local killed = success == 1 or success == true
	local raidKey, bossKey
	editLog(function(log)
		local b = bossEntry(log, id, name)
		-- every attempt with its start and end (the timeline shows them)
		b.tries = b.tries or {}
		b.tries[#b.tries + 1] = {s = start, e = X.Now(), k = killed or nil}
		if killed then
			b.killed = X.Now()
			b.dur = X.Now() - start
			log.lastKill = X.Now()
			snapshot(log, true)
			local n = 0
			for _, x in ipairs(log.bosses) do if x.killed then n = n + 1 end end
			if log.total and n >= log.total then
				log.cleared = true
				log.ended = X.Now()
			end
		else
			b.wipes = (b.wipes or 0) + 1
		end
		raidKey, bossKey = log.raidKey, X.KeyOf(name)
	end)
	X.Fire("XNRT_LOG")
	if killed then
		local log = X.Doc(current.team, current.key)
		X.Print(name .. " killed" .. (log and log.cleared and (" - raid cleared in " .. X.Clock((log.lastKill or 0) - (log.firstPull or log.started))) or ""))
		X.Fire("XNRT_BOSS_KILLED", raidKey, bossKey)
	end
	-- a fight report for every attempt, wipes too
	readReport(current.team, current.key, id, name, X.Now() - start, killed)
end)

-- [[ loot ]] "Name receives loot: [Item]." - master loot, free for all and won rolls all end in this message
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
local function itemFromLink(link)
	local id = tonumber(link:match("item:(%d+)"))
	local name = link:match("%[(.-)%]")
	local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
	local q
	for i, h in pairs(X.QUALITY_HEX) do if hex and h == hex:lower() then q = i end end
	if not q and id then q = X.Try(C_Item.GetItemQualityByID, id) end
	return id, name, q
end
local LOOT_METHOD = {[0] = "free for all", [1] = "round robin", [2] = "master loot", [3] = "group loot", [4] = "need before greed", [5] = "personal"}
-- the recorder adds a loot entry; the same item for the same player within a minute is one entry (it can come from the
-- chat line and from that player's own report)
local function recordLoot(who, id, name, q, count)
	if not current then return end
	local method = X.Try(C_PartyInfo.GetLootMethod)
	local now = X.Now()
	local log = X.Doc(current.team, current.key)
	for _, e in ipairs(log and log.loot or {}) do
		if e.who == who and e.item == id and math.abs(now - (e.t or 0)) < 60 then return end
	end
	editLog(function(l)
		local boss = "Trash"
		local last
		for _, b in ipairs(l.bosses) do if b.killed and (not last or b.killed > last.killed) then last = b end end
		if last and now - last.killed < 30 * 60 then boss = last.name end
		l.loot[#l.loot + 1] = {t = now, item = id, name = name, q = q, who = who, boss = boss, how = LOOT_METHOD[method or -1], n = count > 1 and count or nil}
	end)
	X.Fire("XNRT_LOG")
end
X.On("CHAT_MSG_LOOT", function(text)
	if X.IsSecret(text) then return end
	local who, link, count = X.ParseLoot(text)
	if not who then return end
	local id, name, q = itemFromLink(link)
	if not id or (q or 0) < (X.S().lootQuality or 4) then return end
	if current then
		recordLoot(who, id, name, q, count)
	elseif who == X.Me() and IsInRaid() and select(2, GetInstanceInfo()) == "raid" then
		-- my own loot: tell the recorder too, in case it was too far away to see the line
		X.Send({k = "LT", item = id, name = name, q = q, n = count}, nil, 2)
	end
end)
X.commHandlers.LT = function(msg, sender)
	if not current or not X.InMyGroup(sender) or type(msg.item) ~= "number" then return end
	if (tonumber(msg.q) or 0) < (X.S().lootQuality or 4) then return end
	recordLoot(sender, msg.item, type(msg.name) == "string" and msg.name or nil, tonumber(msg.q), tonumber(msg.n) or 1)
end

-- leaders and officers fix loot entries: a new owner, another boss, "disenchanted", or remove it
function X.EditLoot(team, key, index, fields)
	return X.EditDoc(team, key, function(log)
		local e = log.loot and log.loot[index]
		if not e then return false end
		if fields.remove then table.remove(log.loot, index) return end
		for k, v in pairs(fields) do e[k] = v end
	end)
end
function X.AddLoot(team, key, entry)
	return X.EditDoc(team, key, function(log)
		log.loot = log.loot or {}
		entry.t = entry.t or X.Now()
		log.loot[#log.loot + 1] = entry
	end)
end
function X.SetBench(team, key, names)
	return X.EditDoc(team, key, function(log) log.bench = names end)
end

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
	local team = r.team
	local log = X.Doc(team, r.logKey)
	if not log then return end
	local repKey = "rep:" .. r.logKey:sub(5) .. ":" .. ((#X.DocKeys(team, "rep:" .. r.logKey:sub(5) .. ":")) + 1)
	-- who died first
	local first, firstT
	for name, p in pairs(players) do
		if p.dt2 and (not firstT or p.dt2 < firstT) then first, firstT = name, p.dt2 end
	end
	X.EditDoc(team, repKey, function(d)
		d.boss = r.name
		d.id = r.id
		d.dur = dur or r.dur
		d.t = X.Now()
		d.kill = r.killed and true or false
		d.first = first and {name = first, t = firstT} or nil
		d.players = players
	end, true) -- reports are not pushed; raiders ask for them when they open one
	X.EditDoc(team, r.logKey, function(l)
		for _, b in ipairs(l.bosses or {}) do
			if b.name == r.name then b.reps = b.reps or {} b.reps[#b.reps + 1] = repKey end
		end
	end)
	X.Fire("XNRT_LOG")
end
readReport = function(team, logKey, id, name, dur, killed)
	reportWaiting = {team = team, logKey = logKey, id = id, name = name, dur = dur, killed = killed}
	if not InCombatLockdown() then X.After(2, doReadReport) end
end
X.On("PLAYER_REGEN_ENABLED", function() if reportWaiting then X.After(2, doReadReport) end end)

-- [[ the game's combat log, for Warcraft Logs ]] while a raid log runs (inside the raid, or one started by hand with
-- "Start a log here"), leaders and officers write the game's combat log (/combatlog) to Logs\WoWCombatLog*.txt, with
-- Advanced Combat Logging on (Warcraft Logs needs it). It is turned off again when the raid is over - only if XNRT
-- turned it on.
local loggingByUs = false
local function isLogging()
	if C_ChatInfo.IsLoggingCombat then return X.Try(C_ChatInfo.IsLoggingCombat) == true end
	return X.Try(LoggingCombat) == true
end
function X.UpdateCombatLog()
	local team = X.Team()
	local log = team and X.CurrentLog(team)
	local _, kind = GetInstanceInfo()
	local want = X.S().combatLog and log ~= nil and team ~= nil and X.IsLead(team) and IsInGroup() and (kind == "raid" or log.manual == true)
	local on = isLogging()
	if want and not on then
		if X.S().advancedLog and C_CVar and C_CVar.SetCVar then X.Try(C_CVar.SetCVar, "advancedCombatLogging", "1") end
		X.Try(LoggingCombat, true)
		loggingByUs = true
		X.Print("combat log on: the game writes it to Logs\\WoWCombatLog*.txt - upload that with the Warcraft Logs uploader")
	elseif not want and on and loggingByUs then
		X.Try(LoggingCombat, false)
		loggingByUs = false
		X.Print("combat log off")
	end
end
X.On("XNRT_LOG", function() X.Debounce("combatlog", 1, X.UpdateCombatLog) end)
X.On("ZONE_CHANGED_NEW_AREA", function() X.Debounce("combatlog", 4, X.UpdateCombatLog) end)
X.On("PLAYER_ENTERING_WORLD", function() X.Debounce("combatlog", 6, X.UpdateCombatLog) end)
X.On("GROUP_ROSTER_UPDATE", function() X.Debounce("combatlog", 5, X.UpdateCombatLog) end)

-- the list of all logs ("logindex") is changed by whoever records; two raids at the same time (a split raid) each add
-- their own entry, and the newer list would drop the other one. Leaders and officers add every log they have that is
-- missing from it, so the list always ends up with all of them.
local function healIndex()
	local team = X.Team()
	if not team or not X.IsLead(team) or (IsInGroup() and not X.IsRecorder(team)) then return end
	local idx = X.Doc(team, "logindex")
	local listed = {}
	for _, e in ipairs(idx and idx.list or {}) do listed[e.key] = true end
	local missing = {}
	for _, e in ipairs(X.Logs(team)) do
		if not listed[e.key] then missing[#missing + 1] = {key = e.key, raid = e.log.raid, started = e.log.started} end
	end
	if #missing == 0 then return end
	X.EditDoc(team, "logindex", function(d)
		d.list = d.list or {}
		for _, m in ipairs(missing) do d.list[#d.list + 1] = m end
		table.sort(d.list, function(a, b) return (a.started or 0) > (b.started or 0) end)
	end)
end
X.On("XNRT_DOC", function(_, key)
	if key == "logindex" or key:sub(1, 4) == "log:" then X.Debounce("healindex", 6, healIndex) end
end)

-- [[ history numbers ]]
-- attendance of a player (and their alts) over the team's last `n` logs: raids attended, raids, boss kills present, kills
function X.Attendance(team, main, n)
	team = team or X.Team()
	local names = {[main] = true}
	for _, alt in ipairs(X.AltsOf(main, team)) do names[alt] = true end
	local raids, attended, kills, present = 0, 0, 0, 0
	for i, e in ipairs(X.Logs(team)) do
		if n and i > n then break end
		local log = e.log
		raids = raids + 1
		kills = kills + (log.kills or 0)
		local here, k = false, 0
		for name in pairs(names) do
			local a = log.att and log.att[name]
			if a then here = true k = math.max(k, a.k or 0) end
			if X.Contains(log.bench, name) then here = true k = math.max(k, log.kills or 0) end
		end
		if here then attended = attended + 1 end
		present = present + k
	end
	return attended, raids, present, kills
end
-- every loot entry of a player (and alts): {{log, entry}}
function X.LootOf(team, main)
	team = team or X.Team()
	local names = {[main] = true}
	for _, alt in ipairs(X.AltsOf(main, team)) do names[alt] = true end
	local out = {}
	for _, e in ipairs(X.Logs(team)) do
		for _, l in ipairs(e.log.loot or {}) do
			if names[l.who] then out[#out + 1] = {log = e.log, entry = l} end
		end
	end
	return out
end
-- every player in the team's logs, by main
function X.HistoryPlayers(team)
	team = team or X.Team()
	local set = {}
	for _, e in ipairs(X.Logs(team)) do
		for name in pairs(e.log.att or {}) do set[X.MainOf(name, team)] = true end
	end
	return X.Keys(set)
end

-- [[ performance trends ]] (shown to raid leaders only) a player's damage and healing per second in each kill's fight
-- report, oldest first: {{t, boss, dps, hps}}
function X.PlayerTrend(team, name)
	team = team or X.Team()
	local out = {}
	for _, key in ipairs(X.DocKeys(team, "rep:")) do
		local rep = X.Doc(team, key)
		local p = rep and rep.players and rep.players[name]
		if p and rep.dur and rep.dur > 0 and rep.kill ~= false then
			out[#out + 1] = {t = rep.t or 0, boss = rep.boss, dps = (p.d or 0) / rep.dur, hps = (p.h or 0) / rep.dur}
		end
	end
	table.sort(out, function(a, b) return a.t < b.t end)
	return out
end
-- who got better: the last three kills against the three before (damage + healing per second), best first
function X.MostImproved(team)
	team = team or X.Team()
	local names = {}
	for _, key in ipairs(X.DocKeys(team, "rep:")) do
		local rep = X.Doc(team, key)
		for n in pairs(rep and rep.players or {}) do names[n] = true end
	end
	local out = {}
	for n in pairs(names) do
		local trend = X.PlayerTrend(team, n)
		if #trend >= 6 then
			local function avg(from, to) local s = 0 for i = from, to do s = s + trend[i].dps + trend[i].hps end return s / (to - from + 1) end
			local before, after = avg(#trend - 5, #trend - 3), avg(#trend - 2, #trend)
			if before > 0 then out[#out + 1] = {name = n, change = (after - before) / before, now = after} end
		end
	end
	table.sort(out, function(a, b) return a.change > b.change end)
	return out
end

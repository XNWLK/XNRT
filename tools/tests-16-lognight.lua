-- XNRT test scenes, part 16: the raid log over a real evening. A log nobody stopped, one stopped by mistake, a /reload in
-- the middle of a boss fight, the chat reminders, fight reports (deaths, one report per attempt), team names across the
-- account sync, two logs of one raid, and the text for Discord.
local A = T.X
local function n(t) local c = 0 for _ in pairs(t or {}) do c = c + 1 end return c end
local function said(p, text, from)
	local c = 0
	for i = from or 1, #p.chat do if tostring(p.chat[i]):find(text, 1, true) then c = c + 1 end end
	return c
end
local function open(p, tab)
	local X = A(p)
	if not (p.env.XNRTFrame and p.env.XNRTFrame:IsShown()) then p.env.SlashCmdList.XNRT("") end
	X.UI.Select(tab)
	W.advance(1)
end
local function screen(p) return W.screen(p, p.env.XNRTFrame) end
local function shows(p, text) return screen(p):find(text, 1, true) ~= nil end
-- the question window ("Your log from ... is still running"): its text (nil = not there) and its buttons
local function question(p)
	for _, f in ipairs(p.frames) do
		if f.ok and f.no and f:IsVisible() then return W.screen(p, f), f end
	end
end
-- the kind of place somebody is in ("party", "pvp", "raid", "none")
local function place(p, name, kind)
	p.env.GetInstanceInfo = function() return name, kind, 1, "", 5, 0, false, 1, 5 end
end
-- the damage meter's session of the next fight: rows {name, class, damage}, deaths {name, class, seconds or nil}
local function meter(id, boss, dur, rows, deaths)
	W.meter = W.meter or {sessions = {}}
	local s = {id = id, name = boss, dur = dur, [0] = {}, [9] = {}}
	for _, r in ipairs(rows) do s[0][#s[0] + 1] = r end
	for _, d in ipairs(deaths or {}) do s[9][#s[9] + 1] = {d[1], d[2], 0, 0, d[3]} end
	W.meter.sessions[#W.meter.sessions + 1] = s
	return s
end
local function trio()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray"})
	W.advance(5)
	return ps, ps[1], A(ps[1])
end
local BOSS, NAME = 3337, "Bandit Lord"

-- [[ a log nobody stopped ]] a raid, the group ends, Stop log is forgotten. Returns the player and when the raid ended.
local function forgotten()
	local ps, xn, X = trio()
	local log = X.StartLog()
	X.AssignLog("Xn raid")
	T.enter(ps, T.HYJAL)
	W.advance(600)
	T.boss(ps, BOSS, NAME, false, 60)
	W.advance(60)
	T.boss(ps, BOSS, NAME, true, 100)
	W.advance(5)
	T.loot("Bob Ray", 30000)
	W.advance(600)
	local over = X.Now()
	T.leave(ps)
	W.group = nil
	W.fireAll("GROUP_ROSTER_UPDATE")
	W.advance(60)
	return ps, xn, X, log, over
end

T.scene("log night: a forgotten log is asked about at login, and Stop takes out what is not the raid's", function()
	local ps, xn, X, log, over = forgotten()
	W.advance(3600)
	xn = W.reload(xn)
	W.advance(15)
	T.check("no question an hour later", question(xn), nil)
	W.advance(19 * 3600)
	xn = W.reload(xn)
	X = A(xn)
	W.advance(10)
	local text, f = question(xn)
	T.ok("asked at login the next day", text ~= nil)
	T.ok("it says which log", text and text:find("Your log from", 1, true) and text:find("still running", 1, true) and text:find("Hyjal Summit", 1, true) ~= nil, text)
	log = X.ActiveLog()
	local last = X.LastRaidActivity(log)
	T.ok("the last activity is the end of the raid", last <= over + 60 and last > over - 120, last - over)
	T.ok("the time is on the button", f and tostring(f.ok:GetText() or f.ok.label and f.ok.label.text or text):find(os.date("%H:%M", last), 1, true) ~= nil)
	T.ok("the log still runs until I answer", X.ActiveLog() ~= nil)
	-- meanwhile a dungeon: a group of others
	log.loot[#log.loot + 1] = {item = 30002, name = "Ashen Greatsword", q = 4, who = "Xn Xn", t = X.Now()}
	f.ok:Click()
	W.advance(1)
	log = X.Logs()[1]
	T.check("no log running", X.ActiveLog(), nil)
	T.check("stopped at the last activity", log.stopped, last)
	T.check("the raid's item stays, the later one is gone", #log.loot, 1)
	T.check("the boss stays", log.bosses[1].killed ~= nil, true)
	T.check("pulls", log.bosses[1].pulls, 2)
	T.check("kills", log.kills, 1)
	T.check("the combat log is off", X.IsCombatLogging(), false)
end)

T.scene("log night: Keep running is remembered; the question also comes when joining a group", function()
	local ps, xn, X = forgotten()
	W.advance(5 * 3600)
	T.check("nothing by itself", question(xn), nil)
	W.makeGroup({"Xn Xn", "Ann Lee"}, false)
	W.advance(5)
	local text, f = question(xn)
	T.ok("asked when joining a group", text ~= nil)
	if f then f.no:Click() end
	W.advance(1)
	T.ok("Keep running: it runs on", X.ActiveLog() ~= nil)
	xn = W.reload(xn)
	W.advance(15)
	T.check("not asked again right away", question(xn), nil)
end)

T.scene("log night: once a log was in a raid, a dungeon group and a battleground do not count", function()
	local ps, xn, X, log = forgotten()
	local xnMinutes, loot = log.att["Xn Xn"].m, #log.loot
	W.makeGroup({"Xn Xn", "Ann Lee"}, false)
	W.advance(1800)
	T.check("no minutes in a party", log.att["Xn Xn"].m, xnMinutes)
	W.fire(xn, "ENCOUNTER_START", 99, "Dungeon Boss", 1, 5)
	W.advance(30)
	W.fire(xn, "ENCOUNTER_END", 99, "Dungeon Boss", 1, 5, 1)
	T.check("no dungeon boss", #log.bosses, 1)
	T.check("no dungeon kill", log.kills, 1)
	-- a battleground group is a raid group
	place(xn, "Warsong Gulch", "pvp")
	W.makeGroup({"Xn Xn", "Bob Ray"})
	W.advance(1800)
	T.check("no minutes in a battleground", log.att["Xn Xn"].m, xnMinutes)
	T.check("InRaidOf says so for the loot lines", X.InRaidOf(log), false)
	-- loot of a later dungeon group: not in the raid's log
	W.makeGroup({"Xn Xn", "Ann Lee"}, false)
	place(xn, "Some Dungeon", "party")
	T.loot("Ann Lee", 30000)
	W.advance(2)
	T.check("no dungeon loot", #log.loot, loot)
	-- a log that never saw a raid counts its party as before
	local ps2 = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup({"Xn Xn", "Ann Lee"}, false)
	W.advance(2)
	local small = A(ps2[1]).StartLog()
	W.advance(600)
	T.ok("a dungeon's own log counts", (small.att["Ann Lee"].m or 0) >= 9)
end)

T.scene("log night: stopping at an earlier time cuts later fights, reports and players", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	T.enter(ps, T.HYJAL)
	W.advance(300)
	meter(1, NAME, 60, {{"Xn Xn", "WARLOCK", 1000}})
	T.boss(ps, BOSS, NAME, false, 60)
	W.advance(120)
	local cut = X.Now()
	W.advance(600)
	meter(2, NAME, 60, {{"Xn Xn", "WARLOCK", 2000}})
	T.boss(ps, BOSS, NAME, true, 60)
	W.advance(60)
	meter(3, "Other Boss", 60, {{"Xn Xn", "WARLOCK", 3000}})
	T.boss(ps, 3338, "Other Boss", true, 60)
	W.advance(60)
	log.att["Late Guy"] = {c = "ROGUE", j = cut + 500, l = cut + 900, m = 5, k = 1}
	T.check("three reports before", #log.reps, 3)
	X.StopLogAt(log, cut)
	T.check("one report left", #log.reps, 1)
	T.check("one boss left", #log.bosses, 1)
	local b = log.bosses[1]
	T.check("its pulls", b.pulls, 1)
	T.check("its wipes", b.wipes, 1)
	T.check("not killed any more", b.killed, nil)
	T.check("its report", b.reps[1], 1)
	T.check("no kills", log.kills, 0)
	T.check("nobody has more kills than the log", log.att["Ann Lee"].k, 0)
	T.check("who came later is gone", log.att["Late Guy"], nil)
	T.check("stopped then", log.stopped, cut)
end)

-- [[ Start / Stop / Continue ]]
T.scene("log night: Continue this log after a Stop by mistake; Start log takes the picked team", function()
	local ps, xn, X = trio()
	X.AddTeamName("PUG")
	X.AddTeamName("Xn raid")
	open(xn, "team")
	W.click(xn, "Xn raid")
	W.advance(1)
	W.click(xn, "Start log")
	W.advance(1)
	local log = X.ActiveLog()
	T.check("the picked team at once", log and log.team, "Xn raid")
	W.advance(300)
	open(xn, "raid")
	T.ok("Start log greyed out on the Raid tab", W.findButton(xn, "Start log").disabled)
	W.click(xn, "Stop log")
	W.advance(1)
	T.check("Stop log on the Raid tab", X.ActiveLog(), nil)
	T.check("the combat log is off", X.IsCombatLogging(), false)
	T.ok("the chat says how to undo it", said(xn, "Continue this log") == 1)
	W.advance(120)
	W.click(xn, "Continue this log")
	W.advance(1)
	T.check("the same log runs", X.ActiveLog() and X.ActiveLog().id, log.id)
	T.check("no stop time", log.stopped, nil)
	T.check("the same team", log.team, "Xn raid")
	T.check("the combat log is on again", X.IsCombatLogging(), true)
	T.check("one log only", #X.Logs(), 1)
	-- only the newest, and only for a while
	X.StopLog()
	W.advance(13 * 3600)
	T.check("not the day after", X.ContinuableLog(), nil)
	open(xn, "raid")
	T.ok("no button then", not W.findButton(xn, "Continue this log") or not W.findButton(xn, "Continue this log"):IsVisible())
	W.click(xn, "Start log")
	W.advance(1)
	T.ok("Start log on the Raid tab", X.ActiveLog() ~= nil and X.ActiveLog().id ~= log.id)
end)

T.scene("log night: a combat log that was on before Start log comes back after a relog and stays on", function()
	local ps, xn, X = trio()
	xn.env.LoggingCombat(true)
	X.StartLog()
	W.advance(60)
	X.StopLog()
	T.check("Stop log leaves it on", X.IsCombatLogging(), true)
	X.StartLog()
	W.advance(60)
	xn = W.reload(xn) -- (the game turns its combat log off)
	X = A(xn)
	W.advance(10)
	T.check("on again after the relog", X.IsCombatLogging(), true)
	X.StopLog()
	T.check("XNRT turned it on this time: off", X.IsCombatLogging(), false)
end)

-- [[ chat reminders ]]
local RELOAD = "it saves the raid log"
T.scene("log night: a reminder to /reload at a break and after a kill, never twice", function()
	local ps, xn, X = trio()
	X.StartLog()
	T.enter(ps, T.HYJAL)
	W.advance(20 * 60)
	T.boss(ps, BOSS, NAME, true, 60)
	W.advance(10)
	T.check("a kill after 20 minutes: nothing", said(xn, RELOAD), 0)
	X.Break(5)
	W.advance(3)
	T.check("at the break: one line", said(xn, RELOAD), 1)
	W.advance(30 * 60)
	T.boss(ps, BOSS, NAME, true, 60)
	W.advance(10)
	T.check("half an hour later: nothing", said(xn, RELOAD), 1)
	W.advance(35 * 60)
	T.boss(ps, BOSS, NAME, false, 60)
	W.advance(10)
	T.check("not after a wipe", said(xn, RELOAD), 1)
	T.boss(ps, BOSS, NAME, true, 60)
	W.advance(10)
	T.check("a kill more than an hour after the last: one line", said(xn, RELOAD), 2)
	X.StopLog()
	W.advance(2 * 3600)
	X.Break(5)
	W.advance(3)
	T.check("no log, no line", said(xn, RELOAD), 2)
end)

local NOLOG = "no raid log is running"
T.scene("log night: no log at the first pull is said once per raid visit", function()
	local ps, xn, X = trio()
	T.check("on by default", X.S().remindLog, true)
	T.combat(ps, true) T.combat(ps, false)
	T.check("quiet in the open world", said(xn, NOLOG), 0)
	T.enter(ps, T.HYJAL)
	W.advance(60)
	T.check("quiet when walking in", said(xn, NOLOG), 0)
	T.combat(ps, true)
	T.check("said at the first trash fight", said(xn, NOLOG), 1)
	T.check("nothing started by itself", X.ActiveLog(), nil)
	T.combat(ps, false)
	T.boss(ps, BOSS, NAME, false, 60)
	T.boss(ps, BOSS, NAME, false, 60)
	T.check("not again after a wipe", said(xn, NOLOG), 1)
	T.leave(ps)
	W.advance(300)
	T.enter(ps, T.HYJAL)
	T.combat(ps, true) T.combat(ps, false)
	T.check("not again after a trip outside", said(xn, NOLOG), 1)
	xn = W.reload(xn)
	X = A(xn)
	ps[1] = xn
	W.advance(5)
	T.enter(ps, T.HYJAL)
	T.combat(ps, true) T.combat(ps, false)
	T.check("not again after a /reload", said(xn, NOLOG), 0)
	T.enter(ps, {name = "Other Raid", size = 20, id = 535, map = 330})
	T.boss(ps, BOSS, NAME, false, 60)
	T.check("again in another raid", said(xn, NOLOG), 1)
	W.advance(20 * 3600)
	T.boss(ps, BOSS, NAME, false, 60)
	T.check("again on another day", said(xn, NOLOG), 2)
end)

T.scene("log night: the no-log reminder stays quiet with a log, after Stop log, in dungeons and battlegrounds, and when off", function()
	local ps, xn, X = trio()
	T.enter(ps, T.HYJAL)
	X.StartLog()
	T.boss(ps, BOSS, NAME, true, 60)
	T.check("quiet while a log runs", said(xn, NOLOG), 0)
	X.StopLog()
	T.combat(ps, true) T.combat(ps, false)
	T.check("quiet after Stop log in the same visit", said(xn, NOLOG), 0)
	T.leave(ps)
	W.advance(20 * 3600)
	X.StartLog().zone = "Hyjal Summit"
	W.group = nil
	W.advance(6 * 3600)
	X.StopLog()
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray"})
	T.enter(ps, T.HYJAL)
	T.combat(ps, true) T.combat(ps, false)
	T.check("a forgotten log stopped at home does not silence the raid after it", said(xn, NOLOG), 1)
	ps, xn, X = trio()
	place(xn, "Warsong Gulch", "pvp")
	T.combat(ps, true) T.combat(ps, false)
	T.check("quiet in a battleground", said(xn, NOLOG), 0)
	place(xn, "Deadmines", "party")
	W.makeGroup({"Xn Xn", "Ann Lee"}, false)
	W.advance(1)
	T.boss(ps, BOSS, NAME, true, 60)
	T.check("quiet in a dungeon", said(xn, NOLOG), 0)
	place(xn, "Hyjal Summit", "raid")
	T.combat(ps, true) T.combat(ps, false)
	T.check("quiet without a raid group", said(xn, NOLOG), 0)
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray"})
	W.advance(1)
	X.S().remindLog = false
	T.combat(ps, true) T.combat(ps, false)
	T.check("quiet when turned off", said(xn, NOLOG), 0)
	X.S().remindLog = true
	T.combat(ps, true) T.combat(ps, false)
	T.check("(and it speaks when on)", said(xn, NOLOG), 1)
end)

-- [[ a /reload during a boss fight ]]
T.scene("log night: the kill time is right after a /reload during the fight", function()
	for _, again in ipairs({false, true}) do
		local ps, xn, X = trio()
		X.StartLog()
		W.fire(xn, "ENCOUNTER_START", BOSS, NAME, 9, 20)
		W.advance(100)
		xn = W.reload(xn)
		X = A(xn)
		W.advance(2)
		if again then W.fire(xn, "ENCOUNTER_START", BOSS, NAME, 9, 20) end
		W.advance(78)
		W.fire(xn, "ENCOUNTER_END", BOSS, NAME, 9, 20, 1)
		W.advance(5)
		local b = X.ActiveLog().bosses[1]
		local how = again and " (the game announces the fight again)" or ""
		T.check("one pull" .. how, b.pulls, 1)
		T.check("the whole fight" .. how, b.dur, 180)
		T.check("the attempt's start" .. how, b.tries[1].e - b.tries[1].s, 180)
	end
	-- the start was never seen: no kill time, not 0:00
	local ps, xn, X = trio()
	X.StartLog()
	W.fire(xn, "ENCOUNTER_END", BOSS, NAME, 9, 20, 1)
	W.advance(5)
	local b = X.ActiveLog().bosses[1]
	T.check("start not seen: no time", b.dur, nil)
	T.check("start not seen: still one pull", b.pulls, 1)
	T.ok("the export copes", X.ExportLog(X.ActiveLog()):find(NAME, 1, true) ~= nil)
	open(xn, "raid")
	T.ok("the Raid tab copes", shows(xn, NAME))
end)

-- [[ fight reports ]]
local function three(d) return {{"Xn Xn", "WARLOCK", d}, {"Ann Lee", "PRIEST", d / 10}, {"Bob Ray", "MAGE", d / 2}} end
T.scene("log night: everybody who died is in the report, though the game's amount is 0", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	meter(1, NAME, 100, three(50000), {{"Bob Ray", "MAGE", 42}, {"Ann Lee", "PRIEST", 61}, {"Bob Ray", "MAGE", 90}})
	T.boss(ps, BOSS, NAME, false, 100)
	W.advance(10)
	local rep = log.reps[1]
	T.check("Bob died twice", rep.players["Bob Ray"].x, 2)
	T.check("Ann once", rep.players["Ann Lee"].x, 1)
	T.check("Xn did not", rep.players["Xn Xn"].x, nil)
	T.check("Bob first", rep.first and rep.first.name, "Bob Ray")
	T.check("at", rep.first and rep.first.t, 42)
	-- a time that cannot be one: who died, without a time
	for i, bad in ipairs({0, 5000}) do
		meter(1 + i, NAME, 100, three(60000 + i), {{"Bob Ray", "MAGE", bad}, {"Ann Lee", "PRIEST", 61}})
		T.boss(ps, BOSS, NAME, false, 100)
		W.advance(10)
		rep = log.reps[1 + i]
		T.check("time " .. bad .. ": Bob's death counts", rep.players["Bob Ray"].x, 1)
		T.check("time " .. bad .. ": nobody is called first", rep.first, nil)
	end
	open(xn, "raid")
	W.click(xn, NAME)
	W.advance(0.2)
	W.click(xn, "Wipe 2")
	W.advance(0.2)
	T.ok("the report says who died", screen(xn):find("Died:|r [^\n]*Ann Lee[^\n]*Bob Ray") ~= nil, screen(xn))
	T.ok("not that nobody did", not shows(xn, "Nobody died"))
	T.ok("no Avoidable tab when nobody took any", not W.findButton(xn, "Avoidable") or not W.findButton(xn, "Avoidable"):IsVisible())
end)

T.scene("log night: reports saved earlier (0 deaths for the dead) show the deaths, unchanged in the saved data", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	local t = X.Now()
	W.advance(300)
	local function old(extra)
		local players = {["Xn Xn"] = {c = "WARLOCK", d = 5000}, ["Bob Ray"] = {c = "MAGE", d = 100, x = 0, av = extra}}
		return {boss = NAME, id = BOSS, dur = 60, t = t + 63, kill = false, players = players}
	end
	log.reps = {old()}
	log.bosses = {{name = NAME, id = BOSS, pulls = 1, wipes = 1, reps = {1}, tries = {{s = t, e = t + 60}}}}
	T.check("one death", X.DeathsIn(log, log.reps[1], "Bob Ray"), 1)
	T.check("none for who has no entry", X.DeathsIn(log, log.reps[1], "Xn Xn"), 0)
	T.check("a Warcraft Logs 0 is 0", X.DeathsIn({wcl = "abc"}, log.reps[1], "Bob Ray"), 0)
	open(xn, "raid")
	W.click(xn, NAME)
	W.advance(0.2)
	T.ok("one attempt with a report opens at once", screen(xn):find("Died:|r [^\n]*Bob Ray") ~= nil, screen(xn))
	W.click(xn, "Deaths")
	W.advance(0.2)
	T.ok("and in the Deaths list", not shows(xn, "Nothing for this in the fight."))
	T.check("the saved data is as it was", log.reps[1].players["Bob Ray"].x, 0)
end)

T.scene("log night: one report per attempt, never the last one again", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	meter(5, NAME, 60, three(50000))
	T.boss(ps, BOSS, NAME, false, 60)
	W.advance(60)
	T.check("the first attempt has its report", #log.reps, 1)
	-- the meter keeps showing the old session
	for _ = 1, 3 do
		T.boss(ps, BOSS, NAME, false, 70)
		W.advance(60)
	end
	T.check("no copy for the attempts without one", #log.reps, 1)
	T.check("but all four attempts are there", #log.bosses[1].tries, 4)
	-- the session comes late
	T.boss(ps, BOSS, NAME, false, 70)
	W.advance(4)
	T.check("not there yet", #log.reps, 1)
	meter(6, NAME, 70, three(60000))
	W.advance(10)
	T.check("found a few seconds later", #log.reps, 2)
	T.check("the right one", log.reps[2].players["Xn Xn"].d, 60000)
	W.advance(60)
	meter(7, NAME, 80, three(70000))
	T.boss(ps, BOSS, NAME, true, 80)
	W.advance(30)
	T.check("and the kill", log.reps[3] and log.reps[3].kill, true)
	local list = X.Attempts(log, log.bosses[1])
	T.check("six attempts", #list, 6)
	T.check("first with a report", list[1].rep, log.reps[1])
	T.check("second without", list[2].rep, nil)
	T.check("fifth with the second report", list[5].rep, log.reps[2])
	T.check("the kill last", list[6].k and list[6].rep, log.reps[3])
	open(xn, "raid")
	W.click(xn, NAME)
	W.advance(0.2)
	T.ok("the menu lists an attempt without a report", W.findButton(xn, "no fight report") ~= nil)
	T.ok("and counts every wipe", W.findButton(xn, "Wipe 5") ~= nil)
end)

T.scene("log night: reports with a session of trash before, a meter reset, and a /reload during the fight", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	-- the session of the trash before must not become the boss's
	meter(3, "Some Trash", 20, three(900))
	T.combat(ps, true) W.advance(20) T.combat(ps, false)
	W.advance(5)
	xn.env.C_DamageMeter.GetAvailableCombatSessions() -- (the stand-in: seen now, so it is not the coming fight's)
	T.boss(ps, BOSS, NAME, false, 60)
	W.advance(40)
	T.check("trash is no report", #(log.reps or {}), 0)
	-- the meter is reset: its numbers start over
	W.meter = {sessions = {}}
	W.fireAll("DAMAGE_METER_RESET")
	meter(1, NAME, 60, three(1000))
	T.boss(ps, BOSS, NAME, false, 60)
	W.advance(40)
	T.check("a report after a reset", #(log.reps or {}), 1)
	-- reset during the fight, without the game saying so
	W.fire(xn, "ENCOUNTER_START", BOSS, NAME, 9, 20)
	W.advance(60)
	W.meter = {sessions = {}}
	meter(0, NAME, 60, three(1100))
	W.fire(xn, "ENCOUNTER_END", BOSS, NAME, 9, 20, 0)
	W.advance(40)
	T.check("a report when the numbers began again meanwhile", #log.reps, 2)
	-- a /reload during the fight: the session before the pull is known from the log
	W.meter = nil
	meter(8, NAME, 60, three(1200))
	T.boss(ps, BOSS, NAME, false, 60)
	W.advance(40)
	T.check("(a report for the fight before)", #log.reps, 3)
	W.fire(xn, "ENCOUNTER_START", BOSS, NAME, 9, 20)
	W.advance(30)
	xn = W.reload(xn)
	X = A(xn)
	W.advance(30)
	W.fire(xn, "ENCOUNTER_END", BOSS, NAME, 9, 20, 0)
	W.advance(4)
	T.check("the old session is not taken again", #X.ActiveLog().reps, 3)
	meter(9, NAME, 60, three(1300))
	W.advance(30)
	T.check("the new one is", #X.ActiveLog().reps, 4)
	T.check("its numbers", X.ActiveLog().reps[4].players["Xn Xn"].d, 1300)
end)

-- [[ team names and the account sync ]]
local function syncFile()
	for _, f in ipairs({"tools/sync-accounts.lua", "sync-accounts.lua", "../tools/sync-accounts.lua", "C:/Claude/XNRT/tools/sync-accounts.lua"}) do
		local chunk = loadfile(f)
		if chunk then return chunk end
	end
end
local function sync(ps)
	ACCTS = {}
	for i, p in ipairs(ps) do ACCTS[i] = {label = "ACC" .. i, db = p.env.XNRTDB} end
	NOW = A(ps[1]).Now()
	assert(syncFile(), "tools/sync-accounts.lua not found")()
	for i, p in ipairs(ps) do
		local env = {}
		assert(load(SYNC.out[i], "=x", "t", env))()
		p.env.XNRTDB = env.XNRTDB
	end
end
local function teams(p) return table.concat(A(p).TeamNames(), ", ") end
T.scene("log night: removed and renamed team names stay gone after an account sync", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Tyrant Devilsaur:WARLOCK"})
	local X, Y = A(ps[1]), A(ps[2])
	X.StartLog()
	X.AssignLog("Xn raid")
	W.advance(600)
	X.StopLog()
	X.AddTeamName("Tpyo")
	sync(ps)
	T.check("both know both", teams(ps[2]), teams(ps[1]))
	W.advance(60)
	X.RemoveTeamName("Tpyo")
	X.RenameTeam("Xn raid", "Xn Thursday")
	W.advance(60)
	sync(ps)
	T.check("gone here", teams(ps[1]), "Xn Thursday")
	T.check("gone there", teams(ps[2]), "Xn Thursday")
	T.check("their copy of the log is renamed too", Y.Logs()[1].team, "Xn Thursday")
	sync(ps)
	T.check("and after another sync", teams(ps[1]) .. "/" .. teams(ps[2]), "Xn Thursday/Xn Thursday")
	-- added again later: it is back
	W.advance(60)
	Y.AddTeamName("Tpyo")
	W.advance(60)
	sync(ps)
	T.ok("added again: back on both", X.Contains(X.TeamNames(), "Tpyo") and X.Contains(Y.TeamNames(), "Tpyo"), teams(ps[1]))
end)

-- [[ two logs of one raid ]]
T.scene("log night: importing a log of a raid I logged too is pointed out, a split raid's is not", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	local X, Y, Z = A(ps[1]), A(ps[2]), A(ps[3])
	W.makeGroup({"Xn Xn", "Ann Lee"})
	W.advance(5)
	X.StartLog()
	W.advance(7)
	Y.StartLog()
	Z.StartLog()
	T.enter({ps[1], ps[2]}, T.HYJAL)
	W.advance(300)
	for i = 1, 3 do T.boss({ps[1], ps[2]}, BOSS + i, NAME .. " " .. i, true, 100) W.advance(200) end
	-- Bob was in the other raid of the evening: the same bosses at other times
	Z.ActiveLog().bosses = {}
	for i = 1, 3 do
		W.fire(ps[3], "ENCOUNTER_START", BOSS + i, NAME .. " " .. i, 9, 20)
		W.advance(120)
		W.fire(ps[3], "ENCOUNTER_END", BOSS + i, NAME .. " " .. i, 9, 20, 1)
		W.advance(150)
	end
	X.StopLog() Y.StopLog() Z.StopLog()
	local _, note = X.ImportLogCode(Y.ExportLogCode(Y.Logs()[1]))
	T.ok("Ann's log of my raid: said", tostring(note):find("the same raid as a log you have already", 1, true) ~= nil, note)
	local added, other = X.ImportLogCode(Z.ExportLogCode(Z.Logs()[1]))
	T.ok("Bob's log of the other raid: added", added ~= nil)
	T.check("and nothing to say about it", other, nil)
	T.check("all are there", #X.Logs(), 3)
end)

-- [[ Discord ]]
local function letters(s) local c = 0 for i = 1, #s do local b = s:byte(i) if b < 128 or b > 191 then c = c + 1 end end return c end
T.scene("log night: the Discord text has straight columns and parts that fit a message", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	W.advance(60)
	log.bosses = {{name = "A Boss", pulls = 1, wipes = 0}}
	log.loot = {
		{item = 1, name = "Short", q = 4, who = "Bob Ray", t = 1, boss = "A Boss"},
		{item = 2, name = "The Very Long Name of a Legendary Two-Handed Sword", q = 4, who = "Ïneffective Hölyshock", t = 2, boss = "A Boss"},
		{item = 3, name = "Nobody's", q = 4, who = "Bob Ray", nobody = true, t = 3, boss = "A Boss"}}
	local text = X.ExportLog(log)
	local at = {}
	for line in text:gmatch("[^\n]+") do
		if line:find("  A Boss", 1, true) then at[#at + 1] = letters(line:sub(1, line:find("  A Boss", 1, true))) end
	end
	T.check("three items", #at, 3)
	T.ok("the boss column is straight", at[1] == at[2] and at[2] == at[3], table.concat(at, " "))
	T.ok("an item for nobody", text:find("Nobody (disenchant / bank)  Nobody's", 1, true) ~= nil, text)
	T.check("a short text is one part", #X.TextParts(text), 1)
	for i = 4, 120 do log.loot[i] = {item = i, name = "Item number " .. i .. " Ö", q = 4, who = "Bob Ray", t = i, boss = "A Boss"} end
	text = X.ExportLog(log)
	local parts = X.TextParts(text)
	T.ok("a long one is several", #parts > 3, #parts)
	local items = 0
	for i, part in ipairs(parts) do
		T.ok("part " .. i .. " fits", letters(part) < 2000, letters(part))
		local _, fences = part:gsub("```", "")
		T.check("part " .. i .. " closes its block", fences % 2, 0)
		for _ in part:gmatch("Item number") do items = items + 1 end
	end
	T.check("nothing is lost", items, 117)
	open(xn, "raid")
	W.click(xn, "Export")
	W.advance(0.2)
	W.click(xn, "For Discord")
	W.advance(0.2)
	T.ok("the window says which part", W.screen(xn, xn.env.XNRTDialog):find("part 1 of " .. #parts, 1, true) ~= nil)
	W.click(xn, "Next part")
	W.advance(0.2)
	T.ok("and goes on to the next", W.screen(xn, xn.env.XNRTDialog):find("part 2 of " .. #parts, 1, true) ~= nil)
end)

-- [[ loot ]]
T.scene("log night: an item for nobody counts for no player; answers in the Loot tab's colours", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	X.AssignLog("Xn raid")
	W.advance(60)
	log.loot = {{item = 30000, name = "Robe of Unseen Whispers", q = 4, who = "Bob Ray", nobody = true, t = X.Now()},
		{item = 30002, name = "Ashen Greatsword", q = 4, who = "Bob Ray", winner = "Ann Lee", t = X.Now(), answers = {["Ann Lee"] = {c = "other", x = "pvp"}}}}
	T.check("nobody owns it", X.LootOwner(log.loot[1]), nil)
	T.check("in words", X.LootOwnerText(log.loot[1]), "Nobody (disenchant / bank)")
	T.check("others as before", X.LootOwner(log.loot[2]), "Ann Lee")
	open(xn, "raid")
	T.ok("the Raid tab says so", shows(xn, "Nobody (disenchant / bank)"))
	T.ok("the answer has the Loot tab's colour", shows(xn, (X.ChoiceText("other"):gsub("|r$", "")) .. ": pvp"))
	T.ok("in the CSV", X.ExportLog(log, "csv"):find("Nobody (disenchant / bank)", 1, true) ~= nil)
	X.StopLog()
	open(xn, "history")
	T.ok("History copes", screen(xn) ~= "")
	T.ok("the loot export copes", X.ExportLoot():find("Nobody (disenchant / bank)", 1, true) ~= nil)
end)

T.scene("log night: the quality is read from the game's own link form when the game does not know the item yet", function()
	local ps, xn, X = trio()
	local log = X.StartLog()
	local function line(q, id) return "Ann Lee receives loot: |cnIQ" .. q .. ":|Hitem:" .. id .. "::::::::60:1490:::::::::|h[Some Item]|h|r." end
	W.fire(xn, "CHAT_MSG_LOOT", line(4, 99999))
	T.check("an unknown epic is logged", #log.loot, 1)
	W.fire(xn, "CHAT_MSG_LOOT", line(2, 99998))
	T.check("an unknown green is not", #log.loot, 1)
end)

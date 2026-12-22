-- XNRT test scenes, run by tools/test.js inside the stand-in world (tools/world.lua + tools/world-*.lua).
-- Part 1: the test kit every other tests-*.lua file uses, and the base: names, who has XNRT, raid logs.
T = {results = {}, pass = 0, fail = 0}
local function eq(a, b) return a == b end
function T.check(title, got, expect)
	if eq(got, expect) then T.pass = T.pass + 1
	else T.fail = T.fail + 1 T.results[#T.results + 1] = "FAIL " .. title .. "\n  expected: " .. tostring(expect) .. "\n  got:      " .. tostring(got) end
end
function T.ok(title, cond, detail) T.check(title .. (detail and (" (" .. tostring(detail) .. ")") or ""), cond and true or false, true) end
function T.scene(title, fn)
	if FILTER ~= "" and not title:find(FILTER, 1, true) then return end
	SCENES = SCENES + 1
	if (SCENES - PART) % PARTS ~= 0 then return end
	PLAYED = PLAYED + 1
	local before = #W.errors
	local started = os.clock()
	local ok, e = xpcall(fn, function(m) return debug.traceback(m, 2) end)
	T.times = T.times or {}
	T.times[#T.times + 1] = string.format("%6.1fs  %s", os.clock() - started, title)
	if not ok then T.fail = T.fail + 1 T.results[#T.results + 1] = "FAIL " .. title .. ": " .. tostring(e) end
	local walked = os.clock()
	if HOSTUP then HOSTUP.walk() end
	T.walked = (T.walked or 0) + os.clock() - walked
	if #W.errors > before then
		T.fail = T.fail + 1
		local lines = {}
		for i = before + 1, math.min(#W.errors, before + 5) do lines[#lines + 1] = "  " .. W.errors[i] end
		T.results[#T.results + 1] = "FAIL " .. title .. ": Lua errors\n" .. table.concat(lines, "\n")
	end
end
function T.report()
	local out = table.concat(T.results, "\n")
	if os.getenv and os.getenv("XNRT_TIMES") then out = table.concat(T.times or {}, "\n") .. string.format("\n%6.1fs  counting upvalues\n", T.walked or 0) .. out end
	return (out ~= "" and out .. "\n" or "") .. (T.fail == 0 and "OK" or "FAIL") .. ": " .. T.pass .. " checks passed, " .. T.fail .. " failed" ..
		" (" .. W.sent .. " addon messages, " .. (W.bytes or 0) .. " bytes)"
end
-- a fresh world for a scene: players = {"Xn:WARLOCK", "Ann:PRIEST", "Pug:MAGE:-" (no XNRT), ...}.
-- T.regional = true (the default): Forever names - write them "Xn Xn", "Ann Lee".
T.regional = true
function T.world(list)
	W.timers, W.players, W.order, W.group, W.encounter, W.npcs, W.meter, W.calendar = {}, {}, {}, nil, nil, nil, nil, nil
	W.trade, W.far, W.traded = nil, {}, nil -- (a trade left open by the scene before)
	W.regional = T.regional
	local ps = {}
	for i, spec in ipairs(list) do
		local name, class, none = spec:match("^(.-):(%u+)(:?%-?)$")
		ps[i] = W.newPlayer(name, class, {noAddon = none == ":-"})
	end
	return ps
end
-- the addon table of a player
function T.X(p) return p.X end
local A = T.X

-- [[ helpers for raid scenes ]]
local CLASSES = {"WARRIOR", "PRIEST", "MAGE", "WARLOCK", "ROGUE", "HUNTER", "DRUID", "SHAMAN", "PALADIN"}
-- n players "P1 Test" ...; `withAddon` of them (default all) run XNRT
function T.raidOf(n, firstSpecs, withAddon)
	local list = {}
	for i, s in ipairs(firstSpecs or {}) do list[i] = s end
	for i = #list + 1, n do list[i] = "P" .. i .. " Test:" .. CLASSES[(i % #CLASSES) + 1] .. ((withAddon and i > withAddon) and ":-" or "") end
	return list
end
function T.names(ps) local out = {} for i, p in ipairs(ps) do out[i] = p.short end return out end
function T.enter(ps, inst)
	for _, p in ipairs(ps) do p.instance = inst p.zone = inst.name end
	for _, p in ipairs(ps) do W.fire(p, "ZONE_CHANGED_NEW_AREA") W.fire(p, "PLAYER_ENTERING_WORLD", false, false) end
end
function T.leave(ps)
	for _, p in ipairs(ps) do p.instance = nil p.zone = "Stormwind" end
	for _, p in ipairs(ps) do W.fire(p, "ZONE_CHANGED_NEW_AREA") W.fire(p, "PLAYER_ENTERING_WORLD", false, false) end
end
function T.combat(ps, on)
	for _, p in ipairs(ps) do p.combat = on end
	for _, p in ipairs(ps) do W.fire(p, on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED") end
end
function T.boss(ps, enc, name, kill, seconds)
	T.combat(ps, true)
	W.encounter = {id = enc}
	W.fireGroup("ENCOUNTER_START", enc, name, 9, #ps)
	W.advance(seconds or 120)
	W.encounter = nil
	W.fireGroup("ENCOUNTER_END", enc, name, 9, #ps, kill and 1 or 0)
	T.combat(ps, false)
end
-- the loot line every group member sees ("Ann Lee receives loot: [Item].")
function T.loot(who, id)
	for _, n in ipairs(W.members()) do
		local p = W.players[n]
		local text = (p.short == who) and ("You receive loot: " .. W.link(id) .. ".") or (who .. " receives loot: " .. W.link(id) .. ".")
		W.fire(p, "CHAT_MSG_LOOT", text, who)
	end
end
T.HYJAL = {name = "Hyjal Summit", size = 20, id = 534, map = 329}
W.items[30000] = {name = "Robe of Unseen Whispers", q = 4}
W.items[30001] = {name = "Bracers of the Test", q = 3}
W.items[30002] = {name = "Ashen Greatsword", q = 4}

-- [[ serializer ]]
T.scene("serializer round trip", function()
	local ps = T.world({"Xn Xn:WARLOCK"})
	local X = A(ps[1])
	local t = {a = 1, b = "two|cffff0000x|r:9", c = {1, 2, 3, {d = true, e = false}}, [5] = -3.25, long = string.rep("x", 600)}
	local back = X.Deser(X.Ser(t))
	T.check("string with | and :", back.b, t.b)
	T.check("nested list", back.c[4].d, true)
	T.check("false", back.c[4].e, false)
	T.check("decimal", back[5], -3.25)
	T.check("long string", #back.long, 600)
	T.check("broken text gives nil", (X.Deser("ts3:abcn1")), nil)
	T.check("trailing data gives nil", (X.Deser("n1;n2;")), nil)
end)

-- [[ names on Forever ]]
T.scene("names: every spelling the game uses becomes First Last", function()
	local ps = T.world({"Xn Xn:WARLOCK"})
	local X = A(ps[1])
	T.check("me", X.Me(), "Xn Xn")
	T.check("space", X.Full("Tyrant Devilsaur"), "Tyrant Devilsaur")
	T.check("link dash", X.Full("Tyrant-Devilsaur"), "Tyrant Devilsaur")
	T.check("link dash + server label", X.Full("Tyrant-Devilsaur-" .. W.REALM), "Tyrant Devilsaur")
	T.check("space + server label", X.Full("Tyrant Devilsaur-" .. W.REALM), "Tyrant Devilsaur")
	T.check("first name + server label", X.Full("Tyrant-" .. W.REALM), "Tyrant")
	T.check("another server's label is dropped too", X.Full("Tyrant-Devilsaur-OtherServer"), "Tyrant Devilsaur")
	T.check("first name only", X.Full("Tyrant"), "Tyrant")
end)

-- [[ who has XNRT ]] (sync never worked in the game: messages were held forever and senders cut to the first name)
T.scene("who has XNRT: two players find each other, a player without it is not listed", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Tyrant Devilsaur:WARRIOR", "Pug Guy:MAGE:-"})
	W.makeGroup({"Xn Xn", "Tyrant Devilsaur", "Pug Guy"})
	W.advance(15)
	local X, Y = A(ps[1]), A(ps[2])
	T.check("Xn sees Tyrant's version", X.PeerVersion("Tyrant Devilsaur"), Y.VERSION)
	T.check("Tyrant sees Xn's version", Y.PeerVersion("Xn Xn"), X.VERSION)
	T.check("no XNRT for the pug", X.PeerVersion("Pug Guy"), nil)
	T.ok("messages were sent", X.commStats.sent > 0)
	-- asking again works too
	X.peers = {}
	X.AskVersions()
	W.advance(10)
	T.check("found again after asking", X.PeerVersion("Tyrant Devilsaur"), Y.VERSION)
end)

T.scene("who has XNRT: messages wait during a boss fight and go out after it", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup({"Xn Xn", "Ann Lee"})
	W.advance(15)
	local X, Y = A(ps[1]), A(ps[2])
	Y.peers = {}
	W.encounter = {id = 1}
	X.SendHello()
	W.advance(10)
	T.check("nothing arrives during the fight", Y.PeerVersion("Xn Xn"), nil)
	T.ok("Xn knows messages are blocked", X.CommBlocked())
	W.encounter = nil
	W.fireGroup("ENCOUNTER_END", 1, "Boss", 9, 2, 1)
	W.advance(10)
	T.check("arrives after the fight", Y.PeerVersion("Xn Xn"), X.VERSION)
end)

-- [[ leading ]] raid leader or assist in the game
T.scene("lead: raid leader and assist may lead, others not", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray"})
	W.group.assist["Ann Lee"] = true
	W.advance(3)
	T.ok("leader", A(ps[1]).CanLead())
	T.ok("assist", A(ps[2]).CanLead())
	T.ok("raider not", not A(ps[3]).CanLead())
	T.ok("leader seen by Bob", A(ps[3]).IsLeadName("Xn Xn"))
	T.ok("assist seen by Bob", A(ps[3]).IsLeadName("Ann Lee"))
	T.ok("Bob is no lead", not A(ps[1]).IsLeadName("Bob Ray"))
end)

-- [[ raid logs ]]
T.scene("log: start by hand, combat log on, stays on outside the raid, stop turns it off", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray"})
	W.advance(3)
	local X = A(ps[1])
	T.enter(ps, T.HYJAL)
	W.advance(10)
	T.check("nothing starts by itself", X.ActiveLog(), nil)
	T.check("others do not log either", A(ps[2]).ActiveLog(), nil)
	local log = X.StartLog()
	T.ok("log running", X.ActiveLog() == log)
	T.check("zone", log.zone, "Hyjal Summit")
	T.ok("combat log on", ps[1].combatLogging)
	T.ok("only on my computer", not ps[2].combatLogging)
	T.check("raid members present", X.Keys(log.att) and #X.Keys(log.att), 3)
	-- leaving the raid and the group does not stop it
	T.leave(ps)
	W.leave("Bob Ray")
	W.advance(3600)
	T.ok("still running after leaving", X.ActiveLog() == log)
	T.ok("combat log still on", ps[1].combatLogging)
	-- a relog: the game turned the combat log off, XNRT turns it on again
	ps[1].combatLogging = false
	W.fire(ps[1], "PLAYER_ENTERING_WORLD", true, false)
	W.advance(5)
	T.ok("combat log on again after login", ps[1].combatLogging)
	T.ok("stop", X.StopLog())
	T.check("no log running", X.ActiveLog(), nil)
	T.ok("combat log off", not ps[1].combatLogging)
	T.ok("duration", X.LogDuration(log) >= 3600, X.LogDuration(log))
	T.check("duration is start to stop", X.LogDuration(log), log.stopped - log.started)
	-- setting off: the combat log is left alone
	X.S().combatLog = false
	X.StartLog()
	T.ok("combat log not touched with the setting off", not ps[1].combatLogging)
	X.StopLog()
end)

T.scene("log: assign a team, attendance with minutes, bosses and loot", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Pug Guy:ROGUE:-"})
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray", "Pug Guy"})
	W.advance(3)
	local X = A(ps[1])
	T.enter(ps, T.HYJAL)
	local log = X.StartLog()
	T.check("no team yet", log.team, nil)
	X.AssignLog("Xn raid")
	T.check("team", log.team, "Xn raid")
	T.ok("team name listed", X.Contains(X.TeamNames(), "Xn raid") ~= nil)
	W.advance(10 * 60)
	W.leave("Bob Ray")
	W.advance(5 * 60)
	T.boss(ps, 3337, "Rage Winterchill", false, 90)
	W.advance(30)
	T.boss(ps, 3337, "Rage Winterchill", true, 120)
	W.advance(10)
	local b = log.bosses[1]
	T.check("boss", b and b.name, "Rage Winterchill")
	T.check("pulls", b and b.pulls, 2)
	T.check("wipes", b and b.wipes, 1)
	T.ok("killed", b and b.killed)
	T.check("two tries", b and #b.tries, 2)
	T.check("kills", log.kills, 1)
	T.ok("Ann present ~19 minutes", log.att["Ann Lee"].m >= 18 and log.att["Ann Lee"].m <= 20, log.att["Ann Lee"].m)
	T.ok("Bob present ~10 minutes", log.att["Bob Ray"].m >= 9 and log.att["Bob Ray"].m <= 11, log.att["Bob Ray"].m)
	T.check("Ann there for the kill", log.att["Ann Lee"].k, 1)
	T.check("Bob not there for the kill", log.att["Bob Ray"].k, 0)
	T.check("players without XNRT count too", log.att["Pug Guy"] ~= nil, true)
	-- loot: epic and better
	T.loot("Xn Xn", 30000)
	T.loot("Ann Lee", 30001)
	T.loot("Ann Lee", 30002)
	W.advance(2)
	T.check("epics logged, the blue not", #log.loot, 2)
	T.check("first item", log.loot[1].name, "Robe of Unseen Whispers")
	T.check("looted by me", log.loot[1].who, "Xn Xn")
	T.check("counts for the boss", log.loot[1].boss, "Rage Winterchill")
	T.loot("Xn Xn", 30000)
	W.advance(2)
	T.check("the same item again is its own entry (two drops = two entries)", #log.loot, 3)
	T.check("loot of Xn: both robes", #X.LootOf(nil, "Xn Xn"), 2)
	-- after the log stopped nothing more is added
	X.StopLog()
	T.loot("Xn Xn", 30002)
	W.advance(2)
	T.check("nothing after stop", #log.loot, 3)
	-- history numbers
	local att, raids, kills = X.Attendance("Xn raid", "Ann Lee")
	T.check("Ann attended 1 of 1", att .. "/" .. raids, "1/1")
	T.check("loot of Ann", #X.LootOf("Xn raid", "Ann Lee"), 1)
	T.ok("Ann in the history", X.Contains(X.HistoryPlayers("Xn raid"), "Ann Lee") ~= nil)
	T.check("other team has nothing", #X.Logs("Sesori raid 1"), 0)
end)

T.scene("log: players who do not log keep nothing; team names rename and remove", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup({"Xn Xn", "Ann Lee"})
	W.advance(3)
	local X, Y = A(ps[1]), A(ps[2])
	X.StartLog()
	X.AssignLog("Xn raid")
	T.boss(ps, 3337, "Rage Winterchill", true, 60)
	W.advance(5)
	T.check("Ann did not start a log", #Y.Logs(), 0)
	X.StopLog()
	X.AddTeamName("Sesori raid 1")
	X.AddTeamName("PUG")
	T.check("three team names", #X.TeamNames(), 3)
	X.RenameTeam("Xn raid", "Xn's raid")
	T.check("log renamed with the team", X.Logs()[1].team, "Xn's raid")
	X.RemoveTeamName("PUG")
	T.check("removed", X.Contains(X.TeamNames(), "PUG"), nil)
	T.check("a second log is a new one", X.StartLog() ~= X.Logs()[2], true)
	X.StopLog()
	T.check("two logs", #X.Logs(), 2)
	X.DeleteLog(X.Logs()[1].id)
	T.check("one log after deleting", #X.Logs(), 1)
end)

T.scene("log: 0.2 saved data is replaced, settings and lockouts kept", function()
	local ps = T.world({"Xn Xn:WARLOCK"})
	local p = ps[1]
	-- what an old version left
	p.env.XNRTDB = {version = 1, teams = {a = {}}, settings = {debug = true, reminder = {}, combatLog = false}, chars = {x = 1}}
	W.fire(p, "ADDON_LOADED", "XNRT")
	local db = p.env.XNRTDB
	T.check("version 3", db.version, 3)
	T.check("teams gone", db.teams, nil)
	T.check("setting kept", db.settings.debug, true)
	T.check("old setting dropped", db.settings.reminder, nil)
	T.check("chars kept", db.chars.x, 1)
	T.ok("logs ready", type(db.logs) == "table")
end)

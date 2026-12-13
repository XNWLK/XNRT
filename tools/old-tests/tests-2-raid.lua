-- XNRT test scenes, part 2: roster sorting, raid logs, sign-ups, assignments, checks. Run by tools/test.js after tests.lua.
local function A(p) return p.X end

-- [[ helpers for raid scenes ]]
local CLASSES = {"WARRIOR", "PRIEST", "MAGE", "WARLOCK", "ROGUE", "HUNTER", "DRUID", "SHAMAN", "PALADIN"}
-- n players; `withAddon` of them (default all) run XNRT
function T.raidOf(n, firstSpecs, withAddon)
	local list = {}
	for i, s in ipairs(firstSpecs or {}) do list[i] = s end
	for i = #list + 1, n do list[i] = "P" .. i .. ":" .. CLASSES[(i % #CLASSES) + 1] .. ((withAddon and i > withAddon) and ":-" or "") end
	return list
end
function T.names(ps) local out = {} for i, p in ipairs(ps) do out[i] = p.short end return out end
function T.enter(ps, inst)
	for _, p in ipairs(ps) do p.instance = inst p.zone = inst.name end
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
function T.loot(ps, who, id)
	for _, n in ipairs(W.members()) do
		local p = W.players[n]
		local text = (p.short == who) and ("You receive loot: " .. W.link(id) .. ".") or (who .. " receives loot: " .. W.link(id) .. ".")
		W.fire(p, "CHAT_MSG_LOOT", text, who)
	end
end

T.scene("roster: a caster group sorted warlock warlock mage mage shaman", function()
	local ps = T.world({"Xn:WARLOCK", "Mo:MAGE", "Sha:SHAMAN", "Mia:MAGE", "Wil:WARLOCK"})
	local X = A(ps[1])
	X.CreateTeam("Night Shift")
	X.SetClassOrder(X.Team(), {"WARLOCK", "MAGE", "SHAMAN"})
	W.makeGroup({"Xn", "Mo", "Sha", "Mia", "Wil"})
	W.advance(3)
	T.check("before", W.layout(), "Xn Mo Sha Mia Wil")
	X.SortRaidGroups()
	W.advance(30)
	T.check("after", W.layout(), "Wil Xn Mia Mo Sha")
	T.ok("the mover finished", not X.MoverBusy())
end)

T.scene("roster: 40 players, no free place, a layout applied and sorted", function()
	local ps = T.world(T.raidOf(40, {"Xn:WARLOCK"}, 4)) -- only 4 of the 40 have XNRT
	local X = A(ps[1])
	X.CreateTeam("Night Shift")
	W.makeGroup(T.names(ps))
	W.advance(3)
	W.moves = 0
	local all = {}
	for _, p in ipairs(ps) do all[#all + 1] = p.name end
	local target = X.AutoLayout(all, X.Team())
	X.SaveLayout(X.Team(), "Default", target)
	X.ApplyLayout(X.Layouts(X.Team())[1], true)
	for _ = 1, 90 do W.advance(10) if not X.MoverBusy() then break end end
	T.ok("the mover finished", not X.MoverBusy())
	local now = X.CurrentGroups()
	local same = true
	for g = 1, 8 do for i = 1, 5 do if now[g][i] ~= target[g][i] then same = false end end end
	T.ok("every group and order as the layout", same, W.layout())
	T.ok("in a sensible number of moves", (W.moves or 0) < 160, W.moves)
end)

T.scene("roster: only raid leader or assistants move players", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(3)
	T.check("Ann may not", A(ps[2]).SortRaidGroups(), false)
end)

local BARROW = {name = "Barrow Deeps", id = 2900, size = 10, map = 2900}
local function journal()
	W.journal = {{name = "Barrow Deeps", map = 2900, bosses = {{name = "Grave Warden", enc = 3001}, {name = "Lady Mournwhisper", enc = 3002}, {name = "The Hollow King", enc = 3003}}}}
end

T.scene("log: a raid night - first pull, bosses, wipes, loot, clear time, attendance", function()
	local ps = T.world(T.raidOf(10, {"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE", "Tor:WARRIOR"}))
	journal()
	W.items[19019] = {name = "Thunderfury", q = 5}
	W.items[16900] = {name = "Stormrage Cover", q = 4}
	W.items[2589] = {name = "Linen Cloth", q = 1}
	W.items[18000] = {name = "Blue Thing", q = 3}
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann-Stormreach", "officer")
	W.makeGroup(T.names(ps))
	W.advance(15)
	T.enter(ps, BARROW)
	W.advance(10)
	local log = X.CurrentLog()
	T.ok("Xn records a log", log ~= nil)
	T.check("raid name", log and log.raid, "Barrow Deeps")
	T.check("3 bosses known", log and log.total, 3)
	T.check("nobody else records", A(ps[2]).IsRecorder(), false)
	W.advance(60)
	ps[4].combat = true -- a trash pull
	W.advance(2)
	T.ok("first pull noted", X.CurrentLog().firstPull ~= nil)
	ps[4].combat = false
	W.advance(300)
	T.boss(ps, 3001, "Grave Warden", false, 90)
	W.advance(120)
	T.boss(ps, 3001, "Grave Warden", true, 150)
	T.loot(ps, "Bob", 16900)
	T.loot(ps, "Xn", 19019)
	T.loot(ps, "Tor", 2589)
	T.loot(ps, "Tor", 18000)
	W.advance(600)
	T.boss(ps, 3002, "Lady Mournwhisper", true, 200)
	W.advance(600)
	local annLog = A(ps[2]).CurrentLog()
	T.check("Ann sees 2 bosses", annLog and #annLog.bosses, 2)
	T.boss(ps, 3003, "The Hollow King", true, 240)
	W.advance(30)
	local key = X.Logs()[1].key
	log = X.Doc(team, key)
	T.check("raid cleared", log.cleared, true)
	T.check("log ended", log.ended ~= nil, true)
	T.check("Grave Warden: 2 pulls", log.bosses[1].pulls, 2)
	T.check("Grave Warden: 1 wipe", log.bosses[1].wipes, 1)
	T.check("Grave Warden fight length", log.bosses[1].dur, 150)
	T.ok("clear time from the first pull", log.lastKill - log.firstPull >= 2300 and log.lastKill - log.firstPull <= 2310, log.lastKill - log.firstPull)
	T.check("epic loot only (default)", #log.loot, 2)
	T.check("Bob got the cover", log.loot[1].who, "Bob-Stormreach")
	T.check("from Grave Warden", log.loot[1].boss, "Grave Warden")
	T.check("Xn's own loot", log.loot[2].who, "Xn-Stormreach")
	T.check("master loot noted", log.loot[1].how, "master loot")
	T.check("attendance: 10 players", #X.Keys(log.att), 10)
	T.check("3 kills present", log.att["Ann-Stormreach"].k, 3)
	-- loot the recorder could not see: Ann's own client reports it
	W.items[18001] = {name = "Far Away Epic", q = 4}
	W.fire(ps[2], "CHAT_MSG_LOOT", "You receive loot: " .. W.link(18001) .. ".", "Ann")
	W.advance(10)
	log = X.Doc(team, key)
	T.check("Ann's own report arrived", log.loot[3] and log.loot[3].name, "Far Away Epic")
	T.loot(ps, "Ann", 18001)
	W.advance(10)
	T.check("the same item seen twice counts once", #X.Doc(team, key).loot, 3)
	W.advance(30)
	T.check("Ann's copy: cleared too", A(ps[2]).Doc(A(ps[2]).GetTeam(team.id), key).cleared, true)
	local at = A(ps[2]).GetTeam(team.id)
	T.ok("Ann (officer) reassigns loot", A(ps[2]).EditLoot(at, key, 1, {who = "Tor-Stormreach"}))
	W.advance(15)
	T.check("Xn sees the change", X.Doc(team, key).loot[1].who, "Tor-Stormreach")
	T.check("Bob (raider) may not change loot", A(ps[3]).EditLoot(A(ps[3]).GetTeam(team.id), key, 1, {who = "Bob-Stormreach"}), false)
	local text = X.ExportLog(X.Doc(team, key))
	T.ok("export names the raid", text:find("Barrow Deeps", 1, true) ~= nil)
	T.ok("export lists the loot", text:find("Thunderfury", 1, true) ~= nil)
	T.ok("export has the clear time", text:find("Clear time: 38", 1, true) ~= nil, text:match("Clear time: [^|]*"))
	local attended, raids = X.Attendance(team, "Tor-Stormreach")
	T.check("attendance numbers", attended .. "/" .. raids, "1/1")
end)

T.scene("log: reports from the damage meter; the officer takes over when the leader is gone", function()
	local ps = T.world(T.raidOf(6, {"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"}))
	journal()
	W.meter = {sessions = {}}
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann-Stormreach", "officer")
	W.makeGroup(T.names(ps))
	W.advance(15)
	T.enter(ps, BARROW)
	W.advance(10)
	W.meter.sessions[1] = {id = 7, name = "Grave Warden", dur = 150,
		[0] = {{"Xn", "WARLOCK", 300000, 2000}, {"Bob", "MAGE", 280000, 1866}},
		[2] = {{"Ann", "PRIEST", 250000, 1666}},
		[8] = {{"Bob", "MAGE", 12000}},
		[9] = {{"Bob", "MAGE", 1}}}
	T.boss(ps, 3001, "Grave Warden", true, 150)
	W.advance(10)
	local log = X.CurrentLog()
	local repKey = log and log.bosses[1].reps and log.bosses[1].reps[1]
	T.ok("a report was made", repKey ~= nil)
	local rep = repKey and X.Doc(team, repKey)
	T.check("Xn's damage", rep and rep.players["Xn-Stormreach"].d, 300000)
	T.check("Ann's healing", rep and rep.players["Ann-Stormreach"].h, 250000)
	T.check("Bob's avoidable damage", rep and rep.players["Bob-Stormreach"].av, 12000)
	T.check("Bob's deaths", rep and rep.players["Bob-Stormreach"].x, 1)
	local bt = A(ps[3]).GetTeam(team.id)
	T.check("Bob has no report yet", repKey and A(ps[3]).Doc(bt, repKey), nil)
	if repKey then A(ps[3]).Want(bt, {repKey}) end
	W.advance(10)
	T.ok("Bob received it when he asked", repKey and A(ps[3]).Doc(bt, repKey) ~= nil)
	-- Xn disconnects: Ann records the rest
	ps[1].online = false
	W.leave("Xn")
	W.advance(20)
	T.check("Ann records now", A(ps[2]).IsRecorder(), true)
	T.boss({ps[2], ps[3], ps[4], ps[5], ps[6]}, 3002, "Lady Mournwhisper", true, 100)
	W.advance(20)
	local annLog = A(ps[2]).CurrentLog(A(ps[2]).GetTeam(team.id))
	T.check("Ann continued the same log", annLog and #annLog.bosses, 2)
end)

T.scene("signups: pasted list, calendar event, invites", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE", "Cid:WARRIOR", "Dee:ROGUE", "Eve:DRUID", "Fay:HUNTER"})
	local X = A(ps[1])
	X.CreateTeam("Night Shift")
	local n = X.ImportSignupText("1. Ann - Priest - Healer\nBob Mage\nCid warrior tank tentative\nDee rogue bench\nEve - Druid - absent\n", "Thursday")
	T.check("5 sign-ups read", n, 5)
	local s = X.Signups()
	T.check("Ann's class", s.list[1].class, "PRIEST")
	T.check("Cid is maybe", s.list[3].status, "maybe")
	T.check("Dee is bench", s.list[4].status, "bench")
	T.check("Eve said no", s.list[5].status, "no")
	W.calendar = {{title = "Barrow Deeps", day = 3, hour = 20, invites = {{"Ann", "PRIEST", 1}, {"Bob", "MAGE", 8}, {"Fay", "HUNTER", 2}}}}
	local events = X.CalendarEvents()
	T.check("the calendar event is found", events[1] and events[1].title, "Barrow Deeps")
	X.ImportCalendarEvent(events[1])
	W.advance(1)
	s = X.Signups()
	T.check("calendar sign-ups", s and #s.list, 3)
	T.check("Bob tentative", s.list[2].status, "maybe")
	W.invites = {}
	X.InviteNames({"Ann-Stormreach", "Bob-Stormreach", "Cid-Stormreach", "Dee-Stormreach", "Eve-Stormreach", "Fay-Stormreach"})
	W.advance(3)
	T.check("four invited while still alone", #W.invites, 4)
	W.makeGroup({"Xn", "Ann"}, false)
	W.advance(10)
	T.ok("converted to a raid", W.group.raid)
	T.check("the rest invited", #W.invites, 6)
end)

T.scene("assignments: up next, my jobs, raiders see it", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Tor:WARRIOR"})
	journal()
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Tor"})
	W.advance(15)
	local raid = X.RaidList()[1]
	T.check("journal raid", raid.name, "Barrow Deeps")
	T.check("bosses from the journal", #raid.bosses, 3)
	local bk = raid.bosses[1].key
	X.AddRow(team, raid.key, bk, "Main tank", 8, {"Tor-Stormreach"})
	X.AddRow(team, raid.key, bk, "Raid heals", 0, {"Ann-Stormreach"})
	X.AddRow(team, raid.key, X.GENERAL, "Curse of the Elements", 0, {"Xn-Stormreach"})
	X.EditAssignment(team, raid.key, bk, function(d) d.note = "Spread out at 50%" end)
	X.SetUpNext(team, raid.key, bk)
	W.advance(10)
	local tor = A(ps[3])
	local tt = tor.GetTeam(team.id)
	local up = tor.UpNext(tt)
	local jobs = up and tor.MyAssignments(tt, up.raid, up.boss) or {}
	T.check("Tor's job", jobs[1] and jobs[1].task, "Main tank")
	T.check("Tor's mark", jobs[1] and jobs[1].mark, 8)
	local xj = X.MyAssignments(team, raid.key, bk)
	T.check("Xn's whole-raid job", xj[1] and xj[1].task, "Curse of the Elements")
	T.check("note arrives", tor.Assignment(tt, raid.key, bk).note, "Spread out at 50%")
	local lines = X.AssignmentLines(team, raid.key, bk)
	T.check("chat lines", lines[2], "{rt8} Main tank: Tor")
	T.enter(ps, BARROW)
	W.advance(10)
	T.boss(ps, 3001, "Grave Warden", true, 60)
	W.advance(10)
	T.check("next boss up after the kill", tor.UpNext(tt) and tor.UpNext(tt).boss, raid.bosses[2].key)
end)

T.scene("checks: buffs, consumables, summons, break, marks", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local X = A(ps[1])
	X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(15)
	ps[1].auras = {"Flask of Supreme Power", "Well Fed", "Arcane Intellect", "Power Word: Fortitude"}
	ps[2].auras = {"Well Fed", "Arcane Intellect"}
	ps[3].auras = {"Flask of Distilled Wisdom", "Prayer of Fortitude", "Arcane Brilliance", "Well Fed"}
	local res = X.BuffCheck()
	T.check("Xn has all", #res[1].missing, 0)
	T.check("Ann misses flask and fortitude", table.concat(res[2].missing, ","), "Flask,Fortitude")
	T.check("Bob has all", #res[3].missing, 0)
	ps[2].combat = true
	res = X.BuffCheck()
	T.check("in combat: unknown", res[2].unknown, true)
	ps[2].combat = false
	W.items[13444] = {name = "Major Mana Potion", q = 1}
	W.items[6265] = {name = "Soul Shard", q = 1}
	ps[2].bags = {{id = 13444, count = 5}}
	ps[1].bags = {{id = 6265, count = 20}, {id = 13444, count = 3}}
	X.AskConsumables()
	W.advance(5)
	T.check("Ann's mana potions", X.consumables["Ann-Stormreach"] and X.consumables["Ann-Stormreach"].counts["Major Mana Potion"], 5)
	T.check("my shards", X.consumables["Xn-Stormreach"].counts["Soul Shard"], 20)
	ps[3].zone = "Barrens"
	A(ps[2]).AskSummon(true)
	W.advance(2)
	local list = X.SummonList()
	T.check("Ann asked first", list[1] and list[1].name, "Ann-Stormreach")
	T.check("Bob is elsewhere", list[2] and list[2].name, "Bob-Stormreach")
	X.Break(5)
	W.advance(2)
	T.ok("Bob sees the break", A(ps[3]).breakEnds ~= nil)
	W.npcs = {["Ghoul A"] = {guid = "C-1"}, ["Ghoul B"] = {guid = "C-2"}}
	ps[1].env.XNRT_MarkKey(true)
	ps[1].mouseover = "Ghoul A" W.fire(ps[1], "UPDATE_MOUSEOVER_UNIT")
	ps[1].mouseover = "Ghoul B" W.fire(ps[1], "UPDATE_MOUSEOVER_UNIT")
	ps[1].mouseover = "Ghoul A" W.fire(ps[1], "UPDATE_MOUSEOVER_UNIT")
	T.check("first: skull", W.npcs["Ghoul A"].mark, 8)
	T.check("second: cross", W.npcs["Ghoul B"].mark, 7)
end)

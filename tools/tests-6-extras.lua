-- XNRT test scenes, part 6: lockouts, assignment check, pull reminder, wipe reports, auto-fill, preparation, trends,
-- soft reserve, and the new pages opening.
local function A(p) return p.X end

local function journal()
	W.journal = {{name = "Barrow Deeps", map = 2900, bosses = {
		{name = "Grave Warden", enc = 3001, portrait = "onyxia", loot = {40001, 40002, 40003}},
		{name = "Lady Mournwhisper", enc = 3002, loot = {40004}}}}}
	W.items[40001] = {name = "Warden's Helm", q = 4, icon = "inv_helmet_01"}
	W.items[40002] = {name = "Grave Blade", q = 4, icon = "inv_sword_01"}
	W.items[40003] = {name = "Barrow Ring", q = 4, icon = "inv_jewelry_ring_01"}
	W.items[40004] = {name = "Mournwhisper Veil", q = 4, icon = "inv_misc_cape_01"}
end
local BARROW = {name = "Barrow Deeps", id = 2900, size = 10, map = 2900}

T.scene("lockouts: shared for every character of the account", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local xn, ann, bob = ps[1], ps[2], ps[3]
	A(xn).CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(10)
	ann.saved = {{"Hyjal Summit", 3 * 86400, 5, 13}}
	-- an alt on Ann's account, seen earlier
	ann.env.XNRTDB.chars["Annie-Stormreach"] = {locks = {{raid = "Barrow Deeps", ends = A(ann).Now() + 86400, done = 8, total = 8}}}
	A(bob).S().shareLockouts = false
	bob.saved = {{"Hyjal Summit", 86400, 2, 13}}
	ann.env.RequestRaidInfo() bob.env.RequestRaidInfo()
	W.advance(15)
	local X = A(xn)
	local l = X.LockFor("Ann-Stormreach", "Hyjal Summit")
	T.check("Ann is saved to Hyjal", l and l.done, 5)
	T.check("13 bosses", l and l.total, 13)
	T.ok("Ann's alt came along", X.LockFor("Annie-Stormreach", "Barrow Deeps") ~= nil)
	T.check("Bob shares nothing (turned off)", X.LockFor("Bob-Stormreach", "Hyjal Summit"), nil)
	T.check("Ann free for Barrow", X.LockFor("Ann-Stormreach", "Barrow Deeps"), nil)
end)

T.scene("assignment check: Got it, and asked again after a change", function()
	local ps = T.world({"Xn:WARLOCK", "Tor:WARRIOR", "Ann:PRIEST"})
	journal()
	local xn, tor = ps[1], ps[2]
	local X = A(xn)
	local team = X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Tor", "Ann"})
	W.advance(15)
	X.AddRow(team, "barrow-deeps", "grave-warden", "Main tank", 8, {"Tor-Stormreach"})
	X.SetUpNext(team, "barrow-deeps", "grave-warden")
	W.advance(10)
	T.check("not seen yet", X.HasAcked(team, "barrow-deeps", "grave-warden", "Tor-Stormreach"), false)
	local rem = tor.env.XNRTReminder
	T.ok("Tor's reminder has Got it", rem and rem.gotIt and rem.gotIt:IsShown())
	rem.gotIt:Click()
	W.advance(3)
	T.check("Xn sees Tor's Got it", X.HasAcked(team, "barrow-deeps", "grave-warden", "Tor-Stormreach"), true)
	T.ok("Tor's reminder says seen", rem.seen:IsShown() and not rem.gotIt:IsShown())
	X.AddRow(team, "barrow-deeps", "grave-warden", "Interrupts", 0, {"Tor-Stormreach"})
	W.advance(5)
	T.check("changed: asked again", X.HasAcked(team, "barrow-deeps", "grave-warden", "Tor-Stormreach"), false)
	T.ok("the button is back", rem.gotIt:IsShown())
	-- the Assignments page shows who has seen it
	xn.env.SlashCmdList.XNRT("")
	X.UI.Select("assign")
	W.advance(0.5)
	rem.gotIt:Click()
	W.advance(3)
	X.UI.Refresh(true)
	T.ok("leader page: seen by 1 of 1", W.screen(xn, xn.env.XNRTFrame):find("seen by 1 of 1", 1, true) ~= nil)
end)

T.scene("pull reminder: my assignment big on screen at the pull", function()
	local ps = T.world({"Xn:WARLOCK", "Tor:WARRIOR"})
	journal()
	local xn, tor = ps[1], ps[2]
	local X = A(xn)
	local team = X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Tor"})
	W.advance(15)
	X.AddRow(team, "barrow-deeps", "grave-warden", "Main tank", 8, {"Tor-Stormreach"})
	W.advance(5)
	W.fire(tor, "ENCOUNTER_START", 3001, "Grave Warden", 9, 2)
	local f = tor.env.XNRTPullFlash
	T.ok("shown at the pull", f and f:IsShown())
	T.ok("names the assignment", f and tostring(f.text.text):find("Main tank", 1, true) ~= nil)
	W.advance(6)
	T.ok("gone after a few seconds", not f:IsShown())
	A(tor).S().pullFlash = false
	W.fire(tor, "ENCOUNTER_START", 3001, "Grave Warden", 9, 2)
	T.ok("turned off: not shown", not f:IsShown())
end)

T.scene("wipe reports: every attempt, with the first death", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	journal()
	W.meter = {sessions = {}}
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(15)
	T.enter(ps, BARROW)
	W.advance(10)
	W.meter.sessions[1] = {id = 1, name = "Grave Warden", dur = 80, [0] = {{"Xn", "WARLOCK", 80000, 1000}}, [9] = {{"Bob", "MAGE", 1, 0, 42}, {"Ann", "PRIEST", 1, 0, 61}}}
	T.boss(ps, 3001, "Grave Warden", false, 80)
	W.advance(10)
	W.meter.sessions[2] = {id = 2, name = "Grave Warden", dur = 150, [0] = {{"Xn", "WARLOCK", 300000, 2000}}, [9] = {}}
	T.boss(ps, 3001, "Grave Warden", true, 150)
	W.advance(10)
	local b = X.CurrentLog().bosses[1]
	T.check("two reports", b.reps and #b.reps, 2)
	local wipe = X.Doc(team, b.reps[1])
	T.check("the first is a wipe", wipe and wipe.kill, false)
	T.check("Bob died first", wipe and wipe.first and wipe.first.name, "Bob-Stormreach")
	T.check("after 42 seconds", wipe and wipe.first and wipe.first.t, 42)
	T.check("the second is the kill", X.Doc(team, b.reps[2]).kill, true)
	T.check("both attempts on the timeline", #b.tries, 2)
end)

T.scene("auto-fill: empty rows by role and class", function()
	local ps = T.world({"Xn:WARLOCK", "Tor:WARRIOR", "Gor:WARRIOR", "Ann:PRIEST", "Lyra:PRIEST", "Fenn:DRUID", "Mo:MAGE", "Rook:ROGUE", "Vex:WARLOCK"})
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.short end
	W.makeGroup(names)
	W.advance(10)
	X.SetMember(team, "Tor-Stormreach", {class = "WARRIOR", role = "tank"})
	X.SetMember(team, "Gor-Stormreach", {class = "WARRIOR", role = "tank"})
	X.SetMember(team, "Fenn-Stormreach", {class = "DRUID", role = "healer"})
	for _, task in ipairs({"Main tank", "Off tank", "Main tank heals", "Raid heals", "Curse of the Elements", "Curse of Recklessness", "Interrupts", "Decurse"}) do
		X.AddRow(team, "r", "b", task, 0, {})
	end
	X.AddRow(team, "r", "b", "Kite", 0, {"Mo-Stormreach"}) -- has a player: stays
	local n = X.AutoFill(team, "r", "b")
	local rows = X.Assignment(team, "r", "b").rows
	local function who(i) return table.concat(rows[i].who, ",") end
	T.check("8 rows filled", n, 8)
	T.check("main tank: a tank", (who(1) == "Gor-Stormreach" or who(1) == "Tor-Stormreach"), true)
	T.ok("off tank: the other tank", who(2) ~= who(1) and (who(2) == "Gor-Stormreach" or who(2) == "Tor-Stormreach"), who(2))
	T.check("tank heals: two healers", #rows[3].who, 2)
	T.check("raid heals: the healer left", #rows[4].who, 1)
	T.ok("curses: two different warlocks", who(5) ~= who(6) and X.ClassOf(rows[5].who[1], team) == "WARLOCK", who(5) .. " / " .. who(6))
	T.ok("interrupts: rogue / warrior", X.ClassOf(rows[7].who[1], team) == "ROGUE" or X.ClassOf(rows[7].who[1], team) == "WARRIOR")
	T.ok("decurse: mage / druid", X.ClassOf(rows[8].who[1], team) == "MAGE" or X.ClassOf(rows[8].who[1], team) == "DRUID")
	T.check("a row with players stays", who(9), "Mo-Stormreach")
end)

T.scene("preparation: buff checks saved in the raid log", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST"})
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann"})
	W.advance(10)
	X.StartLogHere()
	W.advance(2)
	ps[1].auras = {"Flask of Supreme Power", "Well Fed", "Power Word: Fortitude"}
	ps[2].auras = {"Well Fed"}
	X.BuffCheck()
	X.BuffCheck()
	local log = X.CurrentLog()
	T.check("two checks in the log", log.prep and #log.prep, 2)
	T.check("Ann missed the flask", log.prep[1].missing["Ann-Stormreach"], "Flask, Fortitude")
	local prep = X.PrepOf(team, "Ann-Stormreach")
	T.check("history: two checks", prep.checks, 2)
	T.check("history: flask missing twice", prep.missed["Flask"], 2)
	T.check("Xn always ready", next(X.PrepOf(team, "Xn-Stormreach").missed), nil)
end)

T.scene("trends: per player over the kills, most improved, leader only", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local xn, ann = ps[1], ps[2]
	local X = A(xn)
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann-Stormreach", "officer")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(15)
	X.StartLogHere() -- the players list of History comes from the raid logs
	W.advance(10)
	for i = 1, 6 do
		X.EditDoc(team, "rep:t:" .. i, function(d) d.dur = 100 d.t = 1000 + i d.boss = "Boss " .. i d.kill = true
			d.players = {["Bob-Stormreach"] = {d = 50000 + i * 10000}, ["Xn-Stormreach"] = {d = 80000}} end)
	end
	local trend = X.PlayerTrend(team, "Bob-Stormreach")
	T.check("six kills", #trend, 6)
	T.check("oldest first", math.floor(trend[1].dps), 600)
	local best = X.MostImproved(team)
	T.check("Bob improved most", best[1] and best[1].name, "Bob-Stormreach")
	T.ok("by about 43% (last 3 kills against the 3 before)", best[1] and best[1].change > 0.42 and best[1].change < 0.44, best[1] and best[1].change)
	-- the History page: the leader sees the chart, the officer does not
	for _, who in ipairs({xn, ann}) do
		who.env.SlashCmdList.XNRT("")
		A(who).UI.Select("history")
		W.click(who, "Players")
		W.advance(0.5)
	end
	T.ok("leader sees trends", W.screen(xn, xn.env.XNRTFrame):find("only raid leaders see this", 1, true) ~= nil)
	T.ok("officer does not", W.screen(ann, ann.env.XNRTFrame):find("only raid leaders see this", 1, true) == nil)
end)

T.scene("soft reserve: reserve, limits, the loot window", function()
	local ps = T.world({"Xn:WARLOCK", "Tor:WARRIOR", "Ann:PRIEST", "Bob:MAGE"})
	journal()
	local xn, tor, ann, bob = ps[1], ps[2], ps[3], ps[4]
	local X = A(xn)
	local team = X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Tor", "Ann", "Bob"})
	W.advance(15)
	local loot = X.RaidLoot("barrow-deeps")
	T.check("loot from the journal", #loot, 4)
	T.check("with the boss", loot[1].boss, "Grave Warden")
	local tt = A(tor).GetTeam(team.id)
	A(tor).ToggleReserve(tt, "barrow-deeps", loot[1])
	A(tor).ToggleReserve(tt, "barrow-deeps", loot[2])
	W.advance(5)
	T.check("Xn sees Tor's two reserves", #(X.Reserves(team, "barrow-deeps").list["Tor-Stormreach"] or {}), 2)
	T.check("Ann sees them too", #A(ann).ReservedBy(A(ann).GetTeam(team.id), "barrow-deeps", loot[1]), 1)
	T.check("a third is refused (max 2)", A(tor).ToggleReserve(tt, "barrow-deeps", loot[3]), false)
	A(bob).ToggleReserve(A(bob).GetTeam(team.id), "barrow-deeps", loot[1])
	W.advance(5)
	T.check("two reservers for the helm", table.concat(X.ReservedBy(team, "barrow-deeps", loot[1]), ","), "Bob-Stormreach,Tor-Stormreach")
	X.SetReserveRules(team, "barrow-deeps", {locked = true})
	W.advance(5)
	A(ann).ToggleReserve(A(ann).GetTeam(team.id), "barrow-deeps", loot[3])
	W.advance(5)
	T.check("locked: Ann's reserve not taken", X.Reserves(team, "barrow-deeps").list["Ann-Stormreach"], nil)
	-- a corpse with the reserved blade: the loot rules leave it, the panel gives it to Tor
	for _, p in ipairs(ps) do p.instance = BARROW end
	W.masterLooter = "Xn-Stormreach" W.lootMethod = 2 W.lootThreshold = 2 W.given = {}
	X.S().lootRules.enabled = true
	for q = 0, 5 do X.SetLootRule(q, "me") end
	xn.loot = {{id = 40002}, {id = 40004}}
	W.fire(xn, "LOOT_OPENED")
	W.advance(1)
	T.check("loot rules took only the unreserved veil", #W.given == 1 and W.items[W.given[1].id].name, "Mournwhisper Veil")
	local panel = xn.env.XNRTReservePanel
	T.ok("the reserve panel is shown", panel and panel:IsShown())
	W.click(xn, "Tor")
	T.check("the blade went to Tor", W.given[2] and W.given[2].to, "Tor-Stormreach")
	-- two reservers: a roll
	W.given = {}
	xn.loot = {{id = 40001}}
	W.fire(xn, "LOOT_OPENED")
	W.advance(1)
	W.click(xn, "Roll among them")
	W.advance(1)
	local to = W.given[1] and W.given[1].to
	T.ok("the helm went to one of its reservers", to == "Bob-Stormreach" or to == "Tor-Stormreach", to)
	T.ok("Ann saw the roll", table.concat(ann.chat, "\n"):find("soft reserve roll", 1, true) ~= nil)
	W.masterLooter, W.lootMethod, W.lootThreshold = nil, nil, nil
end)

T.scene("ui: the new pages open for leader and raider", function()
	local ps = T.world({"Xn:WARLOCK", "Tor:WARRIOR"})
	journal()
	local xn, tor = ps[1], ps[2]
	A(xn).CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Tor"})
	W.advance(15)
	for _, who in ipairs({xn, tor}) do
		who.env.SlashCmdList.XNRT("")
		A(who).UI.Select("reserves")
		W.advance(0.5)
		A(who).UI.Select("tools")
		W.click(who, "Lockouts")
		W.advance(0.5)
		A(who).UI.Select("raid")
		W.advance(0.5)
	end
	T.ok("reserves page lists the journal loot", (function()
		A(xn).UI.Select("reserves") W.advance(0.5)
		return W.screen(xn, xn.env.XNRTFrame):find("Warden's Helm", 1, true) ~= nil
	end)())
	T.ok("the assignment page shows the boss picture", (function()
		A(xn).UI.Select("assign") W.advance(0.5)
		W.click(xn, "Grave Warden") W.advance(0.5)
		for _, f in ipairs(xn.frames) do if f.texture and tostring(f.texture):find("UI%-EJ%-BOSS%-onyxia") and f:IsVisible() then return true end end
	end)())
end)

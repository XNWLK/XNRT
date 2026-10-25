-- XNRT test scenes, part 5: splitting a raid in two, raid log codes, the combat log, loot rules.
local function A(p) return p.X end

T.scene("split: a 20-player raid into two equally strong raids", function()
	local specs = {"Xn:WARLOCK", "Ann:PRIEST", "Gorak:WARRIOR", "Tor:WARRIOR", "Lyra:PRIEST", "Sel:PRIEST", "Fenn:DRUID", "Oak:DRUID",
		"Mo:MAGE", "Mia:MAGE", "Zed:MAGE", "Wil:WARLOCK", "Vex:WARLOCK", "Sha:SHAMAN", "Tika:SHAMAN", "Rook:ROGUE", "Nyx:ROGUE",
		"Hawk:HUNTER", "Arro:HUNTER", "Brim:WARRIOR"}
	for i = 6, #specs do specs[i] = specs[i] .. ":-" end -- only five run XNRT
	local ps = T.world(specs)
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann-Stormreach", "officer")
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.short end
	W.makeGroup(names)
	W.advance(10)
	X.SetMember(team, "Gorak-Stormreach", {class = "WARRIOR", role = "tank"})
	X.SetMember(team, "Tor-Stormreach", {class = "WARRIOR", role = "tank"})
	X.SetMember(team, "Fenn-Stormreach", {class = "DRUID", role = "healer"})
	X.SetMember(team, "Sha-Stormreach", {class = "SHAMAN", role = "healer"})
	local layoutName = X.SaveSplit(team, "Ann-Stormreach")
	local layout
	for _, l in ipairs(X.Layouts(team)) do if l.name == layoutName then layout = l end end
	T.ok("a split layout was saved", layout and layout.split ~= nil)
	local side = {}
	for g = 1, 4 do for _, n in ipairs(layout.groups[g]) do side[n] = g <= 2 and 1 or 2 end end
	T.check("I stay in raid 1", side["Xn-Stormreach"], 1)
	T.check("Ann leads raid 2", side["Ann-Stormreach"], 2)
	T.check("one tank each", (side["Gorak-Stormreach"] or 0) + (side["Tor-Stormreach"] or 0), 3)
	local s = layout.split.summary
	T.check("10 players each", s[1].players .. "/" .. s[2].players, "10/10")
	T.check("healers spread", math.abs(s[1].healer - s[2].healer) <= 1, true)
	local mages = 0
	for _, n in ipairs({"Mo-Stormreach", "Mia-Stormreach", "Zed-Stormreach"}) do if side[n] == 1 then mages = mages + 1 end end
	T.ok("mages spread", mages >= 1 and mages <= 2, mages)
	T.ok("groups 5-8 empty", #layout.groups[5] == 0 and #layout.groups[8] == 0)
	T.ok("summary text", X.SplitText(layout.split):find("Raid 2 is led by Ann", 1, true) ~= nil)
end)

T.scene("split: strength from fight reports is balanced", function()
	local ps = T.world({"Xn:WARLOCK", "A1:MAGE", "A2:MAGE", "A3:MAGE", "A4:MAGE", "A5:MAGE"})
	local X = A(ps[1])
	local team = X.CreateTeam("Night Shift")
	-- a report: A1 and A2 are strong, the rest weak
	X.EditDoc(team, "rep:test:1", function(d) d.dur = 100 d.players = {["A1-Stormreach"] = {d = 100000}, ["A2-Stormreach"] = {d = 90000},
		["A3-Stormreach"] = {d = 20000}, ["A4-Stormreach"] = {d = 20000}, ["A5-Stormreach"] = {d = 20000}, ["Xn-Stormreach"] = {d = 50000}} end)
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.name end
	local groups = X.SplitRaid(names, "A5-Stormreach", team)
	local side = {}
	for g = 1, 4 do for _, n in ipairs(groups[g]) do side[n] = g <= 2 and 1 or 2 end end
	T.ok("the two strongest are split up", side["A1-Stormreach"] ~= side["A2-Stormreach"])
end)

T.scene("log code: the second raid's log brought into my history", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE", "Cid:ROGUE"})
	local xn, ann = ps[1], ps[2]
	local X = A(xn)
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann-Stormreach", "officer")
	W.makeGroup({"Xn", "Ann", "Bob", "Cid"})
	W.advance(15)
	-- the raid splits: Ann, Bob, Cid go their own way, Ann records
	W.leave("Ann") W.leave("Bob") W.leave("Cid")
	W.makeGroup({"Ann", "Bob", "Cid"})
	W.advance(10)
	local at = A(ann).GetTeam(team.id)
	T.check("Ann's XNRT keeps the team", A(ann).Team() and A(ann).Team().id, team.id)
	A(ann).StartLogHere()
	W.advance(2)
	local key = A(ann).CurrentLogKey(at)
	T.ok("Ann records raid 2", key ~= nil)
	A(ann).AddLoot(at, key, {item = 1, name = "Barrow Tier Token: Head", q = 4, who = "Bob-Stormreach", boss = "Grave Warden"})
	A(ann).EndRaid("done")
	local code = A(ann).ExportLogCode(at, key)
	T.ok("a code", code and code:find("^XNRTLOG1:") ~= nil)
	-- Xn is not in that group: he imports the code
	T.check("Xn does not have it", team.docs[key], nil)
	local log, problem = X.ImportLogCode(team, code)
	T.check("imported without a problem", problem, nil)
	T.check("the loot came along", X.Doc(team, key).loot[1].who, "Bob-Stormreach")
	T.check("a second import changes nothing", select(2, X.ImportLogCode(team, code)), "you have this raid log already")
	T.check("a cut-off code is refused", select(2, X.ImportLogCode(team, code:sub(1, #code - 20))), "the code is damaged or cut off - copy all of it")
	-- a log recorded by a raider is refused
	local forged = A(ps[3]).ExportLogCode(A(ps[3]).GetTeam(team.id), key)
	T.ok("Bob has no copy to export", forged == nil)
	-- the list of logs ends up with both raids
	W.advance(10)
	T.ok("log list includes the imported raid", (function()
		for _, e in ipairs((X.Doc(team, "logindex") or {}).list or {}) do if e.key == key then return true end end
	end)())
end)

T.scene("log code: also comes by itself when in a group again", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local xn, ann = ps[1], ps[2]
	local X = A(xn)
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann-Stormreach", "officer")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(15)
	W.leave("Xn")
	W.advance(5)
	local at = A(ann).GetTeam(team.id)
	A(ann).StartLogHere()
	W.advance(2)
	local key = A(ann).CurrentLogKey(at)
	A(ann).EndRaid("done")
	W.advance(5)
	T.check("Xn has not got it yet", team.docs[key], nil)
	W.join("Xn")
	W.advance(30)
	T.ok("it arrived when Xn joined the group again", team.docs[key] ~= nil)
end)

T.scene("combat log: on with the raid log, off after", function()
	local ps = T.world({"Xn:WARLOCK", "Bob:MAGE"})
	local xn, bob = ps[1], ps[2]
	local X = A(xn)
	X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Bob"})
	W.advance(10)
	X.StartLogHere()
	W.advance(3)
	T.check("combat log on", xn.combatLogging, true)
	T.check("advanced combat logging on", xn.cvars.advancedCombatLogging, "1")
	T.ok("the raider's client does not log", not bob.combatLogging)
	X.EndRaid("done")
	W.advance(3)
	T.check("combat log off", xn.combatLogging, false)
	-- someone who logs by hand: XNRT leaves it alone
	xn.combatLogging = true
	X.UpdateCombatLog()
	T.check("left on when XNRT did not turn it on", xn.combatLogging, true)
end)

T.scene("loot settings: method, master looter, threshold down to grey", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local xn, ann = ps[1], ps[2]
	local X = A(xn)
	X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(10)
	W.lootMethod = 3
	X.SetLootMethod(2) -- master loot, me
	W.advance(1)
	T.check("master loot", W.lootMethod, 2)
	T.check("I am master looter", X.MasterLooterName(), "Xn-Stormreach")
	X.SetLootMethod(2, "Ann-Stormreach")
	W.advance(1)
	T.check("Ann is master looter", A(ann).MasterLooterIsMe(), true)
	T.check("seen from my side", X.MasterLooterName(), "Ann-Stormreach")
	X.SetThreshold(0)
	T.check("threshold grey", W.lootThreshold, 0)
	X.SetThreshold(1)
	T.check("threshold white", W.lootThreshold, 1)
	T.check("Ann (not leader) can't change it", A(ann).SetThreshold(4), false)
	T.check("still white", W.lootThreshold, 1)
	X.SetLootMethod(0)
	W.advance(1)
	T.check("free for all", W.lootMethod, 0)
	-- the buttons on the page
	xn.env.SlashCmdList.XNRT("")
	X.UI.Select("tools")
	W.click(xn, "Loot rules")
	W.advance(0.5)
	W.click(xn, "Free for all")
	W.click(xn, "Group loot")
	W.advance(1)
	T.check("method picked on the page", W.lootMethod, 3)
	W.lootMethod, W.masterLooter, W.lootThreshold = nil, nil, nil
end)

T.scene("loot rules: grey left, green to a player, blue to me, epic by hand", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local xn = ps[1]
	local X = A(xn)
	X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(10)
	for _, p in ipairs(ps) do p.instance = {name = "Barrow Deeps", id = 2900, size = 10, map = 2900} end
	W.items[1] = {name = "Broken Tooth", q = 0}
	W.items[2] = {name = "Linen Scrap", q = 1}
	W.items[3] = {name = "Green Belt", q = 2}
	W.items[4] = {name = "Blue Ring", q = 3}
	W.items[5] = {name = "Epic Sword", q = 4}
	W.masterLooter = "Xn-Stormreach"
	W.lootThreshold = 2
	W.given = {}
	local rules = X.S().lootRules
	rules.enabled = true
	X.SetLootRule(0, "leave") X.SetLootRule(1, "leave")
	X.SetLootRule(2, "player", "Bob-Stormreach")
	X.SetLootRule(3, "me")
	X.SetLootRule(4, "leave")
	xn.loot = {{id = 1}, {id = 2}, {id = 3}, {id = 4}, {id = 5}}
	W.fire(xn, "LOOT_OPENED")
	W.advance(1)
	local got = {}
	for _, g in ipairs(W.given) do got[#got + 1] = W.items[g.id].name .. " -> " .. W.short(g.to) end
	T.check("what was handed out", table.concat(got, ", "), "Green Belt -> Bob, Blue Ring -> Xn")
	T.ok("grey, white and the epic stay", not xn.loot[1].taken and not xn.loot[2].taken and not xn.loot[5].taken)
	-- everything to me, no master loot: picked up
	W.masterLooter = nil
	W.lootMethod = 0
	for q = 0, 5 do X.SetLootRule(q, "me") end
	W.given = {}
	xn.loot = {{id = 1}, {id = 5}}
	W.fire(xn, "LOOT_OPENED")
	W.advance(1)
	T.check("free for all: everything picked up", #W.given, 2)
	-- giving to a player without master loot is not possible: the item stays
	X.SetLootRule(4, "player", "Bob-Stormreach")
	W.given = {}
	xn.loot = {{id = 5}}
	W.fire(xn, "LOOT_OPENED")
	W.advance(1)
	T.check("no master loot: stays", #W.given, 0)
	-- the rules only work inside raids (by default)
	W.masterLooter = "Xn-Stormreach" W.lootMethod = 2
	for _, p in ipairs(ps) do p.instance = nil end
	X.SetLootRule(4, "me")
	W.given = {}
	xn.loot = {{id = 5}}
	W.fire(xn, "LOOT_OPENED")
	W.advance(1)
	T.check("outside a raid: nothing happens", #W.given, 0)
	W.lootMethod = nil
end)

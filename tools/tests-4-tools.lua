-- XNRT test scenes, part 4: the Tools tab - loot rules under master loot (as the game really does it, see
-- tools/world-masterloot.lua), ground markers, buff checks kept in the running log, the sub-tabs.
local A = T.X

W.items[30010] = {name = "Pattern of the Test", q = 2}
W.items[30011] = {name = "Shoulders of the Test", q = 3}
W.items[30012] = {name = "Ashbringer of the Test", q = 5}
W.items[30013] = {name = "Linen Scrap of the Test", q = 1}

-- a raid in Hyjal: Xn leads and is master looter; rules: epics to me, blues to Ann, greens left
local function lootRaid(specs)
	W.resetLoot()
	local ps = T.world(specs or {"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Pug Guy:ROGUE:-"})
	W.makeGroup(T.names(ps))
	W.lootMethod, W.masterLooter, W.lootThreshold = 2, "Xn Xn", 2
	W.advance(3)
	T.enter(ps, T.HYJAL)
	local X = A(ps[1])
	X.S().lootRules.enabled = true
	X.SetLootRule(4, "me")
	X.SetLootRule(3, "player", "Ann Lee")
	return ps, X
end
local function chatHas(p, text)
	local n = 0
	for _, line in ipairs(p.chat) do if line:find(text, 1, true) then n = n + 1 end end
	return n
end

T.scene("loot rules: epics to me, blues to another player, greens stay (master loot)", function()
	local ps, X = lootRaid()
	W.openLoot(ps[1], {30000, 30001, 30010, 30011, 30002})
	W.advance(4)
	local mine, ann = W.givenTo("Xn Xn"), W.givenTo("Ann Lee")
	T.check("robe (epic) to me", mine[30000], "master")
	T.check("greatsword (epic) to me", mine[30002], "master")
	T.check("bracers (blue) to Ann", ann[30001], "master")
	T.check("shoulders (blue) to Ann", ann[30011], "master")
	T.check("the green stays", #W.given, 4)
	T.check("never looted a master loot item", W.lootSlotOnMaster, nil)
	T.check("one hand-out per frame (nothing dropped)", W.gmlDropped, nil)
	T.check("the game's player list never opened", ps[1].env.MasterLooterFrame:IsShown(), false)
	T.check("counted", X.lootRuleStats.given, 4)
	W.closeLoot(ps[1])
	W.advance(5)
	T.check("nothing runs after the window closed", W.gmlCalls, 4)
end)

T.scene("loot rules: nothing is handed out when I am not the master looter", function()
	local ps, X = lootRaid()
	W.masterLooter = "Ann Lee"
	W.openLoot(ps[1], {30000, 30001})
	W.advance(4)
	T.check("nothing given", W.given, nil)
	T.check("never looted a master loot item", W.lootSlotOnMaster, nil)
	T.check("said once that I am not master looter", chatHas(ps[1], "you are not the master looter"), 1)
	W.closeLoot(ps[1])
	-- group loot: items of the threshold and better are rolled for and left alone; cheaper ones "to me" are picked up
	W.lootMethod, W.masterLooter, W.lootThreshold = 3, nil, 3
	X.SetLootRule(2, "me")
	W.openLoot(ps[1], {30000, 30010})
	W.advance(4)
	T.check("group loot: only the green picked up", W.given and #W.given, 1)
	T.check("group loot: the green", W.givenTo("Xn Xn")[30010], "self")
	T.check("group loot: said once it is rolled for", chatHas(ps[1], "is rolled for"), 1)
	W.closeLoot(ps[1])
	W.given = nil
	W.lootMethod = 2
	-- rules off: nothing at all, not even a message
	X.S().lootRules.enabled = false
	W.masterLooter = "Xn Xn"
	W.openLoot(ps[1], {30000})
	W.advance(3)
	T.check("rules off: nothing given", W.given, nil)
	W.closeLoot(ps[1])
end)

T.scene("loot rules: a late player list and every spelling of names still work", function()
	for _, style in ipairs({"dash", "first", "space", "mixed"}) do
		local ps = lootRaid()
		W.candStyle = style
		W.listDelay = 1.5
		W.openLoot(ps[1], {30000, 30001})
		W.advance(5)
		T.check(style .. ": epic to me", W.givenTo("Xn Xn")[30000], "master")
		T.check(style .. ": blue to Ann", W.givenTo("Ann Lee")[30001], "master")
		T.check(style .. ": never looted a master loot item", W.lootSlotOnMaster, nil)
		W.closeLoot(ps[1])
	end
	-- a lone first name two raid members share is never guessed
	local ps = lootRaid({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Ann Kay:MAGE"})
	W.candStyle = "first"
	W.openLoot(ps[1], {30001})
	W.advance(10)
	T.check("shared first name: nothing given", W.given, nil)
	T.check("said once that it stays", chatHas(ps[1], "could not give it to Ann Lee"), 1)
	W.closeLoot(ps[1])
end)

T.scene("loot rules: same name helper", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Ann Kay:MAGE", "Bob Ray:MAGE"})
	W.makeGroup(T.names(ps))
	W.advance(2)
	local X = A(ps[1])
	T.ok("link spelling", X.SameName("Bob-Ray", "Bob Ray"))
	T.ok("any case", X.SameName("bob ray", "Bob Ray"))
	T.ok("server label", X.SameName("Bob-Ray-" .. W.REALM, "Bob Ray"))
	T.ok("lone first name, one player has it", X.SameName("Bob", "Bob Ray"))
	T.ok("lone first name, two players have it", not X.SameName("Ann", "Ann Lee"))
	T.ok("other player", not X.SameName("Bob Ray", "Ann Lee"))
	T.ok("nil", not X.SameName(nil, "Ann Lee"))
end)

T.scene("loot rules: full bags are said once, the item stays", function()
	local ps, X = lootRaid()
	ps[2].bagsFull = true
	W.openLoot(ps[1], {30001, 30011, 30000})
	W.advance(8)
	T.check("epic still to me", W.givenTo("Xn Xn")[30000], "master")
	T.check("nothing to Ann", next(W.givenTo("Ann Lee")), nil)
	T.check("bags full said once", chatHas(ps[1], "their bags are full"), 1)
	T.ok("not tried over and over", W.gmlCalls <= 4, W.gmlCalls)
	T.ok("shown in the Tools tab list", X.lootRuleNews[1] and X.lootRuleNews[1].text:find("bags are full", 1, true) ~= nil)
	W.closeLoot(ps[1])
	-- too far away: tried again a few times, then given up, said once
	ps[2].bagsFull = nil
	ps[2].far = true
	W.openLoot(ps[1], {30001})
	W.advance(12)
	T.check("too far: said once", chatHas(ps[1], "- too far away"), 1)
	T.ok("too far: tried at most 5 times", W.gmlCalls - 4 <= 5, W.gmlCalls)
	T.check("too far: gave up once", chatHas(ps[1], "hand it out yourself"), 1)
	ps[2].far = nil
	W.closeLoot(ps[1])
end)

T.scene("loot rules: Shift, the game's player list and a loot question pause them", function()
	local ps = lootRaid()
	local xn = ps[1]
	xn.shift = true
	W.openLoot(xn, {30000})
	W.advance(3)
	T.check("Shift held: nothing", W.given, nil)
	xn.shift = false
	W.advance(2)
	T.check("Shift let go: given", W.givenTo("Xn Xn")[30000], "master")
	W.closeLoot(xn)
	-- the game's player list open (the leader hands out by hand)
	W.openLoot(xn, {30002})
	xn.env.MasterLooterFrame:Show()
	W.advance(3)
	T.check("player list open: nothing", W.givenTo("Xn Xn")[30002], nil)
	xn.env.MasterLooterFrame:Hide()
	W.advance(2)
	T.check("player list closed: given", W.givenTo("Xn Xn")[30002], "master")
	W.closeLoot(xn)
	xn.popups.CONFIRM_LOOT_DISTRIBUTION = true
	W.openLoot(xn, {30000})
	W.advance(3)
	T.check("loot question open: nothing more", #W.given, 2)
	xn.popups.CONFIRM_LOOT_DISTRIBUTION = nil
	W.closeLoot(xn)
end)

T.scene("loot rules: below the threshold only I can take it; legendary and coins are left alone", function()
	local ps, X = lootRaid()
	W.lootThreshold = 3 -- rare
	X.SetLootRule(2, "me")
	X.SetLootRule(1, "player", "Ann Lee")
	X.SetLootRule(4, "me")
	W.openLoot(ps[1], {30010, {id = 30013}, 30012, {id = 30010, bop = true}, 30000})
	W.advance(5)
	local mine = W.givenTo("Xn Xn")
	T.check("green below the threshold: picked up", mine[30010], "self")
	T.check("both greens (one asks first: confirmed)", #W.given, 3)
	T.check("epic still by master loot", mine[30000], "master")
	T.check("legendary left alone", mine[30012], nil)
	T.check("white to Ann can't work: said once", chatHas(ps[1], "only works with master loot"), 1)
	T.check("never looted a master loot item", W.lootSlotOnMaster, nil)
	T.check("the bind question was answered", ps[1].popups.LOOT_BIND, nil)
	W.closeLoot(ps[1])
	-- no group at all: "give to me" picks up
	W.resetLoot()
	local solo = T.world({"Xn Xn:WARLOCK"})
	A(solo[1]).S().lootRules.enabled = true
	A(solo[1]).S().lootRules.raidOnly = false
	A(solo[1]).SetLootRule(4, "me")
	W.openLoot(solo[1], {30000})
	W.advance(2)
	T.check("solo: picked up", W.givenTo("Xn Xn")[30000], "self")
	-- only in raids: outside nothing happens
	A(solo[1]).S().lootRules.raidOnly = true
	W.closeLoot(solo[1])
	W.given = nil
	W.openLoot(solo[1], {30002})
	W.advance(2)
	T.check("only in raids: nothing outside", W.given, nil)
end)

T.scene("loot rules: /xnrt lootdebug shows the game's raw names", function()
	local ps = lootRaid()
	ps[1].shift = true -- keep the items in the window
	W.openLoot(ps[1], {30000, 30001})
	W.advance(1)
	ps[1].env.SlashCmdList.XNRT("lootdebug")
	local all = table.concat(ps[1].chat, "\n")
	T.ok("me in quotes", all:find('me = "Xn Xn"', 1, true) ~= nil)
	T.ok("master looter", all:find("IsMasterLooter = true", 1, true) ~= nil)
	T.ok("raw candidate spelling", all:find('="Ann"', 1, true) ~= nil or all:find('="Ann-Lee"', 1, true) ~= nil or all:find('="Ann Lee"', 1, true) ~= nil, all)
	T.ok("quality per slot", all:find("quality 4", 1, true) ~= nil and all:find("quality 3", 1, true) ~= nil)
	T.ok("threshold", all:find("threshold = 2", 1, true) ~= nil)
	W.closeLoot(ps[1])
end)

T.scene("loot method: threshold set after the method changed, never in combat", function()
	local ps, X = lootRaid()
	W.lootMethod = 3
	W.lootThreshold = 2
	T.ok("set master loot with threshold rare", X.SetLootMethod(2, "Xn Xn", 3))
	W.advance(3)
	T.check("master loot", W.lootMethod, 2)
	T.check("threshold rare (set after the method)", W.lootThreshold, 3)
	T.ok("threshold set again after the game reset it", (W.thresholdCalls or 0) >= 1)
	T.ok("threshold buttons", X.SetThreshold(4))
	W.advance(2)
	T.check("threshold epic", W.lootThreshold, 4)
	-- combat: refused
	ps[1].combat = true
	T.ok("no change during combat", not X.SetThreshold(2))
	W.advance(2)
	T.check("threshold unchanged", W.lootThreshold, 4)
	ps[1].combat = false
	-- not the leader
	T.ok("Ann may not", not A(ps[2]).SetLootMethod(3))
end)

-- [[ ground markers ]]
T.scene("ground markers: secure buttons in their own window, key bindings", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup({"Xn Xn", "Ann Lee"})
	W.advance(3)
	local xn = ps[1]
	local env, X = xn.env, A(xn)
	local bar = env.XNRTGroundMarkers
	T.ok("window built at login", bar ~= nil)
	T.ok("hidden at first", bar and not bar:IsShown())
	T.ok("its own window, not inside the main one", bar and bar.parent == env.UIParent)
	local icons = {6, 4, 3, 7, 1, 2, 5, 8} -- the game's WORLD_MARKER1..8 icons
	for i = 1, 8 do
		local b = env["XNRTGroundMarker" .. i]
		T.ok("button " .. i, b ~= nil)
		if b then
			T.check("button " .. i .. " secure", b.template, "SecureActionButtonTemplate")
			T.check("button " .. i .. " type", b:GetAttribute("type"), "worldmarker")
			T.check("button " .. i .. " marker", b:GetAttribute("marker"), tostring(i))
			T.check("button " .. i .. " left = place", b:GetAttribute("action1"), "set")
			T.check("button " .. i .. " right = remove", b:GetAttribute("action2"), "clear")
			T.check("button " .. i .. " parent", b.parent, bar)
		end
		T.check("marker " .. i .. " icon", X.GROUND_MARKERS[i].icon, icons[i])
		T.ok("binding name " .. i, type(env["BINDING_NAME_CLICK XNRTGroundMarker" .. i .. ":LeftButton"]) == "string")
	end
	local clear = env.XNRTGroundMarkerClear
	T.check("clear all: macro", clear and clear:GetAttribute("type"), "macro")
	T.check("clear all: text", clear and clear:GetAttribute("macrotext"), "/cwm all")
	T.ok("clear all binding name", type(env["BINDING_NAME_CLICK XNRTGroundMarkerClear:LeftButton"]) == "string")
	T.ok("binding header", type(env.BINDING_HEADER_XNRTGROUND) == "string")
	-- shown from the Tools tab, remembered
	env.SlashCmdList.XNRT("")
	X.UI.ToolsPage("ground")
	W.advance(0.5)
	W.click(xn, "Show the ground marker window")
	T.ok("shown", bar:IsShown())
	T.ok("remembered", X.S().groundShown)
	T.ok("button text changes", W.findButton(xn, "Hide the ground marker window") ~= nil)
	-- not during combat
	xn.combat = true
	T.ok("not hidden during combat", not X.ShowGroundMarkers(false))
	T.ok("still shown", bar:IsShown())
	xn.combat = false
	W.fire(xn, "PLAYER_REGEN_ENABLED")
	T.ok("hidden after combat", not bar:IsShown())
	-- who may place them, in plain words
	X.UI.Refresh(true)
	T.ok("leader told he can", W.screen(xn, env.XNRTFrame):find("you can place ground markers", 1, true) ~= nil)
	local ann = ps[2]
	ann.env.SlashCmdList.XNRT("")
	A(ann).UI.ToolsPage("ground")
	W.advance(0.5)
	T.ok("raider told she can't", W.screen(ann, ann.env.XNRTFrame):find("You can't place ground markers now", 1, true) ~= nil)
	W.group.assist["Ann Lee"] = true
	A(ann).UI.Refresh(true)
	T.ok("assist told she can", W.screen(ann, ann.env.XNRTFrame):find("you can place ground markers", 1, true) ~= nil)
end)

T.scene("ground markers: in a party everyone may place them", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup({"Xn Xn", "Ann Lee"}, false)
	W.advance(3)
	local ann = ps[2]
	ann.env.SlashCmdList.XNRT("")
	A(ann).UI.ToolsPage("ground")
	W.advance(0.5)
	T.ok("party: everyone can", W.screen(ann, ann.env.XNRTFrame):find("In a party everyone", 1, true) ~= nil)
end)

-- [[ buff check ]]
T.scene("buff check: on a ready check, kept in the running log", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray"})
	W.advance(3)
	local X, Y, Z = A(ps[1]), A(ps[2]), A(ps[3])
	ps[2].auras = {"Flask of Supreme Power", "Well Fed", "Power Word: Fortitude", "Arcane Intellect"}
	-- no log: the check runs, nothing is stored
	W.fireGroup("READY_CHECK", "Xn Xn", 30)
	T.ok("leader checked", X.lastBuffCheck ~= nil)
	T.check("raider did not check", Z.lastBuffCheck, nil)
	T.ok("leader told who misses what", chatHas(ps[1], "Missing Flask") == 1)
	local log = X.StartLog()
	W.fireGroup("READY_CHECK", "Xn Xn", 30)
	T.check("one check in the log", #(log.prep or {}), 1)
	local check = log.prep and log.prep[1]
	T.check("kind", check and check.kind, "buffs")
	T.ok("Bob misses a flask", check and check.missing["Bob Ray"] and check.missing["Bob Ray"]:find("Flask", 1, true) ~= nil)
	T.check("Ann has everything", check and check.missing["Ann Lee"], nil)
	-- an assist checks too, in her own log
	W.group.assist["Ann Lee"] = true
	local annLog = Y.StartLog()
	W.fireGroup("READY_CHECK", "Xn Xn", 30)
	T.check("assist's log", #(annLog.prep or {}), 1)
	-- the setting off
	X.S().buffCheckOnReady = false
	W.fireGroup("READY_CHECK", "Xn Xn", 30)
	T.check("setting off: no new check", #log.prep, 2)
	X.S().buffCheckOnReady = true
	-- only the last 12
	for i = 1, 14 do X.BuffCheck() end
	T.check("last 12 kept", #log.prep, 12)
	-- preparation over the logs
	X.AssignLog("Xn raid")
	X.StopLog()
	local prep = X.PrepOf("Xn raid", "Bob Ray")
	T.check("12 checks", prep.checks, 12)
	T.check("missed a flask 12 times", prep.missed.Flask, 12)
	T.check("Ann always ready", next(X.PrepOf(nil, "Ann Lee").missed), nil)
	-- consumables: my own list, counted, kept in the log
	ps[1].bags = {{id = 30010, count = 3}}
	X.SetConsumableList({"Pattern of the Test", "Major Mana Potion"})
	local log2 = X.StartLog()
	X.AskConsumables()
	W.advance(10)
	T.check("my count", X.consumables["Xn Xn"].counts["Pattern of the Test"], 3)
	T.ok("Bob answered", X.consumables["Bob Ray"] ~= nil)
	T.check("consumable check in the log", log2.prep and log2.prep[1] and log2.prep[1].kind, "cons")
	X.StopLog()
end)

-- [[ the Tools tab ]]
T.scene("tools tab: every sub-tab builds and redraws without errors", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Pug Guy:ROGUE:-"})
	W.resetLoot()
	W.makeGroup(T.names(ps))
	W.lootMethod, W.masterLooter = 2, "Xn Xn"
	W.advance(15)
	ps[1].saved = {{"Hyjal Summit", 3 * 86400, 2, 5}}
	W.fire(ps[1], "UPDATE_INSTANCE_INFO")
	W.advance(5)
	for _, p in ipairs({ps[1], ps[3]}) do
		local X = A(p)
		p.env.SlashCmdList.XNRT("")
		X.UI.Select("tools")
		W.advance(0.5)
		for _, label in ipairs({"Buffs & consumables", "Timers & marks", "Ground markers", "Loot rules", "Lockouts", "Who has XNRT"}) do
			W.click(p, label)
			W.advance(0.3)
			X.UI.Refresh(true)
		end
		T.ok(p.short .. ": window open", p.env.XNRTFrame:IsShown())
	end
	local xn = ps[1]
	local X = A(xn)
	-- loot rules page: leader sees the group settings, master loot shown
	X.UI.ToolsPage("loot")
	W.advance(0.3)
	local screen = W.screen(xn, xn.env.XNRTFrame)
	T.ok("master loot (you)", screen:find("master loot (you)", 1, true) ~= nil, screen)
	T.ok("threshold warning", screen:find("Poor and Common as threshold have not been tried", 1, true) ~= nil)
	W.click(xn, "Everything to me")
	T.check("everything to me", X.S().lootRules[4].act, "me")
	T.check("legendary has no rule row", X.S().lootRules[5].act, "leave")
	-- lockouts page lists the saved raid
	X.UI.ToolsPage("locks")
	W.advance(0.3)
	T.ok("lockout shown", W.screen(xn, xn.env.XNRTFrame):find("saved 2/5", 1, true) ~= nil)
	-- who has XNRT
	X.UI.ToolsPage("versions")
	W.advance(0.3)
	T.ok("3 of 4 have XNRT", W.screen(xn, xn.env.XNRTFrame):find("3 of 4 have XNRT", 1, true) ~= nil)
	-- buff page after a check
	X.UI.ToolsPage("checks")
	W.click(xn, "Buff check")
	W.advance(0.3)
	T.ok("buff results listed", W.screen(xn, xn.env.XNRTFrame):find("Flask", 1, true) ~= nil)
	-- timers page: mark order box opens
	X.UI.ToolsPage("marks")
	W.advance(0.3)
	W.click(xn, "Mark order...")
	T.ok("pull button", W.findButton(xn, "Pull 10") ~= nil)
end)

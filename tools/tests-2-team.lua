-- XNRT test scenes, part 2: the Team tab - raid groups sorted and moved, layouts, splitting a raid, team names and the
-- Start / Stop / Assign log buttons. The stand-in raid behaves like the game's (tools/world-roster.lua): the order inside
-- a group is the order of raid indexes, a player entering a group does NOT go to its end.
local A = T.X

-- lets the mover work until it is done (or `seconds` pass); returns the seconds it took
local function settle(X, seconds)
	local t = 0
	while t < (seconds or 120) do
		W.advance(1)
		t = t + 1
		if not X.MoverBusy() then return t end
	end
	return t
end
local function chat(p) return table.concat(p.chat, "\n") end
-- clicks the newest visible button with that text (a menu item rather than a group place with the same name)
local function clickLast(p, text)
	for i = #p.frames, 1, -1 do
		local f = p.frames[i]
		if f.kind == "Button" and f.scripts.OnClick and f:IsVisible() and f.label and tostring(f.label.text or ""):find(text, 1, true) then
			return f:Click()
		end
	end
	error("no menu item " .. text)
end
-- the groups as the game shows them, with the player at raid index 1 put first in their group (the mover never moves
-- that player for the order)
local function expected(groups)
	local first = W.members()[1]
	local out = {}
	for g = 1, 8 do
		out[g] = {}
		local list = groups[g] or {}
		if X_CONTAINS(list, first) then out[g][1] = first end
		for _, n in ipairs(list) do if n ~= first then out[g][#out[g] + 1] = n end end
	end
	return out
end
local function same(a, b)
	for g = 1, 8 do
		if #(a[g] or {}) ~= #(b[g] or {}) then return false end
		for i = 1, #(a[g] or {}) do if a[g][i] ~= b[g][i] then return false end end
	end
	return true
end
local function show(groups)
	local out = {}
	for g = 1, 8 do if #groups[g] > 0 then out[#out + 1] = table.concat(groups[g], ", ") end end
	return table.concat(out, " | ")
end

-- [[ the bug from the game ]] "it was infinitely swapping 2 people to the same spot": moving a player out of a group
-- and back in does not change their place, so the old way never got there and moved the same two players over and over
T.scene("team: sorting a group never swaps forever (the bug from the game)", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Mo Fire:MAGE", "Sha Man:SHAMAN", "Mia Frost:MAGE", "Wil Shadow:WARLOCK",
		"Ann Lee:PRIEST", "Tor Axe:WARRIOR", "Rook Knife:ROGUE", "Hawk Eye:HUNTER", "Oak Leaf:DRUID"})
	local xn = ps[1]
	local X = A(xn)
	X.SetClassOrder({"WARRIOR", "ROGUE", "HUNTER", "DRUID", "WARLOCK", "MAGE", "SHAMAN", "PRIEST"})
	W.makeGroup(T.names(ps))
	W.advance(3)
	T.check("before", W.groupClasses(1), "WARLOCK MAGE SHAMAN MAGE WARLOCK")
	W.moves, W.commands = 0, 0
	T.ok("sort starts", X.SortRaidGroups())
	local took = settle(X, 120)
	T.ok("the mover stopped by itself", not X.MoverBusy())
	T.ok("quickly (seconds)", took <= 20, took)
	T.check("group 1: warlock warlock mage mage shaman", W.groupClasses(1), "WARLOCK WARLOCK MAGE MAGE SHAMAN")
	T.check("group 2 sorted too", W.groupClasses(2), "WARRIOR ROGUE HUNTER DRUID PRIEST")
	T.ok("Xn stays first (raid index 1)", W.groups()[1][1] == "Xn Xn", W.layout())
	T.ok("few moves", W.commands <= 30, W.commands)
	T.ok("said it is done", chat(xn):find("raid groups arranged", 1, true) ~= nil, chat(xn))
	-- sorting again moves nobody
	W.moves, W.commands = 0, 0
	X.SortRaidGroups()
	settle(X, 30)
	T.check("nothing moved the second time", W.commands, 0)
	T.ok("says so", chat(xn):find("already as wanted", 1, true) ~= nil)
end)

T.scene("team: a caster group sorted warlock warlock mage mage shaman (five players, no other group)", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Mo Fire:MAGE", "Sha Man:SHAMAN", "Mia Frost:MAGE", "Wil Shadow:WARLOCK"})
	local X = A(ps[1])
	X.SetClassOrder({"WARLOCK", "MAGE", "SHAMAN"})
	T.check("class order kept on this computer", ps[1].env.XNRTDB.classOrder[1], "WARLOCK")
	W.makeGroup(T.names(ps))
	W.advance(3)
	T.check("before", W.layout(), "Xn Xn Mo Fire Sha Man Mia Frost Wil Shadow")
	W.commands = 0
	X.SortRaidGroups()
	settle(X, 120)
	T.ok("the mover stopped by itself", not X.MoverBusy())
	T.check("after", W.layout(), "Xn Xn Wil Shadow Mia Frost Mo Fire Sha Man")
	T.ok("bounded number of moves", W.commands <= 20, W.commands)
end)

T.scene("team: a full 20-player raid sorted by class", function()
	local ps = T.world(T.raidOf(20, {"Xn Xn:WARLOCK"}, 3))
	local X = A(ps[1])
	W.makeGroup(T.names(ps))
	W.advance(3)
	local want = expected(X.SortedGroups(W.groups()))
	W.commands = 0
	X.SortRaidGroups()
	local took = settle(X, 180)
	T.ok("the mover stopped by itself", not X.MoverBusy())
	T.ok("every group sorted", same(W.groups(), want), show(W.groups()) .. "  wanted: " .. show(want))
	T.ok("nobody changed group", #W.groups()[1] == 5 and #W.groups()[4] == 5 and #W.groups()[5] == 0)
	T.ok("in a few rounds", took <= 40, took)
	T.ok("bounded number of moves", W.commands <= 80, W.commands)
end)

T.scene("team: a layout applied when every group is full (needs swaps), 20 and 40 players", function()
	for _, n in ipairs({20, 40}) do
		local ps = T.world(T.raidOf(n, {"Xn Xn:WARLOCK"}, 2))
		local X = A(ps[1])
		W.makeGroup(T.names(ps))
		W.advance(3)
		-- a layout by class order: almost everyone changes group
		local all = {}
		for _, p in ipairs(ps) do all[#all + 1] = p.name end
		X.SaveLayout("By class", X.AutoLayout(all))
		local target = X.GetLayout("By class").groups
		W.commands = 0
		X.ApplyLayout("By class")
		local took = settle(X, 300)
		T.ok(n .. ": the mover stopped by itself", not X.MoverBusy())
		local want = expected(target)
		T.ok(n .. ": every group and order as the layout", same(W.groups(), want), show(W.groups()) .. "  wanted: " .. show(want))
		T.ok(n .. ": rounds stay under the limit", X.MoverRound() <= X.MOVER_MAX_ROUNDS and took < 120, took)
		T.ok(n .. ": bounded number of moves", W.commands <= n * 5, W.commands)
	end
end)

T.scene("team: combat holds the mover", function()
	local ps = T.world(T.raidOf(20, {"Xn Xn:WARLOCK"}, 3))
	local X = A(ps[1])
	W.makeGroup(T.names(ps))
	W.advance(3)
	-- nothing is sent while somebody fights
	ps[7].combat = true
	W.commands = 0
	T.check("taken, but waiting", X.SortRaidGroups(), true)
	T.check("nothing sent", W.commands, 0)
	T.ok("says why", chat(ps[1]):find("in combat", 1, true) ~= nil)
	X.StopMover()
	ps[7].combat = false
	-- started, then a pull
	local all = {}
	for _, p in ipairs(ps) do all[#all + 1] = p.name end
	X.ApplyGroups(X.AutoLayout(all))
	T.ok("moving", X.MoverBusy())
	ps[12].combat = true
	W.advance(10)
	T.ok("says who is in combat", chat(ps[1]):find("in combat: P12 Test", 1, true) ~= nil, chat(ps[1]))
	local after = W.commands
	W.advance(30)
	T.check("no moves during the fight", W.commands, after)
	W.advance(100)
	T.ok("given up when the fight goes on", not X.MoverBusy())
	T.check("no moves after the stop", W.commands, after)
end)

T.scene("team: a raider without lead cannot move anyone; an assist can", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Wil Shadow:WARLOCK", "Mo Fire:MAGE", "Tor Axe:WARRIOR"})
	W.makeGroup(T.names(ps))
	W.advance(3)
	local bob = ps[3]
	W.commands = 0
	T.check("Bob may not sort", A(bob).SortRaidGroups(), false)
	T.check("Bob may not apply groups", A(bob).ApplyGroups({{"Tor Axe"}, {"Bob Ray"}}), false)
	T.check("nothing sent", W.commands, 0)
	-- the game refuses his moves anyway
	bob.env.SetRaidSubgroup(2, 3)
	T.check("the game ignores a raider", W.group.sub["Ann Lee"], 1)
	-- the Team tab: Sort is greyed out, clicking players moves nobody
	A(bob).UI.Toggle("team")
	W.advance(1)
	local sort = W.findButton(bob, "Sort by class")
	T.ok("Sort greyed out for Bob", sort and sort.disabled, sort)
	W.click(bob, "Wil Shadow")
	W.click(bob, "Tor Axe")
	W.advance(5)
	T.check("still nothing sent", W.commands, 0)
	-- an assist may
	W.group.assist["Ann Lee"] = true
	W.rosterChanged()
	W.advance(3)
	local ann = ps[2]
	A(ann).SetClassOrder({"WARRIOR", "WARLOCK", "MAGE", "PRIEST"})
	T.ok("Ann (assist) may sort", A(ann).SortRaidGroups())
	settle(A(ann), 60)
	T.check("sorted by Ann", W.groupClasses(1), "WARLOCK WARLOCK MAGE MAGE PRIEST")
end)

T.scene("team: the mover always stops, also when the game does not do what is expected", function()
	for _, model in ipairs({"frozen", "groupsOnly", "endFirst"}) do
		local ps = T.world(T.raidOf(20, {"Xn Xn:WARLOCK"}, 2))
		local X = A(ps[1])
		W.makeGroup(T.names(ps))
		W.advance(3)
		W.rosterModel = model
		W.commands = 0
		local all = {}
		for _, p in ipairs(ps) do all[#all + 1] = p.name end
		X.ApplyGroups(X.AutoLayout(all))
		local took = settle(X, 600)
		T.ok(model .. ": stopped by itself", not X.MoverBusy(), took)
		T.ok(model .. ": within the round limit", X.MoverRound() <= X.MOVER_MAX_ROUNDS)
		T.ok(model .. ": bounded number of moves", W.commands <= 200, W.commands)
		T.ok(model .. ": said something plain", chat(ps[1]):find("raid groups", 1, true) ~= nil or chat(ps[1]):find("stopped moving players", 1, true) ~= nil, chat(ps[1]))
		if model == "frozen" then T.ok("frozen: the game did not move anyone", chat(ps[1]):find("did not move anyone", 1, true) ~= nil, chat(ps[1])) end
		local after = W.commands
		W.advance(60)
		T.check(model .. ": nothing more sent", W.commands, after)
	end
end)

T.scene("team: layouts are saved on this computer, applied and deleted", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Wil Shadow:WARLOCK", "Mo Fire:MAGE", "Tor Axe:WARRIOR", "Rook Knife:ROGUE"})
	local X = A(ps[1])
	W.makeGroup(T.names(ps))
	W.advance(3)
	local name = X.SaveLayout("Thursday", {{"Xn Xn", "Tor Axe", "Ann Lee"}, {"Bob Ray", "Wil Shadow", "Mo Fire", "Rook Knife"}})
	T.check("saved", name, "Thursday")
	T.ok("in XNRTDB.layouts", ps[1].env.XNRTDB.layouts.Thursday ~= nil)
	T.check("listed", X.Layouts()[1].name, "Thursday")
	T.check("six players in a group are cut to five", #X.GetLayout(X.SaveLayout("Big", {{"a", "b", "c", "d", "e", "f"}})).groups[1], 5)
	X.DeleteLayout("Big")
	X.ApplyLayout("Thursday")
	settle(X, 60)
	T.check("applied", W.layout(), "Xn Xn Tor Axe Ann Lee | Bob Ray Wil Shadow Mo Fire Rook Knife")
	-- the Team tab shows it and Apply / Delete work through the buttons
	X.UI.Toggle("team")
	W.advance(1)
	W.click(ps[1], "View: the raid now")
	W.click(ps[1], "Layout: Thursday")
	W.advance(1)
	T.ok("layout shown", W.findButton(ps[1], "Layout: Thursday") ~= nil and W.findButton(ps[1], "Apply to raid") ~= nil)
	W.click(ps[1], "Delete")
	T.ok("asked first", ps[1].env.XNRTConfirm:IsShown() and X.GetLayout("Thursday") ~= nil)
	ps[1].env.XNRTConfirm.ok:Click()
	W.advance(1)
	T.check("deleted", X.GetLayout("Thursday"), nil)
	T.ok("back to the raid view", W.findButton(ps[1], "View: the raid now") ~= nil)
	-- Save as layout through the button
	W.click(ps[1], "Save as layout")
	ps[1].env.XNRTDialog.line:SetText("Friday")
	ps[1].env.XNRTDialog.ok:Click()
	W.advance(1)
	T.ok("saved from the raid", X.GetLayout("Friday") and X.GetLayout("Friday").groups[2][4] == "Rook Knife")
end)

T.scene("team: split a 20-player raid into two equally strong raids", function()
	local specs = {"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Gorak Stone:WARRIOR", "Tor Axe:WARRIOR", "Lyra Light:PRIEST", "Sel Dawn:PRIEST",
		"Fenn Moss:DRUID", "Oak Leaf:DRUID", "Mo Fire:MAGE", "Mia Frost:MAGE", "Zed Spark:MAGE", "Wil Shadow:WARLOCK", "Vex Void:WARLOCK",
		"Sha Man:SHAMAN", "Tika Tide:SHAMAN", "Rook Knife:ROGUE", "Nyx Dusk:ROGUE", "Hawk Eye:HUNTER", "Arro Bow:HUNTER", "Brim Stone:WARRIOR"}
	for i = 6, #specs do specs[i] = specs[i] .. ":-" end -- only five run XNRT
	local ps = T.world(specs)
	local X = A(ps[1])
	W.makeGroup(T.names(ps))
	W.advance(5)
	X.SetRole("Gorak Stone", "tank")
	X.SetRole("Tor Axe", "tank")
	X.SetRole("Fenn Moss", "healer")
	X.SetRole("Sha Man", "healer")
	-- strength from the fight reports of my logs: Mo and Mia are strong
	ps[1].env.XNRTDB.logs.old = {id = "old", started = 1, stopped = 2, bosses = {}, loot = {}, att = {}, kills = 1,
		reps = {{boss = "Rage", dur = 100, players = {["Mo Fire"] = {d = 200000}, ["Mia Frost"] = {d = 190000}, ["Zed Spark"] = {d = 20000}}}}}
	T.ok("strength read from the logs", X.PlayerStrength("Mo Fire") == 2000, X.PlayerStrength("Mo Fire"))
	local name = X.SaveSplit("Ann Lee")
	local layout = X.GetLayout(name)
	T.ok("a split layout was saved", layout and layout.split ~= nil)
	local side = {}
	for g = 1, 4 do for _, n in ipairs(layout.groups[g]) do side[n] = g <= 2 and 1 or 2 end end
	T.check("I stay in raid 1", side["Xn Xn"], 1)
	T.check("Ann leads raid 2", side["Ann Lee"], 2)
	T.ok("one tank each", side["Gorak Stone"] ~= side["Tor Axe"])
	T.ok("the two strongest are split up", side["Mo Fire"] ~= side["Mia Frost"])
	local s = layout.split.summary
	T.check("10 players each", s[1].players .. "/" .. s[2].players, "10/10")
	T.ok("healers spread", math.abs(s[1].healer - s[2].healer) <= 1, s[1].healer .. "/" .. s[2].healer)
	T.ok("groups 5-8 empty", #layout.groups[5] == 0 and #layout.groups[8] == 0)
	T.ok("summary text", X.SplitText(layout.split):find("Raid 2 is led by Ann Lee", 1, true) ~= nil, X.SplitText(layout.split))
	-- through the Team tab: Split into two raids..., pick the leader of raid 2
	X.UI.Toggle("team")
	W.advance(1)
	ps[1].env.XNRTDB.layouts = {}
	W.click(ps[1], "Split into two raids...")
	clickLast(ps[1], "Tor Axe") -- in the menu (not his place in the groups)
	W.advance(1)
	local made = X.Layouts()[1]
	T.ok("split made from the tab", made and made.split and made.split.lead2 == "Tor Axe")
	T.ok("the split is shown", W.screen(ps[1], ps[1].env.XNRTFrame):find("Raid 2 is led by Tor Axe", 1, true) ~= nil)
end)

T.scene("team: roles from the player menu, the game, or the class", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Tor Axe:WARRIOR", "Mo Fire:MAGE"})
	ps[3].combatRole = "TANK"
	local X = A(ps[1])
	W.makeGroup(T.names(ps))
	W.advance(3)
	T.check("priest heals by default", X.SplitRole("Ann Lee"), "healer")
	T.check("the game says tank", X.SplitRole("Tor Axe"), "tank")
	T.check("others deal damage", X.SplitRole("Mo Fire"), "damage")
	X.UI.Toggle("team")
	W.advance(1)
	W.findButton(ps[1], "Mo Fire"):Click("RightButton")
	W.click(ps[1], "Healer")
	W.advance(1)
	T.check("set from the menu", X.RoleOf("Mo Fire"), "healer")
	T.check("used for the split", X.SplitRole("Mo Fire"), "healer")
	W.findButton(ps[1], "Mo Fire"):Click("RightButton")
	W.click(ps[1], "No role set")
	T.check("taken off again", X.RoleOf("Mo Fire"), nil)
end)

T.scene("team: click two players in the Team tab to swap them", function()
	local ps = T.world(T.raidOf(10, {"Xn Xn:WARLOCK", "Mo Fire:MAGE"}, 2))
	local X = A(ps[1])
	W.makeGroup(T.names(ps))
	W.advance(3)
	X.UI.Toggle("team")
	W.advance(1)
	local last = W.groups()[2][3]
	W.click(ps[1], "Mo Fire")
	W.click(ps[1], last)
	settle(X, 60)
	T.check("Mo is in group 2", W.group.sub["Mo Fire"], 2)
	T.check("and in the third place there", W.groups()[2][3], "Mo Fire")
	T.check("the other one took Mo's place", W.groups()[1][2], last)
end)

T.scene("team: team names and the Start / Stop / Assign log buttons", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	local xn = ps[1]
	local X = A(xn)
	W.makeGroup(T.names(ps))
	W.advance(3)
	X.UI.Toggle("team")
	W.advance(1)
	local P = X.UI.tabs.team.panel
	T.ok("Start log ready", not W.findButton(xn, "Start log").disabled)
	T.ok("Stop log greyed out without a log", W.findButton(xn, "Stop log").disabled)
	T.ok("Assign log greyed out without a log", W.findButton(xn, "Assign log").disabled)
	T.ok("no teams yet", W.screen(xn, P):find("No teams yet", 1, true) ~= nil)
	-- start: Assign log waits for a team
	W.click(xn, "Start log")
	W.advance(1)
	local log = X.ActiveLog()
	T.ok("log running", log ~= nil)
	T.ok("combat log on", xn.combatLogging)
	T.ok("Start log greyed out while it runs", W.findButton(xn, "Start log").disabled)
	T.ok("Stop log ready", not W.findButton(xn, "Stop log").disabled)
	T.ok("Assign log waits for a team", W.findButton(xn, "Assign log").disabled)
	T.ok("the line says no team yet", W.screen(xn, P):find("none yet", 1, true) ~= nil)
	-- team names: typed and added
	for _, n in ipairs({"Sesori raid 1", "Xn raid", "Sesori raid 2", "PUG"}) do
		P.teamBox:SetText(n)
		W.click(xn, "Add")
	end
	W.advance(1)
	T.check("four team names", #X.TeamNames(), 4)
	T.check("an empty name is not added", (function() P.teamBox:SetText("  ") W.click(xn, "Add") return #X.TeamNames() end)(), 4)
	-- pick a team, assign
	W.click(xn, "Xn raid")
	W.advance(1)
	T.ok("Assign log ready", not W.findButton(xn, "Assign log").disabled)
	W.click(xn, "Assign log")
	W.advance(1)
	T.check("assigned", log.team, "Xn raid")
	local screen = W.screen(xn, P)
	T.ok("the line shows the team", screen:find("Team: |cffffd100Xn raid", 1, true) ~= nil, screen)
	T.ok("the line shows the combat log", screen:find("Combat log: |cff33ff33on", 1, true) ~= nil)
	W.advance(125)
	T.ok("the line shows how long it runs", W.screen(xn, P):find("for 2:0", 1, true) ~= nil, W.screen(xn, P))
	-- rename the team: the log moves along
	W.click(xn, "Rename")
	xn.env.XNRTDialog.line:SetText("Xn's raid")
	xn.env.XNRTDialog.ok:Click()
	W.advance(1)
	T.check("renamed on the log", log.team, "Xn's raid")
	-- stop
	W.click(xn, "Stop log")
	W.advance(1)
	T.check("no log running", X.ActiveLog(), nil)
	T.ok("combat log off", not xn.combatLogging)
	T.ok("Stop log greyed out again", W.findButton(xn, "Stop log").disabled)
	T.ok("Start log ready again", not W.findButton(xn, "Start log").disabled)
	-- remove: a name without logs goes at once, one with logs asks first
	W.click(xn, "PUG")
	W.click(xn, "Remove")
	W.advance(1)
	T.check("PUG removed", X.Contains(X.TeamNames(), "PUG"), nil)
	W.click(xn, "Xn's raid")
	W.click(xn, "Remove")
	T.ok("asked first", xn.env.XNRTConfirm:IsShown() and X.Contains(X.TeamNames(), "Xn's raid"))
	xn.env.XNRTConfirm.ok:Click()
	W.advance(1)
	T.check("removed from the list", X.Contains(X.TeamNames(), "Xn's raid"), nil)
	T.check("the log stays", #X.Logs(), 1)
	T.check("the log has no team now", log.team, nil)
	-- a raider uses the same buttons for their own log
	A(ps[3]).UI.Toggle("team")
	W.advance(1)
	W.click(ps[3], "Start log")
	T.ok("Bob logs for himself", A(ps[3]).ActiveLog() ~= nil and X.ActiveLog() == nil)
end)

-- XNRT test scenes, part 4: WoW Forever's "First Last" names, team switching, the loot dialog, mark order, summons.
local function A(p) return p.X end

T.scene("names: Forever's first name + surname everywhere", function()
	T.regional = true
	local ps = T.world({"John Hank:WARLOCK", "Ann Vale:PRIEST", "Bob:MAGE", "Tor Ironside:WARRIOR"})
	T.regional = false
	local john, ann, bob, tor = ps[1], ps[2], ps[3], ps[4]
	local X = A(john)
	T.check("my name is first + surname", X.Me(), "John Hank")
	T.check("Bob has no surname", A(bob).Me(), "Bob")
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann Vale", "officer")
	W.makeGroup({"John Hank", "Ann Vale", "Bob", "Tor Ironside"})
	W.advance(15)
	local at = A(ann).GetTeam(team.id)
	T.ok("Ann joined (messages arrive as 'John Hank-Realm')", at ~= nil)
	T.check("Ann sees John as leader", at and A(ann).Role(at, "John Hank"), "leader")
	T.check("Ann is officer", at and A(ann).MyRole(at), "officer")
	T.check("raid roster names", A(bob).Raid()[1].name, "John Hank")
	T.check("in my group by full name", X.InMyGroup("Tor Ironside"), true)
	-- assignments name the right player
	X.AddRow(team, "r", "b", "Main tank", 8, {"Tor Ironside"})
	X.SetUpNext(team, "r", "b")
	W.advance(10)
	local tt = A(tor).GetTeam(team.id)
	T.check("Tor's assignment", tt and A(tor).MyAssignments(tt, "r", "b")[1].task, "Main tank")
	-- loot lines with a surname
	W.items[19019] = {name = "Thunderfury", q = 5}
	T.check("loot line parsed", (A(john).ParseLoot("Ann Vale receives loot: " .. W.link(19019) .. ".")), "Ann Vale")
	T.check("own loot line", (A(john).ParseLoot("You receive loot: " .. W.link(19019) .. ".")), "John Hank")
	-- sign-ups pasted with two-part names, any case
	local n = X.ImportSignupText("john hank warlock\nAnn Vale - Priest - Healer\nTor Ironside warrior tank tentative\nBob mage bench\n")
	T.check("4 sign-ups", n, 4)
	local s = X.Signups()
	T.check("two-part name, capitalised", s.list[1].name, "John Hank")
	T.check("class after the name", s.list[1].class, "WARLOCK")
	T.check("name with dashes around the class", s.list[2].name, "Ann Vale")
	T.check("status read", s.list[3].status, "maybe")
	T.check("one-part name", s.list[4].name, "Bob")
	-- a typed name finds the player
	local names = {"John Hank", "Johanna Reed", "Ann Vale"}
	T.check("first name is enough when only one matches", X.ResolveName("ann", names), "Ann Vale")
	T.check("whole name, any case", X.ResolveName("john hank", names), "John Hank")
	T.check("two players start with 'jo': nobody", X.ResolveName("jo", names), nil)
	-- the summon list targets by raid slot, not by name
	tor.zone = "Barrens"
	local list = X.SummonList()
	T.ok("summon target is a unit token", list[1] and list[1].unit and list[1].unit:find("^raid%d") ~= nil, list[1] and list[1].unit)
	-- consumables answer to one player only (over the group channel)
	W.items[13444] = {name = "Major Mana Potion", q = 1}
	ann.bags = {{id = 13444, count = 7}}
	X.AskConsumables()
	W.advance(5)
	T.check("Ann's answer reached John", X.consumables["Ann Vale"] and X.consumables["Ann Vale"].counts["Major Mana Potion"], 7)
	T.check("Bob did not keep Ann's answer", A(bob).consumables["Ann Vale"], nil)
end)

T.scene("team: a second team can be picked while in the raid", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local X = A(ps[1])
	local first = X.CreateTeam("Night Shift")
	X.SetRole(first, "Ann-Stormreach", "officer")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(15)
	local second = X.CreateTeam("Alt Run")
	T.check("the new team is in use", X.Team().id, second.id)
	X.SetActiveTeam(first.id)
	T.check("switched back", X.Team().id, first.id)
	X.SetActiveTeam(second.id)
	T.check("and to the new one again", X.Team().id, second.id)
	W.advance(15)
	T.check("Bob's XNRT also knows both teams", #A(ps[3]).Teams(), 2)
	-- a raider whose last team has no leader here follows the team led in this group
	A(ps[3]).SetActiveTeam(first.id)
	T.check("Bob: the team you picked, its leader is here", A(ps[3]).Team().id, first.id)
end)

T.scene("ui: add loot with two boxes, mark order list, summon list toggle", function()
	local ps = T.world({"Xn:WARLOCK", "John Hank:WARRIOR", "Ann:PRIEST"})
	local xn = ps[1]
	local X = A(xn)
	local team = X.CreateTeam("Night Shift")
	W.makeGroup({"Xn", "John Hank", "Ann"})
	W.advance(15)
	X.StartLogHere()
	W.advance(2)
	xn.env.SlashCmdList.XNRT("")
	X.UI.Select("raid")
	W.advance(0.5)
	W.click(xn, "Add loot...")
	local d = xn.env.XNRTDialog2
	T.ok("the dialog has two boxes", d and d.box1 and d.box2)
	d.box1:SetText("Thunderfury")
	d.box2:SetText("john")
	d.ok:Click()
	W.advance(1)
	local log = X.CurrentLog()
	T.check("item from the first box", log.loot[1] and log.loot[1].name, "Thunderfury")
	T.check("'john' became the raid's John Hank", log.loot[1] and log.loot[1].who, "John Hank-Stormreach")
	-- mark order: untick skull, move cross down
	X.UI.Select("tools")
	W.click(xn, "Timers, invites, marks")
	W.advance(0.5)
	W.click(xn, "Mark order...")
	local before = table.concat(X.S().markOrder, ",")
	T.check("default order", before, "8,7,6,5,4,3,2,1")
	-- the first row is Skull: untick it
	local box
	for _, f in ipairs(xn.frames) do if f.rows and f.rows[1] and f.rows[1].use then box = f end end
	box.rows[1].use:Click()
	T.check("skull no longer used", table.concat(X.S().markOrder, ","), "7,6,5,4,3,2,1")
	box.rows[1].down:Click()
	T.check("cross moved down one", table.concat(X.S().markOrder, ","), "6,7,5,4,3,2,1")
	-- summon list: show, then hide with the same button
	W.click(xn, "Show the summon list")
	W.advance(0.5)
	T.ok("summon list shown", xn.env.XNRTSummonFrame and xn.env.XNRTSummonFrame:IsShown())
	W.click(xn, "Hide the summon list")
	W.advance(0.5)
	T.ok("summon list hidden", not xn.env.XNRTSummonFrame:IsShown())
end)

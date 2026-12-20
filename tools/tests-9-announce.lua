-- XNRT test scenes, part 9: saying assigned loot in chat. Assign -> ONE line from the player who pressed it, to RAID in a
-- raid / PARTY in a party: "[Item] has been assigned to Bob Ray for BiS" (BiS / Upgrade / Offspec / the Other text;
-- "." after a pass or no answer). Plain loot says nothing; test items are plain text; blocked chat waits and goes out
-- in order later; the setting announceAssign (Loot tab checkbox) turns it off.
-- The stand-in world records SendChatMessage in p.said ("RAID: text") and blocks chat while p.instance is set
-- (C_ChatInfo.InChatMessagingLockdown), see tools/world.lua.
local A = T.X

W.items[30010] = {name = "Cloak of the Test", q = 4}
W.items[30011] = {name = "Ring of the Test", q = 4}
W.items[30012] = {name = "Helm of the Test", q = 4}
W.items[30013] = {name = "Boots of the Test", q = 4}
W.items[30014] = {name = "Wand of the Test", q = 4}

-- Xn Xn leads, Ann Lee assists, the rest are raiders; raid = false makes a party
local function group(raid)
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Fox:HUNTER", "Dan Oak:ROGUE"})
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.short end
	W.makeGroup(names, raid)
	W.group.assist["Ann Lee"] = true
	W.advance(15)
	return ps
end
-- an item of Xn's (real link, like the loot message's), given out to the group
local function giveOut(xn, id)
	local X = A(xn)
	local it = X.AddLootItem({item = id, name = W.items[id].name, q = 4, link = W.link(id), who = "Xn Xn"})
	X.GiveOut(it)
	W.advance(2)
	return it
end
local function said(p) return p.said or {} end
local function nobodyElseSaid(ps, title)
	for i = 2, #ps do T.check(title .. ": " .. ps[i].short .. " sends nothing", #said(ps[i]), 0) end
end

T.scene("announce: assigned loot says the item, the winner and the button they pressed", function()
	local ps = group()
	local xn, ann, bob, cat, dan = ps[1], ps[2], ps[3], ps[4], ps[5]
	local X = A(xn)
	local its = {}
	for i, id in ipairs({30010, 30011, 30012, 30013, 30014}) do its[i] = giveOut(xn, id) end
	A(bob).Answer(its[1].u, "bis")
	A(cat).Answer(its[2].u, "upgrade")
	A(dan).Answer(its[3].u, "offspec")
	A(ann).Answer(its[4].u, "other", "pvp")
	A(bob).Answer(its[5].u, "pass")
	W.advance(3)
	T.check("nothing said before Assign", #said(xn), 0)
	X.AssignLoot(its[1], "Bob Ray")
	W.advance(1)
	T.check("one line after the first Assign", #said(xn), 1)
	T.check("BiS", said(xn)[1], "RAID: " .. W.link(30010) .. " has been assigned to Bob Ray for BiS")
	X.AssignLoot(its[2], "Cat Fox")
	W.advance(1)
	X.AssignLoot(its[3], "Dan Oak")
	W.advance(1)
	X.AssignLoot(its[4], "Ann Lee")
	W.advance(1)
	-- Bob passed on the wand, Dan never answered on it
	X.AssignLoot(its[5], "Bob Ray")
	W.advance(1)
	local wand2 = giveOut(xn, 30014)
	X.AssignLoot(wand2, "Dan Oak")
	W.advance(3)
	T.check("Upgrade", said(xn)[2], "RAID: " .. W.link(30011) .. " has been assigned to Cat Fox for Upgrade")
	T.check("Offspec", said(xn)[3], "RAID: " .. W.link(30012) .. " has been assigned to Dan Oak for Offspec")
	T.check("Other: the text they typed", said(xn)[4], "RAID: " .. W.link(30013) .. " has been assigned to Ann Lee for pvp")
	T.check("passed: no reason", said(xn)[5], "RAID: " .. W.link(30014) .. " has been assigned to Bob Ray.")
	T.check("no answer: no reason", said(xn)[6], "RAID: " .. W.link(30014) .. " has been assigned to Dan Oak.")
	T.check("one line per Assign", #said(xn), 6)
	nobodyElseSaid(ps, "raid")
	T.check("Bob still knows he won", A(bob).lootSession[its[1].u].w, "Bob Ray")
end)

T.scene("announce: only the one who pressed Assign sends (an assist assigning Xn's item)", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	A(xn).SetLootAssists(true) -- assists may assign (tests-12-lootrights.lua)
	local it = giveOut(xn, 30010)
	A(bob).Answer(it.u, "upgrade")
	W.advance(3)
	A(ann).AssignLoot(A(ann).lootSession[it.u], "Bob Ray")
	W.advance(3)
	T.check("Ann sends one line", #said(ann), 1)
	T.check("Ann's line", said(ann)[1], "RAID: " .. W.link(30010) .. " has been assigned to Bob Ray for Upgrade")
	T.check("Xn (the giver) sends nothing", #said(xn), 0)
	T.check("Bob sends nothing", #said(bob), 0)
	T.check("Xn knows the winner", A(xn).lootSession[it.u].w, "Bob Ray")
end)

T.scene("announce: loot looted without Give out / Assign says nothing; a party gets PARTY", function()
	local ps = group()
	local xn = ps[1]
	A(xn).StartLog()
	A(ps[2]).StartLog()
	T.loot("Xn Xn", 30010)
	T.loot("Bob Ray", 30011)
	W.advance(5)
	T.check("the drops are logged", #A(xn).ActiveLog().loot, 2)
	for _, p in ipairs(ps) do T.check("plain loot: " .. p.short .. " sends nothing", #said(p), 0) end
	-- given out but not assigned: nothing either
	local e = A(xn).ActiveLog().loot[1]
	A(xn).GiveOut(e, A(xn).ActiveLog())
	A(ps[3]).Answer(e.u, "bis")
	W.advance(3)
	T.check("given out, not assigned: nothing", #said(xn), 0)
	-- a party: PARTY, never SAY / YELL / GUILD
	ps = group(false)
	xn = ps[1]
	T.ok("a party, not a raid", not xn.env.IsInRaid() and xn.env.IsInGroup())
	local it = giveOut(xn, 30012)
	A(ps[4]).Answer(it.u, "offspec")
	W.advance(3)
	A(xn).AssignLoot(it, "Cat Fox")
	W.advance(1)
	T.check("party line", said(xn)[1], "PARTY: " .. W.link(30012) .. " has been assigned to Cat Fox for Offspec")
	T.check("once", #said(xn), 1)
	nobodyElseSaid(ps, "party")
	-- alone (not in a group): nothing, no error
	ps = T.world({"Xn Xn:WARLOCK"})
	local solo = A(ps[1])
	local it2 = solo.AddLootItem({item = 30013, name = "Boots of the Test", q = 4, link = W.link(30013), who = "Xn Xn"})
	solo.AssignLoot(it2, "Xn Xn")
	W.advance(2)
	T.check("solo: nothing said", #said(ps[1]), 0)
end)

T.scene("announce: blocked chat waits and goes out in order; old lines are dropped", function()
	local ps = group()
	local xn, bob, cat = ps[1], ps[3], ps[4]
	local X = A(xn)
	local a, b, c = giveOut(xn, 30010), giveOut(xn, 30011), giveOut(xn, 30012)
	A(bob).Answer(a.u, "bis")
	A(cat).Answer(b.u, "upgrade")
	W.advance(3)
	-- the game blocks addon chat (the stand-in: inside an instance)
	xn.instance = T.HYJAL
	T.ok("chat is blocked", xn.env.C_ChatInfo.InChatMessagingLockdown())
	X.AssignLoot(a, "Bob Ray")
	X.AssignLoot(b, "Cat Fox")
	X.AssignLoot(c, "Dan Oak")
	W.advance(30)
	T.check("nothing while blocked", #said(xn), 0)
	-- allowed again: all three, in order, 0.3 s apart
	xn.instance = nil
	W.fire(xn, "PLAYER_REGEN_ENABLED")
	W.advance(1.05)
	T.check("the first goes out after combat", #said(xn), 1)
	W.advance(0.31)
	T.check("the second 0.3 s later", #said(xn), 2)
	W.advance(3)
	T.check("all three", #said(xn), 3)
	T.check("first in order", said(xn)[1], "RAID: " .. W.link(30010) .. " has been assigned to Bob Ray for BiS")
	T.check("second in order", said(xn)[2], "RAID: " .. W.link(30011) .. " has been assigned to Cat Fox for Upgrade")
	T.check("third in order", said(xn)[3], "RAID: " .. W.link(30012) .. " has been assigned to Dan Oak.")
	-- without any event: the few-second check finds chat allowed again
	local d = giveOut(xn, 30013)
	xn.instance = T.HYJAL
	X.AssignLoot(d, "Bob Ray")
	W.advance(10)
	T.check("still blocked", #said(xn), 3)
	xn.instance = nil
	W.advance(4)
	T.check("sent by the check every few seconds", said(xn)[4], "RAID: " .. W.link(30013) .. " has been assigned to Bob Ray.")
	-- blocked for more than 15 minutes: dropped, never sent late
	local e = giveOut(xn, 30014)
	xn.instance = T.HYJAL
	X.AssignLoot(e, "Cat Fox")
	W.advance(16 * 60)
	xn.instance = nil
	W.advance(10)
	T.check("a line older than 15 minutes is dropped", #said(xn), 4)
	-- and nothing keeps running afterwards: a new line goes out at once
	local f = giveOut(xn, 30010)
	X.AssignLoot(f, "Cat Fox")
	T.check("a new line goes out at once", #said(xn), 5)
	nobodyElseSaid(ps, "blocked")
end)

T.scene("announce: the setting turns it off (Loot tab checkbox); test items are plain text, no made-up link", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	T.check("on by default", X.S().announceAssign, true)
	-- the checkbox in the Loot tab
	xn.env.SlashCmdList.XNRT("")
	X.UI.Select("loot")
	W.advance(0.5)
	local box = W.findButton(xn, "Say assigned loot in raid chat")
	T.ok("the Loot tab has the checkbox", box ~= nil)
	T.check("shown checked", box and box:GetChecked(), true)
	box.checked = false -- a click flips it, then OnClick runs
	box:Click()
	T.check("unticked: setting off", X.S().announceAssign, false)
	local it = giveOut(xn, 30010)
	A(bob).Answer(it.u, "bis")
	W.advance(3)
	X.AssignLoot(it, "Bob Ray")
	W.advance(3)
	T.check("setting off: nothing said", #said(xn), 0)
	T.check("still assigned", A(bob).lootSession[it.u].w, "Bob Ray")
	box.checked = true
	box:Click()
	T.check("ticked again: setting on", X.S().announceAssign, true)
	-- a test item (Test tab): its name as plain text, never a link the game might refuse
	local fake = X.FakeDrop()
	T.ok("a test item", fake and fake.test == true)
	X.GiveOut(fake)
	W.advance(2)
	A(bob).Answer(fake.u, "other", "for my alt")
	W.advance(3)
	X.AssignLoot(fake, "Bob Ray")
	W.advance(1)
	T.check("test item line", said(xn)[1], "RAID: [Onyxia Tooth Pendant] (test item) has been assigned to Bob Ray for my alt")
	T.ok("no link in it", not tostring(said(xn)[1]):find("|H", 1, true))
	-- a real item without a link of its own: the game's link; unknown to the game: [name]
	local plain = X.AddLootItem({item = 30011, name = "Ring of the Test", q = 4, who = "Xn Xn"})
	X.AssignLoot(plain, "Bob Ray")
	W.advance(1)
	T.check("the game's link", said(xn)[2], "RAID: " .. W.link(30011) .. " has been assigned to Bob Ray.")
	local unknown = X.AddLootItem({item = 99998, name = "Mystery Blade", q = 4, link = "[Mystery Blade]", who = "Xn Xn"})
	X.AssignLoot(unknown, "Bob Ray")
	W.advance(1)
	T.check("no usable link: [name]", said(xn)[3], "RAID: [Mystery Blade] has been assigned to Bob Ray.")
end)

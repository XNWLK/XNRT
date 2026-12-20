-- XNRT test scenes, part 12: who may give out loot, "Give out all", "Pass all" asking first, and "Hide assigned".
-- Giving out, assigning and closing items for the raid is for the raid leader (party leader) and the master looter;
-- assists only when the raid leader ticks "Assists can give out and assign" in the Loot tab (off by default). The
-- leader's tick reaches everyone with XNRT (LR, and LS after a /reload or a late join); everyone refuses GO / AS / CX
-- from players who may not give out loot.
local A = T.X

-- Xn Xn leads, Ann Lee assists, Bob Ray and Cat Fox are raiders; raid = false makes a party
local function group(raid)
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Fox:HUNTER"})
	W.resetLoot()
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.short end
	W.makeGroup(names, raid)
	if raid ~= false then W.group.assist["Ann Lee"] = true end
	W.advance(15)
	return ps
end
local function rows(p)
	local f = A(p).UI.lootPopup
	local out = {}
	if f and f:IsShown() then
		for _, r in ipairs(f.rows) do if r:IsShown() then out[#out + 1] = r end end
	end
	return out
end
local function rowFor(p, name)
	for _, r in ipairs(rows(p)) do if tostring(r.name:GetText()):find(name, 1, true) then return r end end
end
local function openTab(p, tab)
	if not p.env.XNRTFrame or not p.env.XNRTFrame:IsShown() then p.env.SlashCmdList.XNRT("") end
	A(p).UI.Select(tab)
	W.advance(0.5)
end
local function screen(p) return W.screen(p, p.env.XNRTFrame) end
local function has(s, text) return tostring(s or ""):find(text, 1, true) ~= nil end
local function button(p, text) return W.findButton(p, text) end
-- a tick box clicked like a mouse would (the click flips it first)
local function tick(p, text)
	local c = W.findButton(p, text)
	if not c then error("no tick box '" .. text .. "' for " .. p.short) end
	if c.disabled then return false end
	c:SetChecked(not c:GetChecked())
	c:Click()
	W.advance(0.2)
	return true
end
local function confirmShown(p) return p.env.XNRTConfirm ~= nil and p.env.XNRTConfirm:IsShown() end
local function confirmText(p) return confirmShown(p) and tostring(p.env.XNRTConfirm.text:GetText()) or nil end
local function answerOf(p, u, name)
	local it = A(p).lootSession[u]
	local a = it and it.a and it.a[name]
	return a and a.c or nil
end
local function selectedName(p)
	local v = A(p).UI.LootSelected()
	return v and v.name or nil
end
-- n made-up items into the giver's running log, a second apart (the Loot tab lists the newest first)
local function addItems(p, n, from)
	local X = A(p)
	local out = {}
	for i = from or 1, (from or 1) + n - 1 do
		out[#out + 1] = select(1, X.AddLootItem({item = 40000 + i, name = string.format("Test Relic %02d", i), q = 4, who = p.short}))
		W.advance(1)
	end
	return out
end

T.scene("loot rights: off by default - an assist may not give out, assign or close; the master looter may", function()
	local ps = group()
	local xn, ann, bob, cat = ps[1], ps[2], ps[3], ps[4]
	local X = A(xn)
	T.check("off by default", X.S().lootAssists, false)
	T.ok("the raid leader may give out", X.CanGiveLoot())
	T.ok("an assist may not", not A(ann).CanGiveLoot())
	T.ok("an assist still leads otherwise (sorting, timers)", A(ann).CanLead())
	local it = X.GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4})
	W.advance(3)
	local u = it.u
	T.ok("Bob has the popup", rowFor(bob, "Robe of Unseen Whispers") ~= nil)
	T.check("Ann's Give out is refused", A(ann).GiveOut({item = 30002, name = "Ashen Greatsword", q = 4}), false)
	T.check("Ann's Assign is refused", A(ann).AssignLoot(A(ann).lootSession[u], "Ann Lee"), false)
	T.ok("Ann is told who may", has(table.concat(ann.chat, "\n"), "only the raid leader or the master looter can"))
	-- her messages sent anyway are ignored by everyone
	A(ann).Send({k = "GO", u = "Ann Lee#1-1", i = 30002, n = "Ashen Greatsword", q = 4, by = "Ann Lee"})
	A(ann).Send({k = "AS", u = u, w = "Ann Lee", i = 30000, n = "Robe of Unseen Whispers", q = 4, by = "Xn Xn"})
	A(ann).Send({k = "CX", u = u})
	W.advance(3)
	T.check("her give out is ignored", A(bob).lootSession["Ann Lee#1-1"], nil)
	T.ok("no popup for it", rowFor(bob, "Ashen Greatsword") == nil)
	T.check("her assign is ignored (Xn)", X.lootSession[u].w, nil)
	T.check("her assign is ignored (Bob)", A(bob).lootSession[u].w, nil)
	T.ok("her close is ignored", rowFor(bob, "Robe of Unseen Whispers") ~= nil)
	-- her Loot tab: the buttons greyed out, the tick box shows the leader's choice and cannot be changed
	openTab(ann, "loot")
	A(ann).UI.LootSelect(u)
	T.ok("Ann's Give out is greyed out", not button(ann, "Give out"):IsEnabled())
	T.ok("Ann's Assign is greyed out", not button(ann, "Assign"):IsEnabled())
	T.ok("Ann's Give out all is greyed out", not button(ann, "Give out all"):IsEnabled())
	T.ok("Ann's tick box is greyed out", not button(ann, "Assists can give out and assign"):IsEnabled())
	T.ok("and not ticked", not button(ann, "Assists can give out and assign"):GetChecked())
	T.ok("the state line says who gives out", has(screen(ann), "Given out - waiting for answers.") or has(screen(ann), "the raid leader or the master looter"))
	T.check("her Remove only changes her list", A(ann).LootRemoveKind({u = u, it = A(ann).lootSession[u]}), "openOther")
	-- master loot with Cat as master looter (not leader, not assist): Cat may
	W.lootMethod, W.masterLooter = 2, "Cat Fox"
	T.ok("everyone sees Cat as master looter", X.IsMasterLooterName("Cat Fox") and A(bob).IsMasterLooterName("Cat Fox"))
	T.ok("Cat sees herself", A(cat).IsMasterLooterName("Cat Fox"))
	T.ok("Bob is not", not X.IsMasterLooterName("Bob Ray"))
	T.ok("Cat may give out", A(cat).CanGiveLoot())
	local it2 = A(cat).GiveOut({item = 30002, name = "Ashen Greatsword", q = 4})
	T.ok("Cat gives out", it2 ~= false)
	W.advance(3)
	T.ok("Bob gets Cat's item", rowFor(bob, "Ashen Greatsword") ~= nil)
	T.ok("Xn too", A(xn).lootSession[it2.u] ~= nil)
	T.ok("Cat assigns", A(cat).AssignLoot(A(cat).lootSession[u], "Bob Ray") ~= false)
	W.advance(3)
	T.check("Cat's assign counts", X.lootSession[u].w, "Bob Ray")
	T.check("Bob knows", A(bob).lootSession[u].w, "Bob Ray")
	T.ok("Ann still may not", not A(ann).CanGiveLoot())
	-- not master loot any more: Cat may not
	W.lootMethod = 3
	T.ok("group loot: Cat may not", not A(cat).CanGiveLoot())
	T.ok("nobody is master looter", not X.IsMasterLooterName("Cat Fox"))
	T.check("Cat's give out refused", A(cat).GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4}), false)
	W.resetLoot()
end)

T.scene("loot rights: in a party the party leader and the master looter give out", function()
	local ps = group(false)
	local xn, ann, bob = ps[1], ps[2], ps[3]
	T.ok("the party leader may", A(xn).CanGiveLoot())
	T.ok("Ann may not", not A(ann).CanGiveLoot())
	W.lootMethod, W.masterLooter = 2, "Bob Ray"
	T.ok("Bob as master looter may (his own view)", A(bob).CanGiveLoot())
	T.ok("Xn sees Bob as master looter", A(xn).IsMasterLooterName("Bob Ray"))
	T.ok("Ann sees Bob as master looter", A(ann).IsMasterLooterName("Bob Ray"))
	T.ok("Ann is not", not A(xn).IsMasterLooterName("Ann Lee"))
	local it = A(bob).GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4})
	W.advance(3)
	T.ok("Ann gets Bob's item", rowFor(ann, "Robe of Unseen Whispers") ~= nil)
	T.ok("in a party the tooltip names the party leader", has(A(ann).LootGiversText(), "party leader"))
	T.ok("the item", it ~= false)
	W.resetLoot()
end)

T.scene("loot rights: the raid leader's tick box reaches the raid; only the leader changes it; reload, late join, new leader", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	-- only the raid leader can change it
	T.check("Ann cannot change it", A(ann).SetLootAssists(true), false)
	openTab(ann, "loot")
	T.check("Ann's tick box takes no clicks", tick(ann, "Assists can give out and assign"), false)
	T.check("still off for Ann", A(ann).LootAssistsOn(), false)
	-- Xn ticks it in his Loot tab
	openTab(xn, "loot")
	T.ok("Xn's tick box is on", button(xn, "Assists can give out and assign"):IsEnabled())
	tick(xn, "Assists can give out and assign")
	T.check("Xn's choice is saved", X.S().lootAssists, true)
	W.advance(2)
	T.ok("Ann learned it", A(ann).LootAssistsOn())
	T.ok("Bob learned it", A(bob).LootAssistsOn())
	T.ok("Ann's box shows it ticked", button(ann, "Assists can give out and assign"):GetChecked())
	T.ok("still greyed out for her", not button(ann, "Assists can give out and assign"):IsEnabled())
	-- now Ann gives out and assigns
	T.ok("Ann may give out", A(ann).CanGiveLoot())
	T.ok("Bob (no assist) still may not", not A(bob).CanGiveLoot())
	local it = A(ann).GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4})
	T.ok("Ann gives out", it ~= false)
	W.advance(3)
	T.ok("Bob gets Ann's item", rowFor(bob, "Robe of Unseen Whispers") ~= nil)
	A(ann).UI.LootSelect(it.u)
	T.ok("Ann's Assign is on", button(ann, "Assign"):IsEnabled())
	A(ann).AssignLoot(it, "Bob Ray")
	W.advance(3)
	T.check("Xn accepts Ann's assign", X.lootSession[it.u].w, "Bob Ray")
	-- a /reload with nothing saved: Ann asks and the leader answers with the tick box
	ann.env.XNRTDB.lootRights = nil
	local ann2 = W.reload(ann)
	T.check("nothing known right after the reload", A(ann2).LootAssistsOn(), false)
	W.advance(15)
	T.ok("after the reload Ann knows it again", A(ann2).LootAssistsOn())
	-- a player joining late learns it too
	local dan = W.newPlayer("Dan Cole", "SHAMAN")
	W.join("Dan Cole")
	W.advance(15)
	T.ok("Dan learned it when joining", A(dan).LootAssistsOn())
	-- Xn unticks it: everyone follows
	X.SetLootAssists(false)
	W.advance(2)
	T.check("off again for Ann", A(ann2).LootAssistsOn(), false)
	T.check("off again for Dan", A(dan).LootAssistsOn(), false)
	T.check("Ann's Give out refused again", A(ann2).GiveOut({item = 30002, name = "Ashen Greatsword", q = 4}), false)
	-- leading passes to Ann (her own choice: off), Xn becomes an assist; Xn's old tick does not count any more
	X.SetLootAssists(true)
	W.advance(2)
	W.group.leader = "Ann Lee"
	W.group.assist["Xn Xn"] = true
	W.rosterChanged()
	W.advance(5)
	T.ok("Ann leads now", A(ann2).CanGiveLoot() and A(ann2).CanSetLootAssists())
	T.ok("Xn's tick box is greyed out now", not X.CanSetLootAssists())
	T.check("Bob follows Ann's choice (off)", A(bob).LootAssistsOn(), false)
	T.ok("Xn (assist now) may not give out", not X.CanGiveLoot())
	A(ann2).SetLootAssists(true)
	W.advance(2)
	T.ok("Ann allows assists: Xn may", X.CanGiveLoot())
	T.ok("Dan follows too", A(dan).LootAssistsOn())
end)

T.scene("loot rights: Give out all gives out every open item at once; 12 reach the raiders' popups in order", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	local items = addItems(xn, 12)
	local log = X.ActiveLog()
	-- one given out already, one assigned already: neither is given out again
	X.GiveOut(items[1], log)
	X.AssignLoot(items[2], "Ann Lee", log)
	W.advance(3)
	openTab(xn, "loot")
	T.check("ten items are open", #X.LootOpenRows(), 10)
	T.ok("Xn's Give out all is on", button(xn, "Give out all"):IsEnabled())
	openTab(ann, "loot")
	T.ok("Ann's Give out all is greyed out (box off)", not button(ann, "Give out all"):IsEnabled())
	T.check("Ann's Give out all gives nothing", A(ann).GiveOutAll(), 0)
	local sent = W.sent
	W.click(xn, "Give out all")
	T.ok("no question asked", not confirmShown(xn))
	T.check("nothing open any more", #X.LootOpenRows(), 0)
	W.advance(0.5)
	T.ok("Give out all greys out", not button(xn, "Give out all"):IsEnabled())
	T.check("the assigned one keeps its winner", X.lootSession[items[2].u].w, "Ann Lee")
	W.advance(10)
	T.ok("ten more messages went out", W.sent - sent >= 10)
	-- Bob: 11 open items, 5 shown, the rest waiting, oldest first
	T.check("Bob has 11 items waiting", #A(bob).lootPopup, 11)
	T.check("five rows shown", #rows(bob), 5)
	T.ok("the rest is waiting", has(A(bob).UI.lootPopup.more:GetText(), "6 more items"))
	local order = {}
	for _, u in ipairs(A(bob).lootPopup) do order[#order + 1] = A(bob).lootSession[u].n:sub(-2) end
	T.check("in the order they dropped", table.concat(order, ","), "01,03,04,05,06,07,08,09,10,11,12")
	T.ok("the assigned one is not in Bob's popup", A(bob).lootSession[items[2].u] == nil or A(bob).lootSession[items[2].u].w ~= nil)
	T.check("Ann has them too", #A(ann).lootPopup, 11)

	-- Pass all asks first; No does nothing
	W.advance(0.6)
	local f = A(bob).UI.lootPopup
	f.passAll:Click()
	T.ok("Pass all asks", has(confirmText(bob), "Pass on all 5 items?") and has(confirmText(bob), "Are you sure?"), confirmText(bob))
	T.check("Yes", bob.env.XNRTConfirm.ok:GetText(), "Yes")
	T.check("No", bob.env.XNRTConfirm.no:GetText(), "No")
	T.check("nothing passed while asking", answerOf(bob, items[1].u, "Bob Ray"), nil)
	bob.env.XNRTConfirm.no:Click()
	T.ok("the question is gone", not confirmShown(bob))
	T.check("No passes nothing", answerOf(bob, items[1].u, "Bob Ray"), nil)
	T.check("still five rows", #rows(bob), 5)
	-- Yes passes exactly the five shown
	f.passAll:Click()
	bob.env.XNRTConfirm.ok:Click()
	for _, i in ipairs({1, 3, 4, 5, 6}) do T.check("passed: " .. items[i].name, answerOf(bob, items[i].u, "Bob Ray"), "pass") end
	T.check("not shown, not passed", answerOf(bob, items[7].u, "Bob Ray"), nil)
	T.check("the next five show", #rows(bob), 5)
	T.ok("one more waiting", has(f.more:GetText(), "1 more item"))
	-- while the question is open, one of the shown items is assigned and Bob answers another: Yes passes only the rest
	W.advance(0.6)
	f.passAll:Click()
	T.ok("asks again", confirmShown(bob))
	X.AssignLoot(items[7], "Ann Lee", log)
	A(bob).Answer(items[8].u, "bis")
	W.advance(3)
	bob.env.XNRTConfirm.ok:Click()
	T.check("the assigned one is not passed", answerOf(bob, items[7].u, "Bob Ray"), nil)
	T.check("Bob's own answer stays", answerOf(bob, items[8].u, "Bob Ray"), "bis")
	T.check("the others are passed", answerOf(bob, items[9].u, "Bob Ray"), "pass")
	W.advance(3)
	T.check("Xn sees Bob's passes", answerOf(xn, items[10].u, "Bob Ray"), "pass")
	T.check("the last item shows", #rows(bob), 1)
	-- the popup goes away while the question is open: Yes does not fail
	W.advance(0.6)
	f.passAll:Click()
	X.AssignLoot(items[12], "Ann Lee", log)
	W.advance(3)
	T.check("the popup closed", #rows(bob), 0)
	bob.env.XNRTConfirm.ok:Click()
	T.check("nothing passed for the assigned item", answerOf(bob, items[12].u, "Bob Ray"), nil)
end)

T.scene("loot rights: Hide assigned hides only assigned rows, is saved over a /reload, the selection stays valid", function()
	local ps = group()
	local xn = ps[1]
	local X = A(xn)
	X.StartLog()
	local items = addItems(xn, 4) -- listed newest first: 04, 03, 02, 01
	local log = X.ActiveLog()
	X.AssignLoot(items[2], "Bob Ray", log)
	W.advance(2)
	openTab(xn, "loot")
	T.ok("off by default: the assigned row shows", has(screen(xn), "Test Relic 02"))
	tick(xn, "Hide assigned")
	T.check("saved", X.S().lootHideAssigned, true)
	local s = screen(xn)
	T.ok("the assigned row is hidden", not has(s, "Test Relic 02"), s)
	T.ok("the others show", has(s, "Test Relic 01") and has(s, "Test Relic 03") and has(s, "Test Relic 04"))
	T.ok("the tick box counts the hidden rows", has(s, "Hide assigned") and has(s, "(1)"))
	-- the picked row gets assigned: hidden, the row in its place is picked
	X.UI.LootSelectEntry(items[4])
	T.check("04 picked", selectedName(xn), "Test Relic 04")
	X.AssignLoot(items[4], "Ann Lee", log)
	W.advance(1)
	T.ok("04 is hidden now", not has(screen(xn), "Test Relic 04"))
	T.check("the next row is picked", selectedName(xn), "Test Relic 03")
	-- the last shown row: the one before is picked
	X.UI.LootSelectEntry(items[1])
	X.AssignLoot(items[1], "Ann Lee", log)
	W.advance(1)
	T.check("the row before is picked", selectedName(xn), "Test Relic 03")
	X.AssignLoot(items[3], "Cat Fox", log)
	W.advance(1)
	T.check("nothing left to pick", selectedName(xn), nil)
	T.ok("the list says why it is empty", has(screen(xn), "All 4 items are assigned"), screen(xn))
	T.ok("Remove is greyed out", not button(xn, "Remove"):IsEnabled())
	-- a /reload keeps it
	local xn2 = W.reload(xn)
	W.advance(10)
	T.check("still on after the reload", A(xn2).S().lootHideAssigned, true)
	openTab(xn2, "loot")
	T.ok("still hidden after the reload", not has(screen(xn2), "Test Relic 0"), screen(xn2))
	-- untick: all back
	tick(xn2, "Hide assigned")
	s = screen(xn2)
	T.ok("all four back", has(s, "Test Relic 01") and has(s, "Test Relic 02") and has(s, "Test Relic 03") and has(s, "Test Relic 04"), s)
end)

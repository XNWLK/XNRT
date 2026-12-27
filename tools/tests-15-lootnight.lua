-- XNRT test scenes, part 15: what goes wrong with loot on a long raid night. Items of an earlier raid, alts, a giver who
-- reloads or crashes, late joiners, notes typed while rows move, items added by hand, two winners in a row, items that
-- go to nobody, and players who still have version 0.3.7 (its messages are sent by hand here).
local A = T.X
for i = 1, 3 do W.items[33000 + i] = {name = "Trinket " .. ("ABC"):sub(i, i), q = 4} end
W.items[33010] = {name = "Never Seen Blade", q = 3, uncached = true, loadAfter = 0.5, class = 2, sub = 15, loc = "INVTYPE_WEAPON"}

local TRIO = {"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"}
-- the first player leads; Ann Lee assists
local function group(list)
	local ps = T.world(list or TRIO)
	W.resetLoot()
	W.trade, W.trades, W.far = nil, 0, {}
	W.makeGroup(T.names(ps))
	W.group.assist["Ann Lee"] = true
	W.advance(15)
	return ps
end
local function has(s, text) return tostring(s or ""):find(text, 1, true) ~= nil end
local function popped(p)
	local out = {}
	local f = A(p).UI.lootPopup
	if f and f:IsShown() then
		for _, r in ipairs(f.rows) do if r:IsShown() then out[#out + 1] = A(p).lootSession[r.u].n end end
	end
	return table.concat(out, ", ")
end
local function answerOf(p, u, name)
	local it = A(p).lootSession[u]
	local a = it and it.a and it.a[name]
	return a and (a.c .. (a.x and (":" .. a.x) or "")) or nil
end
local function openTab(p)
	if not p.env.XNRTFrame or not p.env.XNRTFrame:IsShown() then p.env.SlashCmdList.XNRT("") end
	A(p).UI.Select("loot")
	W.advance(0.5)
end
local function screen(p) return W.screen(p, p.env.XNRTFrame) end
local function chatHas(p, text) return has(table.concat(p.chat, "\n"), text) end
-- Xn loots item id with his log running; returns the log entry
local function drop(xn, id)
	if not A(xn).ActiveLog() then A(xn).StartLog() end
	T.loot(xn.short, id)
	W.advance(1)
	local loot = A(xn).ActiveLog().loot
	return loot[#loot], A(xn).ActiveLog()
end
local function disband()
	W.group = nil
	W.fireAll("GROUP_ROSTER_UPDATE")
end
local function names(list) local out = {} for _, e in ipairs(list) do out[#out + 1] = e.name .. ">" .. tostring(e.winner) end return table.concat(out, ", ") end

T.scene("lootnight: a second raid the same evening gets nothing of the first one", function()
	local ps = group({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Cat Fox:HUNTER", "Dan Cole:MAGE"})
	local xn, ann, cat, dan = ps[1], ps[2], ps[3], ps[4]
	W.makeGroup({"Xn Xn", "Ann Lee"})
	W.advance(10)
	local X = A(xn)
	local open, log = drop(xn, 30000)
	local given = drop(xn, 30002)
	X.GiveOut(open, log)
	X.GiveOut(given, log)
	W.advance(3)
	X.AssignLoot(given, "Ann Lee", log)
	X.StopLog()
	disband()
	W.advance(2 * 3600)
	T.check("Xn's own popup closed with the raid", popped(xn), "")
	W.makeGroup({"Xn Xn", "Cat Fox", "Dan Cole"})
	A(cat).StartLog()
	X.StartLog()
	W.advance(40)
	T.check("Cat: no popup of the first raid", popped(cat), "")
	T.check("Dan: no popup of the first raid", popped(dan), "")
	T.check("Cat's new log stays empty", names(A(cat).ActiveLog().loot), "")
	-- Xn corrects a winner of the first raid: his own log only
	X.AssignLoot(X.lootSession[given.u], "Xn Xn")
	W.advance(3)
	T.check("the first log has the new winner", given.winner, "Xn Xn")
	T.check("nobody else hears of it", A(cat).lootSession[given.u], nil)
	T.check("nothing in Xn's new log", #X.ActiveLog().loot, 0)
	-- the open one can still be given out, to the new raid, with no old answers
	local it = X.GiveOut(X.lootSession[open.u])
	W.advance(3)
	T.check("given out anew: Cat's popup", popped(cat), "Robe of Unseen Whispers")
	T.check("without old answers", next(X.lootSession[it.u].a), nil)
	T.check("in the first log, not in the new one", #X.ActiveLog().loot .. " " .. tostring(open.u == it.u), "0 true")
end)

T.scene("lootnight: popups end when I leave the raid and do not follow me to another character", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	local e1, log = drop(xn, 30000)
	local e2 = drop(xn, 30002)
	X.GiveOut(e1, log)
	X.GiveOut(e2, log)
	W.advance(3)
	A(bob).Answer(e1.u, "bis")
	-- the alt logs in while Bob is still in the raid
	bob.online = false
	local alt = W.newPlayer("Bobs Alt", "PRIEST", {db = bob.env.XNRTDB})
	W.advance(20)
	T.check("no popup on the alt", popped(alt), "")
	alt.online = false
	-- Bob comes back to the same raid; the game tells late that he is in it
	local g = W.group
	for i, n in ipairs(W.order) do if n == bob.name then table.remove(W.order, i) break end end
	W.group = nil
	bob = W.newPlayer("Bob Ray", "MAGE", {db = bob.env.XNRTDB})
	W.advance(7)
	T.check("no popup before the game says he is in the raid", popped(bob), "")
	W.group = g
	W.fire(bob, "GROUP_ROSTER_UPDATE")
	W.advance(2)
	T.check("the one he has not answered is back", popped(bob), "Ashen Greatsword")
	-- a hiccup of the group info is not leaving
	W.group = nil
	W.fire(bob, "GROUP_ROSTER_UPDATE")
	W.advance(2)
	W.group = g
	W.fire(bob, "GROUP_ROSTER_UPDATE")
	W.advance(10)
	T.check("still there after a hiccup", popped(bob), "Ashen Greatsword")
	-- leaving for real, then invited again into the same raid
	W.leave("Bob Ray")
	W.advance(8)
	T.check("left the raid: the popup is gone", popped(bob), "")
	T.check("and cannot be answered", A(bob).Answer(e2.u, "bis"), false)
	W.join("Bob Ray")
	W.advance(15)
	T.check("invited again: it comes back", popped(bob), "Ashen Greatsword")
	-- logged out for the night without an answer: nothing the next morning
	W.group = nil
	bob = W.reload(bob)
	W.advance(20)
	T.check("no group after the login: over", popped(bob), "")
end)

T.scene("lootnight: answers and an assist's Assign made while the giver reloads reach him", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.SetLootAssists(true)
	W.give(xn, 30002)
	local e1, log = drop(xn, 30000)
	local e2 = drop(xn, 30002)
	local e3 = drop(xn, 33001)
	for _, e in ipairs({e1, e2, e3}) do X.GiveOut(e, log) end
	W.advance(4)
	xn.online = false -- the loading screen
	A(bob).Answer(e1.u, "bis")
	A(ann).Answer(e1.u, "other", "pvp")
	A(ann).AssignLoot(A(ann).lootSession[e2.u], "Bob Ray")
	A(ann).AssignNobody(A(ann).lootSession[e3.u])
	W.advance(8)
	local bags = xn.bags
	xn = W.reload(xn)
	xn.bags = bags
	W.advance(30)
	X = A(xn)
	T.check("Bob's answer", answerOf(xn, e1.u, "Bob Ray"), "bis")
	T.check("Ann's answer", answerOf(xn, e1.u, "Ann Lee"), "other:pvp")
	T.check("Ann's Assign", X.lootSession[e2.u].w, "Bob Ray")
	T.check("in Xn's log", X.FindLoot(X.ActiveLog(), e2.u).winner, "Bob Ray")
	T.ok("and the trade with Bob opens", W.trade ~= nil and W.trade.b == bob)
	T.check("Ann's Nobody", X.lootSession[e3.u].nobody, true)
	T.check("only the open one in his popup", popped(xn), "Robe of Unseen Whispers")
end)

T.scene("lootnight: after a crash the raid gives the giver his open items back; nothing can be forged that way", function()
	local ps = group({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Fox:HUNTER"})
	local xn, ann, bob, cat = ps[1], ps[2], ps[3], ps[4]
	local X = A(xn)
	local e, log = drop(xn, 30000)
	local gone = drop(xn, 30002)
	X.GiveOut(e, log)
	X.GiveOut(gone, log)
	W.advance(3)
	A(bob).Answer(e.u, "bis")
	W.advance(2)
	-- Cat misses that Xn removed the sword
	cat.online = false
	X.RemoveLoot({e = gone, log = log, u = gone.u})
	W.advance(2)
	cat.online = true
	T.ok("Cat still has the removed one", A(cat).lootSession[gone.u] ~= nil)
	-- the crash: the robe was never saved
	xn.env.XNRTDB.lootSession = {}
	e.u, e.out, e.by, e.answers = nil, nil, nil, nil
	xn = W.reload(xn)
	X = A(xn)
	W.advance(8)
	-- forged: an answer for Bob, an item that is not Xn's, a winner
	A(cat).Send({k = "LB", f = "Xn Xn", u = "Cat Fox#1-1", i = 30002, n = "Ashen Greatsword", q = 4, by = "Cat Fox"})
	A(cat).Send({k = "LB", f = "Xn Xn", u = "Xn Xn#5-5", i = 33001, n = "Trinket A", q = 4, by = "Xn Xn", w = "Cat Fox"})
	A(cat).Send({k = "CX", nb = true, u = "Xn Xn#5-5"})
	W.advance(40)
	local it
	for _, x in pairs(X.lootSession) do if x.i == 30000 then it = x end end
	T.ok("the robe is back", it ~= nil and it.by == "Xn Xn" and it.go == true)
	T.check("with Bob's answer", it and answerOf(xn, it.u, "Bob Ray"), "bis")
	T.check("in his log again", it and e.u, it and it.u)
	T.ok("Xn has the popup", has(popped(xn), "Robe of Unseen Whispers"))
	T.check("an item with a foreign id is not taken", X.lootSession["Cat Fox#1-1"], nil)
	local forged = X.lootSession["Xn Xn#5-5"]
	T.ok("a winner in it does not count", forged ~= nil and forged.w == nil and not forged.nobody)
	T.check("the removed one stays removed", X.lootSession[gone.u], nil)
	T.check("and Cat's popup for it closes", A(cat).lootSession[gone.u], nil)
	-- later nobody can push items to him
	W.advance(120)
	A(cat).Send({k = "LB", f = "Xn Xn", u = "Xn Xn#6-6", i = 33002, n = "Trinket B", q = 4, by = "Xn Xn"})
	W.advance(3)
	T.check("not without having asked", X.lootSession["Xn Xn#6-6"], nil)
end)

T.scene("lootnight: Give out all takes only what I looted or added by hand, from this raid; the button says how many", function()
	local ps = group()
	local xn, ann = ps[1], ps[2]
	local X = A(xn)
	X.StartLog()
	T.loot("Xn Xn", 33001) -- never handed out
	W.advance(2)
	X.StopLog()
	W.advance(7 * 86400)
	openTab(xn)
	T.check("last week's log: nothing to give out", #X.LootOpenRows(), 0)
	T.ok("greyed out", not W.findButton(xn, "Give out all"):IsEnabled())
	X.StartLog()
	T.loot("Bob Ray", 30000) -- his already (a loot rule, a won roll)
	T.loot("Xn Xn", 30002)
	X.AddLootByHand(W.link(33002), "Ann Lee")
	W.advance(1)
	T.check("the button's number", W.findButton(xn, "Give out all"):GetText(), "Give out all (2)")
	W.click(xn, "Give out all")
	W.advance(4)
	T.check("Ann's popup", popped(ann), "Ashen Greatsword, Trinket B")
	-- one by one still works for the other
	T.ok("Bob's item by itself", X.GiveOut(X.ActiveLog().loot[1], X.ActiveLog()) ~= false)
end)

-- the box of a popup row gets a cursor (the stand-in frames have none)
local function withCursor(f)
	local at
	for _, r in ipairs(f.rows) do
		r.text.HasFocus = function(self) return at == self end
		r.text.SetFocus = function(self) at = self end
		r.text.ClearFocus = function(self) if at == self then at = nil end end
		r.text.GetCursorPosition = function(self) return #(self.text or "") end
	end
	return function() return at end
end
local function typeText(box, text)
	box:SetText(text)
	box:GetScript("OnTextChanged")(box, true)
end
T.scene("lootnight: a note belongs to its item when the rows move", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	local us = {}
	for i = 1, 3 do us[i] = X.GiveOut({item = 33000 + i, name = W.items[33000 + i].name, q = 4, link = W.link(33000 + i)}).u end
	W.advance(4)
	local f = A(bob).UI.lootPopup
	local cursor = withCursor(f)
	f.rows[2].text:SetFocus()
	typeText(f.rows[2].text, "for my al")
	X.AssignLoot(X.lootSession[us[1]], "Ann Lee")
	W.advance(1)
	T.check("the rows moved up", popped(bob), "Trinket B, Trinket C")
	T.check("the text moved with its item", f.rows[1].text:GetText(), "for my al")
	T.check("the other row is empty", f.rows[2].text:GetText(), "")
	T.ok("the cursor too", cursor() == f.rows[1].text)
	T.ok("Other can be pressed", f.rows[1].other:IsEnabled() and not f.rows[2].other:IsEnabled())
	local box = cursor() or f.rows[2].text
	typeText(box, (box:GetText() or "") .. "t")
	box:GetScript("OnEnterPressed")(box)
	W.advance(1)
	T.check("Enter only ends the typing", tostring(answerOf(xn, us[2], "Bob Ray")) .. " / " .. tostring(cursor()), "nil / nil")
	f.rows[1].other:Click()
	W.advance(2)
	T.check("the answer is for B", answerOf(xn, us[2], "Bob Ray"), "other:for my alt")
	T.check("nothing for C", answerOf(xn, us[3], "Bob Ray"), nil)
	-- the item being typed for is assigned: the cursor leaves the box
	f.rows[1].text:SetFocus()
	typeText(f.rows[1].text, "pvp")
	X.AssignLoot(X.lootSession[us[3]], "Ann Lee")
	W.advance(1)
	T.check("no cursor left in a box", cursor(), nil)
end)

T.scene("lootnight: added by hand, then looted, is one entry; real double drops stay two", function()
	local ps = group()
	local xn, ann = ps[1], ps[2]
	local X = A(xn)
	X.StartLog()
	A(ann).StartLog()
	-- assigned first, then given by master loot
	local e = X.AddLootByHand(W.link(30000), "")
	X.GiveOut(e, X.ActiveLog())
	W.advance(2)
	X.AssignLoot(e, "Bob Ray", X.ActiveLog())
	W.advance(2)
	T.loot("Bob Ray", 30000)
	W.advance(1)
	-- the other way round: master loot first, then Assign
	local e2 = X.AddLootByHand(W.link(30002), "")
	X.GiveOut(e2, X.ActiveLog())
	W.advance(2)
	T.loot("Bob Ray", 30002)
	W.advance(2)
	X.AssignLoot(e2, "Bob Ray", X.ActiveLog())
	W.advance(2)
	for _, p in ipairs({xn, ann}) do
		T.check(p.short .. ": Bob got two items", names(A(p).ActiveLog().loot), "Robe of Unseen Whispers>Bob Ray, Ashen Greatsword>Bob Ray")
		T.check(p.short .. ": looted by Bob", A(p).ActiveLog().loot[1].who, "Bob Ray")
	end
	-- a second robe is a second entry
	T.loot("Bob Ray", 30000)
	W.advance(1)
	T.check("the second drop counts", #X.LootOf(nil, "Bob Ray"), 3)
	T.check("for Ann too", #A(ann).LootOf(nil, "Bob Ray"), 3)
end)

T.scene("lootnight: correcting a winner a day later keeps the answers", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	local e, log = drop(xn, 30000)
	X.GiveOut(e, log)
	W.advance(3)
	A(bob).Answer(e.u, "other", "pvp")
	W.advance(2)
	X.AssignLoot(e, "Ann Lee", log)
	W.advance(13 * 3600)
	xn = W.reload(xn)
	W.advance(20)
	X = A(xn)
	e = X.ActiveLog().loot[1]
	X.AssignLoot(e, "Bob Ray", X.ActiveLog())
	T.check("the new winner", e.winner, "Bob Ray")
	T.check("Bob's answer stays", e.answers["Bob Ray"] and e.answers["Bob Ray"].x, "pvp")
end)

T.scene("lootnight: an item typed by its id gets its name once the game knows it", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	X.StartLog()
	local e = X.AddLootByHand("33010")
	T.check("not known yet", e.name, "item 33010")
	X.GiveOut(e, X.ActiveLog())
	W.advance(6)
	T.check("the name in the log", e.name, "Never Seen Blade")
	T.check("its quality", e.q, 3)
	T.ok("its link", has(e.link, "Hitem:33010"))
	T.check("Bob's popup has the name", popped(bob), "Never Seen Blade")
	T.ok("shown", has(A(bob).UI.lootPopup.rows[1].name:GetText(), "Never Seen Blade"))
	-- saved without a name by an older version: filled in after the next login
	X.ActiveLog().loot[1].name, X.ActiveLog().loot[1].link = "item 33010", nil
	X.lootSession[e.u] = nil
	xn = W.reload(xn)
	W.advance(10)
	T.check("filled in after a login", A(xn).ActiveLog().loot[1].name, "Never Seen Blade")
	-- an entry with a name but no link (an imported log) stays as it is: the account sync would take it for an edit
	A(xn).ActiveLog().loot[1].link = nil
	xn = W.reload(xn)
	W.advance(10)
	T.check("a named entry is not touched", A(xn).ActiveLog().loot[1].link, nil)
end)

T.scene("lootnight: a late joiner gets the rights and the open item within seconds, then the assigned ones", function()
	local list = {"Xn Xn:WARLOCK", "Ann Lee:PRIEST"}
	for i = 3, 39 do list[i] = "Player" .. i .. " Testname:MAGE:-" end
	local ps = group(list)
	local xn, ann = ps[1], ps[2]
	local X = A(xn)
	X.SetLootAssists(true)
	local us = {}
	for i = 1, 20 do
		local it = X.GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4, link = W.link(30000)})
		us[i] = it.u
		for k = 3, 39 do it.a["Player" .. k .. " Testname"] = {c = "pass", x = "can't use", t = X.Now()} end
		if i > 1 then it.w, it.wt = "Ann Lee", X.Now() it.a["Ann Lee"] = {c = "bis", t = X.Now()} end
	end
	W.advance(60)
	local bytes = W.bytes
	local dan = W.newPlayer("Dan Cole", "SHAMAN")
	W.join("Dan Cole")
	W.advance(6)
	-- an assist gives something out before Dan knows that assists may: it is kept, not dropped
	local early = A(ann).GiveOut({item = 30002, name = "Ashen Greatsword", q = 4, link = W.link(30002)}).u
	W.advance(9)
	T.ok("Dan knows that assists may give out loot", A(dan).LootAssistsOn())
	T.ok("his popup has the open item after 15 s", has(popped(dan), "Robe of Unseen Whispers"))
	T.ok("and the assist's", A(dan).lootSession[early] ~= nil)
	T.check("with all answers", answerOf(dan, us[1], "Player3 Testname"), "pass:can't use")
	W.advance(30)
	T.check("the assigned ones came too", A(dan).lootSession[us[20]] and A(dan).lootSession[us[20]].w, "Ann Lee")
	T.check("with the winner's answer", answerOf(dan, us[20], "Ann Lee"), "bis")
	T.ok("less than a third of the text of before (51000 bytes)", W.bytes - bytes < 17000, W.bytes - bytes)
end)

T.scene("lootnight: players with 0.3.7 and we understand each other", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	A(bob).StartLog()
	-- 0.3.7's messages: no drop time, no looter, everything open and assigned in one LS
	A(xn).Send({k = "GO", u = "Xn Xn#1-1", i = 30000, n = "Robe of Unseen Whispers", q = 4, l = W.link(30000), by = "Xn Xn"})
	W.advance(2)
	T.check("its Give out", popped(bob), "Robe of Unseen Whispers")
	A(xn).Send({k = "AS", u = "Xn Xn#1-1", w = "Ann Lee", i = 30000, n = "Robe of Unseen Whispers", q = 4, by = "Xn Xn"})
	W.advance(2)
	T.check("its Assign", names(A(bob).ActiveLog().loot), "Robe of Unseen Whispers>Ann Lee")
	A(xn).Send({k = "AS", u = "Xn Xn#1-1", w = "Bob Ray", i = 30000, n = "Robe of Unseen Whispers", q = 4, by = "Xn Xn"})
	W.advance(2)
	T.check("its correction", names(A(bob).ActiveLog().loot), "Robe of Unseen Whispers>Bob Ray")
	local now = A(xn).Now()
	A(xn).Send({k = "LS", ar = true, items = {{u = "Xn Xn#1-2", i = 30002, n = "Ashen Greatsword", q = 4, by = "Xn Xn", t = now, a = {["Ann Lee"] = {c = "bis", t = now}}},
		{u = "Xn Xn#1-3", i = 33001, n = "Trinket A", q = 4, by = "Xn Xn", t = now, w = "Ann Lee", a = {}},
		{u = "Xn Xn#1-4", i = 33002, n = "Trinket B", q = 4, by = "Xn Xn", t = now - 7200, w = "Ann Lee", a = {}}}}, "Bob Ray")
	W.advance(2)
	T.check("its list: the open one", popped(bob), "Ashen Greatsword")
	T.check("its list: assigned, given out before my log started: not in it", names(A(bob).ActiveLog().loot),
		"Robe of Unseen Whispers>Bob Ray, Trinket A>Ann Lee")
	-- what 0.3.7 reads of ours: an LQ without a list is answered; every LS item has the fields it knows; nobody's items
	-- are never in an LS (0.3.7 would open a popup) but a CX with their id
	local seen = {}
	local old = A(ann).commHandlers
	for _, k in ipairs({"LS", "CX"}) do
		local fn = old[k]
		old[k] = function(m, s) seen[#seen + 1] = m fn(m, s) end
	end
	local a = A(xn).GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4})
	local b = A(xn).GiveOut({item = 33003, name = "Trinket C", q = 4})
	W.advance(2)
	A(xn).AssignNobody(b)
	W.advance(2)
	T.check("nobody goes out as a CX with the id", seen[1] and seen[1].k .. seen[1].u, "CX" .. b.u)
	seen = {}
	A(ann).Send({k = "LQ"})
	W.advance(10)
	local open, nobody = false, false
	for _, m in ipairs(seen) do
		for _, x in ipairs(m.items or {}) do
			if x.u == a.u then open = x.by == "Xn Xn" and x.n == "Robe of Unseen Whispers" and type(x.t) == "number" and type(x.a) == "table" end
			if x.u == b.u then nobody = true end
		end
	end
	T.ok("the open item in an LS", open)
	T.ok("nobody's item in none", not nobody)
end)

T.scene("lootnight: two winners in a row - the second trade follows the first; what is left is said and shown", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	for _, id in ipairs({30000, 30002, 33001}) do W.give(xn, id) end
	local e1, log = drop(xn, 30000)
	local e2 = drop(xn, 30002)
	local e3 = drop(xn, 33001)
	X.AssignLoot(e1, "Ann Lee", log)
	W.advance(1)
	X.AssignLoot(e2, "Bob Ray", log)
	W.advance(1)
	openTab(xn)
	T.ok("Status: to trade", has(screen(xn), "to trade"))
	W.acceptTrade()
	W.advance(4)
	T.ok("the trade with Bob opens by itself", W.trade ~= nil and W.trade.b == bob)
	T.check("with his item", W.trade and table.concat(W.tradeItems(xn), ","), "30002")
	-- the next winner is far away: a line, no trade
	W.far["Ann Lee"] = true
	X.AssignLoot(e3, "Ann Lee", log)
	W.acceptTrade()
	W.advance(5)
	T.ok("no trade with somebody far away", W.trade == nil)
	T.ok("Xn is told what is left", chatHas(xn, "still to trade:") and has(xn.chat[#xn.chat], "Trinket A") and has(xn.chat[#xn.chat], "Ann Lee"), xn.chat[#xn.chat])
	-- a cancelled trade does not open again by itself
	W.far = {}
	X.TradeLoot(e3.u)
	W.advance(1)
	local trades = W.trades
	W.cancelTrade()
	W.advance(6)
	T.check("cancelled: not opened again", W.trades, trades)
	-- the raid is over: when the winner opens the trade, his item still goes in
	disband()
	W.advance(10)
	W.trade = {a = ann, b = xn, slots = {[ann.name] = {}, [xn.name] = {}}}
	xn.env.TradeFrame.shown = true
	W.fire(xn, "TRADE_SHOW")
	W.advance(1)
	T.check("after the raid the owed item goes in", table.concat(W.tradeItems(xn), ","), "33001")
	W.trade = nil
end)

T.scene("lootnight: no distance check in combat; the trade opens after it", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	W.give(xn, 30000)
	local e, log = drop(xn, 30000)
	local asked, real = 0, xn.env.CheckInteractDistance
	xn.env.CheckInteractDistance = function(...) if xn.combat then asked = asked + 1 end return real(...) end
	T.combat(ps, true)
	X.AssignLoot(e, "Bob Ray", log)
	W.advance(2)
	T.check("the game is not asked in combat", asked, 0)
	T.ok("no trade yet", W.trade == nil)
	T.ok("Xn is told", chatHas(xn, "waits until combat is over"))
	T.combat(ps, false)
	W.advance(3)
	T.ok("the trade opens", W.trade ~= nil and W.trade.b == bob)
end)

T.scene("lootnight: No answer yet names eight and counts the rest, without offline players; Status shows how many", function()
	local list = {"Xn Xn:WARLOCK", "Ann Lee:PRIEST"}
	for i = 3, 20 do list[i] = "Player" .. string.format("%02d", i) .. " Testname:MAGE:-" end
	local ps = group(list)
	local xn = ps[1]
	local X = A(xn)
	for i = 3, 20 do X.peers[ps[i].short] = {v = "0.3.7", t = 0} end
	ps[3].online = false
	local it = X.GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4, link = W.link(30000)})
	W.advance(2)
	A(ps[2]).Answer(it.u, "bis")
	X.Answer(it.u, "pass")
	W.advance(2)
	openTab(xn)
	X.UI.LootSelect(it.u)
	local s = screen(xn)
	local line = s:match("No answer yet:[^\n]*") or ""
	local n = select(2, line:gsub("Testname", ""))
	T.check("eight names", n, 8)
	T.ok("and the rest as a number", has(line, "+9 more"), line)
	T.ok("the offline player is not waited for", not has(line, "Player03"))
	T.ok("Status: 2 of 19", has(s, "2 / 19"), s)
	-- all names in the tooltip
	local tip = {}
	xn.env.GameTooltip.AddLine = function(_, t) tip[#tip + 1] = tostring(t) end
	for _, f in ipairs(xn.frames) do
		if f.kind == "Frame" and f.scripts.OnEnter and f:IsVisible() then f.scripts.OnEnter(f) end
	end
	T.check("the tooltip has them all", select(2, table.concat(tip, "\n"):gsub("Testname", "")), 17)
end)

T.scene("lootnight: Nobody (disenchant / bank) closes the popups, trades nothing and counts for no player", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	A(ann).StartLog()
	W.give(xn, 30000)
	local e, log = drop(xn, 30000)
	X.GiveOut(e, log)
	W.advance(3)
	A(bob).Answer(e.u, "pass")
	W.advance(1)
	openTab(xn)
	X.UI.LootSelectEntry(e)
	W.click(xn, "Assign")
	W.click(xn, "Nobody (disenchant / bank)")
	W.advance(3)
	for _, p in ipairs(ps) do T.check(p.short .. ": popup closed", popped(p), "") end
	T.ok("no trade", W.trade == nil and W.trades == 0)
	T.check("said in raid chat", xn.said and xn.said[#xn.said], "RAID: " .. W.link(30000) .. " goes to nobody (disenchant / bank).")
	T.ok("shown in the Loot tab", has(screen(xn), "-> nobody") and has(screen(xn), "Goes to nobody"))
	for _, p in ipairs({xn, ann}) do
		local x = A(p).ActiveLog().loot[1]
		T.check(p.short .. "'s log", tostring(x.nobody) .. " " .. tostring(x.winner) .. " " .. tostring(x.who) .. " " .. tostring(x.looter), "true nil nil Xn Xn")
		T.check(p.short .. ": one entry", #A(p).ActiveLog().loot, 1)
		for _, n in ipairs({"Xn Xn", "Ann Lee", "Bob Ray"}) do T.check(p.short .. ": not " .. n .. "'s", #A(p).LootOf(nil, n), 0) end
	end
	T.check("no more answers", A(bob).Answer(e.u, "bis"), false)
	T.check("not given out again", #X.LootOpenRows(), 0)
	-- forged by a raider: refused
	local e2 = drop(xn, 30002)
	X.GiveOut(e2, log)
	W.advance(2)
	T.check("Bob may not", A(bob).AssignNobody(A(bob).lootSession[e2.u]), false)
	A(bob).Send({k = "CX", nb = true, u = e2.u})
	W.advance(2)
	T.ok("his message is ignored", not X.lootSession[e2.u].nobody and X.LootIsOpen(X.lootSession[e2.u]))
	-- a late joiner learns it, without a popup
	local dan = W.newPlayer("Dan Cole", "SHAMAN")
	W.join("Dan Cole")
	W.advance(20)
	T.check("Dan's popup: only the open one", popped(dan), "Ashen Greatsword")
	T.check("Dan knows", A(dan).lootSession[e.u] and A(dan).lootSession[e.u].nobody, true)
	-- somebody wants it after all
	X.AssignLoot(e, "Bob Ray", log)
	W.advance(2)
	T.check("the winner counts now", tostring(e.nobody) .. " " .. e.winner .. " " .. e.who, "nil Bob Ray Xn Xn")
	T.check("for Ann too", #A(ann).LootOf(nil, "Bob Ray"), 1)
end)

T.scene("lootnight: an item of the first log assigned while the second runs stays in the first", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	for _, p in ipairs({xn, ann}) do A(p).StartLog() end
	T.boss(ps, 1, "Onyxia", true, 60)
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30002)
	W.advance(5)
	local robe, sword = X.ActiveLog().loot[1], X.ActiveLog().loot[2]
	local first = {[xn] = X.ActiveLog(), [ann] = A(ann).ActiveLog()}
	X.GiveOut(robe, X.ActiveLog())
	W.advance(2)
	for _, p in ipairs({xn, ann}) do A(p).StopLog() end
	W.advance(900)
	-- the next raid, same group; Bob logs too now
	for _, p in ipairs({xn, ann, bob}) do A(p).StartLog() end
	W.advance(60)
	T.boss(ps, 2, "Last Boss", true, 60)
	X.AssignLoot(X.lootSession[robe.u], "Ann Lee")
	X.AssignLoot(sword, "Bob Ray") -- never given out
	W.advance(3)
	for _, p in ipairs({xn, ann}) do
		T.check(p.short .. ": the first log has the winners", names(first[p].loot), "Robe of Unseen Whispers>Ann Lee, Ashen Greatsword>Bob Ray")
	end
	for _, p in ipairs({xn, ann, bob}) do T.check(p.short .. ": the second log has nothing", names(A(p).ActiveLog().loot), "") end
	-- a /reload or joining (LS) does the same
	ann = W.reload(ann)
	W.advance(20)
	T.check("Ann after a /reload", names(A(ann).ActiveLog().loot), "")
	-- a sender with 0.3.7 (no drop time): the entry that is there is used
	local plain = {item = 33001, name = "Trinket A", q = 4, who = "Xn Xn", t = A(ann).Now() - 1200, boss = "Onyxia"}
	A(ann).GetLog(first[xn].id).loot[3] = plain
	X.Send({k = "AS", u = "Xn Xn#9-9", w = "Bob Ray", i = 33001, n = "Trinket A", q = 4, by = "Xn Xn"})
	W.advance(2)
	T.check("0.3.7: the winner goes to the first log", plain.winner, "Bob Ray")
	T.check("0.3.7: not into the second", names(A(ann).ActiveLog().loot), "")
	-- out of sight in this raid: added with its own time and boss
	local at = X.Now()
	X.AddLoot(X.ActiveLog(), {item = 33002, name = "Trinket B", q = 4, who = "Xn Xn", link = W.link(33002)})
	W.advance(30)
	T.boss(ps, 3, "Bonus Boss", true, 30)
	X.AssignLoot(X.ActiveLog().loot[1], "Bob Ray", X.ActiveLog())
	W.advance(2)
	local got = A(bob).ActiveLog().loot
	local b = got[#got]
	T.check("Bob's log: with the drop's boss and time", b and (b.name .. " " .. b.boss .. " " .. tostring(b.t == at)), "Trinket B Last Boss true")
end)

T.scene("lootnight: an assist assigns an item another player holds - one trade, by the one who has it", function()
	local ps = group({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Fox:HUNTER"})
	local xn, ann, bob, cat = ps[1], ps[2], ps[3], ps[4]
	local X = A(xn)
	X.SetLootAssists(true)
	A(ann).StartLog()
	X.StartLog()
	-- Cat looted it (free for all), Ann gives it out and assigns it
	T.loot("Cat Fox", 30000)
	W.advance(1)
	W.give(cat, 30000)
	local e = A(ann).ActiveLog().loot[1]
	A(ann).GiveOut(e, A(ann).ActiveLog())
	W.advance(3)
	A(ann).AssignLoot(e, "Bob Ray")
	W.advance(6)
	T.ok("Cat's trade with Bob", W.trade ~= nil and W.trade.a == cat and W.trade.b == bob)
	T.check("one trade", W.trades, 1)
	W.cancelTrade()
	W.advance(5)
	-- both the looter and the giver have one in the bags: only the looter trades
	W.trades = 0
	T.loot("Cat Fox", 30002)
	W.advance(1)
	W.give(cat, 30002)
	W.give(xn, 30002)
	local e2 = X.ActiveLog().loot[2]
	X.GiveOut(e2, X.ActiveLog())
	W.advance(3)
	A(ann).AssignLoot(A(ann).lootSession[e2.u], "Bob Ray")
	W.advance(2)
	T.ok("Cat trades", W.trade ~= nil and W.trade.a == cat)
	W.advance(4)
	T.check("Xn does not", X.lootSession[e2.u].trade, nil)
	W.cancelTrade()
	W.advance(5)
	-- the looter passed it to the giver by hand: the giver trades after a moment
	T.loot("Cat Fox", 33001)
	W.advance(1)
	W.give(xn, 33001)
	W.trades = 0
	local e3 = X.ActiveLog().loot[3]
	X.GiveOut(e3, X.ActiveLog())
	W.advance(3)
	A(ann).AssignLoot(A(ann).lootSession[e3.u], "Bob Ray")
	W.advance(6)
	T.ok("Xn trades", W.trade ~= nil and W.trade.a == xn and W.trades == 1)
end)

T.scene("lootnight: Say assigned loot is greyed out for players who cannot assign", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	openTab(xn)
	openTab(bob)
	T.ok("Xn's is on", W.findButton(xn, "Say assigned loot"):IsEnabled())
	T.ok("Bob's is greyed out", not W.findButton(bob, "Say assigned loot"):IsEnabled())
	W.leave("Bob Ray")
	W.advance(6)
	T.ok("out of the group he may set it", W.findButton(bob, "Say assigned loot"):IsEnabled())
end)

T.scene("lootnight: a raider cannot take over an item or name a winner with the answer to a late joiner's question", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	W.give(xn, 30000)
	local e, log = drop(xn, 30000)
	X.GiveOut(e, log)
	W.advance(3)
	-- Bob says the item is his to give, with himself as the winner and a made-up answer of Ann
	A(bob).Send({k = "LS", v = 2, items = {{u = e.u, i = 30000, n = "Robe of Unseen Whispers", q = 4, by = "Bob Ray", lo = "Xn Xn", t = X.Now(),
		w = "Bob Ray", wt = X.Now() + 100, a = {["Ann Lee"] = {c = "pass", t = X.Now() + 100}}}}})
	-- and an item nobody knows, already his
	A(bob).Send({k = "LS", v = 2, items = {{u = "Bob Ray#7-7", i = 30002, n = "Ashen Greatsword", q = 4, by = "Bob Ray", t = X.Now(), w = "Bob Ray", wt = X.Now(), a = {}}}})
	W.advance(5)
	for _, p in ipairs({xn, ann}) do
		local it = A(p).lootSession[e.u]
		T.check(p.short .. ": still Xn's, no winner", it.by .. " " .. tostring(it.w), "Xn Xn nil")
		T.check(p.short .. ": no made-up answer", answerOf(p, e.u, "Ann Lee"), nil)
		local x = A(p).lootSession["Bob Ray#7-7"]
		T.ok(p.short .. ": no made-up winner", x == nil or x.w == nil)
	end
	T.check("no trade", W.trades, 0)
	T.check("one item in Xn's log", names(log.loot), "Robe of Unseen Whispers>nil")
end)

T.scene("lootnight: while XNRT still finds out who has it, nobody is said to have answered", function()
	local ps = group()
	local xn = ps[1]
	local X = A(xn)
	local settled = false
	X.PeersSettled = function() return settled end
	for name in pairs(X.peers) do X.peers[name] = nil end
	local it = X.GiveOut({item = 30000, name = "Robe of Unseen Whispers", q = 4, link = W.link(30000)})
	X.Answer(it.u, "bis")
	W.advance(1)
	openTab(xn)
	X.UI.LootSelect(it.u)
	T.ok("still finding out", has(screen(xn), "Still finding out who has XNRT") and not has(screen(xn), "has answered"), screen(xn))
	settled = true
	X.Fire("XNRT_PEERS")
	W.advance(1)
	T.ok("then it counts", has(screen(xn), "Everyone with XNRT has answered."))
end)

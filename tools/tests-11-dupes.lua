-- XNRT test scenes, part 11: two of the same item. Every loot line is its own entry (no merging), a line with a count
-- ("[Item]x2") is that many entries, and each copy is given out, assigned, traded and removed on its own: two copies to
-- two players or both to one, each trade takes a different bag slot, and only the copies that left the bags count.
local A = T.X

-- Xn Xn leads (master looter), Ann Lee assists, Bob Ray is a raider
local function group(extra)
	local list = {"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"}
	for _, s in ipairs(extra or {}) do list[#list + 1] = s end
	local ps = T.world(list)
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.short end
	W.makeGroup(names)
	W.group.assist["Ann Lee"] = true
	W.advance(15)
	return ps
end
-- the loot line with a count every group member sees ("Ann Lee receives loot: [Item]x2.")
local function lootMany(who, id, count)
	for _, n in ipairs(W.members()) do
		local p = W.players[n]
		local text = (p.short == who) and ("You receive loot: " .. W.link(id) .. "x" .. count .. ".")
			or (who .. " receives loot: " .. W.link(id) .. "x" .. count .. ".")
		W.fire(p, "CHAT_MSG_LOOT", text, who)
	end
end
local function openTab(p, tab)
	if not p.env.XNRTFrame or not p.env.XNRTFrame:IsShown() then p.env.SlashCmdList.XNRT("") end
	A(p).UI.Select(tab)
	W.advance(0.5)
end
local function count(s, text)
	local n, from = 0, 1
	while true do
		local a, b = tostring(s or ""):find(text, from, true)
		if not a then return n end
		n, from = n + 1, b + 1
	end
end
-- the entries of an item in a player's running log
local function entriesOf(p, id)
	local out = {}
	for _, e in ipairs(A(p).ActiveLog().loot) do if e.item == id then out[#out + 1] = e end end
	return out
end
local function popupHas(p, u) return A(p).lootPopup and A(p).Contains(A(p).lootPopup, u) ~= nil end
-- the bag item a player has put into trade slot i (the stand-in world's own table: one per bag slot)
local function tradeSlot(p, i) return W.trade and W.trade.slots[p.name][i] end
local function bagCount(p, id) return p.env.C_Item.GetItemCount(id) end

T.scene("dupes: two identical drops are two entries and two Loot tab rows; an x2 line is two entries", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	A(ann).StartLog()
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	T.check("two drops of the same item: two entries", #log.loot, 2)
	T.ok("two separate entries", log.loot[1] ~= log.loot[2] and log.loot[1].item == 30000 and log.loot[2].item == 30000)
	T.check("Ann's log has both too", #entriesOf(ann, 30000), 2)
	T.check("two Loot tab rows", #X.LootRows(), 2)
	openTab(xn, "loot")
	T.check("the Loot tab shows the item twice", count(W.screen(xn, xn.env.XNRTFrame), "Robe of Unseen Whispers"), 2)
	-- a minute later the same item again: a third entry (no merging, whatever the time)
	W.advance(70)
	T.loot("Xn Xn", 30000)
	W.advance(2)
	T.check("the same item later: its own entry", #entriesOf(xn, 30000), 3)
	-- "You receive loot: [Item]x2." and "Xn Xn receives loot: [Item]x2."
	local who, link, n = X.ParseLoot("You receive loot: " .. W.link(30002) .. "x2.")
	T.check("the count is read", n, 2)
	T.check("the link without the count", link, W.link(30002))
	T.check("looted by me", who, "Xn Xn")
	lootMany("Xn Xn", 30002, 2)
	W.advance(2)
	local swords = entriesOf(xn, 30002)
	T.check("an x2 line: two entries", #swords, 2)
	T.ok("each copy its own table", swords[1] ~= swords[2])
	T.check("Ann's log: two entries from the x2 line", #entriesOf(ann, 30002), 2)
	T.check("no count kept on the entry", swords[1].n, nil)
	-- another player's line with a count
	lootMany("Ann Lee", 30002, 3)
	W.advance(2)
	local annSwords = 0
	for _, e in ipairs(entriesOf(xn, 30002)) do if e.who == "Ann Lee" then annSwords = annSwords + 1 end end
	T.check("Ann's x3: three entries looted by Ann", annSwords, 3)
	-- a silly count is capped
	lootMany("Bob Ray", 30000, 25)
	W.advance(2)
	local bobRobes = 0
	for _, e in ipairs(entriesOf(xn, 30000)) do if e.who == "Bob Ray" then bobRobes = bobRobes + 1 end end
	T.check("x25 is capped at 10 entries", bobRobes, 10)
	-- the rows of an x2 line keep their order when one copy is given out
	local before = {}
	for _, r in ipairs(X.LootRows()) do before[#before + 1] = r.e end
	X.GiveOut(swords[2], log)
	W.advance(2)
	local same = true
	for i, r in ipairs(X.LootRows()) do if r.e ~= before[i] then same = false end end
	T.ok("the Loot tab order stays when one copy is given out", same)
	-- the history counts both
	X.AssignLoot(log.loot[1], "Bob Ray", log)
	X.AssignLoot(log.loot[2], "Bob Ray", log)
	X.AssignLog("Xn raid")
	W.advance(2)
	T.check("Bob's history: the 2 robes assigned to him + his 10", #X.LootOf("Xn raid", "Bob Ray"), 12)
	local csv = X.ExportLoot("Xn raid", "csv")
	T.check("the export lists every copy", count(csv, "Robe of Unseen Whispers"), 13)
	W.advance(2)
end)

T.scene("dupes: one copy given out and assigned, the other stays open; two players, each trade its own bag slot", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	W.give(xn, 30000)
	W.give(xn, 30000)
	X.StartLog()
	A(ann).StartLog()
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	local e1, e2 = log.loot[1], log.loot[2]
	-- give out the first copy only
	X.GiveOut(e1, log)
	W.advance(3)
	local u1 = e1.u
	T.ok("the first copy has an id", type(u1) == "string")
	T.check("the second copy is not given out", e2.u, nil)
	T.ok("Bob's popup has the first copy", popupHas(bob, u1))
	T.check("Bob has one popup", #A(bob).lootPopup, 1)
	local annE = entriesOf(ann, 30000)
	T.ok("Ann's log links one of her two entries", (annE[1].u == u1) ~= (annE[2].u == u1))
	-- the second copy too: its own id, its own popup
	X.GiveOut(e2, log)
	W.advance(3)
	local u2 = e2.u
	T.ok("the second copy has its own id", type(u2) == "string" and u2 ~= u1)
	T.check("Bob has two popups", #A(bob).lootPopup, 2)
	T.ok("Ann's log links both, each to its own entry", annE[1].u ~= nil and annE[2].u ~= nil and annE[1].u ~= annE[2].u)
	A(bob).Answer(u1, "bis")
	A(ann).Answer(u2, "bis")
	A(bob).Answer(u2, "upgrade")
	W.advance(3)
	T.check("Xn sees Bob's answer on copy 1", X.lootSession[u1].a["Bob Ray"].c, "bis")
	T.check("Xn sees Ann's answer on copy 2", X.lootSession[u2].a["Ann Lee"].c, "bis")
	T.check("copy 1 has no answer from Ann", X.lootSession[u1].a["Ann Lee"], nil)
	-- assign copy 1 to Bob: copy 2 stays open
	X.AssignLoot(e1, "Bob Ray", log)
	W.advance(1)
	T.check("copy 1 to Bob", e1.winner, "Bob Ray")
	T.check("copy 2 not assigned", e2.winner, nil)
	T.check("copy 2 still open", X.lootSession[u2].w, nil)
	T.ok("Xn's popup for copy 2 is still open", popupHas(xn, u2))
	T.ok("Bob's popup for copy 1 is gone", not popupHas(bob, u1))
	local annCopy1, annCopy2
	for _, e in ipairs(annE) do if e.u == u1 then annCopy1 = e else annCopy2 = e end end
	T.check("Ann's log: copy 1 to Bob", annCopy1 and annCopy1.winner, "Bob Ray")
	T.check("Ann's log: copy 2 open", annCopy2 and annCopy2.winner, nil)
	-- a trade with Bob opens, with one robe
	T.ok("a trade with Bob is open", W.trade ~= nil and W.trade.b == bob)
	T.check("one robe in the trade", table.concat(W.tradeItems(xn), ","), "30000")
	local slot1 = tradeSlot(xn, 1)
	-- copy 2 is assigned to Ann while the trade with Bob is still open: no second trade yet, it waits
	local trades = W.trades
	X.AssignLoot(e2, "Ann Lee", log)
	W.advance(1)
	T.check("no second trade while one is open", W.trades, trades)
	T.ok("copy 2 waits for its trade", X.LootTradePending(X.lootSession[u2]))
	T.check("the trade with Bob still has one robe", table.concat(W.tradeItems(xn), ","), "30000")
	W.acceptTrade()
	W.advance(3)
	T.ok("copy 1 traded", X.lootSession[u1].traded == true and e1.traded == true)
	T.ok("copy 2 not traded", not X.lootSession[u2].traded and not e2.traded)
	T.check("Bob has one robe", bagCount(bob, 30000), 1)
	T.check("Xn has one robe left", bagCount(xn, 30000), 1)
	-- the Trade button for copy 2: the other bag slot
	openTab(xn, "loot")
	X.UI.LootSelectEntry(e2)
	W.click(xn, "Trade")
	W.advance(1)
	T.ok("a trade with Ann is open", W.trade ~= nil and W.trade.b == ann)
	T.check("one robe in it", table.concat(W.tradeItems(xn), ","), "30000")
	local slot2 = tradeSlot(xn, 1)
	T.ok("a different bag slot than Bob's", slot2 ~= nil and slot2 ~= slot1)
	W.acceptTrade()
	W.advance(3)
	T.ok("copy 2 traded", X.lootSession[u2].traded == true and e2.traded == true)
	T.check("Ann has one robe", bagCount(ann, 30000), 1)
	T.check("Bob still has one", bagCount(bob, 30000), 1)
	T.check("Xn has none left", bagCount(xn, 30000), 0)
end)

T.scene("dupes: both copies to one player go into one trade from two bag slots; only the copies that went count", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	W.give(xn, 30000)
	W.give(xn, 30000)
	X.StartLog()
	lootMany("Xn Xn", 30000, 2)
	W.advance(2)
	local log = X.ActiveLog()
	local e1, e2 = log.loot[1], log.loot[2]
	X.AssignLoot(e1, "Bob Ray", log)
	X.AssignLoot(e2, "Bob Ray", log)
	W.advance(1)
	local u1, u2 = e1.u, e2.u
	T.ok("two ids", u1 ~= nil and u2 ~= nil and u1 ~= u2)
	T.ok("a trade with Bob is open", W.trade ~= nil and W.trade.b == bob)
	T.check("both robes in the trade", table.concat(W.tradeItems(xn), ","), "30000,30000")
	T.ok("from two different bag slots", tradeSlot(xn, 1) ~= nil and tradeSlot(xn, 2) ~= nil and tradeSlot(xn, 1) ~= tradeSlot(xn, 2))
	-- Xn takes one out and the trade goes through with the other: only one copy counts as traded
	W.takeOut(xn, 2)
	W.acceptTrade()
	W.advance(3)
	local n = (X.lootSession[u1].traded and 1 or 0) + (X.lootSession[u2].traded and 1 or 0)
	T.check("one copy traded", n, 1)
	T.check("Bob has one", bagCount(bob, 30000), 1)
	T.check("Xn has one", bagCount(xn, 30000), 1)
	local waiting = X.lootSession[u1].traded and u2 or u1
	T.ok("the other copy still waits for its trade", X.LootTradePending(X.lootSession[waiting]))
	-- Bob opens the trade: the copy that is left goes in
	bob.env.InitiateTrade("raid1")
	W.advance(1)
	T.check("the other robe is placed", table.concat(W.tradeItems(xn), ","), "30000")
	W.acceptTrade()
	W.advance(3)
	T.ok("both copies traded", X.lootSession[u1].traded == true and X.lootSession[u2].traded == true)
	T.ok("both log entries traded", e1.traded == true and e2.traded == true)
	T.check("Bob has both", bagCount(bob, 30000), 2)
	T.check("Xn has none", bagCount(xn, 30000), 0)
end)

T.scene("dupes: without the trade-complete message the bags tell how many copies went", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	-- Xn's game says something else when a trade completes: XNRT falls back to counting the items in the bags
	xn.env.ERR_TRADE_COMPLETE = "Handel abgeschlossen."
	W.give(xn, 30000)
	W.give(xn, 30000)
	X.StartLog()
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	local e1, e2 = log.loot[1], log.loot[2]
	X.AssignLoot(e1, "Bob Ray", log)
	X.AssignLoot(e2, "Bob Ray", log)
	W.advance(1)
	T.check("both robes in the trade", table.concat(W.tradeItems(xn), ","), "30000,30000")
	W.takeOut(xn, 1)
	W.acceptTrade()
	W.advance(3)
	local n = (X.lootSession[e1.u].traded and 1 or 0) + (X.lootSession[e2.u].traded and 1 or 0)
	T.check("one copy left the bags: one traded", n, 1)
	bob.env.InitiateTrade("raid1")
	W.advance(1)
	W.acceptTrade()
	W.advance(3)
	T.ok("then the other", X.lootSession[e1.u].traded == true and X.lootSession[e2.u].traded == true)
end)

T.scene("dupes: removing one copy leaves the other", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	A(ann).StartLog()
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	local e1, e2 = log.loot[1], log.loot[2]
	X.GiveOut(e1, log)
	X.GiveOut(e2, log)
	W.advance(3)
	local u1, u2 = e1.u, e2.u
	-- Xn removes copy 1 through the Loot tab
	openTab(xn, "loot")
	X.UI.LootSelectEntry(e1)
	W.click(xn, "Remove")
	xn.env.XNRTConfirm.ok:Click()
	W.advance(3)
	T.check("one entry left in Xn's log", #log.loot, 1)
	T.ok("it is copy 2", log.loot[1] == e2 and e2.u == u2)
	T.check("copy 1 gone from Xn's session", X.lootSession[u1], nil)
	T.ok("copy 2 still in Xn's session", X.lootSession[u2] ~= nil)
	T.check("one Loot tab row", #X.LootRows(), 1)
	for _, p in ipairs({ann, bob}) do
		T.ok(p.short .. ": the popup for copy 1 closed", not popupHas(p, u1))
		T.ok(p.short .. ": the popup for copy 2 stays", popupHas(p, u2))
	end
	-- Ann's own log keeps both drops: copy 1 as a plain looted item again, copy 2 still given out
	local annE = entriesOf(ann, 30000)
	T.check("Ann's log keeps both entries", #annE, 2)
	local plain, linked = 0, 0
	for _, e in ipairs(annE) do
		if e.u == nil and not e.out then plain = plain + 1 elseif e.u == u2 then linked = linked + 1 end
	end
	T.ok("Ann's entries: one plain, one copy 2", plain == 1 and linked == 1)
	-- copy 2 can still be assigned
	X.AssignLoot(e2, "Bob Ray", log)
	W.advance(3)
	T.check("copy 2 to Bob", e2.winner, "Bob Ray")
	-- two plain copies (never given out): removing one keeps the other
	T.loot("Xn Xn", 30002)
	T.loot("Xn Xn", 30002)
	W.advance(2)
	local s1, s2 = log.loot[2], log.loot[3]
	T.ok("two plain copies", s1.item == 30002 and s2.item == 30002 and s1.u == nil and s2.u == nil)
	local row
	for _, r in ipairs(X.LootRows()) do if r.e == s2 then row = r end end
	T.ok("removed", X.RemoveLoot(row))
	T.check("two entries left", #log.loot, 2)
	T.ok("the other plain copy stays", log.loot[2] == s1)
	W.advance(2)
end)

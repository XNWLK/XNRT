-- XNRT test scenes, part 3: handing out loot. Give out -> a popup for everyone with XNRT, answers seen by everyone,
-- Assign by the raid leader / an assist only, the winner in every running log, a trade with the winner, the Loot tab
-- and the temporary Test tab.
local A = T.X

-- Xn Xn leads, Ann Lee assists, Bob Ray is a raider; `extra` adds more players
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
-- the shown rows of a player's loot popup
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
local function typeInto(box, text)
	box:SetText(text)
	local s = box:GetScript("OnTextChanged")
	if s then s(box, true) end
end
local function answerOf(p, u, name)
	local it = A(p).lootSession[u]
	local a = it and it.a and it.a[name]
	return a and (a.c .. (a.x and (":" .. a.x) or "")) or nil
end
local function openTab(p, tab)
	local X = A(p)
	if not p.env.XNRTFrame or not p.env.XNRTFrame:IsShown() then p.env.SlashCmdList.XNRT("") end
	X.UI.Select(tab)
	W.advance(0.5)
end
local function screen(p)
	return W.screen(p, p.env.XNRTFrame)
end
local function chatHas(p, text)
	for _, line in ipairs(p.chat) do if line:find(text, 1, true) then return true end end
	return false
end

T.scene("loot: give out reaches everyone with XNRT, answers are seen by all, Other needs text, close = pass", function()
	local ps = group({"Pug Guy:ROGUE:-"})
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	A(ann).StartLog()
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	local e = log.loot[1]
	T.check("the drop is in Xn's log", e and e.name, "Robe of Unseen Whispers")
	local it = X.GiveOut(e, log)
	T.ok("given out", it ~= nil)
	local u = e.u
	T.ok("the entry has an id", type(u) == "string")
	W.advance(3)
	-- everyone with XNRT has the popup, also Bob who does not log
	for _, p in ipairs({xn, ann, bob}) do
		T.ok(p.short .. " sees the popup", rowFor(p, "Robe of Unseen Whispers") ~= nil)
	end
	T.check("Bob does not log", A(bob).ActiveLog(), nil)
	T.ok("Bob keeps the item in his session", A(bob).lootSession[u] ~= nil)
	local annEntry = A(ann).ActiveLog().loot[1]
	T.check("Ann's own log entry is the same item", annEntry and annEntry.u, u)
	-- Bob: BiS
	rowFor(bob, "Robe").bis:Click()
	-- Ann: Other stays greyed out until something is typed
	local r = rowFor(ann, "Robe")
	T.ok("Other is greyed out", not r.other:IsEnabled())
	r.other:Click()
	T.check("Other without text does nothing", answerOf(ann, u, "Ann Lee"), nil)
	T.check("Other without text is refused", A(ann).Answer(u, "other", "   "), false)
	typeInto(r.text, "pvp")
	T.ok("Other can be pressed after typing", r.other:IsEnabled())
	r.other:Click()
	-- Xn closes his popup: pass
	rowFor(xn, "Robe").close:Click()
	W.advance(3)
	for _, p in ipairs({xn, ann, bob}) do
		T.check(p.short .. " sees Bob's BiS", answerOf(p, u, "Bob Ray"), "bis")
		T.check(p.short .. " sees Ann's Other", answerOf(p, u, "Ann Lee"), "other:pvp")
		T.check(p.short .. " sees Xn's pass", answerOf(p, u, "Xn Xn"), "pass")
		T.check(p.short .. "'s popup is closed", #rows(p), 0)
	end
	T.check("answers in Ann's log", annEntry.answers["Bob Ray"] and annEntry.answers["Bob Ray"].c, "bis")
	T.check("answers in Xn's log", e.answers["Ann Lee"] and e.answers["Ann Lee"].x, "pvp")
	-- Bob changes his mind (until it is assigned)
	T.ok("the popup opens again", A(bob).ShowLootPopup(u))
	T.ok("Bob's popup is back", rowFor(bob, "Robe") ~= nil)
	W.advance(0.6) -- the popup's buttons take clicks half a second after it shows (tests-10-popup.lua)
	rowFor(bob, "Robe").upgrade:Click()
	W.advance(3)
	T.check("Xn sees the new answer", answerOf(xn, u, "Bob Ray"), "upgrade")
	T.check("Ann sees the new answer", answerOf(ann, u, "Bob Ray"), "upgrade")
	-- everyone's Loot tab shows who pressed what
	openTab(bob, "loot")
	A(bob).UI.LootSelect(u)
	local s = screen(bob)
	T.ok("Bob's Loot tab lists the item", s:find("Robe of Unseen Whispers", 1, true) ~= nil)
	T.ok("Bob's Loot tab: Ann's note", s:find("pvp", 1, true) ~= nil, s)
	T.ok("Bob's Loot tab: Ann's name", s:find("Ann Lee", 1, true) ~= nil)
end)

T.scene("loot: only the raid leader (or an allowed assist) gives out and assigns; the winner goes into every running log", function()
	local ps = group({"Cat Fox:HUNTER", "Dan Cole:SHAMAN"})
	local xn, ann, bob, cat, dan = ps[1], ps[2], ps[3], ps[4], ps[5]
	local X = A(xn)
	X.StartLog()
	A(ann).StartLog()
	A(cat).StartLog()
	T.loot("Xn Xn", 30000)
	A(cat).ActiveLog().loot = {}
	W.advance(2)
	-- Cat started logging before the drop but was out of sight of it; Dan starts only after it
	A(dan).StartLog()
	local e = X.ActiveLog().loot[1]
	-- a raider cannot give out
	T.check("Bob cannot give out", A(bob).GiveOut({item = 30002, name = "Ashen Greatsword", q = 4}), false)
	X.GiveOut(e, X.ActiveLog())
	local u = e.u
	W.advance(3)
	rowFor(bob, "Robe").bis:Click()
	W.advance(3)
	-- a raider's Assign is refused, also a forged message
	T.check("Bob cannot assign", A(bob).AssignLoot(A(bob).lootSession[u], "Bob Ray"), false)
	A(bob).Send({k = "AS", u = u, w = "Bob Ray", i = 30000, n = "Robe of Unseen Whispers", q = 4, by = "Xn Xn"})
	A(bob).Send({k = "GO", u = "Bob Ray#1-1", i = 30002, n = "Ashen Greatsword", q = 4, by = "Bob Ray"})
	W.advance(3)
	T.check("the forged assign is ignored", A(xn).lootSession[u].w, nil)
	T.check("the forged give out is ignored", A(ann).lootSession["Bob Ray#1-1"], nil)
	T.ok("Ann's popup still open", rowFor(ann, "Robe") ~= nil)
	-- Ann (assist) assigns to Bob: once Xn lets assists give out loot (tests-12-lootrights.lua)
	T.check("Ann may not yet", A(ann).AssignLoot(A(ann).lootSession[u], "Bob Ray"), false)
	X.SetLootAssists(true)
	W.advance(2)
	T.ok("Ann assigns", A(ann).AssignLoot(A(ann).lootSession[u], "Bob Ray") ~= false)
	W.advance(3)
	T.check("winner in Xn's log", e.winner, "Bob Ray")
	T.check("winner in Ann's log", A(ann).ActiveLog().loot[1].winner, "Bob Ray")
	local catEntry = A(cat).FindLoot(A(cat).ActiveLog(), u)
	T.ok("Cat's log got the entry", catEntry ~= nil)
	T.check("winner in Cat's log", catEntry and catEntry.winner, "Bob Ray")
	T.check("dropped before Dan's log started: not in it", #A(dan).ActiveLog().loot, 0)
	T.check("Bob (no log) knows the winner", A(bob).lootSession[u].w, "Bob Ray")
	for _, p in ipairs(ps) do T.check(p.short .. "'s popup closed", #rows(p), 0) end
	-- no more answers after the assign
	T.check("answers are closed", A(cat).Answer(u, "bis"), false)
	T.check("my answer cannot be changed", A(cat).ShowLootPopup(u), false)
	-- it counts in the history of the loggers
	T.check("Bob's loot in Xn's history", #X.LootOf(nil, "Bob Ray"), 1)
end)

T.scene("loot: several items at once all reach the player", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	X.StartLog()
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30002)
	W.advance(2)
	local log = X.ActiveLog()
	X.GiveOut(log.loot[1], log)
	X.GiveOut(log.loot[2], log)
	W.advance(3)
	T.check("Bob has two popup rows", #rows(bob), 2)
	rowFor(bob, "Ashen Greatsword").offspec:Click()
	T.check("one row left", #rows(bob), 1)
	W.advance(0.6) -- the rows changed: half a second before the buttons take clicks again
	rowFor(bob, "Robe").bis:Click()
	W.advance(3)
	T.check("first answer", answerOf(xn, log.loot[1].u, "Bob Ray"), "bis")
	T.check("second answer", answerOf(xn, log.loot[2].u, "Bob Ray"), "offspec")
	-- more than fit: the rest waits
	for _ = 1, 7 do X.GiveOut({item = 30002, name = "Ashen Greatsword", q = 4}) end
	W.advance(5)
	T.check("five rows shown", #rows(bob), 5)
	T.ok("the rest is waiting", tostring(A(bob).UI.lootPopup.more:GetText()):find("2 more items", 1, true) ~= nil)
	A(bob).UI.lootPopup.passAll:Click()
	W.advance(0.6)
	A(bob).UI.lootPopup.yes:Click() -- "are you sure?" Yes
	T.check("the last two show after passing", #rows(bob), 2)
end)

T.scene("loot: after a reload or a late join the open items come back", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30002)
	W.advance(2)
	local log = X.ActiveLog()
	X.GiveOut(log.loot[1], log)
	X.GiveOut(log.loot[2], log)
	W.advance(3)
	rowFor(ann, "Robe").bis:Click()
	W.advance(2)
	X.AssignLoot(log.loot[2], "Ann Lee", log)
	W.advance(3)
	local u1, u2 = log.loot[1].u, log.loot[2].u
	-- Bob's /reload: the saved list brings his unanswered popup back
	local B = A(bob)
	B.lootSession = {}
	for i = #B.lootPopup, 1, -1 do B.lootPopup[i] = nil end
	B.UI.RefreshLootPopup()
	T.check("popup gone before the reload", #rows(bob), 0)
	W.fire(bob, "ADDON_LOADED", "XNRT")
	W.advance(5)
	T.ok("the popup is back after the reload", rowFor(bob, "Robe") ~= nil)
	-- and with nothing saved (a new computer): he asks the giver
	B.lootSession = {}
	bob.env.XNRTDB.lootSession = {}
	for i = #B.lootPopup, 1, -1 do B.lootPopup[i] = nil end
	W.fire(bob, "PLAYER_ENTERING_WORLD", false, true)
	W.advance(15)
	T.ok("open item came back from Xn", B.lootSession[u1] ~= nil)
	T.check("with Ann's answer", answerOf(bob, u1, "Ann Lee"), "bis")
	T.check("the assigned one with its winner", B.lootSession[u2] and B.lootSession[u2].w, "Ann Lee")
	T.ok("popup for the open item", rowFor(bob, "Robe") ~= nil)
	T.ok("no popup for the assigned item", rowFor(bob, "Ashen") == nil)
	-- a player joining late
	local dan = W.newPlayer("Dan Cole", "SHAMAN")
	W.join("Dan Cole")
	W.advance(15)
	T.ok("Dan got the open item", A(dan).lootSession[u1] ~= nil)
	T.ok("Dan's popup", rowFor(dan, "Robe") ~= nil)
	rowFor(dan, "Robe").upgrade:Click()
	W.advance(3)
	T.check("Xn sees Dan's answer", answerOf(xn, u1, "Dan Cole"), "upgrade")
end)

T.scene("loot: after Assign a trade opens with the winner and the item goes in; not when out of range", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	W.give(xn, 30000)
	W.give(xn, 30002)
	W.give(xn, 30002)
	X.StartLog()
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	local e = log.loot[1]
	X.GiveOut(e, log)
	W.advance(3)
	rowFor(bob, "Robe").bis:Click()
	W.advance(3)
	-- Assign through the Loot tab: the menu lists Bob with his answer first
	openTab(xn, "loot")
	X.UI.LootSelectEntry(e)
	W.click(xn, "Assign")
	local menuItem = W.findButton(xn, "Bob Ray")
	T.ok("Bob is in the menu with his answer", menuItem and W.screen(xn, menuItem):find("BiS", 1, true) ~= nil)
	menuItem:Click()
	W.advance(1)
	T.check("winner", e.winner, "Bob Ray")
	T.ok("a trade is open", W.trade ~= nil and W.trade.a == xn and W.trade.b == bob)
	T.check("the item is in the trade", table.concat(W.tradeItems(xn), ","), "30000")
	T.ok("nobody accepted it", W.trade ~= nil)
	W.acceptTrade()
	W.advance(3)
	T.ok("Bob has the item", A(bob).LootInBags(30000))
	T.ok("marked traded", X.lootSession[e.u].traded == true)
	T.ok("traded in the log", e.traded == true)
	-- out of range: no trade, a hint; the Trade button later works
	local it2 = X.AddLootItem({item = 30002, name = "Ashen Greatsword", q = 4, who = "Xn Xn"})
	W.far["Ann Lee"] = true
	local trades = W.trades
	X.AssignLoot(it2, "Ann Lee", log)
	W.advance(2)
	T.check("no trade when out of range", W.trades, trades)
	T.ok("Xn is told", chatHas(xn, "too far away"))
	T.ok("trade waiting", X.LootTradePending(X.lootSession[it2.u]))
	W.far["Ann Lee"] = nil
	X.UI.LootSelectEntry(it2)
	W.click(xn, "Trade")
	W.advance(1)
	T.ok("the Trade button opens it", W.trade ~= nil and W.trade.b == ann)
	T.check("with the item", table.concat(W.tradeItems(xn), ","), "30002")
	-- a cancelled trade is not counted
	W.cancelTrade()
	W.advance(3)
	T.ok("not traded after a cancel", not X.lootSession[it2.u].traded)
	-- Ann opens the trade herself: the waiting item goes in
	ann.env.InitiateTrade("raid1")
	W.advance(1)
	T.check("placed when the winner opens the trade", table.concat(W.tradeItems(xn), ","), "30002")
	-- Xn takes it out again and the trade goes through without it: not traded
	W.takeOut(xn, 1)
	W.acceptTrade()
	W.advance(3)
	T.ok("not traded when taken out before accepting", not X.lootSession[it2.u].traded)
	ann.env.InitiateTrade("raid1")
	W.advance(1)
	T.check("placed again", table.concat(W.tradeItems(xn), ","), "30002")
	W.acceptTrade()
	W.advance(3)
	T.ok("traded", X.lootSession[it2.u].traded == true)
	-- the winner is me, or the item is not in my bags: no trade
	trades = W.trades
	local it3 = X.AddLootItem({item = 30002, name = "Ashen Greatsword", q = 4, who = "Xn Xn"})
	X.AssignLoot(it3, "Xn Xn", log)
	local it4 = X.AddLootItem({item = 30000, name = "Robe of Unseen Whispers", q = 4, who = "Xn Xn"})
	X.AssignLoot(it4, "Bob Ray", log)
	W.advance(2)
	T.check("no trade for my own item or one I do not have", W.trades, trades)
	T.ok("Xn still has his own", X.LootInBags(30002))
end)

T.scene("loot: the Loot tab and the Test tab by clicks; test items do not count", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local X = A(xn)
	-- no log running: the Test tab's fake drop still shows in the Loot tab
	openTab(xn, "test")
	W.click(xn, "Fake item drop")
	W.advance(1)
	T.ok("the Test tab counts it", screen(xn):find("Test items in the Loot tab now: 1", 1, true) ~= nil, screen(xn))
	openTab(xn, "loot")
	T.ok("in the Loot tab", screen(xn):find("Regent's Veil", 1, true) ~= nil, screen(xn))
	T.ok("title without a log", screen(xn):find("no raid log", 1, true) ~= nil)
	W.click(xn, "Regent's Veil")
	W.click(xn, "Give out")
	W.advance(3)
	local r = rowFor(bob, "Regent's Veil")
	T.ok("Bob's popup shows the test item", r ~= nil)
	T.ok("marked as a test", r and tostring(r.name:GetText()):find("(test)", 1, true) ~= nil)
	typeInto(r.text, "for my alt")
	r.other:Click()
	W.advance(3)
	T.ok("Xn's Loot tab shows Bob's note", screen(xn):find("for my alt", 1, true) ~= nil, screen(xn))
	-- Bob's tab: no lead buttons, but his answer can be changed
	openTab(bob, "loot")
	W.click(bob, "Regent's Veil")
	T.ok("Bob's Give out is greyed out", not W.findButton(bob, "Give out"):IsEnabled())
	T.ok("Bob's Assign is greyed out", not W.findButton(bob, "Assign"):IsEnabled())
	W.click(bob, "My answer")
	T.ok("Bob's popup again", rowFor(bob, "Regent") ~= nil)
	rowFor(bob, "Regent").bis:Click()
	W.advance(3)
	-- Xn assigns by clicks
	W.click(xn, "Assign")
	W.click(xn, "Bob Ray")
	W.advance(3)
	local u
	for k, it in pairs(X.lootSession) do if it.test then u = k end end
	T.check("assigned", X.lootSession[u].w, "Bob Ray")
	T.check("Bob knows", A(bob).lootSession[u].w, "Bob Ray")
	T.ok("no trade for a test item (not in the bags)", W.trade == nil)
	-- with a running log the fake drop goes into the log, marked as a test
	X.StartLog()
	X.FakeDrop()
	local e = X.ActiveLog().loot[1]
	T.ok("fake drop in the log", e and e.test == true)
	X.AssignLoot(e, "Bob Ray", X.ActiveLog())
	W.advance(2)
	T.check("test items never count in the history", #X.LootOf(nil, "Bob Ray"), 0)
	openTab(xn, "test")
	W.click(xn, "Clear test items")
	W.advance(1)
	T.check("log has no test items", #X.ActiveLog().loot, 0)
	local left = 0
	for _, it in pairs(X.lootSession) do if it.test then left = left + 1 end end
	T.check("session has no test items", left, 0)
	-- adding an item by hand: shift-click or typed
	T.ok("by link", X.AddLootByHand(W.link(30002), "Ann") ~= nil)
	T.check("looted by Ann (typed short)", X.ActiveLog().loot[1].who, "Ann Lee")
	T.ok("by item id", X.AddLootByHand("30000") ~= nil)
	T.check("name from the game", X.ActiveLog().loot[2].name, "Robe of Unseen Whispers")
	T.check("nothing for empty text", X.AddLootByHand("  "), nil)
	-- an item the game does not know: shown with what the link says, no error
	T.ok("unknown item by link", X.AddLootByHand("|cffa335ee|Hitem:99999::::::::60:::::|h[Mystery Blade]|h|r") ~= nil)
	openTab(xn, "loot")
	T.ok("the unknown item shows by its name", screen(xn):find("Mystery Blade", 1, true) ~= nil)
end)

T.scene("loot: a note goes along with any answer", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	W.resetLoot()
	W.makeGroup(T.names(ps))
	W.advance(15)
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	W.fire(xn, "CHAT_MSG_LOOT", "You receive loot: " .. W.link(30000) .. ".")
	local e = X.ActiveLog().loot[1]
	local u = X.GiveOut(e, X.ActiveLog()).u
	W.advance(3)
	local r = rowFor(bob, "Robe")
	typeInto(r.text, " last piece ")
	r.bis:Click()
	r = rowFor(ann, "Robe")
	typeInto(r.text, "small|one\nonly")
	r.offspec:Click()
	r = rowFor(xn, "Robe")
	r.upgrade:Click()
	W.advance(3)
	for _, p in ipairs(ps) do
		T.check(p.short .. " sees BiS with the note", answerOf(p, u, "Bob Ray"), "bis:last piece")
		T.check(p.short .. " sees Offspec with the note", answerOf(p, u, "Ann Lee"), "offspec:small/one only")
		T.check(p.short .. " sees Upgrade without one", answerOf(p, u, "Xn Xn"), "upgrade")
	end
	openTab(xn, "loot")
	W.click(xn, "Robe")
	T.ok("the Loot tab shows the note", screen(xn):find("last piece", 1, true) ~= nil, screen(xn))
	-- changing the answer: the note is in the box again
	openTab(bob, "loot")
	W.click(bob, "Robe")
	W.click(bob, "My answer")
	W.advance(1)
	r = rowFor(bob, "Robe")
	T.check("the note is back in the box", r and r.text:GetText(), "last piece")
	r.upgrade:Click()
	W.advance(3)
	T.check("changed, note kept", answerOf(xn, u, "Bob Ray"), "upgrade:last piece")
	-- closing with a note: a pass with the note
	W.click(bob, "My answer")
	W.advance(1)
	r = rowFor(bob, "Robe")
	typeInto(r.text, "")
	r.close:Click()
	W.advance(3)
	T.check("the note taken out", answerOf(xn, u, "Bob Ray"), "pass")
	A(bob).Answer(u, "bis", "last piece")
	W.advance(3)
	-- assigned: the raid chat line says BiS, the log and the export keep the note
	T.check("raid chat line", X.AssignChatText({n = "Robe", i = 30000, w = "Bob Ray", a = X.lootSession[u].a}):match("for .*$"), "for BiS")
	X.AssignLoot(X.lootSession[u], "Bob Ray", X.ActiveLog())
	W.advance(2)
	T.check("in the log", e.answers["Bob Ray"].c .. ":" .. tostring(e.answers["Bob Ray"].x), "bis:last piece")
	T.ok("in the Discord text", X.ExportLog(X.ActiveLog()):find("BiS: last piece", 1, true) ~= nil, X.ExportLog(X.ActiveLog()))
	openTab(xn, "raid")
	T.ok("in the Raid tab", screen(xn):find("BiS: last piece", 1, true) ~= nil, screen(xn))
end)

-- XNRT test scenes, part 7: removing an item from the Loot tab ("Remove" + a confirm). Only my own lists change; an item
-- I gave out that is still open closes the raid's popups (CX, accepted from its giver or a lead only); an assigned item
-- only leaves my lists.
local A = T.X

-- Xn Xn leads, Ann Lee assists, Bob Ray is a raider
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
-- the confirm dialog: its text, and its OK / Cancel
local function confirmText(p)
	local c = p.env.XNRTConfirm
	return c and c:IsShown() and tostring(c.text:GetText()) or nil
end
local function confirmOK(p) p.env.XNRTConfirm.ok:Click() W.advance(0.5) end
local function confirmCancel(p) p.env.XNRTConfirm.no:Click() W.advance(0.5) end
local function selectedName(p)
	local v = A(p).UI.LootSelected()
	return v and v.name or nil
end

T.scene("loot remove: a hand-added item by the Remove button with the confirm; the selection moves on", function()
	local ps = group()
	local xn = ps[1]
	local X = A(xn)
	X.StartLog()
	X.AddLootByHand(W.link(30000))
	W.advance(1)
	X.AddLootByHand(W.link(30002))
	W.advance(1)
	X.AddLootByHand("|cffa335ee|Hitem:99999::::::::60:::::|h[Mystery Blade]|h|r")
	W.advance(1)
	local log = X.ActiveLog()
	T.check("three items in the log", #log.loot, 3)
	openTab(xn, "loot")
	-- newest first: Mystery Blade, Ashen Greatsword, Robe of Unseen Whispers
	W.click(xn, "Ashen Greatsword")
	T.check("Ashen Greatsword picked", selectedName(xn), "Ashen Greatsword")
	local btn = W.findButton(xn, "Remove")
	T.ok("the Remove button is there and enabled", btn ~= nil and btn:IsEnabled())
	W.click(xn, "Remove")
	local text = confirmText(xn)
	T.ok("the confirm asks", has(text, "Remove") and has(text, "Ashen Greatsword") and has(text, "from the loot list?"), text)
	T.ok("the confirm says only my list changes", has(text, "Only your own list changes"), text)
	-- Cancel keeps it
	confirmCancel(xn)
	T.check("Cancel keeps the item", #log.loot, 3)
	W.click(xn, "Remove")
	confirmOK(xn)
	T.check("the item is gone from the log", #log.loot, 2)
	T.ok("gone from the Loot tab", not has(screen(xn), "Ashen Greatsword"), screen(xn))
	T.check("the selection moved to the next row", selectedName(xn), "Robe of Unseen Whispers")
	-- the last row: the selection goes to the one before
	W.click(xn, "Remove")
	confirmOK(xn)
	T.check("the selection moved to the row before", selectedName(xn), "Mystery Blade")
	W.click(xn, "Remove")
	confirmOK(xn)
	T.check("the log's loot list is empty", #log.loot, 0)
	T.check("nothing selected", selectedName(xn), nil)
	T.ok("the empty list text shows", has(screen(xn), "No loot yet"), screen(xn))
	T.ok("Remove is greyed out with nothing picked", not W.findButton(xn, "Remove"):IsEnabled())
	-- removing nothing does not fail
	T.check("removing nothing", X.RemoveLoot(nil), false)
	W.advance(2)
end)

T.scene("loot remove: an item I gave out that is still open closes everyone's popups", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	A(ann).StartLog()
	T.loot("Xn Xn", 30000)
	T.loot("Xn Xn", 30002)
	W.advance(2)
	local log = X.ActiveLog()
	local robe, sword = log.loot[1], log.loot[2]
	X.GiveOut(robe, log)
	X.GiveOut(sword, log)
	W.advance(3)
	local u = robe.u
	T.ok("Bob has the popup", rowFor(bob, "Robe of Unseen Whispers") ~= nil)
	T.ok("Ann has the popup", rowFor(ann, "Robe of Unseen Whispers") ~= nil)
	rowFor(bob, "Robe").bis:Click()
	W.advance(3)
	-- Xn removes the robe through the Loot tab
	openTab(xn, "loot")
	X.UI.LootSelectEntry(robe)
	W.click(xn, "Remove")
	local text = confirmText(xn)
	T.ok("the confirm says it is open for the raid", has(text, "It is still open for the raid - their popups close too."), text)
	confirmOK(xn)
	W.advance(3)
	T.check("gone from Xn's log", X.FindLoot(log, u), nil)
	T.check("gone from Xn's session", X.lootSession[u], nil)
	T.check("gone from Xn's saved session", xn.env.XNRTDB.lootSession[u], nil)
	for _, p in ipairs({ann, bob}) do
		T.ok(p.short .. "'s popup for it closed", rowFor(p, "Robe of Unseen Whispers") == nil)
		T.check(p.short .. "'s session dropped it", A(p).lootSession[u], nil)
		T.ok(p.short .. "'s other popup stays", rowFor(p, "Ashen Greatsword") ~= nil)
	end
	-- Ann logs: her own record of the drop stays, as a plain looted item
	local annRobe
	for _, e in ipairs(A(ann).ActiveLog().loot) do if e.item == 30000 then annRobe = e end end
	T.ok("Ann's log keeps her own entry", annRobe ~= nil)
	T.ok("no longer marked given out", annRobe and not annRobe.out and annRobe.u == nil)
	-- an assist (not the giver) removes the other open item: also closes it for everyone, once Xn lets assists give out
	-- loot (without that only her own list changes: tests-12-lootrights.lua)
	X.SetLootAssists(true)
	W.advance(2)
	local su = sword.u
	openTab(ann, "loot")
	A(ann).UI.LootSelect(su)
	W.click(ann, "Remove")
	T.ok("Ann's confirm says the popups close", has(confirmText(ann), "their popups close too"), confirmText(ann))
	confirmOK(ann)
	W.advance(3)
	T.ok("Bob's popup closed", rowFor(bob, "Ashen Greatsword") == nil)
	T.check("Xn's session dropped it", X.lootSession[su], nil)
	T.check("Bob has no popup left", #rows(bob), 0)
	-- Xn's own log is his: the entry stays, as a plain looted item again
	T.ok("Xn still has the sword in his log", X.ActiveLog().loot[1] == sword)
	T.ok("not given out any more", not sword.out and sword.u == nil)
	T.check("Ann's own list: gone", A(ann).lootSession[su], nil)
end)

T.scene("loot remove: a raider's CX is ignored; a raider's Remove only changes his own list", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	X.GiveOut(log.loot[1], log)
	W.advance(3)
	local u = log.loot[1].u
	-- a forged close from Bob
	A(bob).Send({k = "CX", u = u})
	W.advance(3)
	T.ok("Ann's popup is still open", rowFor(ann, "Robe of Unseen Whispers") ~= nil)
	T.ok("Ann still has the item", A(ann).lootSession[u] ~= nil)
	T.ok("Xn still has the item", X.lootSession[u] ~= nil)
	-- Bob removes it from his own list: no message, nobody else is touched
	openTab(bob, "loot")
	A(bob).UI.LootSelect(u)
	W.click(bob, "Remove")
	T.ok("Bob's confirm: only his list", has(confirmText(bob), "Only your list changes - it stays open for the raid."), confirmText(bob))
	confirmOK(bob)
	W.advance(3)
	T.check("gone from Bob's list", A(bob).lootSession[u], nil)
	T.ok("Bob's popup closed", rowFor(bob, "Robe") == nil)
	T.ok("Ann's popup still open", rowFor(ann, "Robe of Unseen Whispers") ~= nil)
	T.ok("Xn still has it in his log", X.FindLoot(log, u) ~= nil)
	-- a CX for an item that is not known, or with no id, does nothing
	A(xn).Send({k = "CX", u = "nobody#1"})
	A(xn).Send({k = "CX"})
	W.advance(3)
	T.ok("Ann's popup still open after odd messages", rowFor(ann, "Robe of Unseen Whispers") ~= nil)
end)

T.scene("loot remove: removing an assigned item touches nobody else", function()
	local ps = group()
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local X = A(xn)
	X.StartLog()
	A(ann).StartLog()
	T.loot("Xn Xn", 30000)
	W.advance(2)
	local log = X.ActiveLog()
	local e = log.loot[1]
	X.GiveOut(e, log)
	W.advance(3)
	local u = e.u
	X.AssignLoot(e, "Bob Ray", log)
	W.advance(3)
	T.check("assigned", A(ann).lootSession[u].w, "Bob Ray")
	openTab(xn, "loot")
	X.UI.LootSelectEntry(e)
	W.click(xn, "Remove")
	T.ok("the confirm says it is assigned", has(confirmText(xn), "It is assigned already: only your list changes, nobody else's."), confirmText(xn))
	confirmOK(xn)
	W.advance(3)
	T.check("gone from Xn's log", #log.loot, 0)
	T.check("gone from Xn's session", X.lootSession[u], nil)
	local annE = A(ann).FindLoot(A(ann).ActiveLog(), u)
	T.ok("Ann's log keeps it", annE ~= nil)
	T.check("with the winner", annE and annE.winner, "Bob Ray")
	T.check("Ann's session keeps it", A(ann).lootSession[u] and A(ann).lootSession[u].w, "Bob Ray")
	T.check("Bob's session keeps it", A(bob).lootSession[u] and A(bob).lootSession[u].w, "Bob Ray")
	T.check("still in Ann's history", #A(ann).LootOf(nil, "Bob Ray"), 1)
end)

T.scene("loot remove: without a log, the last item leaves an empty list without errors", function()
	local ps = group()
	local xn = ps[1]
	local X = A(xn)
	T.ok("added without a log", X.AddLootByHand("30000") ~= nil)
	openTab(xn, "loot")
	W.click(xn, "Robe of Unseen Whispers")
	W.click(xn, "Remove")
	T.ok("the confirm asks", has(confirmText(xn), "from the loot list?"), confirmText(xn))
	confirmOK(xn)
	local left = 0
	for _ in pairs(X.lootSession) do left = left + 1 end
	T.check("the session list is empty", left, 0)
	T.check("nothing selected", selectedName(xn), nil)
	T.ok("the empty list text shows", has(screen(xn), "No loot yet"), screen(xn))
	-- the tab is drawn again with the empty list: no errors
	X.UI.Select("raid")
	W.advance(0.5)
	X.UI.Select("loot")
	W.advance(1)
	T.ok("still empty", not has(screen(xn), "Robe of Unseen Whispers"))
end)

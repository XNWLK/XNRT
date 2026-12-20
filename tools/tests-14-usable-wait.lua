-- XNRT test scenes, part 14: "Only show loot I can use" with items this client has not loaded yet. Seen in the game
-- (2026-12-20): one warlock got no popup for the Sentinel token ("Classes: Paladin, Rogue, Priest"), another warlock
-- did - his client had never seen the item, so its tooltip had no "Classes:" line yet. Now XNRT asks the game for the
-- item and waits (at most 3 s, each item on its own) before it decides: popup, automatic pass "can't use", or the
-- popup when it still cannot tell. Also /xnrt usable <item>.
local A = T.X

-- made-up item ids; the world's item cache (tools/world.lua): uncached = not seen by this client yet, loadAfter =
-- seconds until the game sends it, tooltipLate = the tooltip lags behind (tooltipPartial: without the "Classes:" line)
local ITEMS = {
	-- the real Test tab items (Loot.lua X.TEST_ITEMS), for /xnrt usable
	[278207] = {name = "Ironoak Breastplate", q = 4, class = 4, sub = 4, loc = "INVTYPE_CHEST"},
	[279032] = {name = "Corrupted Helm of the Sentinel", q = 4, class = 15, sub = 0, loc = "", classes = "Paladin, Rogue, Priest"},
	-- the Sentinel token on a client that has not seen it: arrives 1 s after asking
	[32001] = {name = "Corrupted Helm of the Sentinel", q = 4, class = 15, sub = 0, loc = "", classes = "|cffff2020Paladin, Rogue, Priest|r", uncached = true, loadAfter = 1},
	-- a token whose data never arrives
	[32002] = {name = "Lost Token", q = 4, class = 15, sub = 0, loc = "", classes = "Mage", uncached = true},
	-- data there at once, the tooltip not ready for 0.3 s ("Retrieving item information")
	[32003] = {name = "Slow Tooltip Token", q = 4, class = 15, sub = 0, loc = "", classes = "Paladin, Rogue, Priest", tooltipLate = 0.3},
	-- arrives after 0.5 s, then the tooltip shows the name only (no "Classes:" line) for 0.3 s more
	[32004] = {name = "Lagging Token", q = 4, class = 15, sub = 0, loc = "", classes = "Paladin, Rogue, Priest", uncached = true, loadAfter = 0.5, tooltipLate = 0.3, tooltipPartial = true},
	-- plain items, cached
	[32005] = {name = "Robe of the Wait", q = 4, class = 4, sub = 1, loc = "INVTYPE_ROBE"},
	[32006] = {name = "Cloak of the Wait", q = 4, class = 4, sub = 1, loc = "INVTYPE_CLOAK"},
	[32007] = {name = "Cached Sentinel Token", q = 4, class = 15, sub = 0, loc = "", classes = "Paladin, Rogue, Priest"},
	-- a cloth robe for mages only, not seen yet: by its type a warlock could wear it, the "Classes:" line says no
	[32009] = {name = "Corrupted Helm of the Sentinel", q = 4, class = 15, sub = 0, loc = "", classes = "Paladin, Rogue, Priest", uncached = true, loadAfter = 2.5},
	[32008] = {name = "Unseen Mage Robe", q = 4, class = 4, sub = 1, loc = "INVTYPE_ROBE", classes = "Mage", uncached = true, loadAfter = 1},
}
for id, it in pairs(ITEMS) do W.items[id] = it end

-- Xn Xn (warlock) leads and gives out; Wil (warlock), Pri (priest), War (warrior)
local function group()
	local ps = T.world({"Xn Xn:WARLOCK", "Wil Dark:WARLOCK", "Pri Light:PRIEST", "War Steel:WARRIOR"})
	W.resetLoot()
	local names = {}
	for _, p in ipairs(ps) do
		names[#names + 1] = p.short
		p.sounds = 0
		p.env.PlaySound = function() p.sounds = p.sounds + 1 end
		-- the giver looted them: his client has every item
		for _, id in ipairs({32001, 32004, 32008, 32009}) do p.loaded[id] = ps[1] == p or nil end
	end
	W.makeGroup(names, true)
	W.advance(15)
	return ps
end
local function give(xn, id)
	local it = W.items[id]
	return A(xn).GiveOut({item = id, name = it.name, q = 4, link = W.link(id)}).u
end
local function popped(p, u) return A(p).Contains(A(p).lootPopup, u) ~= nil end
local function answer(p, u, name)
	local it = A(p).lootSession[u]
	local a = it and it.a and it.a[name or p.name]
	return a and (a.c .. (a.x and (" / " .. a.x) or "")) or nil
end
local function waiting(p, u) return A(p).lootWaits[u] ~= nil end
local function has(s, text) return tostring(s or ""):find(text, 1, true) ~= nil end
-- advances in small steps until fn() is true (at most max seconds)
local function untilTrue(fn, max)
	local t = 0
	while not fn() do
		if t >= max then return false end
		W.advance(0.05)
		t = t + 0.05
	end
	return true
end
local function order(p)
	local out = {}
	for _, u in ipairs(A(p).lootPopup) do out[#out + 1] = A(p).lootSession[u].n end
	return table.concat(out, ", ")
end

T.scene("usable wait: a warlock who never saw the Sentinel token gets no popup and passes once it loads; a priest gets it", function()
	local ps = group()
	local xn, wil, pri, war = ps[1], ps[2], ps[3], ps[4]
	local u = give(xn, 32001)
	W.advance(0.3)
	T.check("Xn's client has it: he passes at once", answer(xn, u), "pass / can't use")
	T.ok("Wil: no popup yet", not popped(wil, u))
	T.check("Wil: no answer yet", answer(wil, u), nil)
	T.ok("Wil waits for the item's data", waiting(wil, u))
	T.ok("Pri: no popup yet either", not popped(pri, u))
	T.ok("Pri waits too", waiting(pri, u))
	T.ok("Wil's client asked the game for it", wil.loadAsks > 0)
	T.check("no sound while waiting", pri.sounds, 0)
	-- the data arrives about 1 s after the GO
	W.advance(0.9)
	T.check("Wil passes by himself: can't use", answer(wil, u), "pass / can't use")
	T.ok("Wil never got the popup", not popped(wil, u))
	T.ok("Wil waits no more", not waiting(wil, u))
	T.check("War passes too", answer(war, u), "pass / can't use")
	T.ok("Pri gets the popup", popped(pri, u))
	T.check("with its sound", pri.sounds, 1)
	T.check("Pri has not answered", answer(pri, u), nil)
	-- the popup that just came is guarded against a misclick
	local f = A(pri).UI.lootPopup
	T.ok("Pri's Pass all takes no click right away", f and not f.passAll:IsEnabled())
	W.advance(0.6)
	T.ok("a moment later it does", f.passAll:IsEnabled())
	-- the giver sees Wil's reason
	W.advance(1)
	T.check("Xn sees Wil's pass with the note", answer(xn, u, "Wil Dark"), "pass / can't use")
	W.advance(5)
	T.check("nothing more from Wil later", answer(xn, u, "Wil Dark"), "pass / can't use")
	T.ok("and still no popup", not popped(wil, u))
end)

T.scene("usable wait: data that never comes shows the popup after about 3 s; cached items decide at once", function()
	local ps = group()
	local xn, wil, pri = ps[1], ps[2], ps[3]
	local lost = give(xn, 32002)
	W.advance(2.5)
	T.ok("2.5 s: Wil still waits", waiting(wil, lost) and not popped(wil, lost))
	W.advance(1)
	T.ok("after 3 s: the popup (cannot tell)", popped(wil, lost))
	T.check("no automatic answer", answer(wil, lost), nil)
	T.check("with its sound", wil.sounds, 1)
	-- cached: no wait at all
	W.advance(1)
	local robe = give(xn, 32005)
	W.advance(0.2)
	T.ok("cached robe: Wil's popup right away", popped(wil, robe) and not waiting(wil, robe))
	W.advance(1)
	local token = give(xn, 32007)
	W.advance(0.2)
	T.check("cached token: Wil passes right away", answer(wil, token), "pass / can't use")
	T.ok("cached token: Pri's popup right away", popped(pri, token) and not waiting(pri, token))
	-- an item the game does not know at all: the game says so, the popup shows without the full wait
	W.advance(1)
	local mystery = A(xn).GiveOut({item = 32999, name = "Mystery Item", q = 4}).u
	W.advance(0.5)
	T.ok("unknown item: the popup", popped(wil, mystery))
end)

T.scene("usable wait: the tooltip lags behind the data - one more look before deciding", function()
	local ps = group()
	local xn, wil, pri = ps[1], ps[2], ps[3]
	-- the data is there, the tooltip says "Retrieving item information" for 0.3 s
	local slow = give(xn, 32003)
	W.advance(0.2)
	T.ok("Wil waits for the tooltip", waiting(wil, slow) and not popped(wil, slow))
	W.advance(1)
	T.check("then passes", answer(wil, slow), "pass / can't use")
	T.ok("no popup for Wil", not popped(wil, slow))
	T.ok("Pri gets it", popped(pri, slow))
	-- the data arrives, but its tooltip has no "Classes:" line yet: one more look 0.5 s later finds it
	local lag = give(xn, 32004)
	W.advance(0.8)
	T.ok("0.8 s: Wil still undecided (no popup, no answer)", not popped(wil, lag) and answer(wil, lag) == nil)
	W.advance(1)
	T.check("then Wil passes", answer(wil, lag), "pass / can't use")
	T.ok("still no popup for Wil", not popped(wil, lag))
	T.ok("Pri gets it", popped(pri, lag))
	-- a cloth robe for mages only that Wil's client has not seen: cloth alone would say yes - the wait finds "Mage"
	local robe = give(xn, 32008)
	W.advance(0.3)
	T.ok("cloth, not loaded: Wil waits (no popup)", waiting(wil, robe) and not popped(wil, robe))
	W.advance(1.5)
	T.check("Classes: Mage - Wil passes", answer(wil, robe), "pass / can't use")
	T.check("and so does Pri", answer(pri, robe), "pass / can't use")
	T.ok("Xn's own client had it: passed at once", answer(xn, robe) == "pass / can't use")
end)

T.scene("usable wait: Give out all with a mix keeps the drop order; a hand answer or Assign while waiting wins", function()
	local ps = group()
	local xn, wil, pri, war = ps[1], ps[2], ps[3], ps[4]
	-- given out together (like Give out all): robe (cached), Sentinel token (not loaded), cloak (cached), lost token
	local robe = give(xn, 32005)
	local token = give(xn, 32001)
	local cloak = give(xn, 32006)
	local lost = give(xn, 32002)
	-- (the GO messages go out a little apart: the token's data comes 1 s after its GO, the cloak's GO before that)
	T.ok("the cloak arrives", untilTrue(function() return popped(pri, cloak) end, 3))
	T.check("Pri at first: the cached ones", order(pri), "Robe of the Wait, Cloak of the Wait")
	T.ok("the token loads", untilTrue(function() return popped(pri, token) end, 3))
	W.advance(0.2)
	T.check("Pri after the token loaded: in the drop order", order(pri), "Robe of the Wait, Corrupted Helm of the Sentinel, Cloak of the Wait")
	T.check("Wil: the token passed, the rest shows", order(wil), "Robe of the Wait, Cloak of the Wait")
	T.check("Wil's pass", answer(wil, token), "pass / can't use")
	T.ok("the lost token shows after its 3 s", untilTrue(function() return popped(pri, lost) end, 5))
	W.advance(0.5)
	T.check("Pri after 3 s: the lost token last", order(pri), "Robe of the Wait, Corrupted Helm of the Sentinel, Cloak of the Wait, Lost Token")
	T.check("War: robe, cloak (the warrior wears cloth), lost token", order(war), "Robe of the Wait, Cloak of the Wait, Lost Token")

	-- "My answer" while waiting: the popup opens by hand, no automatic answer later
	-- (32009: the same token on a slower server, its data comes 2.5 s after asking)
	W.advance(3)
	local t2 = give(xn, 32009)
	local t3 = give(xn, 32009)
	local t4 = give(xn, 32009)
	T.ok("all three reach Wil", untilTrue(function() return A(wil).lootSession[t4] ~= nil end, 2))
	T.ok("Wil waits for all three", waiting(wil, t2) and waiting(wil, t3) and waiting(wil, t4))
	A(wil).ShowLootPopup(t2)
	T.ok("My answer opens it", popped(wil, t2))
	-- an answer by hand while waiting
	A(wil).Answer(t3, "offspec")
	-- assigned while waiting
	A(xn).AssignLoot(A(xn).lootSession[t4], "War Steel")
	T.ok("Wil learns it is assigned (before its data came)", untilTrue(function() local it = A(wil).lootSession[t4] return it and it.w ~= nil end, 2))
	T.ok("the assigned one waits no more", not waiting(wil, t4))
	T.ok("the ones opened or answered by hand wait no more either", not waiting(wil, t3) and not waiting(wil, t2))
	W.advance(3)
	T.check("opened by hand: no automatic answer", answer(wil, t2), nil)
	T.ok("its popup stays", popped(wil, t2))
	T.check("the hand answer stays", answer(wil, t3), "offspec")
	T.check("Xn sees the hand answer", answer(xn, t3, "Wil Dark"), "offspec")
	T.check("the assigned one got no answer from Wil", answer(xn, t4, "Wil Dark"), nil)
	T.ok("no popup for the assigned one", not popped(wil, t4))
	T.check("nothing left waiting", next(A(wil).lootWaits), nil)
end)

T.scene("usable wait: /xnrt usable <item> prints what XNRT sees", function()
	local ps = group()
	local wil, pri = ps[2], ps[3]
	local function run(p, arg)
		p.chat = {}
		p.env.SlashCmdList.XNRT("usable " .. arg)
		return table.concat(p.chat, "\n")
	end
	local s = run(wil, W.link(279032))
	T.ok("names the item and id", has(s, "Corrupted Helm of the Sentinel") and has(s, "(id 279032)"), s)
	T.ok("class and level", has(s, "you: WARLOCK (WARLOCK), level 60"), s)
	T.ok("item type", has(s, "item: other (class 15), subclass 0, slot -"), s)
	T.ok("data loaded", has(s, "data: loaded"), s)
	T.ok("the Classes line", has(s, "Classes line: Paladin, Rogue, Priest"), s)
	T.ok("verdict", has(s, "verdict: cannot use"), s)
	s = run(pri, "279032")
	T.ok("priest by id: can use", has(s, "verdict: can use"), s)
	s = run(wil, "278207")
	T.ok("plate: armor, subclass 4 plate, chest", has(s, "item: armor (class 4), subclass 4 plate, slot INVTYPE_CHEST"), s)
	T.ok("plate: no Classes line", has(s, "Classes line: none"), s)
	T.ok("plate: cannot use", has(s, "verdict: cannot use"), s)
	-- not loaded yet on Wil's client: says so, and asks the game
	s = run(wil, "32001")
	T.ok("not loaded: data", has(s, "data: not loaded yet"), s)
	T.ok("not loaded: Classes line", has(s, "Classes line: not loaded"), s)
	T.ok("not loaded: cannot tell", has(s, "verdict: cannot tell yet (still loading"), s)
	W.advance(1.5)
	s = run(wil, "32001")
	T.ok("a moment later: loaded", has(s, "data: loaded") and has(s, "Classes line: Paladin, Rogue, Priest") and has(s, "verdict: cannot use"), s)
	s = run(wil, "")
	T.ok("no item: how to use it", has(s, "usage: /xnrt usable"), s)
	s = run(wil, "32999")
	T.ok("unknown id", has(s, "type unknown") and has(s, "cannot tell"), s)
	wil.chat = {}
	wil.env.SlashCmdList.XNRT("help")
	T.ok("in the help list", has(table.concat(wil.chat, "\n"), "/xnrt usable <item link or id>"))
end)

for id in pairs(ITEMS) do W.items[id] = nil end

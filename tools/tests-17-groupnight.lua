-- XNRT test scenes, part 17: a raid night in the groups and messages - who has XNRT after a /reload, long messages cut
-- by a boss fight, lockouts sent once, splits of more than 20 players, layouts that are not overwritten, swaps while
-- players move, waiting for a fight, the break timer.
local A = T.X

local function chat(p) return table.concat(p.chat, "\n") end
local function said(p, text) return chat(p):find(text, 1, true) ~= nil end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function settle(X, seconds)
	local t = 0
	while t < (seconds or 120) and X.MoverBusy() do W.advance(0.5) t = t + 0.5 end
	return t
end
-- a group place in the Team tab
local function slots(p)
	local out = {}
	for _, f in ipairs(p.frames) do if f.kind == "Button" and f.label and f.w == 144 then out[#out + 1] = f end end
	return out
end
local function slot(p, name) for _, f in ipairs(slots(p)) do if f.name == name then return f end end end
-- names of the highlighted places
local function highlights(p)
	local marked = {}
	for _, f in ipairs(slots(p)) do f.SetBackdropColor = function(s, _, _, _, a) s.alpha = a end end
	A(p).UI.Refresh(true)
	for _, f in ipairs(slots(p)) do if (f.alpha or 0) > 0.4 then marked[#marked + 1] = tostring(f.name) end end
	return table.concat(marked, ", ")
end
local function answerDialog(p, text)
	local d = p.env.XNRTDialog
	if text then d.line:SetText(text) end
	d.ok:Click()
end

-- [[ who has XNRT ]]
T.scene("group night: after a /reload everyone with XNRT is known again within seconds", function()
	local ps = T.world(T.raidOf(20, {"Xn Xn:WARLOCK"}, 12))
	W.makeGroup(T.names(ps))
	W.advance(40)
	T.check("known before", count(A(ps[1]).peers), 11)
	local xn = W.reload(ps[1])
	local X = A(xn)
	W.advance(1)
	T.check("the list is not to be trusted yet", X.PeersSettled(), false)
	local sent = W.sent
	W.advance(29)
	T.check("all 11 known 30 s after the /reload", count(X.peers), 11)
	T.check("with their version", X.PeerVersion("P2 Test"), X.VERSION)
	T.check("nobody without XNRT", X.PeerVersion("P20 Test"), nil)
	T.check("now the list counts", X.PeersSettled(), true)
	T.ok("few messages for it", W.sent - sent <= 30, W.sent - sent)
end)

T.scene("group night: a raid that forms one by one ends with everyone knowing everyone", function()
	local ps = T.world(T.raidOf(14, {"Xn Xn:WARLOCK"}))
	W.makeGroup({ps[1].short, ps[2].short})
	for i = 3, #ps do W.advance(3) W.join(ps[i].short) end
	W.advance(30)
	local missing = 0
	for _, p in ipairs(ps) do missing = missing + (#ps - 1 - count(A(p).peers)) end
	T.check("nobody misses anybody", missing, 0)
	-- the button pressed many times: one answer each
	local sent = W.sent
	for i = 1, 5 do A(ps[1]).AskVersions() end
	W.advance(20)
	T.ok("one answer per player", W.sent - sent <= 5 + #ps, W.sent - sent)
end)

-- how XNRT 0.3.7 does it (its Sync.lua, shortened): answers a hello only from players new to it, "VQ" at once
local OLD_SYNC = [[
local ADDON, X = ...
X.peers = {}
X.SawPeer = function() end
X.PeersSettled = function() return true end
local lastHello = -100
function X.SendHello() if not X.GroupChannel() then return end lastHello = GetTime() X.Send({k = "H", v = "0.3.7"}, nil, 1) end
X.commHandlers.H = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	local isNew = not X.peers[sender] or GetTime() - X.peers[sender].t > 600
	X.peers[sender] = {v = type(msg.v) == "string" and msg.v or "?", t = GetTime()}
	if isNew and GetTime() - lastHello > 10 then X.Debounce("hello", 1 + math.random() * 2, X.SendHello) end
end
function X.PeerVersion(name) local p = X.peers[name] return p and p.v end
X.commHandlers.VQ = function(msg, sender) if X.InMyGroup(sender) then X.SendHello() end end
local was = false
X.On("GROUP_ROSTER_UPDATE", function()
	if IsInGroup() and not was then X.Debounce("hello", 2 + math.random() * 2, X.SendHello) end
	was = IsInGroup()
end)
]]
T.scene("group night: players with XNRT 0.3.7 are found too, after joining and after a /reload", function()
	local _, sources = debug.getupvalue(W.source, 1)
	local new = sources["Sync.lua"]
	local ps = T.world({"Xn Xn:WARLOCK"})
	W.source("Sync.lua", OLD_SYNC)
	for i, n in ipairs({"Old One", "Old Two", "Old Three"}) do ps[i + 1] = W.newPlayer(n, "MAGE") end
	W.source("Sync.lua", new)
	ps[5] = W.newPlayer("Ann Lee", "PRIEST")
	W.makeGroup(T.names(ps))
	W.advance(30)
	T.check("found after joining", A(ps[1]).PeerVersion("Old Two"), "0.3.7")
	T.check("they know me", A(ps[2]).PeerVersion("Xn Xn"), A(ps[1]).VERSION)
	local xn = W.reload(ps[1])
	W.advance(30)
	T.check("found after a /reload", A(xn).PeerVersion("Old Three"), "0.3.7")
	T.check("all four", count(A(xn).peers), 4)
	T.check("list complete", A(xn).PeersSettled(), true)
end)

T.scene("group night: any message shows that somebody has XNRT; a fight only delays the list", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Pug Guy:MAGE:-"})
	W.makeGroup(T.names(ps))
	W.advance(40)
	local X = A(ps[1])
	X.peers = {}
	A(ps[2]).Send({k = "anything"}, nil, 1)
	W.advance(1)
	T.ok("Ann counts after any message", X.PeerVersion("Ann Lee") ~= nil)
	-- a /reload just before a pull: nothing can be asked during the fight
	W.encounter = {id = 1}
	local xn = W.reload(ps[1])
	W.advance(90)
	T.check("still finding out", A(xn).PeersSettled(), false)
	W.encounter = nil
	W.advance(30)
	T.ok("found after the fight", A(xn).PeerVersion("Ann Lee") ~= nil)
	T.check("list complete", A(xn).PeersSettled(), true)
	-- out of the group
	W.leave("Xn Xn")
	W.advance(1)
	T.check("nobody left", count(A(xn).peers), 0)
end)

-- [[ long messages ]]
T.scene("group night: a long message cut by a boss fight arrives after it", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup(T.names(ps))
	W.advance(40)
	local X, Y = A(ps[1]), A(ps[2])
	local got
	Y.commHandlers.TEST = function(msg) got = msg.text end
	local text = string.rep("0123456789", 400)
	X.Send({k = "TEST", text = text}, nil, 3)
	W.advance(1.5)
	T.check("only a part is there", got, nil)
	T.check("one half-received message", Y.CommPartial and Y.CommPartial(), 1)
	-- Ann is not told about the fight: only the sender's messages are blocked
	W.encounter = {id = 1}
	W.advance(180)
	X.Send({k = "H", v = "1", q = 0}, nil, 1) -- goes out before the rest
	W.encounter = nil
	W.advance(20)
	T.ok("complete after 3 minutes of fight", got == text, got and #got)
	T.check("nothing kept", Y.CommPartial(), 0)
end)

T.scene("group night: half-received messages are given up and never fill the memory", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup(T.names(ps))
	W.advance(40)
	local Y = A(ps[2])
	local function piece(text) W.fire(ps[2], "CHAT_MSG_ADDON", "XNRT", text, "RAID", "Xn-Xn-" .. W.REALM, "Ann Lee") end
	-- the start of many messages, never finished
	for i = 1, 50 do piece("Fx" .. i .. ":" .. string.rep("a", 240)) end
	T.check("eight at most", Y.CommPartial(), 8)
	-- one that never ends
	for i = 1, 3000 do piece("Mx50:" .. string.rep("b", 240)) end
	local _, bytes = Y.CommPartial()
	T.ok("a quarter of a megabyte at most", bytes <= 256 * 1024, bytes)
	-- the sender goes on talking about other things: the rest will not come
	for i = 1, 12 do W.advance(10) piece("Szz:" .. A(ps[1]).Ser({k = "nothing"})) end
	T.check("given up", Y.CommPartial(), 0)
	piece("Fy1:abc")
	W.leave("Xn Xn")
	W.advance(35)
	T.check("gone with the sender", Y.CommPartial(), 0)
	-- broken numbers and lengths are refused without a Lua error
	for _, s in ipairs({"s2.5:abcd", "n1e999;", "s-1:", "tn1;"}) do
		local ok, v = pcall(Y.Deser, s)
		T.ok("refused: " .. s, ok and v == nil, v)
	end
end)

-- [[ lockouts ]]
T.scene("group night: lockouts go out once, and again only for news or a new listener", function()
	local ps = T.world(T.raidOf(10, {"Xn Xn:WARLOCK", "Ann Lee:PRIEST"}))
	local late = W.newPlayer("Late Guy", "ROGUE")
	for _, p in ipairs(ps) do p.saved = {{"Hyjal Summit", 300000, 3, 8}} end
	W.makeGroup(T.names(ps))
	W.advance(60)
	T.check("Ann sees my lockout", A(ps[2]).LockFor("Xn Xn", "Hyjal Summit").done, 3)
	local locks = 0
	for _, p in ipairs(ps) do
		local send = p.env.C_ChatInfo.SendAddonMessage
		p.env.C_ChatInfo.SendAddonMessage = function(prefix, text, ...) if text:find("s2:LK", 1, true) then locks = locks + 1 end return send(prefix, text, ...) end
	end
	for i = 1, 5 do
		W.rosterChanged()
		for _, p in ipairs(ps) do p.env.RequestRaidInfo() end
		for _, p in ipairs(ps) do p.saved[1][2] = p.saved[1][2] - 12 end
		W.advance(12)
	end
	T.check("group changes and the same lockouts: nothing sent", locks, 0)
	ps[1].saved[1][3] = 4
	ps[1].env.RequestRaidInfo()
	W.advance(12)
	T.check("one more boss: sent once", locks, 1)
	T.check("Ann has the news", A(ps[2]).LockFor("Xn Xn", "Hyjal Summit").done, 4)
	W.join("Late Guy")
	W.advance(40)
	T.check("somebody new hears it", (A(late).LockFor("Xn Xn", "Hyjal Summit") or {}).done, 4)
	T.ok("once per player", locks <= 11, locks)
end)

-- [[ split ]]
T.scene("group night: splitting more than 20 players drops nobody and names the real groups", function()
	for _, c in ipairs({{12, "groups 1-2", "groups 3-4"}, {20, "groups 1-2", "groups 3-4"}, {22, "groups 1-3", "groups 4-6"}, {25, "groups 1-3", "groups 4-6"}, {40, "groups 1-4", "groups 5-8"}}) do
		local n = c[1]
		local ps = T.world(T.raidOf(n, {"Xn Xn:WARLOCK", "Ann Lee:PRIEST"}, 1))
		W.makeGroup(T.names(ps))
		W.advance(3)
		local X = A(ps[1])
		local l = X.GetLayout((X.SaveSplit("Ann Lee")))
		local all, seen = 0, {}
		for g = 1, 8 do for _, m in ipairs(l.groups[g]) do if not seen[m] then all = all + 1 seen[m] = true end end end
		T.check(n .. " players: all in the layout", all, n)
		local text = X.SplitText(l.split)
		T.ok(n .. " players: the real groups", text:find("Raid 1 (" .. c[2] .. ")", 1, true) and text:find("Raid 2 (" .. c[3] .. ")", 1, true), text)
		T.check(n .. " players: the numbers add up", l.split.summary[1].players + l.split.summary[2].players, n)
	end
end)

-- [[ layouts ]]
T.scene("group night: saving a layout suggests a free name and asks before replacing one", function()
	local ps = T.world(T.raidOf(10, {"Xn Xn:WARLOCK", "Ann Lee:PRIEST"}, 1))
	W.makeGroup(T.names(ps))
	W.advance(3)
	local xn, X = ps[1], A(ps[1])
	X.SaveLayout("Layout 1", X.CurrentGroups())
	X.SaveLayout("Layout 2", {{"Main Tank", "Off Tank"}})
	X.DeleteLayout("Layout 1")
	X.UI.Toggle("team")
	W.click(xn, "Save as layout")
	T.check("the first free number", xn.env.XNRTDialog.line:GetText(), "Layout 1")
	answerDialog(xn, "Layout 2")
	T.check("not replaced yet", X.GetLayout("Layout 2").groups[1][1], "Main Tank")
	T.ok("it asks", xn.env.XNRTConfirm:IsShown())
	xn.env.XNRTConfirm.no:Click()
	T.check("no: it stays", X.GetLayout("Layout 2").groups[1][1], "Main Tank")
	T.ok("and says so", said(xn, "stays as it was"))
	W.click(xn, "Save as layout")
	answerDialog(xn, "Layout 2")
	xn.env.XNRTConfirm.ok:Click()
	T.check("yes: replaced", X.GetLayout("Layout 2").groups[1][1], "Xn Xn")
	-- the split text follows the groups
	local name = X.SaveSplit("Ann Lee")
	local layout = X.GetLayout(name)
	local mate
	for _, n in ipairs(layout.groups[1]) do if n ~= "Xn Xn" then mate = n end end
	local before = X.SplitText(layout.split)
	X.UI.Refresh(true)
	W.click(xn, "Layout: Layout 2")
	W.click(xn, "Layout: " .. name)
	W.advance(1)
	slot(xn, mate):Click()
	for _, f in ipairs(slots(xn)) do if not f.name and f.parent == X.UI.tabs.team.panel.boxes[4] then f:Click() break end end
	local s = X.GetLayout(name).split
	T.check("one player moved over: 4 and 6", s.summary[1].players .. "/" .. s.summary[2].players, "4/6")
	T.ok("the text is new", X.SplitText(s) ~= before)
	X.SaveLayout(name, X.CurrentGroups())
	T.check("replaced by the raid as it is: no split text", X.GetLayout(name).split, nil)
end)

-- [[ swapping players ]]
T.scene("group night: the highlight stays on the clicked player", function()
	local ps = T.world(T.raidOf(10, {"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Low:ROGUE"}, 1))
	W.makeGroup(T.names(ps))
	W.advance(3)
	local xn, X = ps[1], A(ps[1])
	X.UI.Toggle("team")
	W.advance(1)
	slot(xn, "Bob Ray"):Click()
	W.leave("Ann Lee")
	W.advance(1)
	T.check("Ann left: still Bob", highlights(xn), "Bob Ray")
	W.leave("Bob Ray")
	W.advance(1)
	T.check("Bob left: nobody", highlights(xn), "")
	-- a click on somebody who left before the window was drawn again
	slot(xn, "Cat Low"):Click()
	local gone = slot(xn, "P8 Test")
	W.leave("P8 Test")
	W.advance(0.1)
	W.commands = 0
	local ok, e = pcall(gone.Click, gone)
	T.ok("no Lua error", ok, e)
	T.ok("says why", said(xn, "P8 Test is not in the raid any more"))
	T.check("nobody moved", W.commands, 0)
end)

T.scene("group night: a swap while players are moved is taken along", function()
	local ps = T.world(T.raidOf(20, {"Xn Xn:WARLOCK"}, 1))
	W.makeGroup(T.names(ps))
	W.advance(3)
	local xn, X = ps[1], A(ps[1])
	local want = X.SortedGroups(X.CurrentGroups())
	X.UI.Toggle("team")
	X.SortRaidGroups()
	W.advance(0.7)
	T.ok("still moving", X.MoverBusy())
	local a, b = want[2][2], want[3][4]
	slot(xn, a):Click()
	slot(xn, b):Click()
	T.ok("says so", said(xn, "change places on the way"))
	settle(X)
	want[2][2], want[3][4] = b, a
	-- the player at raid index 1 stays first in group 1
	local first = table.remove(want[1], X.Contains(want[1], "Xn Xn"))
	table.insert(want[1], 1, first)
	local wrong = {}
	for g = 1, 4 do for i = 1, 5 do if W.groups()[g][i] ~= want[g][i] then wrong[#wrong + 1] = g .. "." .. i end end end
	T.check("sorted, and the two swapped", table.concat(wrong, " "), "")
	T.ok("done", said(xn, "raid groups arranged"))
end)

T.scene("group night: the player at the top of the raid list stays first, nobody else moves", function()
	local ps = T.world(T.raidOf(10, {"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"}, 1))
	W.makeGroup(T.names(ps))
	W.advance(3)
	local xn, X = ps[1], A(ps[1])
	X.UI.Toggle("team")
	W.advance(1)
	W.commands = 0
	for _, c in ipairs({{"Xn Xn", "Bob Ray"}, {"Ann Lee", "Xn Xn"}}) do
		xn.chat = {}
		slot(xn, c[1]):Click()
		slot(xn, c[2]):Click()
		W.advance(5)
		T.ok(c[1] .. " and " .. c[2] .. ": explained", said(xn, "Xn Xn is at the top of the raid list and always stays first in their group"), chat(xn))
	end
	T.check("nobody moved", W.commands, 0)
	-- into another group they may go
	local other = W.groups()[2][3]
	slot(xn, "Xn Xn"):Click()
	slot(xn, other):Click()
	settle(X)
	T.check("another group is fine", W.group.sub["Xn Xn"], 2)
end)

-- [[ fights ]]
T.scene("group night: sorting waits for a fight and goes on by itself", function()
	local ps = T.world(T.raidOf(20, {"Xn Xn:WARLOCK"}, 1))
	W.makeGroup(T.names(ps))
	W.advance(3)
	local xn, X = ps[1], A(ps[1])
	local want = X.SortedGroups(X.CurrentGroups())
	ps[17].combat = true
	W.commands = 0
	X.UI.Toggle("team")
	X.SortRaidGroups()
	W.advance(30)
	T.ok("waiting", X.MoverBusy() and X.MoverWaitsFor and X.MoverWaitsFor() == "P17 Test")
	T.check("nothing sent meanwhile", W.commands, 0)
	T.ok("says who", said(xn, "in combat: P17 Test"))
	T.ok("the Team tab says it too", W.screen(xn, xn.env.XNRTFrame):find("Waiting to move players", 1, true) ~= nil)
	ps[17].combat = false
	settle(X)
	T.check("sorted after the fight", table.concat(W.groups()[2], ","), table.concat(want[2], ","))
	-- cancelled
	ps[17].combat = true
	X.ApplyGroups(X.AutoLayout(X.GroupNames()))
	W.advance(5)
	W.click(xn, "Stop moving")
	ps[17].combat = false
	W.commands = 0
	W.advance(10)
	T.check("Stop moving cancels it", W.commands, 0)
	-- a fight that does not end
	ps[17].combat = true
	X.ApplyGroups(X.AutoLayout(X.GroupNames()))
	W.advance(115)
	T.ok("still waiting after 115 s", X.MoverBusy())
	W.advance(10)
	T.ok("given up after 2 minutes", not X.MoverBusy())
	T.ok("and says so", said(xn, "after 2 minutes still in combat: P17 Test"))
end)

-- [[ break ]]
T.scene("group night: the break comes back after a /reload, reaches late joiners and ends with a line and a sound", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	local late = W.newPlayer("Late Guy", "ROGUE")
	W.makeGroup(T.names(ps))
	W.advance(40)
	local function listen(p) p.sounds = 0 p.env.PlaySound = function() p.sounds = p.sounds + 1 end end
	for _, p in ipairs({ps[1], ps[3], late}) do listen(p) end
	local X = A(ps[1])
	-- the same limit for everyone
	X.Break(90)
	W.advance(1)
	T.ok("an hour at most for the leader", X.breakEnds - W.NOW <= 3600, X.breakEnds - W.NOW)
	T.ok("and for Ann", math.abs(A(ps[2]).breakEnds - X.breakEnds) <= 1.1)
	T.ok("Ann reads an hour", said(ps[2], "started a 1:00:00 break") or said(ps[2], "started a 59:59 break"), chat(ps[2]))
	X.Break(10)
	W.advance(100)
	local ends = X.breakEnds
	local ann = W.reload(ps[2])
	listen(ann)
	W.advance(2)
	T.ok("Ann's break is back after a /reload", A(ann).breakEnds and math.abs(A(ann).breakEnds - ends) <= 1.1, A(ann).breakEnds)
	W.join("Late Guy")
	W.advance(20)
	T.ok("Late Guy sees it", A(late).breakEnds and math.abs(A(late).breakEnds - ends) <= 1.1, A(late).breakEnds)
	T.ok("and how long it still runs", said(late, "a break is running, "), chat(late))
	W.advance(ends - W.NOW - 5)
	T.ok("not over yet", not said(ps[1], "Break is over") and ps[1].sounds == 0)
	W.advance(8)
	for _, p in ipairs({ps[1], ann, ps[3], late}) do
		T.ok(p.short .. ": told once, with a sound", select(2, chat(p):gsub("Break is over", "")) == 1 and p.sounds == 1, chat(p))
		T.check(p.short .. ": bar gone", A(p).breakEnds, nil)
	end
	-- stopped by hand: no "over"; leaving the raid ends it
	X.Break(5)
	W.advance(2)
	X.Break(0)
	W.advance(400)
	T.check("stopped: no second line", select(2, chat(ps[3]):gsub("Break is over", "")), 1)
	X.Break(5)
	W.advance(2)
	W.leave("Bob Ray")
	W.advance(2)
	T.check("not in the raid any more: no break", A(ps[3]).breakEnds, nil)
end)

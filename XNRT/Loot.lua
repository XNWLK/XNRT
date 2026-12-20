-- Handing out loot. The raid leader or an assist presses "Give out" on an item: everyone in the group with XNRT gets a
-- popup (also players who do not log) and answers BiS / Upgrade / Offspec / Other (with a text) or closes it (= pass).
-- Every answer goes to the whole group, so everyone sees who wants what. "Assign" gives the item to a player: the
-- popups close, everyone who logs writes the winner into their running log, and the one who has the item opens a trade
-- with the winner and puts it in (never accepting it for anyone). No rolls.
-- Who may give out, assign and close items for others (X.CanGiveLoot): the raid leader (in a party the party leader;
-- on Forever the master looter is always the leader); the raid's assists too when the raid leader ticks "Assists can give out
-- and assign" in the Loot tab (off by default).
-- Messages (over the group channel, X.Send):
--   GO {u, i, n, q, l, by, test}         an item is given out (only from someone who may give out loot)
--   AN {u, c, x}                         an answer: c = bis / upgrade / offspec / other / pass, x = the Other text (or
--                                        "can't use" with the automatic pass of "Only show loot I can use")
--   AS {u, w, i, n, q, l, by, test}      assigned to player w (only from someone who may give out loot)
--   LQ / LS {items, ar}                  after a /reload or joining: "what is open?" - each giver answers with theirs;
--                                        the group leader always answers, with ar = the assists tick box
--   LR {on}                              the group leader's assists tick box (sent when it changes or leading passes)
--   CX {u}                               an open item was removed: popups close (only from its giver or a loot giver)
-- The items given out are kept for 12 hours (X.lootSession, saved), so they survive a /reload.
local ADDON, X = ...

X.lootSession = X.lootSession or {} -- [u] = {u, i, n, q, l, by, t, a = {[name] = {c, x, t}}, go, w, test, trade, traded}
local KEEP = 12 * 3600
local MAX_TEXT = 60

X.LOOT_CHOICES = {"bis", "upgrade", "offspec", "other", "pass"}
X.CHOICE_NAMES = {bis = "BiS", upgrade = "Upgrade", offspec = "Offspec", other = "Other", pass = "Pass"}
X.CHOICE_RANK = {bis = 1, upgrade = 2, offspec = 3, other = 4, pass = 5}
local CHOICE_HEX = {bis = "ff8000", upgrade = "33ff33", offspec = "4fa8ff", other = "ffd100", pass = "888888"}
function X.ChoiceText(c)
	if not c or not X.CHOICE_NAMES[c] then return "" end
	return "|cff" .. CHOICE_HEX[c] .. X.CHOICE_NAMES[c] .. "|r"
end

-- [[ the popup queue ]] items waiting for my answer, oldest first; UILoot.lua shows them
local queue = {}
X.lootPopup = queue
-- the order items were offered to me (the drop order): an item that had to wait first (see "only loot I can use")
-- still goes in before the ones offered after it
local offered, offerSeq = {}, 0
local waits = {} -- [u] = {id, alert, seq, settled} items waiting for their data before the popup / automatic pass
X.lootWaits = waits
local function popupAdd(u, quiet)
	if not X.Contains(queue, u) then
		local at = #queue + 1
		local n = offered[u]
		if n then
			for i, v in ipairs(queue) do
				if offered[v] and offered[v] > n then at = i break end
			end
		end
		table.insert(queue, at, u)
	end
	if not quiet then X.Fire("XNRT_LOOT_POPUP") end
end
local function popupRemove(u)
	waits[u] = nil
	local i = X.Contains(queue, u)
	if i then table.remove(queue, i) X.Fire("XNRT_LOOT_POPUP") end
end
X.PopupRemove = popupRemove
-- [[ only loot I can use ]] (setting lootUsableOnly, on by default; Usable.lua X.CanUseItem) an item given out that my
-- character cannot use opens no popup: XNRT passes for me with the note "can't use" (an AN like any answer), so the
-- giver does not wait for me and sees why. Items I answered already are left alone; "My answer" in the Loot tab still
-- opens the popup for it. Unknown items (the game cannot tell) always show.
-- An item this client has not loaded yet (never seen it: no "Classes:" line on its tooltip yet) does not show at once:
-- XNRT asks the game for it and waits (each item on its own) until its data is there (ITEM_DATA_LOAD_RESULT /
-- GET_ITEM_INFO_RECEIVED, or a look every 0.5 s), at most 3 s. Then: usable -> the popup (with its sound), not usable
-- -> the automatic pass, still unknown -> the popup. When the data came while waiting and shows no "Classes:" line,
-- one more look 0.5 s later (the tooltip can lag behind the item's data). Items whose data is there decide at once.
X.CANT_USE = "can't use"
local WAIT_MAX, WAIT_LOOK = 3, 0.5
local function alertMe()
	if PlaySound then X.Try(PlaySound, 8959) end
	if FlashClientIcon then X.Try(FlashClientIcon) end
end
-- what an item given out means for me now: "show", "pass" or "wait"
local function usableVerdict(it, final)
	if X.S().lootUsableOnly ~= true then return "show" end
	local v, info = X.CanUseItem(it.i)
	if v == false then return "pass" end
	if final or not info or info.ready then return "show" end
	return "wait"
end
-- still waiting for my answer? (not assigned, removed, answered or opened by hand meanwhile)
local function stillOpen(u)
	local it = X.lootSession[u]
	if not it or it.w or not it.go or (it.a and it.a[X.Me()]) or X.Contains(queue, u) then return nil end
	return it
end
local function waitDone(u, how)
	local w = waits[u]
	waits[u] = nil
	local it = stillOpen(u)
	if not it then return end
	if how == "pass" then
		X.Answer(u, "pass", X.CANT_USE)
	else
		popupAdd(u)
		if w and w.alert then alertMe() end
	end
end
local look
-- a look at a waiting item again after `delay` (one pending look per item: a newer one replaces it)
local function lookLater(u, w, delay)
	local token = {}
	w.token = token
	X.After(delay, function() if waits[u] == w and w.token == token then look(u, false, true) end end)
end
look = function(u, final, timer)
	local w = waits[u]
	if not w then return end
	-- the one more look below is due: only its timer (or the 3 s limit) decides, not another event before it
	if w.settling and not final and not timer then return end
	w.settling = nil
	local it = stillOpen(u)
	if not it then waits[u] = nil return end
	local how = usableVerdict(it, final)
	if how == "show" and not final and not w.settled then
		-- the data is there now: no "Classes:" line on the first read? look once more, the tooltip may lag behind
		local _, info = X.CanUseItem(it.i)
		if info and not info.list and info.tip == "ok" then
			w.settled, w.settling = true, true
			lookLater(u, w, WAIT_LOOK)
			return
		end
	end
	if how == "wait" then lookLater(u, w, WAIT_LOOK) return end
	waitDone(u, how)
end
local function startWait(it, alert)
	local w = {id = it.i, alert = alert}
	waits[it.u] = w
	lookLater(it.u, w, WAIT_LOOK)
	X.After(WAIT_MAX, function() if waits[it.u] == w then look(it.u, true) end end)
end
-- the item's data arrived (or the game says it has none): the items waiting for it look again
local function dataArrived(id, ok)
	id = tonumber(X.Plain(id))
	if not id then return end
	local list = {}
	for u, w in pairs(waits) do if w.id == id then list[#list + 1] = u end end
	for _, u in ipairs(list) do look(u, X.Plain(ok) == false) end
end
X.On("ITEM_DATA_LOAD_RESULT", dataArrived)
X.On("GET_ITEM_INFO_RECEIVED", dataArrived)
-- an item given out that waits for my answer: the popup, the automatic pass or a short wait for its data; alert = sound
-- and flash with the popup; quiet = no popup refresh now (after a /reload)
local function offer(it, alert, quiet)
	if it.a and it.a[X.Me()] then return end
	if waits[it.u] or X.Contains(queue, it.u) then return end
	if not offered[it.u] then offerSeq = offerSeq + 1 offered[it.u] = offerSeq end
	local how = usableVerdict(it)
	if how == "pass" then
		X.Answer(it.u, "pass", X.CANT_USE)
		return
	end
	if how == "wait" then startWait(it, alert) return end
	popupAdd(it.u, quiet)
	if alert then alertMe() end
end
-- opens the popup for an item again, to change my answer (also one still waiting for its data: no automatic answer then)
function X.ShowLootPopup(u)
	local it = X.lootSession[u]
	if not it or it.w or not it.go then return false end
	waits[u] = nil
	popupAdd(u)
	return true
end

-- [[ saved between reloads ]]
X.On("XNRT_LOADED", function()
	local saved = XNRTDB.lootSession or {}
	for u, it in pairs(saved) do
		if type(it) ~= "table" or X.Now() - (it.t or 0) > KEEP then saved[u] = nil end
	end
	for u, it in pairs(X.lootSession) do saved[u] = saved[u] or it end
	XNRTDB.lootSession = saved
	X.lootSession = saved
	-- popups I had not answered yet come back
	local open = {}
	for u, it in pairs(saved) do
		if it.go and not it.w and not (it.a and it.a[X.Me()]) then open[#open + 1] = it end
	end
	table.sort(open, function(a, b) return (a.t or 0) < (b.t or 0) end)
	-- the same way as when given out (one not loaded yet waits for its data); one I cannot use stays closed: the giver's
	-- LS after the reload brings it, and then I pass on it
	for _, it in ipairs(open) do
		if usableVerdict(it) ~= "pass" then offer(it, false, true) end
	end
	if #queue > 0 then X.After(3, function() X.Fire("XNRT_LOOT_POPUP") end) end
end)

-- [[ helpers ]]
local seq = 0
local function newId()
	seq = seq + 1
	return X.Me() .. "#" .. X.Now() .. "-" .. seq
end
local function changed()
	X.Fire("XNRT_LOOT")
end
-- the log entry with that id: the running log first, then any log
local function entryOf(u)
	if not u or not XNRTDB then return nil end
	local active = X.ActiveLog()
	local e = X.FindLoot(active, u)
	if e then return e, active end
	for _, log in ipairs(X.Logs()) do
		e = X.FindLoot(log, u)
		if e then return e, log end
	end
	return nil
end
X.LootEntryOf = entryOf
-- in my running log: the entry of that item (looted by the giver, not handed out yet) gets the id
local function linkEntry(log, it)
	if not log then return nil end
	local e = X.FindLoot(log, it.u)
	if e then return e end
	local pick
	for _, x in ipairs(log.loot or {}) do
		if x.item and x.item == it.i and not x.u and not x.winner then
			if x.who == it.by then pick = x break end
			pick = pick or x
		end
	end
	if pick then
		pick.u, pick.out, pick.by = it.u, true, it.by
		X.LootChanged(log)
	end
	return pick
end
-- copies the item's answers and winner into a log entry
local function toEntry(e, log, it)
	if not e then return end
	e.out, e.by = true, it.by
	e.answers = {}
	for name, a in pairs(it.a or {}) do e.answers[name] = {c = a.c, x = a.x} end
	if it.w then e.winner = it.w end
	if it.w then e.traded = it.traded and true or nil end
	if it.test then e.test = true end
	X.LootChanged(log)
end
local function syncEntry(it)
	local e, log = entryOf(it.u)
	if not e then
		log = X.ActiveLog()
		e = linkEntry(log, it)
	end
	toEntry(e, log, it)
	return e
end

-- makes a session item for a log entry or an item {item, name, q, link}
local function itemFor(e)
	if e.u and X.lootSession[e.u] then return X.lootSession[e.u] end
	local u = e.u or newId()
	e.u = u
	local it = {u = u, i = e.item, n = e.name, q = e.q, l = e.link, by = X.Me(), t = X.Now(), a = {}, test = e.test or nil}
	X.lootSession[u] = it
	return it
end
local function wire(it, kind)
	return {k = kind, u = it.u, i = it.i, n = it.n, q = it.q, l = it.l, by = it.by, test = it.test or nil, w = it.w}
end

-- [[ who may give out loot ]] The group leader's tick box "Assists can give out and assign" (X.S().lootAssists, their
-- own saved choice) reaches everyone with XNRT: LR when it changes or when leading passes to them, and in the LS answer
-- after a /reload or a late join. Others keep the last one their leader sent (XNRTDB.lootRights = {by, on}); one sent
-- by a player who is not the leader any more does not count.
function X.LootAssistsOn()
	local leader = X.GroupLeaderName()
	if not leader then return false end
	if leader == X.Me() then return X.S().lootAssists == true end
	local r = XNRTDB.lootRights
	return type(r) == "table" and r.by == leader and r.on == true
end
-- the group leader (on Forever the master looter is always the leader), and (raids only) the assists when allowed
function X.CanGiveLootName(name)
	if not name or not IsInGroup() then return false end
	if name == X.GroupLeaderName() then return true end
	return IsInRaid() and X.LootAssistsOn() and X.IsLeadName(name)
end
function X.CanGiveLoot()
	return X.CanGiveLootName(X.Me())
end
-- "the raid leader" (and "or an assist" when allowed): for chat lines and tooltips
function X.LootGiversText()
	if not IsInRaid() then return "the party leader" end
	if X.LootAssistsOn() then return "the raid leader or an assist" end
	return "the raid leader"
end
-- may I change the tick box? The group leader; out of a group anyone (it is their choice for when they lead)
function X.CanSetLootAssists()
	return not IsInGroup() or X.GroupLeaderName() == X.Me()
end
local function sendLootRights()
	if X.GroupChannel() and X.GroupLeaderName() == X.Me() then X.Send({k = "LR", on = X.S().lootAssists == true}, nil, 1) end
end
function X.SetLootAssists(on)
	if not X.CanSetLootAssists() then X.Print("only the raid leader can change who gives out loot") return false end
	X.S().lootAssists = on and true or false
	sendLootRights()
	changed()
	return true
end
local function takeRights(sender, on)
	if sender ~= X.GroupLeaderName() then return end
	XNRTDB.lootRights = {by = sender, on = on == true}
	changed()
end
X.commHandlers.LR = function(msg, sender)
	takeRights(sender, msg.on)
end
-- leading passed to me: my tick box goes to the group
local lastLeader
X.On("GROUP_ROSTER_UPDATE", function()
	local leader = X.GroupLeaderName()
	if leader ~= lastLeader then
		lastLeader = leader
		if leader and leader == X.Me() then X.Debounce("lootrights", 2, sendLootRights) end
		changed()
	end
end)

-- [[ give out ]] e = a log entry (with its log) or a session item
function X.GiveOut(e, log)
	if not e then return false end
	if not X.CanGiveLoot() then X.Print("only " .. X.LootGiversText() .. " can give out loot") return false end
	local it = (e.u and X.lootSession[e.u]) or itemFor(e)
	if it.w then X.Print("this item is assigned already") return false end
	it.go = true
	it.a = it.a or {}
	if log then e.out, e.by = true, it.by X.LootChanged(log) end
	X.Send(wire(it, "GO"), nil, 1)
	offer(it, false)
	changed()
	return it
end

-- [[ give out all ]] rows (of X.LootRows) not given out yet and without a winner
function X.LootOpenRows(rows)
	local out = {}
	for _, r in ipairs(rows or X.LootRows()) do
		local v = X.LootView(r)
		if not v.out and not v.winner then out[#out + 1] = r end
	end
	return out
end
-- gives out every such row at once, oldest first (the raid's popups show them in the order they dropped); the messages
-- wait in the send queue and go out one after the other. Returns how many.
function X.GiveOutAll(rows)
	if not X.CanGiveLoot() then X.Print("only " .. X.LootGiversText() .. " can give out loot") return 0 end
	local list = X.LootOpenRows(rows)
	local n = 0
	for i = #list, 1, -1 do
		local r = list[i]
		if X.GiveOut(r.e or r.it, r.log) then n = n + 1 end
	end
	return n
end

-- Other needs a text; a pass may carry one (the automatic "can't use"); the others never do
local function validChoice(c, x)
	if type(c) ~= "string" or not X.CHOICE_NAMES[c] then return nil end
	if c == "other" or c == "pass" then
		x = type(x) == "string" and X.Trim(x:gsub("|", "/")):sub(1, MAX_TEXT) or ""
		if x == "" then
			if c == "other" then return nil end
			return c, nil
		end
		return c, x
	end
	return c, nil
end
local function setAnswer(it, name, c, x, t)
	it.a = it.a or {}
	it.a[name] = {c = c, x = x, t = t or X.Now()}
	syncEntry(it)
	changed()
end

-- my answer: "bis", "upgrade", "offspec", "other" (with a text) or "pass"
function X.Answer(u, c, x)
	local it = X.lootSession[u]
	if not it or it.w then return false end
	c, x = validChoice(c, x)
	if not c then return false end
	setAnswer(it, X.Me(), c, x)
	X.Send({k = "AN", u = u, c = c, x = x}, nil, 1)
	popupRemove(u)
	return true
end

-- [[ saying the winner in chat ]] (setting announceAssign) only the player who pressed Assign sends one line to the
-- group (RAID in a raid, PARTY in a party - never SAY / YELL / guild): "[Item] has been assigned to Ann Lee for BiS".
-- When the game blocks addon chat (C_ChatInfo.InChatMessagingLockdown: boss fights, maybe more), the lines wait and go
-- out in order when it allows again (after combat / a boss / every few seconds), 0.3 s apart; after 15 minutes a
-- waiting line is dropped, and so are all of them when I leave the group.
local SAY_KEEP, SAY_GAP, SAY_TICK = 15 * 60, 0.3, 3
local sayQueue = {} -- {text, t}
local sayWaiting, sayNextAt, sayTicker = false, 0, nil
local function chatBlocked()
	if not C_ChatInfo.InChatMessagingLockdown then return false end
	return X.Plain(X.Try(C_ChatInfo.InChatMessagingLockdown)) == true
end
local function sayPump()
	if sayWaiting then return end
	local now = GetTime()
	while sayQueue[1] and now - sayQueue[1].t > SAY_KEEP do table.remove(sayQueue, 1) end
	local channel = IsInRaid() and "RAID" or (IsInGroup() and "PARTY") or nil
	if not channel then sayQueue = {} end
	if #sayQueue == 0 then
		if sayTicker then sayTicker:Cancel() sayTicker = nil end
		return
	end
	if chatBlocked() then
		if not sayTicker then sayTicker = C_Timer.NewTicker(SAY_TICK, function() X.Try(sayPump) end) end
		return
	end
	if now < sayNextAt then
		sayWaiting = true
		X.After(sayNextAt - now, function() sayWaiting = false sayPump() end)
		return
	end
	local line = table.remove(sayQueue, 1)
	sayNextAt = now + SAY_GAP
	X.Try(C_ChatInfo.SendChatMessage, line.text, channel)
	if #sayQueue > 0 then
		sayWaiting = true
		X.After(SAY_GAP, function() sayWaiting = false sayPump() end)
	elseif sayTicker then
		sayTicker:Cancel()
		sayTicker = nil
	end
end
X.On("PLAYER_REGEN_ENABLED", function() if #sayQueue > 0 then X.After(1, sayPump) end end)
X.On("ENCOUNTER_END", function() if #sayQueue > 0 then X.After(2, sayPump) end end)
-- the item for chat: its link (from the loot message, else the game's); a test item (its link may be one XNRT built,
-- which the game would refuse) or an item without a usable link as plain text
local function chatItem(it)
	local name = (type(it.n) == "string" and it.n ~= "" and it.n) or ("item " .. tostring(it.i or "?"))
	if it.test then return "[" .. name .. "] (test item)" end
	local function good(l)
		return type(l) == "string" and l:match("^|c[^|]+|Hitem:[^|]+|h%[[^|%]]+%]|h|r$") ~= nil
	end
	if good(it.l) then return it.l end
	if it.i then
		local _, l = X.Try(C_Item.GetItemInfo, it.i)
		l = X.Plain(l)
		if good(l) then return l end
	end
	return "[" .. name .. "]"
end
-- the line for an assigned item: "for BiS" / "for Upgrade" / "for Offspec" / "for <the Other text>"; nothing after a
-- pass or no answer
function X.AssignChatText(it)
	local text = chatItem(it) .. " has been assigned to " .. X.Short(it.w)
	local a = it.a and it.a[it.w]
	local reason
	if a and a.c == "other" and type(a.x) == "string" then
		reason = X.Trim((a.x:gsub("[%c|]", " ")))
		reason = reason:gsub("^[Ff][Oo][Rr]%s+", "") -- typed "for my alt": not "for for my alt"
		if reason == "" then reason = nil end
	elseif a and a.c ~= "pass" then
		reason = X.CHOICE_NAMES[a.c]
	end
	return reason and (text .. " for " .. reason) or (text .. ".")
end
local function sayAssigned(it)
	if not X.S().announceAssign or not IsInGroup() then return end
	sayQueue[#sayQueue + 1] = {text = X.AssignChatText(it), t = GetTime()}
	sayPump()
end

-- [[ assign ]] the item goes to player w
local applyWinner, wantTrade -- below
function X.AssignLoot(e, w, log)
	if not e or not w then return false end
	if not X.CanGiveLoot() then X.Print("only " .. X.LootGiversText() .. " can assign loot") return false end
	local it = (e.u and X.lootSession[e.u]) or itemFor(e)
	it.a = it.a or {}
	it.w = w
	it.wt = X.Now()
	it.traded = nil
	applyWinner(it)
	X.Send(wire(it, "AS"), nil, 1)
	X.Print(X.ItemText({name = it.n, q = it.q}) .. " assigned to " .. X.ColorName(w, X.ClassOf(w)))
	X.Try(sayAssigned, it)
	wantTrade(it, false)
	changed()
	return it
end
applyWinner = function(it)
	popupRemove(it.u)
	local e, log = entryOf(it.u)
	if not e then
		log = X.ActiveLog()
		e = linkEntry(log, it)
		-- the running log does not have it (looted out of sight): added
		if not e and log then
			e = X.AddLoot(log, {u = it.u, item = it.i, name = it.n, q = it.q, link = it.l, who = it.by, test = it.test or nil})
		end
	end
	toEntry(e, log, it)
end

-- [[ receiving ]]
-- the item of a message: known, or new
local function itemFromMsg(msg, sender)
	if type(msg.u) ~= "string" then return nil end
	local it = X.lootSession[msg.u]
	if not it then
		it = {u = msg.u, a = {}, t = X.Now()}
		X.lootSession[msg.u] = it
	end
	it.i = tonumber(msg.i) or it.i
	it.n = type(msg.n) == "string" and msg.n or it.n
	it.q = tonumber(msg.q) or it.q
	it.l = type(msg.l) == "string" and msg.l or it.l
	it.by = type(msg.by) == "string" and msg.by or it.by or sender
	if msg.test then it.test = true end
	return it
end

X.commHandlers.GO = function(msg, sender)
	if not X.CanGiveLootName(sender) then return end
	local it = itemFromMsg(msg, sender)
	if not it or it.w then return end
	it.go = true
	syncEntry(it)
	offer(it, true)
	changed()
end

X.commHandlers.AN = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	local it = type(msg.u) == "string" and X.lootSession[msg.u]
	if not it or it.w then return end
	local c, x = validChoice(msg.c, msg.x)
	if not c then return end
	setAnswer(it, sender, c, x)
end

X.commHandlers.AS = function(msg, sender)
	if not X.CanGiveLootName(sender) or type(msg.w) ~= "string" then return end
	local it = itemFromMsg(msg, sender)
	if not it then return end
	it.go = true
	it.w = msg.w
	it.wt = X.Now()
	applyWinner(it)
	-- the one who gave it out has the item: the trade is theirs
	if it.by == X.Me() then wantTrade(it, false) end
	changed()
end

-- [[ after a /reload or joining the group ]] ask what is open; whoever gave items out answers
local function askOpen()
	if X.GroupChannel() then X.Send({k = "LQ"}, nil, 3) end
end
X.AskOpenLoot = askOpen
X.commHandlers.LQ = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	local list = {}
	for _, it in pairs(X.lootSession) do
		if it.by == X.Me() and it.go and X.Now() - (it.t or 0) <= KEEP then
			local m = wire(it, "LS")
			m.k = nil
			m.t = it.t
			m.a = it.a
			list[#list + 1] = m
		end
	end
	-- the group leader always answers: the asker learns the assists tick box
	local leader = X.GroupLeaderName() == X.Me()
	if #list > 0 or leader then
		local m = {k = "LS", items = list}
		if leader then m.ar = X.S().lootAssists == true end
		X.Send(m, sender, 3)
	end
end
X.commHandlers.LS = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	if msg.ar ~= nil then takeRights(sender, msg.ar) end
	if type(msg.items) ~= "table" then return end
	for _, m in ipairs(msg.items) do
		if type(m) == "table" and m.by == sender then
			local it = itemFromMsg(m, sender)
			if it then
				it.go = true
				it.t = tonumber(m.t) or it.t
				-- answers: the newer one counts
				for name, a in pairs(type(m.a) == "table" and m.a or {}) do
					local c, x = validChoice(type(a) == "table" and a.c, type(a) == "table" and a.x)
					local mine = it.a[name]
					if c and type(name) == "string" and (not mine or (tonumber(a.t) or 0) > (mine.t or 0)) then
						it.a[name] = {c = c, x = x, t = tonumber(a.t) or X.Now()}
					end
				end
				if type(m.w) == "string" then
					it.w = m.w
					applyWinner(it)
				else
					syncEntry(it)
					offer(it, false)
				end
			end
		end
	end
	changed()
end

local wasInGroup = false
-- only after logging in or a /reload (not on every loading screen)
X.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
	wasInGroup = IsInGroup()
	if wasInGroup and (isLogin or isReload) then X.Debounce("lootask", 6, askOpen) end
end)
X.On("GROUP_ROSTER_UPDATE", function()
	local inGroup = IsInGroup()
	if inGroup and not wasInGroup then X.Debounce("lootask", 5, askOpen) end
	wasInGroup = inGroup
end)

-- [[ trade ]] after Assign: open a trade with the winner and put the item in. Only when the winner is not me, the item
-- is in my bags and the winner is close enough to trade. The trade is never accepted here.
local trade = nil -- the open trade: {partner, placed = {u...}, used = {}, before = {[id] = count}, inTrade = {[id] = true}}
local function bagSlotOf(id, used)
	if not id then return nil end
	for bag = 0, 5 do
		for slot = 1, (X.Try(C_Container.GetContainerNumSlots, bag) or 0) do
			local info = X.Try(C_Container.GetContainerItemInfo, bag, slot)
			if info and X.Plain(info.itemID) == id and not X.Plain(info.isLocked) and not (used and used[bag .. ":" .. slot]) then
				return bag, slot
			end
		end
	end
	return nil
end
X.LootInBags = function(id) return bagSlotOf(id) ~= nil end
local function tradeShown()
	return TradeFrame ~= nil and TradeFrame:IsShown() == true
end
-- puts every item waiting for this trade partner into the trade window
local function placeItems()
	if not trade or not tradeShown() then return end
	local slots = {}
	for s = 1, 6 do slots[s] = X.Try(GetTradePlayerItemLink, s) == nil end
	local list = {}
	for _, it in pairs(X.lootSession) do
		if it.trade and not it.traded and it.w == trade.partner and not X.Contains(trade.placed, it.u) then list[#list + 1] = it end
	end
	table.sort(list, function(a, b) return (a.wt or 0) < (b.wt or 0) end)
	for _, it in ipairs(list) do
		local free
		for s = 1, 6 do if slots[s] then free = s break end end
		if not free then break end
		local bag, slot = bagSlotOf(it.i, trade.used)
		if bag then
			trade.before[it.i] = trade.before[it.i] or X.Try(C_Item.GetItemCount, it.i) or 0
			X.Try(ClearCursor)
			X.Try(C_Container.PickupContainerItem, bag, slot)
			X.Try(ClickTradeButton, free)
			slots[free] = false
			trade.used[bag .. ":" .. slot] = true
			trade.placed[#trade.placed + 1] = it.u
		end
	end
end
-- quiet: no chat line when nothing can be done yet
local function tryTrade(it, quiet)
	local function say(text) if not quiet then X.Print(text) end return false end
	if not it or not it.w then return say("not assigned yet") end
	if it.w == X.Me() then it.trade = nil return false end
	if it.traded then return say("already traded") end
	local name = X.ItemText({name = it.n, q = it.q})
	if not bagSlotOf(it.i) then it.trade = nil return say(name .. " is not in your bags - no trade") end
	it.trade = true
	if tradeShown() then
		if trade and trade.partner == it.w then placeItems() return true end
		return say("finish the open trade first, then press Trade")
	end
	local unit = X.UnitOf(it.w)
	if not unit then return say(X.Short(it.w) .. " is not in your group - no trade") end
	if X.Plain(X.Try(CheckInteractDistance, unit, 2)) ~= true then
		return say(X.Short(it.w) .. " is too far away to trade " .. name .. " - press Trade in the Loot tab when you are close")
	end
	X.Try(InitiateTrade, unit)
	return true
end
wantTrade = function(it, quiet)
	if it.w and it.w ~= X.Me() and not it.traded and bagSlotOf(it.i) then
		it.trade = true
		tryTrade(it, quiet)
	end
end
-- the "Trade" button
function X.TradeLoot(u)
	return tryTrade(X.lootSession[u], false)
end
-- an item I should still trade to its winner
function X.LootTradePending(it)
	return it ~= nil and it.trade == true and not it.traded and it.w ~= nil and it.w ~= X.Me()
end

local function markTraded(u)
	local it = X.lootSession[u]
	if not it or it.traded then return end
	it.traded, it.trade = true, nil
	local e, log = entryOf(u)
	if e then e.traded = true X.LootChanged(log) end
	X.Print(X.ItemText({name = it.n, q = it.q}) .. " traded to " .. X.ColorName(it.w, X.ClassOf(it.w)))
	changed()
end
-- what is in my side of the trade when I accept it (changing the items takes the accept back)
local function snapshotTrade(playerAccepted)
	if not trade or X.Plain(playerAccepted) ~= 1 then return end
	-- [id] = how many copies (two of the same item can go to one winner in one trade)
	trade.inTrade = {}
	for s = 1, 6 do
		local link = X.Plain(X.Try(GetTradePlayerItemLink, s))
		local id = link and tonumber(link:match("item:(%d+)"))
		if id then trade.inTrade[id] = (trade.inTrade[id] or 0) + 1 end
	end
end
-- marks the placed items as traded, at most `left[id]` copies of each item (nil = no limit for that item)
local function markPlaced(t, left)
	for _, u in ipairs(t.placed) do
		local it = X.lootSession[u]
		if it then
			local n = left[it.i]
			if n == nil or n > 0 then
				if n then left[it.i] = n - 1 end
				markTraded(u)
			end
		end
	end
end
local function tradeDone()
	if not trade then return end
	local left = {}
	if trade.inTrade then
		for _, u in ipairs(trade.placed) do
			local it = X.lootSession[u]
			if it then left[it.i] = trade.inTrade[it.i] or 0 end
		end
	end
	markPlaced(trade, left)
	trade.finished = true
end

X.On("TRADE_SHOW", function()
	local partner = X.UnitFull("NPC")
	trade = {partner = partner, placed = {}, used = {}, before = {}}
	X.After(0.3, placeItems)
end)
X.On("TRADE_ACCEPT_UPDATE", snapshotTrade)
X.On("UI_INFO_MESSAGE", function(kind, text)
	text = X.Plain(text)
	if trade and text and text == (ERR_TRADE_COMPLETE or "Trade complete.") then tradeDone() end
end)
X.On("TRADE_CLOSED", function()
	local t = trade
	if not t then return end
	-- the "trade complete" message comes after this; if it cannot be read, the bags tell
	X.After(1.5, function()
		if not t.finished then
			-- as many copies as left my bags (and were in the window when I accepted)
			local left = {}
			for _, u in ipairs(t.placed) do
				local it = X.lootSession[u]
				local before = it and t.before[it.i]
				if it and left[it.i] == nil then
					local gone = before and math.max(0, before - (X.Try(C_Item.GetItemCount, it.i) or 0)) or 0
					if t.inTrade then gone = math.min(gone, t.inTrade[it.i] or 0) end
					left[it.i] = gone
				end
			end
			markPlaced(t, left)
		end
		if trade == t then trade = nil end
	end)
end)

-- [[ adding an item by hand ]] text = an item link, an item id or a name; goes into the running log, else only into
-- this session's list
function X.AddLootByHand(text, who)
	text = X.Trim(text or "")
	if text == "" then return nil end
	local id, name, q, link
	if text:find("item:", 1, true) then
		id, name, q = X.ItemFromLink(text)
		link = text
	else
		id = tonumber(text)
		local n, l, quality = X.Try(C_Item.GetItemInfo, id or text)
		name, link, q = X.Plain(n), X.Plain(l), X.Plain(quality)
		if not id and link then id = tonumber(link:match("item:(%d+)")) end
		name = name or (not id and text) or nil
		if not name and id then name = "item " .. id end
	end
	if not name then return nil end
	who = X.Trim(who or "")
	if who == "" then
		who = X.Me()
	else
		-- a group member's name may be typed short: "ann" -> "Ann Lee" (when only one name starts like that)
		local low, found = who:lower(), nil
		for _, n in ipairs(X.GroupNames()) do
			if n:lower() == low then found = n break end
			if n:lower():sub(1, #low) == low then found = (found == nil) and n or false end
		end
		who = found or who
	end
	local entry = {item = id, name = name, q = q or 4, link = link, who = who, manual = true}
	return X.AddLootItem(entry)
end
-- an item {item, name, q, link, who, manual, test} into the running log, or into the session list without one
function X.AddLootItem(entry)
	local log = X.ActiveLog()
	if log then
		X.AddLoot(log, entry)
		changed()
		return entry, log
	end
	local it = itemFor(entry)
	it.manual, it.who = entry.manual, entry.who
	changed()
	return it
end

-- [[ removing an item ]] (the Loot tab's "Remove") takes an item out of MY lists only: the log entry the row shows (and
-- the running log's entry with the same id), the session item, my popup and a waiting trade. Logs are local, so this
-- never changes anybody else's log.
-- An item still open for answers (given out, not assigned yet): when I gave it out or I may give out loot, everyone's popup
-- closes too (CX). An assigned item only leaves my lists - the give-out is over, nobody is told.
local function canClose(it)
	return it ~= nil and it.go == true and not it.w and (it.by == X.Me() or X.CanGiveLoot())
end
-- what removing a row means: "open" (popups close for the raid), "openOther" (open, but only my list changes),
-- "assigned" or "plain" (not given out)
function X.LootRemoveKind(r)
	local it = r and r.u and X.lootSession[r.u]
	if it and it.go and not it.w then return canClose(it) and "open" or "openOther" end
	if r and X.LootView(r).winner then return "assigned" end
	return "plain"
end
local function dropFromLog(log, e, u)
	local n = 0
	if not log or not log.loot then return 0 end
	for i = #log.loot, 1, -1 do
		local x = log.loot[i]
		if (e and x == e) or (u and x.u == u) then table.remove(log.loot, i) n = n + 1 end
	end
	return n
end
-- r = a row of X.LootRows(); returns true (and whether the raid's popups were closed)
function X.RemoveLoot(r)
	if not r then return false end
	local u = r.u or (r.e and r.e.u) or (r.it and r.it.u)
	local it = u and X.lootSession[u]
	local close = canClose(it)
	local n = dropFromLog(r.log, r.e, u)
	local active = X.ActiveLog()
	if u and active and active ~= r.log then n = n + dropFromLog(active, nil, u) end
	if it then
		it.trade = nil
		X.lootSession[u] = nil
		n = n + 1
	end
	if u then popupRemove(u) end
	if n == 0 then return false end
	if close then X.Send({k = "CX", u = u}, nil, 1) end
	X.LootChanged(r.log or active)
	changed()
	return true, close
end
X.commHandlers.CX = function(msg, sender)
	local it = type(msg.u) == "string" and X.lootSession[msg.u]
	-- an assigned item is not taken back (the giver's Remove only sends CX for open items)
	if not it or it.w then return end
	if sender ~= it.by and not X.CanGiveLootName(sender) then return end
	X.lootSession[msg.u] = nil
	popupRemove(msg.u)
	-- My own log entry stays. Kept simple: a give-out never adds a log entry (only Assign does, and assigned items are
	-- not taken back), so an entry with this id is my own record of the drop - only its "given out" marks and answers
	-- go, it becomes a plain looted item again.
	local e, log = entryOf(msg.u)
	if e then
		e.u, e.out, e.by, e.answers = nil, nil, nil, nil
		X.LootChanged(log)
	end
	changed()
end

-- [[ what the Loot tab lists ]] the running log (else the newest log) and every item of this session, newest first:
-- {{e = log entry or nil, log, it = session item or nil, u}}
function X.LootRows()
	local log = X.ActiveLog() or X.Logs()[1]
	local rows, seen = {}, {}
	for i, e in ipairs(log and log.loot or {}) do
		rows[#rows + 1] = {e = e, log = log, it = e.u and X.lootSession[e.u] or nil, u = e.u, t = e.t or 0, pos = i}
		if e.u then seen[e.u] = true end
	end
	for u, it in pairs(X.lootSession) do
		if not seen[u] then rows[#rows + 1] = {it = it, u = u, t = it.t or 0, pos = 0} end
	end
	-- newest first; the copies of one "[Item]x2" line (same time) keep their log order, whatever is done with them
	table.sort(rows, function(a, b)
		if a.t ~= b.t then return a.t > b.t end
		if a.pos ~= b.pos then return a.pos > b.pos end
		return tostring(a.u) > tostring(b.u)
	end)
	return rows, log
end
-- one view of a row: {u, id, name, q, link, who, boss, winner, answers, out, traded, test, manual}
function X.LootView(r)
	local e, it = r.e, r.it
	local v = {u = r.u}
	if e then
		v.id, v.name, v.q, v.link, v.who, v.boss = e.item, e.name, e.q, e.link, e.who, e.boss
		v.winner, v.answers, v.out, v.traded, v.test, v.manual = e.winner, e.answers, e.out, e.traded, e.test, e.manual
	end
	if it then
		v.id, v.name, v.q, v.link = v.id or it.i, v.name or it.n, v.q or it.q, v.link or it.l
		v.who = v.who or it.who or it.by
		v.winner = it.w or v.winner
		v.answers = it.a or v.answers
		v.out = v.out or it.go
		v.traded = v.traded or it.traded
		v.test = v.test or it.test
		v.manual = v.manual or it.manual
		v.by = it.by
	end
	v.answers = v.answers or {}
	return v
end

-- [[ test items ]] (the Test tab) a made-up drop of a real raid epic; never counts in the history
X.TEST_ITEMS = {
	-- real WoW: Forever raid drops (Hyjal Summit, Onyxia), checked on Wowhead Forever 2026-12-20; older items do not load
	{278550, "Regent's Veil"},               -- cloak, anyone
	{278208, "Seed of Eternity"},               -- trinket, anyone
	{278236, "Robe of Withered Boughs"},        -- cloth chest
	{278229, "Soulrip Staff"},                  -- staff
	-- not for every class, to try "Only show loot I can use"
	{278207, "Ironoak Breastplate"},            -- plate chest
	{279032, "Corrupted Helm of the Sentinel"}, -- token, Classes: Paladin, Rogue, Priest
	{278237, "Mask of Festering Madness"},      -- leather helm
	{278251, "Blightbark Hauberk"},             -- mail chest
	{278217, "Wyr'raendor, the Rotcleaver"},  -- two-handed axe
	{279033, "Corrupted Helm of the Harbinger"}, -- token, Classes: Warrior, Shaman, Warlock
}
local fakeCount = 0
function X.FakeDrop()
	fakeCount = fakeCount + 1
	local pick = X.TEST_ITEMS[(fakeCount - 1) % #X.TEST_ITEMS + 1]
	local id, name = pick[1], pick[2]
	-- the game's own link when it knows the item, else one built here (shows the name; the tooltip may stay empty)
	local _, link = X.Try(C_Item.GetItemInfo, id)
	link = X.Plain(link) or ("|cff" .. X.QUALITY_HEX[4] .. "|Hitem:" .. id .. "::::::::60:::::|h[" .. name .. "]|h|r")
	if C_Item.RequestLoadItemDataByID then X.Try(C_Item.RequestLoadItemDataByID, id) end
	return X.AddLootItem({item = id, name = name, q = 4, link = link, who = X.Me(), test = true, manual = true})
end
function X.ClearTestLoot()
	local n = 0
	for _, log in pairs(XNRTDB.logs) do
		local loot = log.loot or {}
		for i = #loot, 1, -1 do
			if loot[i].test then table.remove(loot, i) n = n + 1 end
		end
	end
	for u, it in pairs(X.lootSession) do
		if it.test then X.lootSession[u] = nil n = n + 1 popupRemove(u) end
	end
	X.LootChanged()
	changed()
	return n
end

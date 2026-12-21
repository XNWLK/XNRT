-- Addon messages between XNRT users in the same group: chunks of at most 255 bytes, a send queue that slows down when
-- the game throttles, and holds everything while the game blocks addon messages (boss fights).
-- Only the group channels (RAID / PARTY) and whispers to group members are used - never guild or public channels.
local ADDON, X = ...

local PREFIX = "XNRT"
local MAX = 255
local HEADER = 8 -- "S" / "F" / "M" / "L" + up to 6 id characters + ":"
X.COMM_PREFIX = PREFIX

local queue = {}       -- {prio, channel, target, text, done}
local sendId = 0
local nextSendAt = 0
local interval = 0.25  -- seconds between messages; grows when the game throttles
local held = false     -- the game refuses addon messages right now
local ticking = false
X.commStats = {sent = 0, received = 0, held = 0, throttled = 0}
-- what "/xnrt comm" shows: the last raw messages and send results, to see in the game where messages get lost
local dbg = {recv = {}, sends = {}, secret = 0, others = 0, dropped = {}}
X.commDebug = dbg
local function remember(list, item, max)
	table.insert(list, 1, item)
	if #list > (max or 6) then list[#list] = nil end
end

local function b36(n)
	local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
	local s = ""
	repeat
		local d = n % 36
		s = digits:sub(d + 1, d + 1) .. s
		n = math.floor(n / 36)
	until n == 0
	return s
end

function X.GroupChannel()
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
	return nil
end

-- Nothing to ask in advance: C_ChatInfo.AreOutgoingAddonChatMessagesRestricted is about ordinary chat text and is
-- always true on Forever's servers (seen in the game 2026-12-13 - it held every message forever). A blocked addon
-- message is found out by sending it: the game answers AddOnMessageLockdown (11), the message waits and is tried again.
local function restricted()
	return false
end

local pump
local function schedule(delay)
	if ticking then return end
	ticking = true
	C_Timer.After(delay, function() ticking = false pump() end)
end

pump = function()
	if #queue == 0 then return end
	if restricted() then
		if not held then held = true X.commStats.held = X.commStats.held + 1 X.Debug("messages held: the game blocks addon messages right now") end
		schedule(2)
		return
	end
	held = false
	local now = GetTime()
	if now < nextSendAt then schedule(nextSendAt - now) return end
	local item = table.remove(queue, 1)
	local channel = item.channel
	if channel ~= "WHISPER" then channel = X.GroupChannel() end -- the group may have changed while it waited
	if not channel then
		local dropped = queue
		queue = {}
		if item.done then item.done(false) end
		for _, q in ipairs(dropped) do if q.done then q.done(false) end end
		return
	end
	local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, item.text, channel, item.target)
	remember(dbg.sends, {t = time(), channel = channel, ok = ok, result = tostring(result), len = #item.text})
	if not ok then
		X.Debug("send failed: " .. tostring(result))
	elseif result == 3 or result == 8 then -- AddonMessageThrottle / ChannelThrottle
		X.commStats.throttled = X.commStats.throttled + 1
		table.insert(queue, 1, item)
		interval = math.min(1.5, interval * 1.5)
		nextSendAt = now + 1
	elseif result == 11 then -- AddOnMessageLockdown
		table.insert(queue, 1, item)
		held = true
		schedule(2)
		return
	else
		X.commStats.sent = X.commStats.sent + 1
		interval = math.max(0.25, interval * 0.95)
		nextSendAt = now + interval
	end
	if item.done and queue[1] ~= item then item.done(ok) end
	if #queue > 0 then schedule(math.max(0, nextSendAt - GetTime())) end
end

-- sends a table to the group; with a target only that player reads it (it still goes over the group channel: no
-- whisper has to name a character, which with Forever's "First Last" names is uncertain); prio 1 = first, 3 = last;
-- done(ok) runs once the message is really out (it may wait for a boss fight to end) or was dropped (ok = false)
function X.Send(msg, target, prio, done)
	local channel = X.GroupChannel()
	if not channel then return false end
	if target then msg.to = target target = nil end
	local text = X.Ser(msg)
	sendId = (sendId + 1) % 2000000000
	local id = b36(sendId)
	local room = MAX - HEADER
	local parts = {}
	local i = 1
	while i <= #text do
		parts[#parts + 1] = text:sub(i, i + room - 1)
		i = i + room
	end
	if #parts == 0 then parts[1] = "" end
	prio = prio or 2
	-- after the last item of the same or a higher priority
	local pos = #queue + 1
	for q = 1, #queue do
		if queue[q].prio > prio then pos = q break end
	end
	local whisperTo = target and X.Short(target) or nil
	for p = 1, #parts do
		local flag = (#parts == 1 and "S") or (p == 1 and "F") or (p == #parts and "L") or "M"
		table.insert(queue, pos, {prio = prio, channel = channel, target = whisperTo, text = flag .. id .. ":" .. parts[p],
			done = p == #parts and done or nil})
		pos = pos + 1
	end
	pump()
	return true
end

-- "/xnrt comm": everything needed to see in the game why other XNRT users are not found
function X.CommReport()
	local q = function(s) return "\"" .. tostring(s) .. "\"" end
	local first, second = UnitName("player")
	X.Print("comm check - me: " .. q(X.Me()) .. "  (UnitName: " .. q(first) .. ", " .. q(second) .. ")  regional names: " ..
		tostring(X.Regional()) .. "  server: " .. q(GetRealmName and GetRealmName()) .. " / " .. q(X.Realm()))
	X.Print("channel: " .. tostring(X.GroupChannel()) .. "  blocked: " .. tostring(X.CommBlocked()) .. "  waiting: " .. #queue ..
		"  sent " .. X.commStats.sent .. ", received " .. X.commStats.received .. ", held " .. X.commStats.held ..
		", throttled " .. X.commStats.throttled .. "  hidden senders: " .. dbg.secret .. "  other addons' messages: " .. dbg.others)
	local names = {}
	for _, n in ipairs(X.GroupNames()) do names[#names + 1] = q(n) end
	X.Print("group: " .. (#names > 0 and table.concat(names, ", ") or "(none)"))
	if #dbg.sends == 0 then X.Print("sent: nothing yet") end
	for _, s in ipairs(dbg.sends) do
		X.Print("sent " .. date("%H:%M:%S", s.t) .. " " .. s.channel .. " " .. s.len .. " bytes -> " .. (s.ok and ("result " .. s.result) or ("ERROR " .. s.result)))
	end
	if #dbg.recv == 0 then X.Print("received: no XNRT message at all (not even my own echo)") end
	for _, r in ipairs(dbg.recv) do
		X.Print("got " .. date("%H:%M:%S", r.t) .. " " .. r.channel .. " from " .. q(r.raw) .. " -> " .. q(r.name) ..
			(r.inGroup and "  in my group" or "  |cffff7777NOT in my group|r"))
	end
	local d = {}
	for why, n in pairs(dbg.dropped) do d[#d + 1] = why .. " " .. n end
	if #d > 0 then X.Print("dropped: " .. table.concat(d, ", ")) end
	local peers = {}
	for n, p in pairs(X.peers or {}) do peers[#peers + 1] = q(n) .. " " .. tostring(p.v) end
	X.Print("XNRT users seen: " .. (#peers > 0 and table.concat(peers, ", ") or "none"))
end

function X.CommQueued()
	return #queue
end
-- the game refuses addon messages right now (boss fight)
function X.CommBlocked()
	return held or restricted()
end

-- [[ receiving ]]
-- Half-received messages: partial[sender] = {[id] = {pieces..., t = last piece, size = bytes, talked = seconds}}.
-- A sender in a boss fight is silent and sends the rest afterwards, and I cannot see their fight. So silence does not
-- count against a message: only the time the sender goes on talking about other things does ("talked").
local partial = {}
local heard = {}              -- [sender] = time of their last piece or message
local FORGET = 60             -- a message is given up when its sender talked this long without going on with it
local MAX_PARTIAL = 8         -- half-received messages kept per sender (the oldest goes first)
local MAX_BYTES = 256 * 1024  -- and their size together
X.commHandlers = {}

-- true only when the game knows every name of the group (not so right after a loading screen) and this is none of them
function X.LeftGroup(name)
	local names = X.GroupNames()
	return #names >= GetNumGroupMembers() and X.Contains(names, name) == nil
end

local function heardFrom(sender, id)
	local now = GetTime()
	local gap = math.min(10, now - (heard[sender] or now))
	heard[sender] = now
	for other, p in pairs(partial[sender] or {}) do
		if other ~= id then
			p.talked = p.talked + gap
			if p.talked > FORGET then partial[sender][other] = nil end
		end
	end
end
-- the first piece of a message
local function startPartial(sender, id, body)
	if X.LeftGroup(sender) then return end
	local mine = partial[sender] or {}
	partial[sender] = mine
	mine[id] = nil
	local count, oldest = 0, nil
	for other, p in pairs(mine) do
		count = count + 1
		if not oldest or p.t < mine[oldest].t then oldest = other end
	end
	if count >= MAX_PARTIAL then mine[oldest] = nil end
	mine[id] = {body, t = GetTime(), size = #body, talked = 0}
end
-- one more piece; returns the message, or nil when its start is missing or it is too big
local function addPiece(sender, id, body)
	local mine = partial[sender]
	local p = mine and mine[id]
	if not p then return nil end
	p[#p + 1] = body
	p.t, p.size, p.talked = GetTime(), p.size + #body, 0
	local total = 0
	for _, o in pairs(mine) do total = total + o.size end
	if total > MAX_BYTES then mine[id] = nil return nil end
	return p
end
-- how much is waiting (for tests): messages, bytes
function X.CommPartial()
	local n, bytes = 0, 0
	for _, mine in pairs(partial) do for _, p in pairs(mine) do n = n + 1 bytes = bytes + p.size end end
	return n, bytes
end

local function deliver(text, sender, channel)
	local msg = X.Deser(text)
	if type(msg) ~= "table" or type(msg.k) ~= "string" then dbg.dropped.unreadable = (dbg.dropped.unreadable or 0) + 1 return end
	X.SawPeer(sender)
	if msg.to and msg.to ~= X.Me() then dbg.dropped.notForMe = (dbg.dropped.notForMe or 0) + 1 return end
	X.commStats.received = X.commStats.received + 1
	local fn = X.commHandlers[msg.k]
	if fn then
		local ok, err = pcall(fn, msg, sender, channel)
		if not ok then X.OnError(err) end
	end
end

X.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
	if prefix ~= PREFIX then dbg.others = dbg.others + 1 return end
	if X.IsSecret(text) or X.IsSecret(sender) then dbg.secret = dbg.secret + 1 return end
	local raw = sender
	sender = X.Full(sender)
	remember(dbg.recv, {t = time(), raw = tostring(raw), name = tostring(sender), channel = tostring(channel),
		inGroup = X.InMyGroup and X.InMyGroup(sender) or false})
	if not sender or sender == X.Me() then return end
	local flag, id, body = text:match("^([SFML])([0-9a-z]+):(.*)$")
	if not flag then return end
	heardFrom(sender, id)
	if flag == "S" then
		deliver(body, sender, channel)
	elseif flag == "F" then
		startPartial(sender, id, body)
	else
		local p = addPiece(sender, id, body)
		if p and flag == "L" then
			partial[sender][id] = nil
			deliver(table.concat(p), sender, channel)
		end
	end
end)

-- forget what players who left the group sent
C_Timer.NewTicker(30, function()
	for sender in pairs(heard) do
		if X.LeftGroup(sender) then partial[sender], heard[sender] = nil, nil end
	end
end)

X.On("ADDON_RESTRICTION_STATE_CHANGED", function() schedule(1) end)
X.On("ENCOUNTER_END", function() schedule(2) end)
X.On("PLAYER_REGEN_ENABLED", function() schedule(1) end)

X.On("PLAYER_LOGIN", function()
	if C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
end)

-- Who in the group has XNRT, and which version. "H" hello: my version, sent when I join a group, after a /reload and
-- every few minutes. A hello with q = 1 asks the others to say hello too (q = 0: no answer wanted). XNRT up to 0.3.7
-- sends no q and answers only players new to it, so if somebody is still unknown after my hello I ask with "VQ" as well.
-- Nothing else is synced here: raid logs stay on each player's own computer.
local ADDON, X = ...

X.peers = {} -- [name] = {v = version ("?" = not known yet), t = time of their last message, hello = they said hello}
local lastHello = -100
local answerPending = false -- my answer is on its way: it answers everyone who asked meanwhile
local ask                   -- finding out who has XNRT in this group: {hello = my question is out, settled = done}

function X.SendHello(question, done)
	if not X.GroupChannel() or not XNRTDB then if done then done(false) end return end
	lastHello = GetTime()
	X.Send({k = "H", v = X.VERSION, q = question and 1 or 0}, nil, 1, done)
end

-- answers come after a random moment, later in a big raid, so that not everyone sends at once
local function longestAnswer()
	return 2 + math.min(5, GetNumGroupMembers() / 8)
end
local function answer()
	if answerPending then return end
	answerPending = true
	X.After(1 + math.random() * (longestAnswer() - 1), function()
		X.SendHello(false, function() answerPending = false end)
	end)
end

-- any message of a group member shows that they have XNRT (Comm.lua calls this for each one it could read)
function X.SawPeer(name, version)
	if not name or not X.InMyGroup(name) then return end
	local p = X.peers[name]
	local isNew = p == nil
	if isNew then p = {v = "?"} X.peers[name] = p end
	local changed = isNew or (version ~= nil and version ~= p.v)
	p.v = version or p.v
	p.t = GetTime()
	if changed then X.Fire("XNRT_PEERS") end
	if isNew then X.Fire("XNRT_PEER_JOINED", name) end
end

X.commHandlers.H = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	X.SawPeer(sender, type(msg.v) == "string" and msg.v or nil)
	local p = X.peers[sender]
	local first = not p.hello
	p.hello = true
	if msg.q == 1 or (msg.q == nil and first) then answer() end
end

-- [[ version check ]]
function X.PeerVersion(name)
	if name == X.Me() then return X.VERSION end
	local p = X.peers[name]
	return p and p.v
end
function X.AskVersions()
	X.Send({k = "VQ"}, nil, 1)
end
X.commHandlers.VQ = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	if ask and ask.hello then ask.heard = true end
	-- a = 1: for those who did not say hello just now
	if msg.a == 1 and GetTime() - lastHello < 20 then return end
	answer()
end

-- [[ finding out who has XNRT ]] after joining a group or a /reload
local function everyoneKnown()
	for _, n in ipairs(X.GroupNames()) do
		if n ~= X.Me() and not (X.peers[n] and X.peers[n].hello) then return false end
	end
	return true
end
-- can the list of XNRT users be trusted? Until then "not on the list" does not mean "has no XNRT"
function X.PeersSettled()
	if not IsInGroup() then return true end
	return ask ~= nil and ask.settled == true
end
local function startAsking(delay)
	local this = {}
	ask = this
	local function later(seconds, fn)
		X.After(seconds, function() if ask == this then fn() end end)
	end
	local function settled()
		this.settled = true
		X.Fire("XNRT_PEERS")
	end
	later(delay, function()
		X.SendHello(true, function()
			this.hello = true
			later(longestAnswer() + 1 + math.random() * 4, function()
				if everyoneKnown() then settled()
				elseif this.heard then later(4, settled) -- somebody else asked after my hello: I heard the answers too
				else X.Send({k = "VQ", a = 1}, nil, 1, function() later(4, settled) end) end
			end)
		end)
	end)
end

-- [[ when to say hello ]]
X.On("GROUP_ROSTER_UPDATE", function()
	if not IsInGroup() then
		ask, answerPending = nil, false
		for name in pairs(X.peers) do X.peers[name] = nil end
		return
	end
	if not ask then startAsking(2 + math.random() * 2) end
	for name in pairs(X.peers) do
		if X.LeftGroup(name) then X.peers[name] = nil end
	end
end)
X.On("PLAYER_ENTERING_WORLD", function()
	if not IsInGroup() then return end
	if not ask then startAsking(4 + math.random() * 2) else X.Debounce("hello", 4 + math.random() * 2, X.SendHello) end
end)
C_Timer.NewTicker(300, function()
	if IsInGroup() and GetTime() - lastHello > 240 then X.SendHello() end
end)

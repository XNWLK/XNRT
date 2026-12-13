-- Who in the group has XNRT, and which version. "H" hello: my version. Sent when I join a group, after a /reload and
-- every few minutes; a player new to me gets my hello back, so both sides know each other. Nothing else is synced:
-- raid logs stay on each player's own computer.
local ADDON, X = ...

X.peers = {} -- [name] = {v = version, t = time of their last hello}
local lastHello = -100

function X.SendHello()
	if not X.GroupChannel() or not XNRTDB then return end
	lastHello = GetTime()
	X.Send({k = "H", v = X.VERSION}, nil, 1)
end

X.commHandlers.H = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	local isNew = not X.peers[sender] or GetTime() - X.peers[sender].t > 600
	X.peers[sender] = {v = type(msg.v) == "string" and msg.v or "?", t = GetTime()}
	X.Fire("XNRT_PEERS")
	if isNew then
		X.Fire("XNRT_PEER_JOINED", sender)
		if GetTime() - lastHello > 10 then X.Debounce("hello", 1 + math.random() * 2, X.SendHello) end
	end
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
	if X.InMyGroup(sender) then X.SendHello() end
end

-- [[ when to say hello ]]
local wasInGroup = false
X.On("GROUP_ROSTER_UPDATE", function()
	local inGroup = IsInGroup()
	if inGroup and not wasInGroup then X.Debounce("hello", 2 + math.random() * 2, X.SendHello) end
	wasInGroup = inGroup
	for name in pairs(X.peers) do
		if not X.InMyGroup(name) then X.peers[name] = nil end
	end
end)
X.On("PLAYER_ENTERING_WORLD", function()
	wasInGroup = IsInGroup()
	if wasInGroup then X.Debounce("hello", 4 + math.random() * 2, X.SendHello) end
end)
C_Timer.NewTicker(300, function()
	if IsInGroup() and GetTime() - lastHello > 240 then X.SendHello() end
end)

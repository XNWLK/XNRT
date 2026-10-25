-- Keeps every XNRT user in the group on the newest documents.
-- "H" hello: who I am and which document revisions I have. Whoever has a newer revision of something another player
-- lacks - leaders first, then officers, then by name - sends it to the group. "D" is one document, "W" asks for
-- documents not sent automatically (older raid logs, fight reports). Nothing is accepted from outside the group.
local ADDON, X = ...

X.peers = {} -- [name] = {v = version, teams = {[teamId] = {[key] = rev}}, t = time of their last hello}
local lastHello = -100
local pending = {} -- [teamId] = {[key] = true} documents I will send

-- the documents a hello reports: everything but fight reports and the older raid logs
local function helloKeys(team)
	local revs = {}
	local logs = {}
	for key, doc in pairs(team.docs) do
		if key:sub(1, 4) == "log:" then
			logs[#logs + 1] = {key = key, t = (type(doc.data) == "table" and doc.data.started) or doc.t or 0, rev = doc.rev}
		elseif key:sub(1, 4) ~= "rep:" then
			revs[key] = doc.rev
		end
	end
	table.sort(logs, function(a, b) return a.t > b.t end)
	for i = 1, math.min(#logs, X.S().historyRecent) do revs[logs[i].key] = logs[i].rev end
	return revs
end

function X.SendHello()
	if not X.GroupChannel() or not XNRTDB then return end
	lastHello = GetTime()
	local teams = {}
	for id, team in pairs(XNRTDB.teams) do teams[id] = helloKeys(team) end
	X.Send({k = "H", v = X.VERSION, tm = teams}, nil, 1)
end

-- leaders before officers before raiders, then by name
local function better(team, a, b)
	local ra, rb = X.ROLE_RANK[X.Role(team, a)], X.ROLE_RANK[X.Role(team, b)]
	if ra ~= rb then return ra > rb end
	return a < b
end

-- am I the one who should send `key` of `team`? (the others in the group with the same or a newer revision decide too)
local function iAnswer(team, key)
	local me = X.Me()
	local myRev = X.DocRev(team, key)
	if myRev == 0 then return false end
	if key == "team" and X.Role(team, me) ~= "leader" then return false end -- only a leader hands out the team itself
	for name, peer in pairs(X.peers) do
		if X.InMyGroup(name) and GetTime() - peer.t < 900 then
			local rev = peer.teams and peer.teams[team.id] and peer.teams[team.id][key] or 0
			if (key ~= "team" or X.Role(team, name) == "leader") then
				if rev > myRev then return false end
				if rev == myRev and better(team, name, me) then return false end
			end
		end
	end
	return true
end

local flush
local function flushLater(teamId)
	X.Debounce("flush" .. teamId, 3, function() flush(teamId) end)
end
flush = function(teamId)
	-- while the game blocks messages, wait: a document changed five times in a fight is then sent once
	if X.CommBlocked() then flushLater(teamId) return end
	local keys = pending[teamId]
	pending[teamId] = nil
	local team = X.GetTeam(teamId)
	if not team or not keys then return end
	local list = {}
	for key in pairs(keys) do list[#list + 1] = key end
	-- the team first, logs last
	table.sort(list, function(a, b)
		local pa = (a == "team" and 0) or (a:sub(1, 4) == "log:" and 2) or (a:sub(1, 4) == "rep:" and 3) or 1
		local pb = (b == "team" and 0) or (b:sub(1, 4) == "log:" and 2) or (b:sub(1, 4) == "rep:" and 3) or 1
		if pa ~= pb then return pa < pb end
		return a < b
	end)
	for _, key in ipairs(list) do
		local doc = team.docs[key]
		if doc then
			X.Send({k = "D", tm = teamId, key = key, rev = doc.rev, by = doc.by, t = doc.t, d = doc.data}, nil, key:sub(1, 4) == "log:" and 3 or 2)
		end
	end
end

local function queueDoc(team, key, delay)
	pending[team.id] = pending[team.id] or {}
	pending[team.id][key] = true
	X.Debounce("flush" .. team.id, delay or 1.5, function() flush(team.id) end)
end

-- called after a local change
function X.ShareDoc(team, key)
	-- raid logs change with every loot and kill: sent at most every 8 seconds
	if X.GroupChannel() then queueDoc(team, key, key:sub(1, 4) == "log:" and 8 or 1) end
end

-- [[ receiving ]]
X.commHandlers.H = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	local isNew = not X.peers[sender] or GetTime() - X.peers[sender].t > 600
	X.peers[sender] = {v = msg.v, teams = type(msg.tm) == "table" and msg.tm or {}, t = GetTime()}
	X.Fire("XNRT_PEERS")
	local behind = false
	for id, team in pairs(XNRTDB.teams) do
		local theirs = X.peers[sender].teams[id] or {}
		local mine = helloKeys(team)
		for key, rev in pairs(mine) do
			if (theirs[key] or 0) < rev and iAnswer(team, key) then queueDoc(team, key, 1 + math.random() * 1.5) end
		end
		for key, rev in pairs(theirs) do
			if type(rev) == "number" and rev > X.DocRev(team, key) then behind = true end
		end
	end
	-- a team they have and I do not (a leader made a new one): my hello lets its leader send it
	for id in pairs(X.peers[sender].teams) do
		if not XNRTDB.teams[id] then behind = true end
	end
	-- answer with my own hello when I am behind them, or when I lead and they just arrived
	if behind or (isNew and X.IsLead(X.Team())) then
		if GetTime() - lastHello > 10 then X.Debounce("hello", 1 + math.random() * 2, X.SendHello) end
	end
end

local function newer(doc, msg)
	if not doc then return true end
	if msg.rev ~= doc.rev then return msg.rev > doc.rev end
	if (msg.t or 0) ~= (doc.t or 0) then return (msg.t or 0) > (doc.t or 0) end
	return (msg.by or "") > (doc.by or "")
end

X.commHandlers.D = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	if type(msg.tm) ~= "string" or type(msg.key) ~= "string" or type(msg.rev) ~= "number" or type(msg.by) ~= "string" then return end
	local team = X.GetTeam(msg.tm)
	-- somebody else answered a request I was going to answer
	if pending[msg.tm] and team and msg.rev >= X.DocRev(team, msg.key) then pending[msg.tm][msg.key] = nil end
	if not team then
		-- a team I do not know: only its leader can hand it to me
		local d = msg.d
		if msg.key ~= "team" or type(d) ~= "table" or type(d.owner) ~= "string" then return end
		local senderIsLeader = sender == d.owner or (type(d.roles) == "table" and d.roles[sender] == "leader")
		if not senderIsLeader or sender ~= msg.by then return end
		team = {id = msg.tm, created = X.Now(), docs = {}}
		XNRTDB.teams[msg.tm] = team
		team.docs.team = {rev = msg.rev, by = msg.by, t = msg.t, data = d}
		if not XNRTDB.active then XNRTDB.active = msg.tm end
		X.Print("you joined the raid team |cffffd100" .. tostring(d.name) .. "|r (leader: " .. X.Short(d.owner) .. ")")
		X.Fire("XNRT_TEAM")
		X.Fire("XNRT_DOC", team.id, "team")
		X.Debounce("hello", 1, X.SendHello) -- now the rest can come
		return
	end
	if not newer(team.docs[msg.key], msg) then return end
	if msg.key == "team" then
		if sender ~= msg.by or X.Role(team, sender) ~= "leader" then return end
		if type(msg.d) ~= "table" then return end
		if msg.d.owner ~= X.Doc(team, "team").owner then return end -- nobody takes a team over
	else
		if not X.CanEdit(team, msg.key, msg.by) then return end
	end
	team.docs[msg.key] = {rev = msg.rev, by = msg.by, t = msg.t, data = msg.d}
	X.Fire("XNRT_DOC", team.id, msg.key)
end

-- asks the group for documents that are not sent by themselves (older logs, fight reports)
function X.Want(team, keys)
	if not team or #keys == 0 then return false end
	return X.Send({k = "W", tm = team.id, keys = keys}, nil, 2)
end

X.commHandlers.W = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.keys) ~= "table" then return end
	local team = X.GetTeam(msg.tm)
	if not team then return end
	for _, key in ipairs(msg.keys) do
		if type(key) == "string" and team.docs[key] and key ~= "team" then
			-- the leader answers at once, others a little later unless somebody else did
			local delay = X.IsLead(team) and 0.5 or (1.5 + math.random() * 2)
			queueDoc(team, key, delay)
		end
	end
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

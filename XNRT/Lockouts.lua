-- Lockouts: who is saved to which raid this week. Each XNRT user reads the lockouts of the character they play and keeps
-- them for every character of their account (XNRTDB.chars[name].locks), so alts count too, and sends them to the group
-- (setting "shareLockouts"). Everyone keeps what they hear (XNRTDB.lockouts[name] = {t, locks}).
-- A lock: {raid = name, ends = server time it resets, done = bosses killed, total = bosses}.
local ADDON, X = ...

local function readMine()
	local locks = {}
	local n = X.Try(GetNumSavedInstances) or 0
	local now = X.Now()
	for i = 1, n do
		local name, _, reset, _, locked, extended, _, isRaid, maxPlayers, _, numEncounters, encounterProgress = X.Try(GetSavedInstanceInfo, i)
		if name and (locked or extended) and isRaid ~= false and (reset or 0) > 0 then
			locks[#locks + 1] = {raid = name, ends = now + reset, done = encounterProgress or 0, total = numEncounters or 0, size = maxPlayers}
		end
	end
	return locks
end

-- the locks still running
local function current(locks)
	local out, now = {}, X.Now()
	for _, l in ipairs(locks or {}) do if (l.ends or 0) > now then out[#out + 1] = l end end
	return out
end

-- my characters' lockouts (this account)
function X.MyLockouts()
	local out = {}
	for name, c in pairs(XNRTDB.chars or {}) do
		local locks = current(c.locks)
		if #locks > 0 then out[name] = locks end
	end
	return out
end

-- the same lockouts? The end time is worked out from "seconds left" at every reading, so it differs a little
local function sameLocks(a, b)
	if #a ~= #b then return false end
	for i, l in ipairs(a) do
		local m = b[i]
		if l.raid ~= m.raid or l.done ~= m.done or l.total ~= m.total or math.abs(l.ends - m.ends) > 600 then return false end
	end
	return true
end
local sent             -- what this group has heard from me: {[name] = locks}
local newListener = false -- somebody with XNRT joined since
local function changed(mine)
	for name, locks in pairs(mine) do
		if not sameLocks(locks, current(sent and sent[name])) then return true end
	end
	return false -- a lock that ran out is no news: everyone sees its end time
end
local function share()
	if not X.S().shareLockouts or not X.GroupChannel() then return end
	local mine = X.MyLockouts()
	if next(mine) == nil or not (newListener or changed(mine)) then newListener = false return end
	newListener = false
	sent = X.Copy(mine)
	X.Send({k = "LK", chars = mine}, nil, 3)
end
X.ShareLockouts = share

local function update()
	local me = X.Me()
	if not me or not XNRTDB then return end
	XNRTDB.chars[me] = XNRTDB.chars[me] or {}
	XNRTDB.chars[me].locks = readMine()
	XNRTDB.chars[me].t = X.Now()
	XNRTDB.lockouts = XNRTDB.lockouts or {}
	XNRTDB.lockouts[me] = {t = X.Now(), locks = XNRTDB.chars[me].locks}
	for name, locks in pairs(X.MyLockouts()) do XNRTDB.lockouts[name] = {t = X.Now(), locks = locks} end
	X.Fire("XNRT_LOCKOUTS")
	X.Debounce("sharelocks", 3, share)
end
X.On("UPDATE_INSTANCE_INFO", update)
X.On("PLAYER_ENTERING_WORLD", function() X.After(8, function() X.Try(RequestRaidInfo) end) end)
X.On("BOSS_KILL", function() X.After(5, function() X.Try(RequestRaidInfo) end) end)
-- I join a group, or somebody with XNRT does: they get mine
X.On("GROUP_ROSTER_UPDATE", function()
	if not IsInGroup() then sent, newListener = nil, false return end
	if not sent then X.Debounce("sharelocks", 8, share) end
end)
X.On("XNRT_PEER_JOINED", function()
	newListener = true
	X.Debounce("sharelocks", 8, share)
end)

X.commHandlers.LK = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.chars) ~= "table" then return end
	XNRTDB.lockouts = XNRTDB.lockouts or {}
	local n = 0
	for name, locks in pairs(msg.chars) do
		if type(name) == "string" and type(locks) == "table" and n < 30 then
			n = n + 1
			local clean = {}
			for _, l in ipairs(locks) do
				if type(l) == "table" and type(l.raid) == "string" and type(l.ends) == "number" then
					clean[#clean + 1] = {raid = l.raid, ends = l.ends, done = tonumber(l.done) or 0, total = tonumber(l.total) or 0}
				end
			end
			XNRTDB.lockouts[name] = {t = X.Now(), locks = clean, from = sender}
		end
	end
	X.Fire("XNRT_LOCKOUTS")
end

-- everyone's running lockouts: {[name] = {locks}}
function X.Lockouts()
	local out = {}
	for name, e in pairs(XNRTDB.lockouts or {}) do
		local locks = current(e.locks)
		if #locks > 0 then out[name] = locks end
	end
	return out
end
-- is a player saved to a raid? -> the lock or nil
function X.LockFor(name, raidName)
	for _, l in ipairs(X.Lockouts()[name] or {}) do
		if l.raid == raidName then return l end
	end
	return nil
end

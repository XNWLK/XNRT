-- Mouseover marking, pull and break timers, export text (Discord / spreadsheets) and raid log codes.
-- Raid logs are kept on each player's own computer; a log code is how one is shared: export it as a line of text,
-- someone else imports it into their own logs.
local ADDON, X = ...

-- [[ mouseover marking ]] hold the key binding (or the chosen modifier) and move the mouse over enemies: each gets the
-- next mark of the order (skull first). The order starts over after combat or after 8 seconds without marking.
-- Inside instances the game may hide whether an enemy is marked already: then each new mouseover marks.
local markHeld = false
local used = 0
local lastMarkAt = 0
local markedGUIDs = {}
function XNRT_MarkKey(down)
	markHeld = down and true or false
end
local function modifierHeld()
	local m = X.S().markModifier
	if m == "ALT" then return IsAltKeyDown() end
	if m == "CTRL" then return IsControlKeyDown() end
	if m == "SHIFT" then return IsShiftKeyDown() end
	return false
end
function X.ResetMarks()
	used = 0
	markedGUIDs = {}
end
X.On("UPDATE_MOUSEOVER_UNIT", function()
	if not (markHeld or modifierHeld()) then return end
	-- in a raid only the raid leader and assists may mark; in a party everyone
	if not IsInGroup() or (IsInRaid() and not X.CanLead()) then return end
	if not UnitExists("mouseover") or UnitIsDeadOrGhost("mouseover") or not UnitCanAttack("player", "mouseover") then return end
	if GetTime() - lastMarkAt > 8 then X.ResetMarks() end
	local guid = X.Plain(UnitGUID("mouseover"))
	if guid and markedGUIDs[guid] then return end
	local have = X.Plain(GetRaidTargetIndex("mouseover"))
	if have and have > 0 then return end
	local order = X.S().markOrder
	if used >= #order then return end
	used = used + 1
	SetRaidTarget("mouseover", order[used])
	lastMarkAt = GetTime()
	if guid then markedGUIDs[guid] = true end
end)
X.On("PLAYER_REGEN_ENABLED", X.ResetMarks)

-- [[ timers ]] pull: the game's countdown; break: a bar on everyone's screen who has XNRT
function X.Pull(seconds)
	seconds = tonumber(seconds) or 10
	if IsInRaid() and not X.CanLead() then X.Print("you need to be raid leader or assistant for a pull timer") return end
	C_PartyInfo.DoCountdown(seconds)
end
-- X.breakEnds = when it ends (GetTime); XNRTDB.breakTimer = {ends = server time, by = who started it, group = in a group?}
-- brings it back after a /reload
X.breakEnds = nil
local MAX_BREAK = 60 -- minutes
local function breakOver()
	X.Print("|cffffd100Break is over.|r")
	if PlaySound then X.Try(PlaySound, 8959) end
end
local function setBreak(left, by)
	local ends = left > 0 and (GetTime() + left) or nil
	X.breakEnds = ends
	XNRTDB.breakTimer = ends and {ends = X.Now() + left, by = by, group = IsInGroup() and true or false} or nil
	if ends then
		X.After(left, function()
			if X.breakEnds ~= ends then return end -- stopped, or another break
			setBreak(0)
			breakOver()
		end)
	end
	X.Fire("XNRT_BREAK")
end
-- s = seconds left; e = when it ends (server time), right also when the message had to wait; r = it runs already
local function breakMessage(left, running)
	return {k = "BR", s = left, e = X.Now() + left, r = running and 1 or nil}
end
function X.Break(minutes)
	minutes = tonumber(minutes) or 5
	if IsInGroup() and not X.CanLead() then X.Print("only the raid leader or assistants start a break") return end
	if minutes > MAX_BREAK then
		minutes = MAX_BREAK
		X.Print("a break is " .. MAX_BREAK .. " minutes at most")
	end
	local left = math.max(0, minutes * 60)
	setBreak(left, X.Me())
	if IsInGroup() then X.Send(breakMessage(left), nil, 1) end
end
X.commHandlers.BR = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.s) ~= "number" then return end
	if not X.IsLeadName(sender) then return end
	local left = math.min(msg.s, MAX_BREAK * 60)
	if left > 0 and type(msg.e) == "number" then
		left = math.min(left, msg.e - X.Now())
		if left <= 0 then return end -- it ended while the message waited
	end
	if msg.r and X.breakEnds then return end
	setBreak(math.max(0, left), sender)
	if left > 0 then X.Print(msg.r and ("a break is running, " .. X.Clock(left) .. " left") or (X.Short(sender) .. " started a " .. X.Clock(left) .. " break")) end
end
-- somebody with XNRT joins during the break: whoever started it tells them, else (they left, or lost assist) the leader
X.On("XNRT_PEER_JOINED", function(name)
	local b = XNRTDB.breakTimer
	if not X.breakEnds or not b or not b.group or not X.PeersSettled() then return end
	local keeper = X.IsLeadName(b.by) and b.by or X.GroupLeaderName()
	if keeper == X.Me() then X.Send(breakMessage(math.max(1, math.floor(X.breakEnds - GetTime())), true), name, 1) end
end)
-- after a /reload or relog
X.On("PLAYER_ENTERING_WORLD", function()
	local b = XNRTDB.breakTimer
	if not b or X.breakEnds then return end
	local left = (tonumber(b.ends) or 0) - X.Now()
	if left <= 0 or left > MAX_BREAK * 60 then
		XNRTDB.breakTimer = nil
		if left <= 0 and left > -60 then breakOver() end -- it ended during the loading screen
		return
	end
	local group = b.group
	setBreak(left, b.by)
	XNRTDB.breakTimer.group = group
	-- the game may know the group only a moment later
	X.After(10, function()
		if group and X.breakEnds and not IsInGroup() then setBreak(0) end
	end)
end)
X.On("GROUP_ROSTER_UPDATE", function()
	local b = XNRTDB and XNRTDB.breakTimer
	if b and b.group and X.breakEnds and not IsInGroup() then setBreak(0) end
end)

-- [[ export ]] plain text for Discord / spreadsheets
local function pad(s, n)
	s = tostring(s or "")
	if #s >= n then return s:sub(1, n) end
	return s .. string.rep(" ", n - #s)
end
local function strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- a spreadsheet cell: quoted when it holds a comma or a quote
local function cell(s)
	s = strip(s)
	if s:find('[,"]') then return '"' .. s:gsub('"', '""') .. '"' end
	return s
end
local ANSWERS = {bis = "BiS", upgrade = "Upgrade", offspec = "Offspec", other = "Other", pass = "Pass"}
-- what the player who has the item answered for it ("BiS", "Other: pvp"), or ""
local function answerOf(e)
	local owner = X.LootOwner(e)
	local a = owner and type(e.answers) == "table" and e.answers[owner]
	if type(a) ~= "table" then return "" end
	local word = ANSWERS[a.c] or ""
	if a.c == "other" and a.x and a.x ~= "" then word = word .. ": " .. a.x end
	return word
end
local function killsOf(log)
	local n = 0
	for _, b in ipairs(log.bosses or {}) do if b.killed then n = n + 1 end end
	return n
end
local function playersOf(log)
	local names = X.Keys(log.att or {})
	table.sort(names, function(a, b)
		local ma, mb = log.att[a].m or 0, log.att[b].m or 0
		if ma ~= mb then return ma > mb end
		return a < b
	end)
	return names
end

-- one raid log: a summary for Discord, or with format "csv" one line per boss, item and player
function X.ExportLog(log, format)
	if not log then return "" end
	local lines = {}
	local title = X.LogTitle(log)
	if format == "csv" then
		lines[#lines + 1] = "type,date,raid,team,name,detail,boss,player,answer"
		local day = date("%Y-%m-%d", log.started or 0)
		local function row(...) local t = {...} for i = 1, 9 do t[i] = cell(t[i] or "") end lines[#lines + 1] = table.concat(t, ",") end
		row("log", day, log.zone or "", log.team or "", X.Clock(X.LogDuration(log)), "started " .. date("%H:%M", log.started or 0) ..
			(log.stopped and (" stopped " .. date("%H:%M", log.stopped)) or " running"), "", log.by or "", "")
		for _, b in ipairs(log.bosses or {}) do
			row("boss", day, log.zone or "", log.team or "", b.name, (b.pulls or 0) .. " pulls " .. (b.wipes or 0) .. " wipes" ..
				(b.killed and (" killed " .. date("%H:%M", b.killed) .. " in " .. X.Clock(b.dur)) or " not killed"), b.name, "", "")
		end
		for _, e in ipairs(log.loot or {}) do
			if not e.test then row("loot", date("%Y-%m-%d %H:%M", e.t or 0), log.zone or "", log.team or "", e.name or ("item " .. tostring(e.item)), "", e.boss or "", X.Short(X.LootOwner(e)), answerOf(e)) end
		end
		for _, n in ipairs(playersOf(log)) do
			local a = log.att[n]
			row("attendance", day, log.zone or "", log.team or "", X.Short(n), (a.m or 0) .. " min, " .. (a.k or 0) .. "/" .. (log.kills or 0) .. " kills", "", X.Short(n), "")
		end
		return table.concat(lines, "\n")
	end
	lines[#lines + 1] = "**" .. title .. "**" .. (log.team and (" - " .. log.team) or "")
	lines[#lines + 1] = "Started " .. date("%H:%M", log.started or 0) .. (log.stopped and (", stopped " .. date("%H:%M", log.stopped)) or ", still running") ..
		" | Duration: " .. X.Clock(X.LogDuration(log)) .. " | Bosses killed: " .. killsOf(log)
	lines[#lines + 1] = "```"
	for _, b in ipairs(log.bosses or {}) do
		lines[#lines + 1] = pad(b.name, 26) .. pad(b.killed and ("killed " .. date("%H:%M", b.killed)) or "not killed", 16) ..
			pad(b.dur and X.Clock(b.dur) or "", 9) .. (b.pulls or 0) .. " pulls" .. ((b.wipes or 0) > 0 and (", " .. b.wipes .. " wipes") or "")
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Loot:"
	local any = false
	for _, e in ipairs(log.loot or {}) do
		if not e.test then
			any = true
			local ans = answerOf(e)
			lines[#lines + 1] = pad(X.Short(X.LootOwner(e)), 18) .. pad(e.name or ("item " .. tostring(e.item)), 34) .. pad(e.boss or "", 22) .. ans
		end
	end
	if not any then lines[#lines + 1] = "(none)" end
	lines[#lines + 1] = ""
	local names = playersOf(log)
	lines[#lines + 1] = "Attendance (" .. #names .. " players, minutes present, boss kills there for):"
	for _, n in ipairs(names) do
		local a = log.att[n]
		lines[#lines + 1] = pad(X.Short(n), 18) .. pad((a.m or 0) .. " min", 9) .. (a.k or 0) .. "/" .. (log.kills or 0) .. " kills"
	end
	lines[#lines + 1] = "```"
	return strip(table.concat(lines, "\n"))
end

-- attendance of everyone in the logs of a team (nil = every log)
function X.ExportAttendance(team, format)
	local lines = {}
	if format == "csv" then lines[1] = "player,raids attended,raids,percent,minutes,boss kills present,boss kills" end
	for _, name in ipairs(X.HistoryPlayers(team)) do
		local attended, raids, present, kills, minutes = X.Attendance(team, name)
		local pct = raids > 0 and math.floor(attended / raids * 100 + 0.5) or 0
		if format == "csv" then
			lines[#lines + 1] = table.concat({cell(X.Short(name)), attended, raids, pct, minutes, present, kills}, ",")
		else
			lines[#lines + 1] = pad(X.Short(name), 18) .. pad(attended .. "/" .. raids, 7) .. pad(pct .. "%", 6) .. pad(minutes .. " min", 10) .. present .. "/" .. kills .. " kills"
		end
	end
	if format ~= "csv" then
		table.insert(lines, 1, "```")
		table.insert(lines, 1, "**Attendance" .. (team and (" - " .. team) or "") .. "** (raids, minutes, boss kills there for)")
		lines[#lines + 1] = "```"
	end
	return strip(table.concat(lines, "\n"))
end
-- every item of the logs of a team (nil = every log), with who has it and what they answered
function X.ExportLoot(team, format)
	local lines = {}
	if format == "csv" then lines[1] = "date,raid,team,player,item,boss,answer"
	else lines[1] = "**Loot" .. (team and (" - " .. team) or "") .. "**" lines[2] = "```" end
	for _, log in ipairs(X.Logs(team)) do
		for _, e in ipairs(log.loot or {}) do
			if not e.test then
				local owner = X.Short(X.LootOwner(e))
				if format == "csv" then
					lines[#lines + 1] = table.concat({date("%Y-%m-%d", e.t or 0), cell(log.zone or ""), cell(log.team or ""), cell(owner), cell(e.name or ""), cell(e.boss or ""), cell(answerOf(e))}, ",")
				else
					lines[#lines + 1] = pad(date("%m-%d", e.t or 0), 7) .. pad(owner, 18) .. pad(e.name or "", 34) .. pad(e.boss or "", 22) .. answerOf(e)
				end
			end
		end
	end
	if format ~= "csv" then lines[#lines + 1] = "```" end
	return strip(table.concat(lines, "\n"))
end

-- [[ raid log codes ]] a whole raid log (with its fight reports) as one line of text: "XNRTLOG1:<check>:<base64>".
-- Whoever imports it gets it among their own logs (never as the running log); the same log twice is kept once.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64V = {}
for i = 1, 64 do B64V[B64:sub(i, i)] = i - 1 end
local function b64encode(s)
	local out = {}
	for i = 1, #s, 3 do
		local a, b, c = s:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local c1, c2, c3, c4 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64
		out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1) .. (b and B64:sub(c3 + 1, c3 + 1) or "=") .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
	end
	return table.concat(out)
end
local function b64decode(s)
	s = s:gsub("[^%w%+/=]", "")
	if #s % 4 ~= 0 then return nil end
	local out = {}
	for i = 1, #s - 3, 4 do
		local q = {s:byte(i, i + 3)}
		local v = {}
		for k = 1, 4 do v[k] = B64V[string.char(q[k])] end
		if not v[1] or not v[2] then return nil end
		local n = v[1] * 262144 + v[2] * 4096 + (v[3] or 0) * 64 + (v[4] or 0)
		out[#out + 1] = string.char(math.floor(n / 65536) % 256)
		if v[3] then out[#out + 1] = string.char(math.floor(n / 256) % 256) end
		if v[4] then out[#out + 1] = string.char(n % 256) end
	end
	return table.concat(out)
end
local function check(s)
	local sum = 0
	for i = 1, #s do sum = (sum * 31 + s:byte(i)) % 16777213 end
	return sum
end
function X.ExportLogCode(log)
	if type(log) ~= "table" or not log.started then return nil end
	local copy = X.Copy(log)
	copy.combatLog = nil
	local body = X.Ser({v = 3, log = copy})
	return "XNRTLOG1:" .. check(body) .. ":" .. b64encode(body)
end

-- the last moment something happened in a log (for a log that was still running when it was shared)
local function lastActivity(log)
	local t = log.started
	local function see(x) if type(x) == "number" and x > t then t = x end end
	for _, a in pairs(log.att) do see(a.l) end
	for _, e in ipairs(log.loot) do see(e.t) end
	for _, b in ipairs(log.bosses) do
		see(b.killed)
		for _, tr in ipairs(type(b.tries) == "table" and b.tries or {}) do see(tr.e) end
	end
	return t
end
-- keeps only what the Raid tab can show safely: lists of tables
local function cleanList(t, keyed)
	local out = {}
	if type(t) ~= "table" then return out end
	if keyed then
		for k, v in pairs(t) do if type(k) == "string" and type(v) == "table" then out[k] = v end end
	else
		for _, v in ipairs(t) do if type(v) == "table" then out[#out + 1] = v end end
	end
	return out
end
-- a log made from a Warcraft Logs report carries the report's code (wcl): the same report is the same log
local function sameLog(a, b)
	if a.wcl or b.wcl then return a.wcl == b.wcl end
	return a.started == b.started and (a.by or "") == (b.by or "")
end
-- a log of the game and a Warcraft Logs copy of the same night: more than half of the shorter one at the same time
local function sameNight(a, b)
	if (a.wcl ~= nil) == (b.wcl ~= nil) then return false end
	local s1, e1, s2, e2 = a.started or 0, a.stopped or X.Now(), b.started or 0, b.stopped or X.Now()
	local both = math.min(e1, e2) - math.max(s1, s2)
	return both > 0 and both * 2 > math.max(1, math.min(e1 - s1, e2 - s2))
end

-- returns the log as it is now in my logs, and a problem or a note (nil when it went in as new)
function X.ImportLogCode(code)
	local sum, data = X.Trim(code or ""):match("^XNRTLOG1:(%d+):(.+)$")
	if not sum then return nil, "that is not an XNRT raid log code" end
	local body = b64decode(data)
	if not body or check(body) ~= tonumber(sum) then return nil, "the code is damaged or cut off - copy all of it" end
	local t = X.Deser(body)
	if type(t) == "table" and t.doc and not t.log then return nil, "this code was made by an older XNRT (0.2) and cannot be read any more" end
	local log = type(t) == "table" and t.log
	if type(log) ~= "table" or type(log.started) ~= "number" or (log.stopped ~= nil and type(log.stopped) ~= "number") then
		return nil, "the code does not hold a raid log"
	end
	log.bosses = cleanList(log.bosses)
	log.reps = cleanList(log.reps)
	log.loot = cleanList(log.loot)
	log.att = cleanList(log.att, true)
	-- buff checks: {t, kind, missing = {[name] = "Flask, Food"}}
	local prep = {}
	for _, c in ipairs(cleanList(log.prep)) do
		if type(c.kind) == "string" then
			local missing = {}
			for n, m in pairs(type(c.missing) == "table" and c.missing or {}) do if type(n) == "string" and type(m) == "string" then missing[n] = m end end
			prep[#prep + 1] = {t = tonumber(c.t), kind = c.kind, missing = missing}
		end
	end
	log.prep = #prep > 0 and prep or nil
	if type(log.team) ~= "string" or X.Trim(log.team) == "" then log.team = nil end
	if type(log.zone) ~= "string" then log.zone = nil end
	if type(log.by) ~= "string" then log.by = nil end
	if type(log.wcl) ~= "string" or log.wcl == "" then log.wcl = nil end
	log.kills = tonumber(log.kills) or 0
	log.combatLog = nil
	-- a log still running when it was shared ends at its last event here: it never runs on this computer
	if not log.stopped then log.stopped = lastActivity(log) log.wasRunning = true end
	log.imported = X.Now()
	-- the same log again: kept once (a newer copy of a log that was still running, or of a Warcraft Logs report that grew,
	-- replaces the older one; its team stays)
	for id, mine in pairs(XNRTDB.logs) do
		if sameLog(mine, log) then
			if mine.imported and (mine.wasRunning or mine.wcl) and log.stopped > (mine.stopped or 0) then
				log.id = id
				log.team = log.team or mine.team
				XNRTDB.logs[id] = log
				X.Fire("XNRT_LOG")
				return log, "updated: this code has more of that raid than the copy you had"
			end
			return mine, "you have this raid log already"
		end
	end
	local id = type(log.id) == "string" and log.id ~= "" and log.id or date("%Y%m%d-%H%M%S", log.started)
	while XNRTDB.logs[id] do id = id .. "i" end
	log.id = id
	XNRTDB.logs[id] = log
	X.Fire("XNRT_LOG")
	-- History would count a night twice when the game's log of it is here too: say so, the player picks
	for _, mine in pairs(XNRTDB.logs) do
		if mine ~= log and sameNight(mine, log) then
			return log, "raid log added: " .. X.LogTitle(log) .. ". You also have " ..
				(log.wcl and "a log of this raid from the game" or "this raid from Warcraft Logs") .. " (" .. X.LogTitle(mine) ..
				"): History counts both - delete one of them in the Raid tab if they are the same raid"
		end
	end
	return log
end

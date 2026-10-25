-- Mouseover marking, pull and break timers, export / import text.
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
	if not IsInGroup() or (IsInRaid() and not X.HasRaidPower()) then return end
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

-- [[ timers ]]
function X.Pull(seconds)
	seconds = tonumber(seconds) or 10
	if not X.HasRaidPower() and IsInRaid() then X.Print("you need to be raid leader or assistant for a pull timer") return end
	C_PartyInfo.DoCountdown(seconds)
end
X.breakEnds = nil
function X.Break(minutes)
	minutes = tonumber(minutes) or 5
	local team = X.Team()
	if not X.HasRaidPower() and not (team and X.IsLead(team)) then X.Print("only the raid leader, assistants or officers start a break") return end
	X.breakEnds = minutes > 0 and (GetTime() + minutes * 60) or nil
	X.Send({k = "BR", s = minutes * 60}, nil, 1)
	X.Fire("XNRT_BREAK")
end
X.commHandlers.BR = function(msg, sender)
	if not X.InMyGroup(sender) or type(msg.s) ~= "number" then return end
	if not (UnitIsGroupLeader(X.Short(sender)) or UnitIsGroupAssistant(X.Short(sender)) or X.Role(X.Team(), sender) ~= "raider") then return end
	X.breakEnds = msg.s > 0 and (GetTime() + math.min(msg.s, 3600)) or nil
	X.Fire("XNRT_BREAK")
	if msg.s > 0 then X.Print(X.Short(sender) .. " started a " .. X.Clock(msg.s) .. " break") end
end

-- [[ export ]] plain text for Discord / spreadsheets
local function pad(s, n)
	s = tostring(s or "")
	if #s >= n then return s:sub(1, n) end
	return s .. string.rep(" ", n - #s)
end
local function strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

function X.ExportLog(log, format)
	local lines = {}
	local function clear() if log.cleared and log.firstPull then return X.Clock(log.lastKill - log.firstPull) end return "-" end
	local kills = 0
	for _, b in ipairs(log.bosses or {}) do if b.killed then kills = kills + 1 end end
	if format == "csv" then
		lines[#lines + 1] = "type,date,raid,player,item,boss,how"
		for _, l in ipairs(log.loot or {}) do
			lines[#lines + 1] = table.concat({"loot", X.Date(l.t), log.raid, X.Short(l.who), '"' .. (l.name or "") .. '"', l.boss or "", l.how or ""}, ",")
		end
		for name, a in pairs(log.att or {}) do
			lines[#lines + 1] = table.concat({"attendance", X.Date(log.started), log.raid, X.Short(name), "", tostring(a.k or 0) .. "/" .. tostring(log.kills or 0) .. " kills", ""}, ",")
		end
		for _, n in ipairs(log.bench or {}) do lines[#lines + 1] = table.concat({"bench", X.Date(log.started), log.raid, X.Short(n), "", "", ""}, ",") end
		return table.concat(lines, "\n")
	end
	lines[#lines + 1] = "**" .. log.raid .. "** - " .. X.Date(log.started)
	lines[#lines + 1] = "Bosses: " .. kills .. (log.total and ("/" .. log.total) or "") .. " | Clear time: " .. clear() ..
		(log.firstPull and (" | First pull: " .. date("%H:%M", log.firstPull)) or "")
	lines[#lines + 1] = "```"
	for _, b in ipairs(log.bosses or {}) do
		lines[#lines + 1] = pad(b.name, 26) .. pad(b.killed and ("killed " .. date("%H:%M", b.killed)) or "not killed", 16) ..
			pad(b.dur and X.Clock(b.dur) or "", 8) .. ((b.wipes or 0) > 0 and (b.wipes .. " wipes") or "")
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Loot:"
	for _, l in ipairs(log.loot or {}) do
		lines[#lines + 1] = pad(X.Short(l.who), 14) .. pad(l.name, 34) .. (l.boss or "")
	end
	lines[#lines + 1] = ""
	local names = X.Keys(log.att or {})
	local short = {}
	for _, n in ipairs(names) do short[#short + 1] = X.Short(n) end
	lines[#lines + 1] = "Attendance (" .. #names .. "): " .. table.concat(short, ", ")
	if log.bench and #log.bench > 0 then
		local b = {}
		for _, n in ipairs(log.bench) do b[#b + 1] = X.Short(n) end
		lines[#lines + 1] = "Bench: " .. table.concat(b, ", ")
	end
	lines[#lines + 1] = "```"
	return strip(table.concat(lines, "\n"))
end

-- attendance of everyone over the last n raids (by main)
function X.ExportAttendance(team, n, format)
	local lines = {}
	if format == "csv" then lines[1] = "player,raids attended,raids,percent,boss kills present,boss kills" end
	for _, main in ipairs(X.HistoryPlayers(team)) do
		local attended, raids, present, kills = X.Attendance(team, main, n)
		local pct = raids > 0 and math.floor(attended / raids * 100 + 0.5) or 0
		if format == "csv" then
			lines[#lines + 1] = table.concat({X.Short(main), attended, raids, pct, present, kills}, ",")
		else
			lines[#lines + 1] = pad(X.Short(main), 14) .. pad(attended .. "/" .. raids, 8) .. pad(pct .. "%", 6) .. present .. "/" .. kills .. " kills"
		end
	end
	if format ~= "csv" then table.insert(lines, 1, "```") lines[#lines + 1] = "```" end
	return table.concat(lines, "\n")
end
function X.ExportLoot(team, format)
	local lines = {format == "csv" and "date,raid,player,item,boss" or "```"}
	for _, e in ipairs(X.Logs(team)) do
		for _, l in ipairs(e.log.loot or {}) do
			if format == "csv" then
				lines[#lines + 1] = table.concat({X.Date(l.t), e.log.raid, X.Short(l.who), '"' .. (l.name or "") .. '"', l.boss or ""}, ",")
			else
				lines[#lines + 1] = pad(date("%m-%d", l.t), 7) .. pad(X.Short(l.who), 14) .. pad(l.name, 34) .. (l.boss or "")
			end
		end
	end
	if format ~= "csv" then lines[#lines + 1] = "```" end
	return table.concat(lines, "\n")
end
-- [[ raid log codes ]] a whole raid log (with its fight reports) as one line of text, to bring a raid you were not in
-- into your history: "XNRTLOG1:<check>:<base64>". The log only goes in if a leader or officer of your team recorded it.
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
function X.ExportLogCode(team, key)
	local doc = team and team.docs[key]
	if not doc or type(doc.data) ~= "table" then return nil end
	local reps = {}
	for _, b in ipairs(doc.data.bosses or {}) do
		for _, rk in ipairs(b.reps or {}) do if team.docs[rk] then reps[rk] = team.docs[rk] end end
	end
	local body = X.Ser({tm = team.id, key = key, doc = doc, reps = reps})
	return "XNRTLOG1:" .. check(body) .. ":" .. b64encode(body)
end
-- returns the log's data, or nil and what went wrong
function X.ImportLogCode(team, code)
	local sum, data = X.Trim(code or ""):match("^XNRTLOG1:(%d+):(.+)$")
	if not sum then return nil, "that is not an XNRT raid log code" end
	local body = b64decode(data)
	if not body or check(body) ~= tonumber(sum) then return nil, "the code is damaged or cut off - copy all of it" end
	local t = X.Deser(body)
	if type(t) ~= "table" or type(t.key) ~= "string" or t.key:sub(1, 4) ~= "log:" or type(t.doc) ~= "table" or type(t.doc.data) ~= "table" then
		return nil, "the code does not hold a raid log"
	end
	team = X.GetTeam(t.tm) or team
	if not team or team.id ~= t.tm then return nil, "this raid log belongs to a raid team you are not in" end
	if not X.CanEdit(team, t.key, t.doc.by) then return nil, "it was recorded by someone who is not a leader or officer of your team" end
	local old = team.docs[t.key]
	if old and (old.rev or 0) >= (t.doc.rev or 0) then return t.doc.data, "you have this raid log already" end
	team.docs[t.key] = {rev = t.doc.rev or 1, by = t.doc.by, t = t.doc.t, data = t.doc.data}
	X.Fire("XNRT_DOC", team.id, t.key)
	if X.ShareDoc then X.ShareDoc(team, t.key) end
	for rk, rd in pairs(type(t.reps) == "table" and t.reps or {}) do
		if type(rk) == "string" and rk:sub(1, 4) == "rep:" and type(rd) == "table" and not team.docs[rk] and X.CanEdit(team, rk, rd.by) then
			team.docs[rk] = {rev = rd.rev or 1, by = rd.by, t = rd.t, data = rd.data}
			X.Fire("XNRT_DOC", team.id, rk)
		end
	end
	X.Fire("XNRT_LOG")
	return t.doc.data
end

-- import members from a pasted list: "Name, Class, Main, Note" per line (tabs or commas)
function X.ImportMembers(team, text)
	if not team or not X.CanEdit(team, "members") then return 0 end
	local count = 0
	X.EditDoc(team, "members", function(d)
		for line in (text or ""):gmatch("[^\r\n]+") do
			local cells = {}
			for cell in (line .. ","):gmatch("([^,\t]*)[,\t]") do cells[#cells + 1] = X.Trim(cell) end
			local name = cells[1]
			if name and name ~= "" and name:lower() ~= "name" then
				name = X.Full(name)
				d[name] = d[name] or {}
				local class = X.ClassFromWord(cells[2])
				if class then d[name].class = class end
				if cells[3] and cells[3] ~= "" then d[name].main = X.Full(cells[3]) end
				if cells[4] and cells[4] ~= "" then d[name].note = cells[4] end
				count = count + 1
			end
		end
	end)
	return count
end

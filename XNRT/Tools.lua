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

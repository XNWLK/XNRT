-- Raid tab: one raid log at a time - the running one, or any past one picked from the list. Its team, start / stop and
-- duration, a timeline of the night, the bosses with every attempt's fight report, the loot with who has it now and
-- what they answered for it, and who was there for how long.
-- History tab: every raid log, or only one team's: the raids, and every player with attendance, the items they ended
-- up with, their preparation and damage / healing trend.
-- Logs are kept on this computer only; nothing here asks anyone else.
local ADDON, X = ...
local K, UI = X.K, X.UI

local function cols(width, list)
	local out = {}
	for i, c in ipairs(list) do out[i] = {c[1], math.floor(width * c[2]), c[3]} end
	return out
end
local function grey(s) return "|cff999999" .. s .. "|r" end
local function white(s) return "|cffffffff" .. s .. "|r" end

-- the answer a player gave for an item: BiS / Upgrade / Offspec / Other / Pass (+ their note), in the Loot tab's colours
local function answerText(a)
	if type(a) ~= "table" then return "" end
	local text = X.ChoiceText(a.c)
	if text ~= "" and type(a.x) == "string" and a.x ~= "" then text = text:gsub("|r$", "") .. ": " .. a.x .. "|r" end
	return text
end
local function ownerAnswer(e)
	local owner = X.LootOwner(e)
	return owner and type(e.answers) == "table" and answerText(e.answers[owner]) or ""
end
local function classIn(log, name)
	return (log and log.att and log.att[name] and log.att[name].c) or X.ClassOf(name)
end
local function killsOf(log)
	local n = 0
	for _, b in ipairs(log.bosses or {}) do if b.killed then n = n + 1 end end
	return n
end
local function lootCount(log)
	local n = 0
	for _, e in ipairs(log.loot or {}) do if not e.test then n = n + 1 end end
	return n
end
local function isRunning(log) return log ~= nil and X.ActiveLog() == log end
-- "Sat 12.12. 20:00, Hyjal Summit, Xn raid, 3:10:00" for pickers
local function logLine(log)
	return (isRunning(log) and "|cff33ff33running|r " or "") .. date("%a %d.%m. %H:%M", log.started or 0) .. "  " .. (log.zone or "no raid") ..
		"  " .. (log.team and ("|cffffd100" .. log.team .. "|r") or grey("no team")) .. "  " .. grey(X.Clock(X.LogDuration(log)))
end

-- [[ a small yes / no dialog ]]
local confirm
-- above the loot popup (DIALOG) too; noText = the other button (default "Cancel"), onNo = what it does (default nothing)
local function Confirm(text, okText, onOK, noText, onNo)
	if not confirm then
		confirm = K.Panel(UIParent, 380, 110, K.colors.bg)
		confirm:SetFrameStrata("FULLSCREEN_DIALOG")
		confirm:SetPoint("CENTER", 0, 120)
		confirm:EnableMouse(true)
		confirm.text = K.Label(confirm, "", "GameFontHighlight", "CENTER")
		confirm.text:SetPoint("TOP", 0, -16)
		confirm.text:SetWidth(350)
		confirm.ok = K.Button(confirm, "OK", 130, 22)
		confirm.ok:SetPoint("BOTTOMRIGHT", -110, 12)
		confirm.no = K.Button(confirm, "Cancel", 90, 22)
		confirm.no:SetPoint("BOTTOMRIGHT", -12, 12)
		tinsert(UISpecialFrames, "XNRTConfirm")
		_G.XNRTConfirm = confirm
	end
	confirm:SetHeight(110)
	confirm.text:SetText(text)
	confirm.ok:SetText(okText)
	confirm.no:SetText(noText or "Cancel")
	confirm.ok:SetScript("OnClick", function() confirm:Hide() onOK() end)
	confirm.no:SetScript("OnClick", function() confirm:Hide() if onNo then onNo() end end)
	confirm:Show()
	return confirm
end
UI.Confirm = Confirm

-- a log that was never stopped, hours after its raid (Log.lua)
X.On("XNRT_LOG_FORGOTTEN", function(log, last, att)
	local sameDay = date("%d.%m.", last) == date("%d.%m.", log.started or 0)
	local at = date(sameDay and "%H:%M" or "%a %H:%M", last)
	local about = {}
	if log.zone then about[#about + 1] = log.zone end
	if log.team then about[#about + 1] = log.team end
	local f = Confirm("Your log from " .. date("%a %d.%m.", log.started or 0) .. " is still running" ..
		(#about > 0 and (" (" .. table.concat(about, ", ") .. ")") or "") .. ".\nThe raid did something last at " .. at ..
		". Stopping it there takes out what was logged after that.", "Stop it at " .. at, function()
		X.StopLogAt(log, last, att)
		UI.Refresh(true)
	end, "Keep running", function() X.KeepLog(log) end)
	f:SetHeight(130)
end)

-- [[ export text for Discord ]] longer than one message: part by part
local function showParts(title, text)
	local parts = X.TextParts(text)
	local function show(i)
		if #parts == 1 then K.ShowText(title, text)
		elseif i == #parts then K.ShowText(title .. ", part " .. i .. " of " .. #parts, parts[i])
		else
			K.Ask(title .. ", part " .. i .. " of " .. #parts .. "  |cff999999(Ctrl+C to copy; one Discord message each)|r", parts[i], true,
				function() show(i + 1) end, "Next part")
		end
	end
	show(1)
end

-- [[ import a log code ]] (Raid tab and History tab)
local function importCode()
	K.Ask("Paste a raid log code (Raid tab > Export > As a code for another XNRT)", "", true, function(code)
		local log, note = X.ImportLogCode(code)
		if log and not note then
			X.Print("raid log added: " .. X.LogTitle(log) .. (log.wcl and " (from Warcraft Logs)" or log.by and (" (logged by " .. X.Short(log.by) .. ")") or ""))
		elseif log then
			X.Print(note)
		else
			X.Print("not added: " .. tostring(note))
		end
		if log then UI.ShowLog(log.id) else UI.Refresh(true) end
	end, "Import")
end

-- [[ fight report ]] players sorted by one number
local METRIC_NAMES = {d = "Damage", h = "Healing", i = "Interrupts", di = "Dispels", av = "Avoidable dmg", dt = "Damage taken", x = "Deaths"}
local METRIC_ORDER = {"d", "h", "i", "di", "av", "dt", "x"}
local PER_SECOND = {d = true, h = true, dt = true, av = true}
local function buildReport(view, w, h)
	local r = K.Panel(view, w, h, K.colors.bg)
	r:SetPoint("TOPLEFT")
	r:SetFrameLevel(view:GetFrameLevel() + 20)
	r:EnableMouse(true)
	r.title = K.Label(r, "", "GameFontNormal")
	r.title:SetPoint("TOPLEFT", 8, -8)
	r.title:SetWidth(w - 100)
	r.back = K.Button(r, "Back", 70, 20, function() r:Hide() end)
	r.back:SetPoint("TOPRIGHT", -6, -6)
	r.tabs = {}
	for _, m in ipairs(METRIC_ORDER) do
		local b = K.Flat(r, 104, 20)
		b:SetLabel(METRIC_NAMES[m])
		b:SetScript("OnClick", function() r.metric = m r:Draw() end)
		r.tabs[m] = b
	end
	local lw = w - 16
	r.list = K.List(r, lw, h - 96, 18, function(row, item)
		row:SetCols(item[1], item[2], item[3], item[4], item[5])
	end, cols(lw, {{"#", 0.06, "RIGHT"}, {"Player", 0.40}, {"Amount", 0.20, "RIGHT"}, {"Per second", 0.18, "RIGHT"}, {"Share", 0.14, "RIGHT"}}))
	r.list:SetPoint("TOPLEFT", 8, -88)
	r.metric = "d"
	function r:Draw()
		local rep = self.rep
		if not rep then return end
		-- avoidable damage: only when the game counted any (its list is empty in many raids)
		local avoidable = false
		for _, p in pairs(rep.players or {}) do avoidable = avoidable or (p.av or 0) > 0 end
		if self.metric == "av" and not avoidable then self.metric = "d" end
		local x = 8
		for _, m in ipairs(METRIC_ORDER) do
			local b = self.tabs[m]
			b:SetShown(m ~= "av" or avoidable)
			b:SetSelected(m == self.metric)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", x, -46)
			if m ~= "av" or avoidable then x = x + 108 end
		end
		local rows = {}
		for name, p in pairs(rep.players or {}) do
			local v = p[self.metric]
			if self.metric == "x" then v = X.DeathsIn(self.log, rep, name) end
			if v and v > 0 then rows[#rows + 1] = {name = name, c = p.c, v = v, died = p.dt2} end
		end
		table.sort(rows, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.name < b.name end)
		local total = 0
		for _, row in ipairs(rows) do total = total + row.v end
		local items = {}
		for i, row in ipairs(rows) do
			local per = (rep.dur and rep.dur > 0 and PER_SECOND[self.metric]) and X.Num(row.v / rep.dur) or ""
			local extra = (self.metric == "x" and row.died) and (" " .. grey("at " .. X.Clock(row.died))) or ""
			items[#items + 1] = {tostring(i) .. ".", X.IconName(row.name, row.c) .. extra, X.Num(row.v), per,
				total > 0 and (math.floor(row.v / total * 100 + 0.5) .. "%") or ""}
		end
		self.list:SetItems(items, "Nothing for this in the fight.")
	end
	r:Hide()
	return r
end
local function openReport(view, rep)
	if type(rep) ~= "table" then return end
	view.report = view.report or buildReport(view, view.w, view.h)
	view.report.rep = rep
	view.report.log = view.log
	local p = rep.first and rep.players and rep.players[rep.first.name]
	local dead = {}
	for _, name in ipairs(X.Keys(rep.players)) do
		local times = X.DeathsIn(view.log, rep, name)
		if times > 0 then dead[#dead + 1] = X.IconName(name, rep.players[name].c) .. (times > 1 and (" x" .. times) or "") end
	end
	local deaths = #dead > 0 and ("|cffff7777Died:|r " .. table.concat(dead, ", ", 1, math.min(#dead, 5)) ..
		(#dead > 5 and grey(" and " .. (#dead - 5) .. " more") or ""))
	view.report.title:SetText((rep.boss or "?") .. "  " .. (rep.kill == false and "|cffff7777wipe|r" or "|cff33ff33kill|r") .. "  " ..
		grey(X.Clock(rep.dur) .. "  " .. X.Date(rep.t)) ..
		(rep.first and ("\n|cffff7777Died first:|r " .. X.IconName(rep.first.name, p and p.c) .. " " .. grey("after " .. X.Clock(rep.first.t))) or deaths and ("\n" .. deaths)
			or ("\n" .. grey("Nobody died. From " .. ((view.log and view.log.wcl) and "Warcraft Logs." or "the game's damage meter.")))))
	view.report:Show()
	view.report:Draw()
end
-- every attempt at a boss: pick one that has a fight report
local function attemptsMenu(view, anchor, log, boss)
	local items = {{text = boss.name .. ": every attempt", isTitle = true}}
	local wipe = 0
	for _, a in ipairs(X.Attempts(log, boss)) do
		local rep = a.rep
		if not a.k then wipe = wipe + 1 end
		local what = a.k and "Kill" or ("Wipe " .. wipe)
		if rep then
			items[#items + 1] = {text = (a.k and "|cff33ff33" or "|cffff7777") .. what .. "|r  " .. X.Clock(rep.dur) .. "  " ..
				grey(date("%H:%M", rep.t or 0) .. (rep.first and ("  died first: " .. X.Short(rep.first.name)) or "")),
				func = function() openReport(view, rep) end}
		else
			items[#items + 1] = {text = what .. "  " .. date("%H:%M", a.e or 0) .. "  no fight report", disabled = true}
		end
	end
	if #items == 1 then items[#items + 1] = {text = "no fight reports (the damage meter had none)", disabled = true} end
	K.Menu(anchor, items)
end

-- [[ the night as a timeline ]] from Start log to Stop log (or now): green = kill, red = wipe
local function buildTimeline(parent, w)
	local tl = CreateFrame("Frame", nil, parent)
	tl:SetSize(w, 26)
	tl.bar = tl:CreateTexture(nil, "BACKGROUND")
	tl.bar:SetPoint("TOPLEFT", 0, -2)
	tl.bar:SetSize(w, 8)
	tl.bar:SetColorTexture(0.25, 0.22, 0.35, 0.9)
	tl.fill = tl:CreateTexture(nil, "BORDER")
	tl.fill:SetPoint("TOPLEFT", 0, -2)
	tl.fill:SetSize(1, 8)
	tl.fill:SetColorTexture(0.56, 0.42, 1, 0.55)
	tl.marks = {}
	tl.left = K.Label(tl, "", "GameFontDisableSmall")
	tl.left:SetPoint("TOPLEFT", 0, -12)
	tl.right = K.Label(tl, "", "GameFontDisableSmall", "RIGHT")
	tl.right:SetPoint("TOPRIGHT", 0, -12)
	tl:EnableMouse(true)
	tl:SetScript("OnEnter", function(self)
		if not self.lines or #self.lines == 0 then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine("The raid night")
		for _, l in ipairs(self.lines) do GameTooltip:AddLine(l, 1, 1, 1) end
		GameTooltip:Show()
	end)
	tl:SetScript("OnLeave", function() GameTooltip:Hide() end)
	function tl:Draw(log)
		for _, m in ipairs(self.marks) do m:Hide() end
		self.lines = {}
		local start = log.started or X.Now()
		local stop = log.stopped or X.Now()
		local span = math.max(60, stop - start)
		local events = {}
		for _, b in ipairs(log.bosses or {}) do
			if type(b.tries) == "table" and #b.tries > 0 then
				for _, tr in ipairs(b.tries) do events[#events + 1] = {t = tr.e or tr.s or start, kill = tr.k, name = b.name} end
			elseif b.killed then
				events[#events + 1] = {t = b.killed, kill = true, name = b.name}
			end
		end
		table.sort(events, function(a, b) return a.t < b.t end)
		for i, e in ipairs(events) do
			local m = self.marks[i]
			if not m then
				m = self:CreateTexture(nil, "ARTWORK")
				self.marks[i] = m
			end
			local x = math.max(0, math.min(w - 3, (e.t - start) / span * w))
			m:ClearAllPoints()
			m:SetPoint("TOPLEFT", x - 1, 0)
			m:SetSize(3, 12)
			if e.kill then m:SetColorTexture(0.2, 1, 0.2, 1) else m:SetColorTexture(1, 0.3, 0.3, 1) end
			m:Show()
			self.lines[#self.lines + 1] = date("%H:%M", e.t) .. "  " .. e.name .. (e.kill and "  |cff33ff33kill|r" or "  |cffff7777wipe|r")
		end
		self.fill:SetWidth(math.max(1, math.min(w, (stop - start) / span * w)))
		self.left:SetText("started " .. date("%H:%M", start))
		self.right:SetText(log.stopped and ("stopped " .. date("%H:%M", log.stopped)) or "running")
	end
	return tl
end

-- [[ the log view ]] one log: info, timeline, bosses, loot, attendance; buttons for its team, export and delete
local ATT_PER_ROW = 4
local function teamMenu(anchor, log)
	local items = {{text = "Team of this log", isTitle = true}}
	for _, n in ipairs(X.TeamNames()) do
		items[#items + 1] = {text = n, checked = log.team == n, func = function() X.AssignLog(n, log) end}
	end
	items[#items + 1] = {text = "A new team name...", func = function()
		K.Ask("Team name for this log (for example \"Xn raid\", \"PUG\")", "", false, function(v)
			if X.Trim(v) ~= "" then X.AssignLog(X.Trim(v), log) end
		end, "Assign")
	end}
	if log.team then items[#items + 1] = {text = "|cffff7777No team|r (take it off)", func = function() X.AssignLog(nil, log) end} end
	K.Menu(anchor, items)
end

function UI.LogView(parent, w, h)
	local v = CreateFrame("Frame", nil, parent)
	v:SetSize(w, h)
	v.w, v.h = w, h
	-- line 1: team, export, delete
	v.teamBtn = K.Flat(v, 260, 20)
	v.teamBtn:SetPoint("TOPLEFT", 0, 0)
	v.teamBtn:SetScript("OnClick", function(self) if v.log then teamMenu(self, v.log) end end)
	K.Tooltip(v.teamBtn, "Team of this log", "Click: put a team name on this log, change it or take it off. History shows each team's raids.")
	v.export = K.Button(v, "Export", 80, 20, function(self)
		local log = v.log
		if not log then return end
		K.Menu(self, {
			{text = "For Discord", func = function() showParts("Raid log", X.ExportLog(log)) end},
			{text = "As CSV (spreadsheet)", func = function() K.ShowText("Raid log (CSV)", X.ExportLog(log, "csv")) end},
			{text = "As a code for another XNRT", func = function()
				local code = X.ExportLogCode(log)
				if code then K.ShowText("Raid log code - they paste it in History > Import a log code", code) end
			end},
		})
	end)
	v.delete = K.Button(v, "Delete log", 90, 20, function()
		local log = v.log
		if not log then return end
		Confirm("Delete this raid log?\n" .. X.LogTitle(log) .. (log.team and (", " .. log.team) or "") ..
			(isRunning(log) and "\n|cffff7777It is still running.|r" or "") .. "\nThis cannot be undone.", "Yes, delete it", function()
			X.DeleteLog(log.id)
			if v.onDelete then v.onDelete(log) end
		end)
	end)
	v.delete:SetPoint("TOPRIGHT", 0, 0)
	v.export:SetPoint("RIGHT", v.delete, "LEFT", -4, 0)
	-- line 2: times and numbers
	v.sub = K.Label(v, "", "GameFontHighlightSmall")
	v.sub:SetPoint("TOPLEFT", 0, -26)
	v.sub:SetWidth(w)
	v.timeline = buildTimeline(v, w)
	v.timeline:SetPoint("TOPLEFT", 0, -44)
	-- bosses and loot side by side
	local bw = math.floor(w * 0.43)
	local lw = w - bw - 10
	local listTop, listH = -106, 166
	v.bossTitle = K.Label(v, "Bosses", "GameFontNormalSmall")
	v.bossTitle:SetPoint("TOPLEFT", 0, -76)
	v.bosses = K.List(v, bw, listH, 18, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4, item.c5, item.c6)
		local b = item.boss
		row:SetScript("OnClick", function(self)
			local tries = X.Attempts(v.log, b)
			if #tries == 1 and tries[1].rep then openReport(v, tries[1].rep) else attemptsMenu(v, self, v.log, b) end
		end)
		K.Tooltip(row, b.name, (b.pulls or 0) .. " pulls, " .. (b.wipes or 0) .. " wipes" ..
			(b.killed and (", killed at " .. date("%H:%M", b.killed) .. (b.dur and (" in " .. X.Clock(b.dur)) or "")) or "") ..
			"\n" .. ((b.reps and #b.reps > 0) and ("Click: the fight report" .. (#b.reps > 1 and "s of every attempt" or "")) or "No fight report"))
	end, cols(bw - 8, {{"Boss", 0.34}, {"Pulls", 0.10, "RIGHT"}, {"Wipes", 0.11, "RIGHT"}, {"Killed", 0.14, "RIGHT"}, {"Time", 0.13, "RIGHT"}, {"Reports", 0.18, "RIGHT"}}))
	v.bosses:SetPoint("TOPLEFT", 0, listTop)
	v.lootTitle = K.Label(v, "Loot", "GameFontNormalSmall")
	v.lootTitle:SetPoint("TOPLEFT", bw + 10, -76)
	v.loot = K.List(v, lw, listH, 18, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4, item.c5)
		local e = item.entry
		-- click: every answer given for the item
		row:SetScript("OnClick", function(self)
			local items = {{text = X.ItemText(e) .. ": the answers", isTitle = true}}
			local names = X.Keys(type(e.answers) == "table" and e.answers or {})
			for _, n in ipairs(names) do
				items[#items + 1] = {text = X.IconName(n, classIn(v.log, n)) .. "  " .. answerText(e.answers[n]), checked = n == X.LootOwner(e), disabled = true}
			end
			if #names == 0 then items[#items + 1] = {text = "nobody answered (not given out with XNRT)", disabled = true} end
			K.Menu(self, items)
		end)
		row:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if e.link and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(e.link)
			elseif e.item and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink("item:" .. e.item)
			else GameTooltip:AddLine(X.ItemText(e)) end
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Looted by " .. X.Short(e.who or e.looter) .. (e.nobody and (", now: " .. X.NOBODY_TEXT) or e.winner and (", given to " .. X.Short(e.winner)) or "") .. (e.manual and " (added by hand)" or ""), 1, 1, 1)
			local names = X.Keys(type(e.answers) == "table" and e.answers or {})
			if #names > 0 then
				GameTooltip:AddLine("Answers:")
				for _, n in ipairs(names) do GameTooltip:AddLine(X.Short(n) .. ": " .. answerText(e.answers[n]), 1, 1, 1) end
			end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, cols(lw - 8, {{"Time", 0.09}, {"Item", 0.32}, {"Boss", 0.22}, {"Has it", 0.21}, {"Answer", 0.16}}))
	v.loot:SetPoint("TOPLEFT", bw + 10, listTop)
	-- attendance: four players a row
	local attTop = listTop - listH - 10
	v.attTitle = K.Label(v, "Attendance", "GameFontNormalSmall")
	v.attTitle:SetPoint("TOPLEFT", 0, attTop)
	local attCols = {}
	for i = 1, ATT_PER_ROW do
		attCols[#attCols + 1] = {"", 0.6 / ATT_PER_ROW}
		attCols[#attCols + 1] = {"", 0.4 / ATT_PER_ROW, "RIGHT"}
	end
	v.att = K.List(v, w, h + attTop - 32, 18, function(row, item) row:SetCols(item[1], item[2], item[3], item[4], item[5], item[6], item[7], item[8]) end, cols(w - 8, attCols))
	v.att:SetPoint("TOPLEFT", 0, attTop - 30)

	function v:Show_(log)
		self.log = log
		if self.report then self.report:Hide() end
		if not log then return false end
		self.teamBtn:SetLabel("Team: " .. (log.team and ("|cffffd100" .. log.team .. "|r") or grey("none")) .. grey("   (click to change)"))
		local state = isRunning(log) and "|cff33ff33running|r" or (log.stopped and grey("stopped") or "|cffff7777not running|r")
		self.sub:SetText(state .. "   Started " .. white(date("%a %d.%m. %H:%M", log.started or 0)) ..
			"   Stopped " .. white(log.stopped and date("%H:%M", log.stopped) or "-") ..
			"   Duration " .. white(X.Clock(X.LogDuration(log))) ..
			"   Bosses killed " .. white(killsOf(log)) .. "   Players " .. white(#X.Keys(log.att or {})) ..
			((log.by and log.by ~= X.Me() and not log.wcl) and ("   " .. grey("logged by " .. X.Short(log.by))) or "") ..
			(log.wcl and ("   " .. grey("from Warcraft Logs")) or log.imported and ("   " .. grey("imported")) or ""))
		self.timeline:Draw(log)
		-- bosses
		local bossItems = {}
		for _, b in ipairs(log.bosses or {}) do
			local n = #(b.reps or {})
			bossItems[#bossItems + 1] = {boss = b, c1 = b.name, c2 = tostring(b.pulls or 0),
				c3 = (b.wipes or 0) > 0 and ("|cffff7777" .. b.wipes .. "|r") or "0",
				c4 = b.killed and ("|cff33ff33" .. date("%H:%M", b.killed) .. "|r") or "|cffff7777-|r",
				c5 = b.dur and X.Clock(b.dur) or "",
				c6 = n > 0 and ("|cff8f6cff" .. (n > 1 and (n .. " reports") or "report") .. "|r") or grey("none")}
		end
		self.bossTitle:SetText("Bosses  " .. grey("(click one: its fight reports)"))
		self.bosses:SetItems(bossItems, "No boss pulled yet.")
		-- loot
		local lootItems = {}
		for _, e in ipairs(log.loot or {}) do
			local owner = X.LootOwner(e)
			local item = X.ItemIcon(e.item, 14) .. " " .. X.ItemText(e) .. (e.test and (" " .. grey("(test)")) or "")
			local answer = ownerAnswer(e)
			if answer == "" and e.out and not e.winner and not e.nobody then answer = grey("given out") end
			lootItems[#lootItems + 1] = {entry = e, c1 = date("%H:%M", e.t or 0), c2 = item, c3 = grey(e.boss or ""),
				c4 = owner and X.IconName(owner, classIn(log, owner)) or e.nobody and grey(X.NOBODY_TEXT) or "?", c5 = answer}
		end
		self.lootTitle:SetText("Loot  " .. grey("(" .. lootCount(log) .. " items; who has it now and what they answered)"))
		self.loot:SetItems(lootItems, "No loot yet (" .. string.lower(X.QUALITY_NAMES[X.S().lootQuality or 4] or "epic") .. " and better is logged).")
		-- attendance
		local names = X.Keys(log.att or {})
		table.sort(names, function(a, b)
			local ma, mb = log.att[a].m or 0, log.att[b].m or 0
			if ma ~= mb then return ma > mb end
			return a < b
		end)
		local attItems, line = {}, {}
		for _, n in ipairs(names) do
			local a = log.att[n]
			line[#line + 1] = X.IconName(n, a.c)
			line[#line + 1] = white((a.m or 0) .. " min") .. " " .. grey((a.k or 0) .. "/" .. (log.kills or 0))
			if #line == ATT_PER_ROW * 2 then attItems[#attItems + 1] = line line = {} end
		end
		if #line > 0 then attItems[#attItems + 1] = line end
		self.attTitle:SetText("Attendance: " .. #names .. " players  " .. grey("(minutes present, boss kills they were there for)"))
		self.att:SetItems(attItems, "Nobody yet.")
		return true
	end
	return v
end

-- [[ Raid tab ]]
local R
local picked -- id of the log the Raid tab shows (nil = the running one, else the newest)
local function pickedLog()
	local log = X.GetLog(picked)
	if log then return log end
	picked = nil
	return X.ActiveLog() or X.Logs()[1]
end
-- shows a log in the Raid tab
function UI.ShowLog(id)
	picked = id
	if UI.current == "raid" then UI.Refresh(true) else UI.Select("raid") end
end
local function buildRaid(panel)
	R = panel
	R.pick = K.Flat(R, 470, 22)
	R.pick:SetPoint("TOPLEFT", 0, 0)
	R.pick:SetScript("OnClick", function(self)
		local items = {{text = "Pick a raid log (newest first)", isTitle = true}}
		local cur = pickedLog()
		for _, log in ipairs(X.Logs()) do
			items[#items + 1] = {text = logLine(log), checked = log == cur, func = function() picked = log.id UI.Refresh(true) end}
		end
		items[#items + 1] = {text = "Import a log code...", func = importCode}
		K.Menu(self, items)
	end)
	K.Tooltip(R.pick, "Raid logs", "Click: pick the running log or any past one, or import a log someone shared.")
	R.stopBtn = K.Button(R, "Stop log", 80, 22, function() X.StopLog() UI.Refresh(true) end)
	R.stopBtn:SetPoint("TOPRIGHT", 0, 0)
	R.startBtn = K.Button(R, "Start log", 80, 22, function()
		X.StartLog(UI.PickedTeam and UI.PickedTeam())
		picked = nil
		UI.Refresh(true)
	end)
	R.startBtn:SetPoint("RIGHT", R.stopBtn, "LEFT", -4, 0)
	K.Tooltip(R.startBtn, "Start log", "Starts a new raid log on this computer, for the team picked in the Team tab (if one is). Also turns the game's combat log on (for Warcraft Logs).")
	R.goOnBtn = K.Button(R, "Continue this log", 140, 22, function()
		X.ContinueLog()
		picked = nil
		UI.Refresh(true)
	end)
	R.goOnBtn:SetPoint("RIGHT", R.startBtn, "LEFT", -4, 0)
	K.Tooltip(R.goOnBtn, "Continue this log", "Stopped by mistake? The log goes on as if it had never stopped: same team, combat log on again. For your newest log, up to 12 hours after it was stopped.")
	R.view = UI.LogView(R, UI.W, UI.H - 30)
	R.view:SetPoint("TOPLEFT", 0, -30)
	R.view.onDelete = function() picked = nil end
	R.none = K.Label(R, "", "GameFontHighlight", "CENTER")
	R.none:SetPoint("TOP", 0, -140)
	R.none:SetWidth(640)
	R.importBtn = K.Button(R, "Import a log code...", 160, 22, importCode)
	R.importBtn:SetPoint("TOP", 0, -230)
end
local function refreshRaid()
	local log = pickedLog()
	local shown = R.view:Show_(log)
	R.view:SetShown(shown)
	R.pick:SetShown(shown)
	R.none:SetShown(not shown)
	R.importBtn:SetShown(not shown)
	R.startBtn:SetEnabled(X.ActiveLog() == nil)
	R.stopBtn:SetEnabled(X.ActiveLog() ~= nil)
	R.goOnBtn:SetShown(log ~= nil and X.ContinuableLog() == log)
	if log then
		local n = #X.Logs()
		R.pick:SetLabel("Log: " .. logLine(log) .. "  " .. grey("(" .. n .. (n == 1 and " log" or " logs") .. " - click to pick)"))
	end
	R.none:SetText("No raid log yet.\n\nPress |cffffd100Start log|r (here or in the Team tab) when the raid forms, and |cffffd100Stop log|r at the end. " ..
		"The log keeps the bosses, the loot and who was there; nobody else needs to log.\n\nSomeone shared a log with you? Import its code:")
end
UI.AddTab("raid", "Raid", buildRaid, refreshRaid)

-- [[ History tab ]]
local Hs
local mode = "raids"
local teamFilter -- nil = all
local pickedPlayer
local TREND_BARS = 14

local function buildTrend(parent, w)
	local tr = CreateFrame("Frame", nil, parent)
	tr:SetSize(w, 100)
	tr.title = K.Label(tr, "", "GameFontNormalSmall")
	tr.title:SetPoint("TOPLEFT", 0, 0)
	tr.title:SetWidth(w)
	tr.bg = tr:CreateTexture(nil, "BACKGROUND")
	tr.bg:SetPoint("TOPLEFT", 0, -18)
	tr.bg:SetSize(w, 60)
	tr.bg:SetColorTexture(0, 0, 0, 0.35)
	tr.bars = {}
	local bw = math.floor((w - 8) / TREND_BARS)
	for i = 1, TREND_BARS do
		local b = CreateFrame("Frame", nil, tr)
		b:SetSize(bw - 4, 56)
		b:SetPoint("BOTTOMLEFT", tr.bg, "BOTTOMLEFT", 4 + (i - 1) * bw, 2)
		b.fill = b:CreateTexture(nil, "ARTWORK")
		b.fill:SetPoint("BOTTOMLEFT")
		b.fill:SetSize(bw - 4, 1)
		b.fill:SetColorTexture(0.56, 0.42, 1, 0.85)
		b:EnableMouse(true)
		b:SetScript("OnEnter", function(self)
			if not self.info then return end
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(self.info[1])
			GameTooltip:AddLine(self.info[2], 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		tr.bars[i] = b
	end
	tr.improved = K.Label(tr, "", "GameFontHighlightSmall")
	tr.improved:SetPoint("TOPLEFT", 0, -84)
	tr.improved:SetWidth(w)
	function tr:Draw(name, team)
		local trend = X.PlayerTrend(name, team)
		-- healing for healers (their role, else more healing than damage)
		local d, hl = 0, 0
		for _, e in ipairs(trend) do d = d + e.dps hl = hl + e.hps end
		local healer = X.RoleOf(name) == "healer" or (X.RoleOf(name) ~= "tank" and hl > d)
		local function val(e) return healer and e.hps or e.dps end
		local from = math.max(1, #trend - TREND_BARS + 1)
		local most = 1
		for i = from, #trend do most = math.max(most, val(trend[i])) end
		for i, b in ipairs(self.bars) do
			local e = trend[from + i - 1]
			if e then
				b.fill:SetHeight(math.max(1, val(e) / most * 54))
				b.info = {(e.boss or "?") .. "  " .. date("%d.%m.", e.t), X.Num(val(e)) .. (healer and " healing" or " damage") .. " per second"}
				b:Show()
			else
				b:Hide()
				b.info = nil
			end
		end
		local first, last = trend[from], trend[#trend]
		local change = (first and last and #trend > 1) and ((val(last) - val(first)) / math.max(1, val(first))) or nil
		self.title:SetText((healer and "Healing" or "Damage") .. " per second, " .. (#trend == 0 and "no kills with a fight report yet" or ("last " .. math.min(#trend, TREND_BARS) .. " kills")) ..
			(change and ("  |cff" .. (change >= 0 and "33ff33+" or "ff7777") .. math.floor(change * 100 + 0.5) .. "%|r") or ""))
		local best = {}
		for i, m in ipairs(X.MostImproved(team)) do
			if i > 4 or m.change <= 0 then break end
			best[#best + 1] = X.Short(m.name) .. " |cff33ff33+" .. math.floor(m.change * 100 + 0.5) .. "%|r"
		end
		self.improved:SetText(#best > 0 and ("Most improved (last 3 kills against the 3 before): " .. table.concat(best, ", "))
			or grey("Most improved: needs 6 kills with fight reports per player."))
		return #trend > 0
	end
	return tr
end

local function teamFilterMenu(anchor)
	local items = {{text = "Show the raids of", isTitle = true}, {text = "All teams", checked = teamFilter == nil, func = function() teamFilter = nil pickedPlayer = nil UI.Refresh(true) end}}
	for _, n in ipairs(X.TeamNames()) do
		items[#items + 1] = {text = n, checked = teamFilter == n, func = function() teamFilter = n pickedPlayer = nil UI.Refresh(true) end}
	end
	K.Menu(anchor, items)
end

local function buildHistory(panel)
	Hs = panel
	Hs.teamBtn = K.Flat(Hs, 240, 22)
	Hs.teamBtn:SetPoint("TOPLEFT", 0, 0)
	Hs.teamBtn:SetScript("OnClick", teamFilterMenu)
	K.Tooltip(Hs.teamBtn, "Team", "Click: every raid, or only the raids of one team.")
	Hs.raidsTab = K.Flat(Hs, 110, 22)
	Hs.raidsTab:SetPoint("LEFT", Hs.teamBtn, "RIGHT", 10, 0)
	Hs.raidsTab:SetLabel("Raids")
	Hs.raidsTab.label:SetJustifyH("CENTER")
	Hs.raidsTab:SetScript("OnClick", function() mode = "raids" UI.Refresh(true) end)
	Hs.playersTab = K.Flat(Hs, 110, 22)
	Hs.playersTab:SetPoint("LEFT", Hs.raidsTab, "RIGHT", 4, 0)
	Hs.playersTab:SetLabel("Players")
	Hs.playersTab.label:SetJustifyH("CENTER")
	Hs.playersTab:SetScript("OnClick", function() mode = "players" UI.Refresh(true) end)
	Hs.import = K.Button(Hs, "Import a log code...", 150, 22, importCode)
	Hs.import:SetPoint("TOPRIGHT", 0, 0)
	K.Tooltip(Hs.import, "Import a raid log", "Raid logs are kept on each player's own computer. Someone who logged a raid can share it: " ..
		"Raid tab > Export > As a code for another XNRT. Paste that code here and the raid is in your logs too.")
	Hs.export = K.Button(Hs, "Export", 80, 22, function(self)
		K.Menu(self, {
			{text = "Attendance (Discord)", func = function() showParts("Attendance", X.ExportAttendance(teamFilter)) end},
			{text = "Attendance (CSV)", func = function() K.ShowText("Attendance", X.ExportAttendance(teamFilter, "csv")) end},
			{text = "All loot (Discord)", func = function() showParts("Loot", X.ExportLoot(teamFilter)) end},
			{text = "All loot (CSV)", func = function() K.ShowText("Loot", X.ExportLoot(teamFilter, "csv")) end},
		})
	end)
	Hs.export:SetPoint("RIGHT", Hs.import, "LEFT", -4, 0)
	Hs.hint = K.Label(Hs, "", "GameFontDisableSmall")
	Hs.hint:SetPoint("TOPLEFT", 0, -28)
	Hs.hint:SetWidth(UI.W)
	-- raids: every log of the team, click one to open it in the Raid tab
	Hs.raids = K.List(Hs, UI.W, UI.H - 62, 20, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4, item.c5, item.c6, item.c7)
		row:SetScript("OnClick", function() UI.ShowLog(item.id) end)
	end, cols(UI.W - 8, {{"Date", 0.17}, {"Raid", 0.22}, {"Team", 0.19}, {"Duration", 0.11, "RIGHT"}, {"Bosses", 0.10, "RIGHT"}, {"Loot", 0.09, "RIGHT"}, {"Players", 0.12, "RIGHT"}}))
	Hs.raids:SetPoint("TOPLEFT", 0, -62)
	-- players: the list on the left, the picked player on the right
	local lw = 300
	Hs.players = K.List(Hs, lw, UI.H - 62, 20, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4)
		row:SetSelected(item.name == pickedPlayer)
		row:SetScript("OnClick", function() pickedPlayer = item.name UI.Refresh(true) end)
	end, cols(lw - 8, {{"", 0.09}, {"Player", 0.53}, {"Raids", 0.22, "RIGHT"}, {"Items", 0.16, "RIGHT"}}))
	Hs.players:SetPoint("TOPLEFT", 0, -62)
	local pw = UI.W - lw - 12
	local p = CreateFrame("Frame", nil, Hs)
	Hs.player = p
	p:SetPoint("TOPLEFT", lw + 12, -46)
	p:SetSize(pw, UI.H - 46)
	p.head = K.Label(p, "", "GameFontNormal")
	p.head:SetPoint("TOPLEFT", 0, 0)
	p.head:SetWidth(pw)
	p.sub = K.Label(p, "", "GameFontHighlightSmall")
	p.sub:SetPoint("TOPLEFT", 0, -20)
	p.sub:SetWidth(pw)
	p.trend = buildTrend(p, pw)
	p.trend:SetPoint("TOPLEFT", 0, -62)
	p.lootTitle = K.Label(p, "Items", "GameFontNormalSmall")
	p.lootTitle:SetPoint("TOPLEFT", 0, -170)
	p.loot = K.List(p, pw, UI.H - 46 - 200, 18, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4)
		local e = item.entry
		row:SetScript("OnEnter", function(self)
			if (e.link or e.item) and GameTooltip.SetHyperlink then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetHyperlink(e.link or ("item:" .. e.item))
				GameTooltip:Show()
			end
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, cols(pw - 8, {{"Date", 0.10}, {"Item", 0.30}, {"Answer", 0.12}, {"Raid, boss", 0.48}}))
	p.loot:SetPoint("TOPLEFT", 0, -200)
end

local function refreshHistory()
	if teamFilter and not X.Contains(X.TeamNames(), teamFilter) then teamFilter = nil end
	Hs.teamBtn:SetLabel("Team: " .. (teamFilter and ("|cffffd100" .. teamFilter .. "|r") or "All teams") .. grey("   (click to change)"))
	Hs.raidsTab:SetSelected(mode == "raids")
	Hs.playersTab:SetSelected(mode == "players")
	local logs = X.Logs(teamFilter)
	Hs.raids:SetShown(mode == "raids")
	Hs.players:SetShown(mode == "players")
	Hs.player:SetShown(mode == "players")
	if mode == "raids" then
		Hs.hint:SetText(#logs .. (#logs == 1 and " raid" or " raids") .. (teamFilter and (" of " .. teamFilter) or "") .. ". Click one to open it in the Raid tab.")
		local items = {}
		for _, log in ipairs(logs) do
			items[#items + 1] = {id = log.id, c1 = date("%a %d.%m.%Y", log.started or 0), c2 = (log.zone or "no raid") .. (isRunning(log) and " |cff33ff33running|r" or ""),
				c3 = log.team and ("|cffffd100" .. log.team .. "|r") or grey("no team"), c4 = X.Clock(X.LogDuration(log)), c5 = tostring(killsOf(log)),
				c6 = tostring(lootCount(log)), c7 = tostring(#X.Keys(log.att or {}))}
		end
		Hs.raids:SetItems(items, teamFilter and "No raids of this team yet. Put a team on a log in the Raid tab." or "No raids yet. Start a log in the Team tab.")
		return
	end
	-- players
	local items = {}
	for _, name in ipairs(X.HistoryPlayers(teamFilter)) do
		local attended, raids = X.Attendance(teamFilter, name)
		local pct = raids > 0 and math.floor(attended / raids * 100 + 0.5) or 0
		local class = X.ClassOf(name)
		if not class then for _, log in ipairs(logs) do class = class or classIn(log, name) end end
		items[#items + 1] = {name = name, class = class, pct = pct, c1 = X.ClassIcon(class, 16), c2 = X.ColorName(name, class),
			c3 = white(attended .. "/" .. raids) .. " " .. grey(pct .. "%"), c4 = grey(tostring(#X.LootOf(teamFilter, name)))}
	end
	table.sort(items, function(a, b) if a.pct ~= b.pct then return a.pct > b.pct end return a.name < b.name end)
	local found = false
	for _, it in ipairs(items) do if it.name == pickedPlayer then found = it end end
	if not found then pickedPlayer = items[1] and items[1].name found = items[1] end
	Hs.hint:SetText(#items .. " players in " .. #logs .. (#logs == 1 and " raid" or " raids") .. (teamFilter and (" of " .. teamFilter) or "") .. ". Click one.")
	Hs.players:SetItems(items, "No players yet.")
	local p = Hs.player
	p:SetShown(found ~= nil and found ~= false)
	if not found then return end
	local name = found.name
	local attended, raids, present, kills, minutes = X.Attendance(teamFilter, name)
	local role = X.RoleOf(name)
	p.head:SetText(X.IconName(name, found.class) .. ((role == "tank" or role == "healer") and ("  " .. X.RoleIcon(role, 14) .. " " .. grey(role)) or ""))
	local prep = X.PrepOf(teamFilter, name)
	local checks, missed = prep.checks, prep.missed
	local missedText = {}
	for label, n in pairs(missed) do missedText[#missedText + 1] = label .. " " .. n .. "x" end
	table.sort(missedText)
	p.sub:SetText("Raids " .. white(attended .. "/" .. raids) .. "   Time in raids " .. white(minutes >= 60 and (math.floor(minutes / 60) .. " h " .. (minutes % 60) .. " min") or (minutes .. " min")) ..
		"   Boss kills there for " .. white(present .. "/" .. kills) ..
		"\nBuff checks: " .. (checks == 0 and grey("none in these raids") or (#missedText == 0 and ("|cff33ff33always ready|r " .. grey("(" .. checks .. " checks)"))
			or ("|cffff7777missing " .. table.concat(missedText, ", ") .. "|r " .. grey("in " .. checks .. " checks")))))
	p.trend:Draw(name, teamFilter)
	local loot = {}
	for _, it in ipairs(X.LootOf(teamFilter, name)) do
		local e = it.entry
		loot[#loot + 1] = {entry = e, c1 = date("%d.%m.%y", e.t or 0), c2 = X.ItemIcon(e.item, 14) .. " " .. X.ItemText(e),
			c3 = (type(e.answers) == "table" and answerText(e.answers[name])) or "",
			c4 = grey((it.log.zone or "?") .. ", " .. (e.boss or "") .. ((e.winner and e.who ~= name) and (" (looted by " .. X.Short(e.who) .. ")") or ""))}
	end
	p.lootTitle:SetText("Items they got: " .. #loot .. "  " .. grey("(and what they answered for each)"))
	p.loot:SetItems(loot, "No items in these raids.")
end
UI.AddTab("history", "History", buildHistory, refreshHistory)

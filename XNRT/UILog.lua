-- Raid tab (the raid going on, or the last one) and History tab (every raid, every player). Both show a raid log with
-- the same view: a timeline of the night, bosses with every attempt's fight report, loot with item icons, attendance.
-- Leaders and officers fix loot entries and the bench. Raid leaders also see performance trends in History.
local ADDON, X = ...
local K, UI = X.K, X.UI

local function team() return X.Team() end
local function canEdit() local t = team() return t and X.IsLead(t) end
local function cols(width, list)
	local out = {}
	for i, c in ipairs(list) do out[i] = {c[1], math.floor(width * c[2]), c[3]} end
	return out
end

-- [[ fight report ]] players sorted by one number
local METRIC_NAMES = {d = "Damage", h = "Healing", i = "Interrupts", di = "Dispels", av = "Avoidable damage taken", dt = "Damage taken", x = "Deaths"}
local METRIC_ORDER = {"d", "h", "i", "di", "av", "dt", "x"}
local function buildReport(view)
	local r = K.Panel(view, view:GetWidth(), view:GetHeight(), K.colors.bg)
	r:SetPoint("TOPLEFT")
	r:SetFrameLevel(view:GetFrameLevel() + 20)
	r:EnableMouse(true)
	r.title = K.Label(r, "", "GameFontNormal")
	r.title:SetPoint("TOPLEFT", 8, -8)
	r.title:SetWidth(view:GetWidth() - 100)
	r.back = K.Button(r, "Back", 70, 20, function() r:Hide() end)
	r.back:SetPoint("TOPRIGHT", -6, -6)
	r.tabs = {}
	local x = 8
	for _, m in ipairs(METRIC_ORDER) do
		local b = K.Flat(r, 96, 20)
		b:SetPoint("TOPLEFT", x, -46)
		b:SetLabel(m == "av" and "Avoidable dmg" or METRIC_NAMES[m])
		b:SetScript("OnClick", function() r.metric = m r:Draw() end)
		r.tabs[m] = b
		x = x + 100
	end
	local lw = view:GetWidth() - 16
	r.list = K.List(r, lw, view:GetHeight() - 96, 18, function(row, item)
		row:SetCols(item[1], item[2], item[3], item[4], item[5])
	end, cols(lw, {{"#", 0.06, "RIGHT"}, {"Player", 0.40}, {"Amount", 0.20, "RIGHT"}, {"Per second", 0.18, "RIGHT"}, {"Share", 0.14, "RIGHT"}}))
	r.list:SetPoint("TOPLEFT", 8, -88)
	r.metric = "d"
	function r:Draw()
		local rep = self.rep
		if not rep then return end
		for m, b in pairs(self.tabs) do b:SetSelected(m == self.metric) end
		local rows = {}
		for name, p in pairs(rep.players or {}) do
			local v = p[self.metric]
			if v and v > 0 then rows[#rows + 1] = {name = name, c = p.c, v = v, died = p.dt2} end
		end
		table.sort(rows, function(a, b) return a.v > b.v end)
		local total = 0
		for _, row in ipairs(rows) do total = total + row.v end
		local items = {}
		for i, row in ipairs(rows) do
			local per = (rep.dur and rep.dur > 0 and (self.metric == "d" or self.metric == "h" or self.metric == "dt" or self.metric == "av")) and X.Num(row.v / rep.dur) or ""
			local extra = (self.metric == "x" and row.died) and (" |cff999999at " .. X.Clock(row.died) .. "|r") or ""
			items[#items + 1] = {tostring(i) .. ".", X.IconName(row.name, row.c) .. extra, X.Num(row.v), per,
				total > 0 and (math.floor(row.v / total * 100 + 0.5) .. "%") or ""}
		end
		self.list:SetItems(items, "Nothing for this in the fight.")
	end
	r:Hide()
	return r
end
local function openReport(view, key)
	local t = team()
	local rep = X.Doc(t, key)
	if not rep then
		X.Want(t, {key})
		X.Print("asking the raid for that fight report - try again in a moment")
		return
	end
	view.report = view.report or buildReport(view)
	view.report.rep = rep
	view.report.title:SetText(rep.boss .. "  " .. (rep.kill == false and "|cffff7777wipe|r" or "|cff33ff33kill|r") .. "  |cff999999" .. X.Clock(rep.dur) ..
		"  " .. X.Date(rep.t) .. "|r" .. (rep.first and ("\n|cffff7777First death:|r " .. X.IconName(rep.first.name, (rep.players[rep.first.name] or {}).c) ..
		" |cff999999after " .. X.Clock(rep.first.t) .. "|r") or "\n|cff999999From the game's damage meter.|r"))
	view.report:Show()
	view.report:Draw()
end
-- a boss with several attempts: pick one
local function attemptsMenu(view, anchor, boss)
	local t = team()
	local items = {{text = boss.name .. ": every attempt", isTitle = true}}
	local wipe = 0
	for _, key in ipairs(boss.reps or {}) do
		local rep = X.Doc(t, key)
		local text
		if rep then
			if rep.kill == false then wipe = wipe + 1 end
			text = (rep.kill == false and ("|cffff7777Wipe " .. wipe .. "|r") or "|cff33ff33Kill|r") .. "  " .. X.Clock(rep.dur) ..
				(rep.first and ("  |cff999999first death: " .. X.Short(rep.first.name) .. "|r") or "")
		else
			text = "|cff999999an attempt (ask the raid for it)|r"
		end
		items[#items + 1] = {text = text, func = function() openReport(view, key) end}
	end
	K.Menu(anchor, items)
end

-- [[ the night as a timeline ]] from the first pull to the last kill: green = kill, red = wipe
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
		local start = log.firstPull or log.started
		local stop = log.ended or (log.cleared and log.lastKill) or X.Now()
		if log.lastKill and log.cleared then stop = log.lastKill end
		local span = math.max(60, (stop or start) - start)
		local events = {}
		for _, b in ipairs(log.bosses or {}) do
			if b.tries then
				for _, tr in ipairs(b.tries) do events[#events + 1] = {t = tr.e or tr.s, kill = tr.k, name = b.name} end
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
		self.fill:SetWidth(math.max(1, math.min(w, ((stop or start) - start) / span * w)))
		self.left:SetText(log.firstPull and ("first pull " .. date("%H:%M", log.firstPull)) or "")
		self.right:SetText(log.cleared and ("cleared " .. date("%H:%M", log.lastKill)) or (log.ended and ("ended " .. date("%H:%M", log.ended)) or "now"))
	end
	return tl
end

-- [[ the log view ]]
local function lootMenu(view, anchor, index, entry)
	local t, key = team(), view.key
	local log = X.Doc(t, key)
	local items = {{text = X.ItemText(entry), isTitle = true}}
	items[#items + 1] = {text = "Given to someone else...", func = function()
		local players = {}
		local names = X.Keys(log.att or {})
		for _, n in ipairs(names) do players[#players + 1] = {text = X.IconName(n, log.att[n].c), func = function() X.EditLoot(t, key, index, {who = n}) end} end
		K.Menu(anchor, players)
	end}
	items[#items + 1] = {text = "From another boss...", func = function()
		local bosses = {{text = "Trash", func = function() X.EditLoot(t, key, index, {boss = "Trash"}) end}}
		for _, b in ipairs(log.bosses or {}) do bosses[#bosses + 1] = {text = b.name, func = function() X.EditLoot(t, key, index, {boss = b.name}) end} end
		K.Menu(anchor, bosses)
	end}
	items[#items + 1] = {text = "Disenchanted", func = function() X.EditLoot(t, key, index, {note = "disenchanted"}) end}
	items[#items + 1] = {text = "To the guild bank", func = function() X.EditLoot(t, key, index, {note = "bank"}) end}
	items[#items + 1] = {text = "Note...", func = function() K.Ask("Note", entry.note or "", false, function(v) X.EditLoot(t, key, index, {note = X.Trim(v)}) end) end}
	items[#items + 1] = {text = "|cffff5555Remove|r", func = function() X.EditLoot(t, key, index, {remove = true}) end}
	return items
end

function UI.LogView(parent, w, h)
	local v = CreateFrame("Frame", nil, parent)
	v:SetSize(w, h)
	v.head = K.Label(v, "", "GameFontNormal")
	v.head:SetPoint("TOPLEFT", 0, -2)
	v.head:SetWidth(w)
	v.sub = K.Label(v, "", "GameFontHighlightSmall")
	v.sub:SetPoint("TOPLEFT", 0, -20)
	v.sub:SetWidth(w)
	v.timeline = buildTimeline(v, w)
	v.timeline:SetPoint("TOPLEFT", 0, -38)
	local bw = math.floor(w * 0.42)
	local listTop, listH = -100, 156
	v.bossTitle = K.Label(v, "Bosses", "GameFontNormalSmall")
	v.bossTitle:SetPoint("TOPLEFT", 0, -70)
	v.bosses = K.List(v, bw, listH, 18, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4, item.c5)
		row:SetScript("OnClick", function(self)
			local reps = item.boss.reps or {}
			if #reps > 1 then attemptsMenu(v, self, item.boss) elseif reps[1] then openReport(v, reps[1]) end
		end)
		K.Tooltip(row, item.boss.name, item.boss.reps and "Click: the fight report" .. (#item.boss.reps > 1 and "s of every attempt" or "") or "No fight report")
	end, cols(bw - 8, {{"Boss", 0.42}, {"Killed", 0.15}, {"Fight", 0.14}, {"Wipes", 0.12, "RIGHT"}, {"", 0.17, "RIGHT"}}))
	v.bosses:SetPoint("TOPLEFT", 0, listTop)
	v.lootTitle = K.Label(v, "Loot", "GameFontNormalSmall")
	v.lootTitle:SetPoint("TOPLEFT", bw + 10, -70)
	local lw = w - bw - 10
	v.loot = K.List(v, lw, listH, 18, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4)
		row:SetScript("OnClick", function(self)
			if canEdit() then K.Menu(self, lootMenu(v, self, item.index, item.entry)) end
		end)
		row:SetScript("OnEnter", function(self)
			if item.entry.item and GameTooltip.SetHyperlink then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetHyperlink("item:" .. item.entry.item)
				GameTooltip:Show()
			end
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, cols(lw - 8, {{"Time", 0.10}, {"Item", 0.46}, {"Player", 0.26}, {"Boss", 0.18}}))
	v.loot:SetPoint("TOPLEFT", bw + 10, listTop)
	v.attTitle = K.Label(v, "Attendance", "GameFontNormalSmall")
	v.attTitle:SetPoint("TOPLEFT", 0, listTop - listH - 8)
	v.att = K.List(v, w, h + listTop - listH - 50, 18, function(row, item) row:SetLabel(item.text) end)
	v.att:SetPoint("TOPLEFT", 0, listTop - listH - 22)
	-- buttons
	v.benchBtn = K.Button(v, "Bench...", 80, 20, function(self)
		local t = team()
		local log = X.Doc(t, v.key)
		if not log then return end
		local bench = X.Copy(log.bench or {})
		local items = {{text = "On the bench (counts as present)", isTitle = true}}
		local names = {}
		for name in pairs(X.Members(t)) do if not (log.att or {})[name] then names[#names + 1] = name end end
		for _, n in ipairs(bench) do if not X.Contains(names, n) then names[#names + 1] = n end end
		table.sort(names)
		for _, n in ipairs(names) do
			local on = X.Contains(bench, n) ~= nil
			items[#items + 1] = {text = X.IconName(n, X.ClassOf(n)), checked = on, func = function()
				local at = X.Contains(bench, n)
				if at then table.remove(bench, at) else bench[#bench + 1] = n end
				X.SetBench(t, v.key, bench)
			end}
		end
		if #names == 0 then items[#items + 1] = {text = "every team member was in the raid", disabled = true} end
		K.Menu(self, items)
	end)
	v.addLoot = K.Button(v, "Add loot...", 86, 20, function()
		K.Ask2("Add loot", {"Item", "", "Item: its name, or shift-click it into the box. Character: the first letters are enough if only one player matches."},
			{"Character", ""}, function(item, who)
			item = X.Trim(item)
			if item == "" then return end
			local id = tonumber(item:match("item:(%d+)"))
			local name = item:match("%[(.-)%]") or item
			-- the character: one of the raid's players if the typed name points at exactly one
			local log = X.Doc(team(), v.key) or {}
			local names = X.Keys(log.att or {})
			for _, m in ipairs(X.Raid()) do if not X.Contains(names, m.name) then names[#names + 1] = m.name end end
			for n in pairs(X.Members()) do if not X.Contains(names, n) then names[#names + 1] = n end end
			local typed = X.Trim(who)
			local resolved = X.ResolveName(typed, names) or (typed ~= "" and X.Full(typed)) or "?"
			X.AddLoot(team(), v.key, {item = id, name = name, q = 4, who = resolved, boss = "Trash", how = "added by hand"})
		end, "Add")
	end)
	v.export = K.Button(v, "Export", 70, 20, function(self)
		local log = X.Doc(team(), v.key)
		if not log then return end
		K.Menu(self, {
			{text = "For Discord", func = function() K.ShowText("Raid log", X.ExportLog(log)) end},
			{text = "As CSV (spreadsheet)", func = function() K.ShowText("Raid log (CSV)", X.ExportLog(log, "csv")) end},
			{text = "As a code for another XNRT", func = function()
				local code = X.ExportLogCode(team(), v.key)
				if code then K.ShowText("Raid log code - paste it into History > Import a raid log", code) end
			end},
		})
	end)
	v.benchBtn:SetPoint("BOTTOMLEFT", 0, 0)
	v.addLoot:SetPoint("LEFT", v.benchBtn, "RIGHT", 4, 0)
	v.export:SetPoint("LEFT", v.addLoot, "RIGHT", 4, 0)

	function v:Show_(key)
		self.key = key
		local t = team()
		local log = key and X.Doc(t, key)
		local edit = canEdit()
		self.benchBtn:SetShown(edit and log ~= nil)
		self.addLoot:SetShown(edit and log ~= nil)
		self.export:SetShown(log ~= nil)
		self.timeline:SetShown(log ~= nil)
		if not log then
			self.head:SetText("")
			self.sub:SetText("")
			self.bosses:SetItems({})
			self.loot:SetItems({})
			self.att:SetItems({})
			return false
		end
		local kills = 0
		for _, b in ipairs(log.bosses or {}) do if b.killed then kills = kills + 1 end end
		local state = log.cleared and "|cff33ff33cleared|r" or (log.ended and "|cff999999ended|r" or "|cffffd100in progress|r")
		self.head:SetText(log.raid .. "  |cff999999" .. X.Date(log.started) .. "|r  " .. state)
		local clear
		if log.cleared and log.firstPull then clear = "Clear time |cffffffff" .. X.Clock(log.lastKill - log.firstPull) .. "|r"
		elseif log.firstPull and not log.ended then clear = "Running |cffffffff" .. X.Clock(X.Now() - log.firstPull) .. "|r"
		elseif log.firstPull then clear = "Time |cffffffff" .. X.Clock((log.lastKill or log.ended) - log.firstPull) .. "|r" end
		self.sub:SetText("Bosses |cffffffff" .. kills .. (log.total and ("/" .. log.total) or "") .. "|r   " ..
			"First pull |cffffffff" .. (log.firstPull and date("%H:%M", log.firstPull) or "-") .. "|r   " .. (clear or "") ..
			"   |cff999999recorded by " .. X.Short(log.recorder) .. "|r")
		self.timeline:Draw(log)
		local bossItems = {}
		for _, b in ipairs(log.bosses or {}) do
			local n = #(b.reps or {})
			bossItems[#bossItems + 1] = {boss = b, c1 = b.name, c2 = b.killed and ("|cff33ff33" .. date("%H:%M", b.killed) .. "|r") or "|cffff7777-|r",
				c3 = b.dur and X.Clock(b.dur) or "", c4 = (b.wipes or 0) > 0 and ("|cffff7777" .. b.wipes .. "|r") or "0",
				c5 = n > 0 and ("|cff8f6cff" .. (n > 1 and (n .. " reports") or "report") .. "|r") or ""}
		end
		self.bosses:SetItems(bossItems, "No boss pulled yet.")
		local lootItems = {}
		for i, l in ipairs(log.loot or {}) do
			lootItems[#lootItems + 1] = {index = i, entry = l, c1 = date("%H:%M", l.t), c2 = X.ItemIcon(l.item, 14) .. " " .. X.ItemText(l),
				c3 = X.IconName(l.who, (log.att and log.att[l.who] and log.att[l.who].c) or X.ClassOf(l.who)),
				c4 = "|cff999999" .. (l.boss or "") .. (l.note and l.note ~= "" and (", " .. l.note) or "") .. "|r"}
		end
		self.loot:SetItems(lootItems, "No loot yet (" .. (({[2] = "uncommon", [3] = "rare", [4] = "epic", [5] = "legendary"})[X.S().lootQuality] or "") .. " and better is logged).")
		local names = X.Keys(log.att or {})
		table.sort(names, function(a, b)
			local ka, kb = log.att[a].k or 0, log.att[b].k or 0
			if ka ~= kb then return ka > kb end
			return a < b
		end)
		local attItems = {}
		local line = {}
		local perLine = w > 700 and 5 or 3
		for _, n in ipairs(names) do
			local a = log.att[n]
			line[#line + 1] = X.IconName(n, a.c) .. " |cff999999" .. (a.k or 0) .. "/" .. (log.kills or 0) .. "|r"
			if #line == perLine then attItems[#attItems + 1] = {text = table.concat(line, "   ")} line = {} end
		end
		for _, n in ipairs(log.bench or {}) do
			line[#line + 1] = X.IconName(n, X.ClassOf(n)) .. " |cff66aaffbench|r"
			if #line == perLine then attItems[#attItems + 1] = {text = table.concat(line, "   ")} line = {} end
		end
		if #line > 0 then attItems[#attItems + 1] = {text = table.concat(line, "   ")} end
		self.attTitle:SetText("Attendance: " .. #names .. " players" .. ((log.bench and #log.bench > 0) and (", " .. #log.bench .. " on the bench") or "") ..
			"  |cff999999(numbers: boss kills they were there for)|r")
		self.att:SetItems(attItems)
		if self.report and self.report:IsShown() then self.report:Draw() end
		return true
	end
	return v
end

-- [[ Raid tab ]]
local R
local function buildRaid(panel)
	R = panel
	R.view = UI.LogView(R, UI.W, UI.H - 30)
	R.view:SetPoint("TOPLEFT", 0, 0)
	R.none = K.Label(R, "", "GameFontHighlight", "CENTER")
	R.none:SetPoint("TOP", 0, -120)
	R.none:SetWidth(600)
	R.startBtn = K.Button(R, "Start a log here", 130, 22, function() X.StartLogHere() end)
	R.endBtn = K.Button(R, "End the raid", 110, 22, function()
		K.Ask("End this raid log? Type yes:", "", false, function(v) if v:lower() == "yes" then X.EndRaid("ended by hand") end end, "End")
	end)
	R.endBtn:SetPoint("BOTTOMRIGHT", 0, 0)
	R.startBtn:SetPoint("RIGHT", R.endBtn, "LEFT", -6, 0)
end
local function refreshRaid()
	local t = team()
	local log, key = X.CurrentLog(t)
	if not key then
		local all = X.Logs(t)
		key = all[1] and all[1].key
	end
	local shown = R.view:Show_(key)
	R.view:SetShown(shown)
	R.none:SetShown(not shown)
	R.none:SetText(t and "No raid log yet.\n\nOne starts by itself when the raid leader (or, without one, an officer) enters a raid instance with the raid. " ..
		"Everyone with XNRT in the raid gets it." or "Make or join a raid team first (Team tab).")
	R.startBtn:SetShown(canEdit())
	R.endBtn:SetShown(canEdit() and log ~= nil)
end
UI.AddTab("raid", "Raid", buildRaid, refreshRaid)

-- [[ History tab ]]
local Hs
local mode = "raids"
local pickedLog, pickedPlayer
local RECENT = 10
local TREND_BARS = 14
local function buildTrend(parent, w)
	local tr = CreateFrame("Frame", nil, parent)
	tr:SetSize(w, 96)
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
	tr.improved:SetPoint("TOPLEFT", 0, -82)
	tr.improved:SetWidth(w)
	function tr:Draw(t, name)
		local trend = X.PlayerTrend(t, name)
		local healer = X.RoleOf(name, t) == "healer"
		local from = math.max(1, #trend - TREND_BARS + 1)
		local most = 1
		for i = from, #trend do most = math.max(most, healer and trend[i].hps or trend[i].dps) end
		for i, b in ipairs(self.bars) do
			local e = trend[from + i - 1]
			if e then
				local v = healer and e.hps or e.dps
				b.fill:SetHeight(math.max(1, v / most * 54))
				b.info = {e.boss .. "  " .. date("%m-%d", e.t), X.Num(v) .. (healer and " healing" or " damage") .. " per second"}
				b:Show()
			else
				b:Hide()
				b.info = nil
			end
		end
		local first, last = trend[from], trend[#trend]
		local change = (first and last and #trend > 1) and (((healer and last.hps or last.dps) - (healer and first.hps or first.dps)) / math.max(1, healer and first.hps or first.dps)) or nil
		self.title:SetText((healer and "Healing" or "Damage") .. " per second, last " .. math.min(#trend, TREND_BARS) .. " kills" ..
			(change and ("  |cff" .. (change >= 0 and "33ff33+" or "ff7777") .. math.floor(change * 100 + 0.5) .. "%|r") or "") ..
			"  |cff777777(only raid leaders see this)|r")
		local best = {}
		for i, m in ipairs(X.MostImproved(t)) do
			if i > 4 or m.change <= 0 then break end
			best[#best + 1] = X.Short(m.name) .. " |cff33ff33+" .. math.floor(m.change * 100 + 0.5) .. "%|r"
		end
		self.improved:SetText(#best > 0 and ("Most improved (last 3 kills against the 3 before): " .. table.concat(best, ", ")) or "|cff777777Most improved: needs 6 kills with fight reports per player.|r")
		return #trend > 0
	end
	return tr
end
local function buildHistory(panel)
	Hs = panel
	Hs.raidsTab = K.Flat(Hs, 120, 20)
	Hs.raidsTab:SetPoint("TOPLEFT", 0, 0)
	Hs.raidsTab:SetLabel("Raids")
	Hs.raidsTab:SetScript("OnClick", function() mode = "raids" UI.Refresh(true) end)
	Hs.playersTab = K.Flat(Hs, 120, 20)
	Hs.playersTab:SetPoint("LEFT", Hs.raidsTab, "RIGHT", 4, 0)
	Hs.playersTab:SetLabel("Players")
	Hs.playersTab:SetScript("OnClick", function() mode = "players" UI.Refresh(true) end)
	Hs.list = K.List(Hs, 250, UI.H - 102, 20, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3, item.c4)
		row:SetSelected((mode == "raids" and item.key == pickedLog) or (mode == "players" and item.name == pickedPlayer))
		row:SetScript("OnClick", function()
			if mode == "raids" then pickedLog = item.key else pickedPlayer = item.name end
			UI.Refresh(true)
		end)
	end, cols(242, {{"", 0.22}, {"", 0.46}, {"", 0.16, "RIGHT"}, {"", 0.16, "RIGHT"}}))
	Hs.list:SetPoint("TOPLEFT", 0, -42)
	Hs.older = K.Button(Hs, "Load older raids", 150, 20, function()
		local t = team()
		local idx = X.Doc(t, "logindex")
		local want = {}
		for _, e in ipairs(idx and idx.list or {}) do
			if not t.docs[e.key] and #want < 5 then want[#want + 1] = e.key end
		end
		if #want == 0 then X.Print("you have every raid log the team has") return end
		X.Want(t, want)
		X.Print("asking the raid for " .. #want .. " older raid logs")
	end)
	Hs.older:SetPoint("BOTTOMLEFT", 0, 0)
	Hs.exportAtt = K.Button(Hs, "Export", 90, 20, function(self)
		K.Menu(self, {
			{text = "Attendance, last " .. RECENT .. " raids (Discord)", func = function() K.ShowText("Attendance", X.ExportAttendance(team(), RECENT)) end},
			{text = "Attendance, all raids (CSV)", func = function() K.ShowText("Attendance", X.ExportAttendance(team(), nil, "csv")) end},
			{text = "All loot (Discord)", func = function() K.ShowText("Loot", X.ExportLoot(team())) end},
			{text = "All loot (CSV)", func = function() K.ShowText("Loot", X.ExportLoot(team(), "csv")) end},
		})
	end)
	Hs.exportAtt:SetPoint("LEFT", Hs.older, "RIGHT", 4, 0)
	Hs.import = K.Button(Hs, "Import a raid log...", 140, 20, function()
		K.Ask("Paste a raid log code (Export > As a code for another XNRT, from the raid's leader)", "", true, function(code)
			local log, problem = X.ImportLogCode(team(), code)
			if log and not problem then
				X.Print("raid log added: " .. tostring(log.raid) .. " " .. X.Date(log.started) .. " (recorded by " .. X.Short(log.recorder) .. ")")
			else
				X.Print("not added: " .. tostring(problem))
			end
			UI.Refresh(true)
		end, "Import")
	end)
	Hs.import:SetPoint("BOTTOMLEFT", Hs.older, "TOPLEFT", 0, 4)
	K.Tooltip(Hs.import, "Import a raid log", "For a raid you were not in, for example the second half of a split raid. It also comes by itself the next time you are in a group with the player who recorded it.")
	Hs.view = UI.LogView(Hs, UI.W - 262, UI.H - 30)
	Hs.view:SetPoint("TOPLEFT", 262, 0)
	local pw = UI.W - 262
	Hs.player = CreateFrame("Frame", nil, Hs)
	Hs.player:SetPoint("TOPLEFT", 262, 0)
	Hs.player:SetSize(pw, UI.H)
	Hs.player.head = K.Label(Hs.player, "", "GameFontNormal")
	Hs.player.head:SetPoint("TOPLEFT", 0, -2)
	Hs.player.sub = K.Label(Hs.player, "", "GameFontHighlightSmall")
	Hs.player.sub:SetPoint("TOPLEFT", 0, -22)
	Hs.player.sub:SetWidth(pw)
	Hs.player.trend = buildTrend(Hs.player, pw)
	Hs.player.trend:SetPoint("TOPLEFT", 0, -62)
	Hs.player.lootTitle = K.Label(Hs.player, "Loot", "GameFontNormalSmall")
	Hs.player.loot = K.List(Hs.player, pw, 200, 18, function(row, item) row:SetCols(item.c1, item.c2, item.c3) end,
		cols(pw - 8, {{"Date", 0.18}, {"Item", 0.46}, {"Raid, boss", 0.36}}))
end
local function refreshHistory()
	local t = team()
	Hs.raidsTab:SetSelected(mode == "raids")
	Hs.playersTab:SetSelected(mode == "players")
	local logs = X.Logs(t)
	local idx = t and X.Doc(t, "logindex")
	local missing = 0
	for _, e in ipairs(idx and idx.list or {}) do if not t.docs[e.key] then missing = missing + 1 end end
	Hs.older:SetShown(missing > 0)
	Hs.older:SetText("Load older raids (" .. missing .. ")")
	if mode == "raids" then
		Hs.list.headers[1]:SetText("|cff999999Date|r") Hs.list.headers[2]:SetText("|cff999999Raid|r")
		Hs.list.headers[3]:SetText("|cff999999Bosses|r") Hs.list.headers[4]:SetText("|cff999999Clear|r")
		local items = {}
		for _, e in ipairs(logs) do
			local kills = 0
			for _, b in ipairs(e.log.bosses or {}) do if b.killed then kills = kills + 1 end end
			items[#items + 1] = {key = e.key, c1 = date("%m-%d", e.log.started), c2 = e.log.raid, c3 = kills .. (e.log.total and ("/" .. e.log.total) or ""),
				c4 = (e.log.cleared and e.log.firstPull) and X.Clock(e.log.lastKill - e.log.firstPull) or "|cff777777-|r"}
		end
		if not pickedLog and items[1] then pickedLog = items[1].key end
		Hs.list:SetItems(items, "No raids yet.")
		Hs.player:Hide()
		Hs.view:SetShown(Hs.view:Show_(pickedLog))
	else
		Hs.list.headers[1]:SetText("") Hs.list.headers[2]:SetText("|cff999999Player|r")
		Hs.list.headers[3]:SetText("|cff999999Attend.|r") Hs.list.headers[4]:SetText("|cff999999Items|r")
		local items = {}
		for _, main in ipairs(X.HistoryPlayers(t)) do
			local attended, raids = X.Attendance(t, main, RECENT)
			local pct = raids > 0 and math.floor(attended / raids * 100 + 0.5) or 0
			local class = X.ClassOf(main, t)
			items[#items + 1] = {name = main, pct = pct, c1 = X.ClassIcon(class, 16) .. " " .. X.RoleIcon(X.RoleOf(main, t), 12), c2 = X.ColorName(main, class),
				c3 = "|cffffffff" .. pct .. "%|r", c4 = "|cff999999" .. #X.LootOf(t, main) .. "|r"}
		end
		table.sort(items, function(a, b) if a.pct ~= b.pct then return a.pct > b.pct end return a.name < b.name end)
		if not pickedPlayer and items[1] then pickedPlayer = items[1].name end
		Hs.list:SetItems(items, "No players yet.")
		Hs.view:Hide()
		local p = Hs.player
		p:SetShown(pickedPlayer ~= nil)
		if pickedPlayer then
			local attended, raids, present, kills = X.Attendance(t, pickedPlayer, RECENT)
			local aAll, rAll = X.Attendance(t, pickedPlayer)
			local alts = X.AltsOf(pickedPlayer, t)
			local altText = {}
			for _, a in ipairs(alts) do altText[#altText + 1] = X.Short(a) end
			p.head:SetText(X.IconName(pickedPlayer, X.ClassOf(pickedPlayer, t)) .. " " .. X.RoleIcon(X.RoleOf(pickedPlayer, t)) ..
				(#alts > 0 and ("  |cff999999alts: " .. table.concat(altText, ", ") .. "|r") or ""))
			-- attendance and preparation
			local prep = X.PrepOf(t, pickedPlayer, RECENT)
			local missed = {}
			for label, n in pairs(prep.missed) do missed[#missed + 1] = label .. " " .. n .. "x" end
			table.sort(missed)
			p.sub:SetText("Last " .. RECENT .. " raids: |cffffffff" .. attended .. "/" .. raids .. "|r, boss kills there for |cffffffff" .. present .. "/" .. kills ..
				"|r.   All raids: |cffffffff" .. aAll .. "/" .. rAll .. "|r\nBuff checks: " .. (prep.checks == 0 and "|cff777777none yet|r" or
				(#missed == 0 and ("|cff33ff33always ready|r (" .. prep.checks .. " checks)") or ("|cffff7777missing " .. table.concat(missed, ", ") .. "|r in " .. prep.checks .. " checks"))))
			-- trends: raid leaders only
			local isLeader = X.MyRole(t) == "leader"
			local hasTrend = isLeader and p.trend:Draw(t, pickedPlayer)
			p.trend:SetShown(isLeader)
			local top = isLeader and -166 or -62
			p.lootTitle:ClearAllPoints()
			p.lootTitle:SetPoint("TOPLEFT", 0, top)
			p.loot:ClearAllPoints()
			p.loot:SetPoint("TOPLEFT", 0, top - 30)
			local items2 = {}
			for _, e in ipairs(X.LootOf(t, pickedPlayer)) do
				items2[#items2 + 1] = {c1 = date("%Y-%m-%d", e.entry.t), c2 = X.ItemIcon(e.entry.item, 14) .. " " .. X.ItemText(e.entry),
					c3 = "|cff999999" .. e.log.raid .. ", " .. (e.entry.boss or "") .. (e.entry.who ~= pickedPlayer and (" (on " .. X.Short(e.entry.who) .. ")") or "") .. "|r"}
			end
			p.loot:SetItems(items2, "No loot.")
		end
	end
end
UI.AddTab("history", "History", buildHistory, refreshHistory)

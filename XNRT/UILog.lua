-- Raid tab (the raid going on, or the last one) and History tab (every raid, every player). Both show a raid log with
-- the same view: bosses, loot, attendance, fight reports. Leaders and officers fix loot entries and the bench.
local ADDON, X = ...
local K, UI = X.K, X.UI

local function team() return X.Team() end
local function canEdit() local t = team() return t and X.IsLead(t) end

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
	r.back = K.Button(r, "Back", 70, 20, function() r:Hide() end)
	r.back:SetPoint("TOPRIGHT", -6, -6)
	r.tabs = {}
	local x = 8
	for _, m in ipairs(METRIC_ORDER) do
		local b = K.Flat(r, 96, 20)
		b:SetPoint("TOPLEFT", x, -30)
		b:SetLabel(m == "av" and "Avoidable dmg" or METRIC_NAMES[m])
		b:SetScript("OnClick", function() r.metric = m r:Draw() end)
		r.tabs[m] = b
		x = x + 100
	end
	r.list = K.List(r, view:GetWidth() - 16, view:GetHeight() - 64, 18, function(row, item)
		row:SetLabel(item.text)
	end)
	r.list:SetPoint("TOPLEFT", 8, -56)
	r.metric = "d"
	function r:Draw()
		local rep = self.rep
		if not rep then return end
		for m, b in pairs(self.tabs) do b:SetSelected(m == self.metric) end
		local rows = {}
		for name, p in pairs(rep.players or {}) do
			local v = p[self.metric]
			if v and v > 0 then rows[#rows + 1] = {name = name, c = p.c, v = v} end
		end
		table.sort(rows, function(a, b) return a.v > b.v end)
		local total = 0
		for _, row in ipairs(rows) do total = total + row.v end
		local items = {}
		for i, row in ipairs(rows) do
			local per = (rep.dur and rep.dur > 0 and (self.metric == "d" or self.metric == "h")) and ("  |cff999999" .. X.Num(row.v / rep.dur) .. "/s|r") or ""
			local pct = total > 0 and ("  |cff777777" .. math.floor(row.v / total * 100 + 0.5) .. "%|r") or ""
			items[#items + 1] = {text = string.format("%2d. ", i) .. X.ColorName(row.name, row.c) .. "   |cffffffff" .. X.Num(row.v) .. "|r" .. per .. pct}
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
	view.report.title:SetText(rep.boss .. "  |cff999999" .. X.Clock(rep.dur) .. "  " .. X.Date(rep.t) .. "  (from the game's damage meter)|r")
	view.report:Show()
	view.report:Draw()
end

-- [[ the log view ]]
local function lootMenu(view, anchor, index, entry)
	local t, key = team(), view.key
	local log = X.Doc(t, key)
	local items = {{text = X.ItemText(entry), isTitle = true}}
	items[#items + 1] = {text = "Given to someone else...", func = function()
		local players = {}
		local names = X.Keys(log.att or {})
		for _, n in ipairs(names) do players[#players + 1] = {text = X.ColorName(n, log.att[n].c), func = function() X.EditLoot(t, key, index, {who = n}) end} end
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
	v.sub:SetPoint("TOPLEFT", 0, -22)
	v.sub:SetWidth(w)
	local bw = math.floor(w * 0.42)
	v.bossTitle = K.Label(v, "Bosses", "GameFontNormalSmall")
	v.bossTitle:SetPoint("TOPLEFT", 0, -46)
	v.bosses = K.List(v, bw, 180, 18, function(row, item)
		row:SetLabel(item.text)
		row:SetScript("OnClick", function() if item.rep then openReport(v, item.rep) end end)
		K.Tooltip(row, item.name, item.rep and "Click: the fight report" or "No fight report")
	end)
	v.bosses:SetPoint("TOPLEFT", 0, -60)
	v.lootTitle = K.Label(v, "Loot", "GameFontNormalSmall")
	v.lootTitle:SetPoint("TOPLEFT", bw + 10, -46)
	v.loot = K.List(v, w - bw - 10, 180, 18, function(row, item)
		row:SetLabel(item.text)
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
	end)
	v.loot:SetPoint("TOPLEFT", bw + 10, -60)
	v.attTitle = K.Label(v, "Attendance", "GameFontNormalSmall")
	v.attTitle:SetPoint("TOPLEFT", 0, -248)
	v.att = K.List(v, w, h - 290, 18, function(row, item) row:SetLabel(item.text) end)
	v.att:SetPoint("TOPLEFT", 0, -262)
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
			items[#items + 1] = {text = X.ColorName(n, X.ClassOf(n)), checked = on, func = function()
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
		local bossItems = {}
		for _, b in ipairs(log.bosses or {}) do
			local text = b.name .. "  " .. (b.killed and ("|cff33ff33" .. date("%H:%M", b.killed) .. "|r  " .. X.Clock(b.dur)) or "|cffff7777not killed|r") ..
				((b.wipes or 0) > 0 and ("  |cffff7777" .. b.wipes .. " wipe" .. (b.wipes > 1 and "s" or "") .. "|r") or "")
			if b.reps then text = text .. "  |cff8f6cff[report]|r" end
			bossItems[#bossItems + 1] = {text = text, name = b.name, rep = b.reps and b.reps[#b.reps]}
		end
		self.bosses:SetItems(bossItems, "No boss pulled yet.")
		local lootItems = {}
		for i, l in ipairs(log.loot or {}) do
			lootItems[#lootItems + 1] = {index = i, entry = l, text = date("%H:%M", l.t) .. "  " .. X.ItemText(l) .. "  " ..
				X.ColorName(l.who, (log.att and log.att[l.who] and log.att[l.who].c) or X.ClassOf(l.who)) .. "  |cff999999" .. (l.boss or "") ..
				(l.note and l.note ~= "" and (", " .. l.note) or "") .. "|r"}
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
		for _, n in ipairs(names) do
			local a = log.att[n]
			line[#line + 1] = X.ColorName(n, a.c) .. " |cff999999" .. (a.k or 0) .. "/" .. (log.kills or 0) .. "|r"
			if #line == 5 then attItems[#attItems + 1] = {text = table.concat(line, "   ")} line = {} end
		end
		for _, n in ipairs(log.bench or {}) do
			line[#line + 1] = X.ColorName(n, X.ClassOf(n)) .. " |cff66aaffbench|r"
			if #line == 5 then attItems[#attItems + 1] = {text = table.concat(line, "   ")} line = {} end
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
	Hs.list = K.List(Hs, 250, UI.H - 86, 20, function(row, item)
		row:SetLabel(item.text)
		row:SetSelected((mode == "raids" and item.key == pickedLog) or (mode == "players" and item.name == pickedPlayer))
		row:SetScript("OnClick", function()
			if mode == "raids" then pickedLog = item.key else pickedPlayer = item.name end
			UI.Refresh(true)
		end)
	end)
	Hs.list:SetPoint("TOPLEFT", 0, -26)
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
	Hs.player = CreateFrame("Frame", nil, Hs)
	Hs.player:SetPoint("TOPLEFT", 262, 0)
	Hs.player:SetSize(UI.W - 262, UI.H)
	Hs.player.head = K.Label(Hs.player, "", "GameFontNormal")
	Hs.player.head:SetPoint("TOPLEFT", 0, -2)
	Hs.player.sub = K.Label(Hs.player, "", "GameFontHighlightSmall")
	Hs.player.sub:SetPoint("TOPLEFT", 0, -22)
	Hs.player.sub:SetWidth(UI.W - 262)
	Hs.player.loot = K.List(Hs.player, UI.W - 262, UI.H - 80, 18, function(row, item) row:SetLabel(item.text) end)
	Hs.player.loot:SetPoint("TOPLEFT", 0, -64)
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
		local items = {}
		for _, e in ipairs(logs) do
			local kills = 0
			for _, b in ipairs(e.log.bosses or {}) do if b.killed then kills = kills + 1 end end
			local clear = (e.log.cleared and e.log.firstPull) and ("  " .. X.Clock(e.log.lastKill - e.log.firstPull)) or ""
			items[#items + 1] = {key = e.key, text = date("%m-%d", e.log.started) .. "  " .. e.log.raid .. "  |cff999999" .. kills .. (e.log.total and ("/" .. e.log.total) or "") .. clear .. "|r"}
		end
		if not pickedLog and items[1] then pickedLog = items[1].key end
		Hs.list:SetItems(items, "No raids yet.")
		Hs.player:Hide()
		Hs.view:SetShown(Hs.view:Show_(pickedLog))
	else
		local items = {}
		for _, main in ipairs(X.HistoryPlayers(t)) do
			local attended, raids = X.Attendance(t, main, RECENT)
			local pct = raids > 0 and math.floor(attended / raids * 100 + 0.5) or 0
			local loot = #X.LootOf(t, main)
			items[#items + 1] = {name = main, pct = pct, text = X.ColorName(main, X.ClassOf(main, t)) .. "  |cffffffff" .. pct .. "%|r  |cff999999" .. loot .. " items|r"}
		end
		table.sort(items, function(a, b) if a.pct ~= b.pct then return a.pct > b.pct end return a.name < b.name end)
		if not pickedPlayer and items[1] then pickedPlayer = items[1].name end
		Hs.list:SetItems(items, "No players yet.")
		Hs.view:Hide()
		Hs.player:SetShown(pickedPlayer ~= nil)
		if pickedPlayer then
			local attended, raids, present, kills = X.Attendance(t, pickedPlayer, RECENT)
			local aAll, rAll = X.Attendance(t, pickedPlayer)
			local alts = X.AltsOf(pickedPlayer, t)
			local altText = {}
			for _, a in ipairs(alts) do altText[#altText + 1] = X.Short(a) end
			Hs.player.head:SetText(X.ColorName(pickedPlayer, X.ClassOf(pickedPlayer, t)) .. (#alts > 0 and ("  |cff999999alts: " .. table.concat(altText, ", ") .. "|r") or ""))
			Hs.player.sub:SetText("Last " .. RECENT .. " raids: |cffffffff" .. attended .. "/" .. raids .. "|r, boss kills there for |cffffffff" .. present .. "/" .. kills ..
				"|r.   All raids: |cffffffff" .. aAll .. "/" .. rAll .. "|r\nLoot:")
			local items2 = {}
			for _, e in ipairs(X.LootOf(t, pickedPlayer)) do
				items2[#items2 + 1] = {text = date("%Y-%m-%d", e.entry.t) .. "  " .. X.ItemText(e.entry) .. "  |cff999999" .. e.log.raid .. ", " .. (e.entry.boss or "") ..
					(e.entry.who ~= pickedPlayer and (" (on " .. X.Short(e.entry.who) .. ")") or "") .. "|r"}
			end
			Hs.player.loot:SetItems(items2, "No loot.")
		end
	end
end
UI.AddTab("history", "History", buildHistory, refreshHistory)

-- Assignments tab: pick a raid and a page (whole raid, trash, each boss); rows of mark + assignment + players, and a note.
-- Leaders and officers edit; everyone else reads. "Up next" shows the page on every XNRT user's reminder.
local ADDON, X = ...
local K, UI = X.K, X.UI

local P
local raidKey, pageKey
local rowOffset = 0
local ROWS = 13

local function team() return X.Team() end
local function canEdit() local t = team() return t and X.IsLead(t) end

local function pages(raid)
	local out = {{key = X.GENERAL, name = "Whole raid"}, {key = X.TRASH, name = "Trash"}}
	for _, b in ipairs(raid and raid.bosses or {}) do out[#out + 1] = {key = b.key, name = b.name} end
	return out
end
local function currentRaid()
	local list = X.RaidList(team())
	if not raidKey then
		-- the raid we are in, else the one up next, else the first
		local name, kind = GetInstanceInfo()
		local r = kind == "raid" and X.RaidForInstance(name)
		local up = X.UpNext(team())
		raidKey = (r and r.key) or (up and up.raid) or (list[1] and list[1].key)
	end
	for _, r in ipairs(list) do if r.key == raidKey then return r end end
	return list[1]
end
local function pageName(raid, key)
	for _, p in ipairs(pages(raid)) do if p.key == key then return p.name end end
	return key
end
local function edit(fn)
	local raid = currentRaid()
	if not raid or not pageKey or not canEdit() then return end
	X.EditAssignment(team(), raid.key, pageKey, fn)
end

local function build(panel)
	P = panel
	P.raidBtn = K.Button(P, "Raid", 200, 22, function(self)
		local items = {}
		for _, r in ipairs(X.RaidList(team())) do
			items[#items + 1] = {text = r.name, checked = r.key == raidKey, func = function() raidKey = r.key pageKey = nil rowOffset = 0 UI.Refresh(true) end}
		end
		if #items == 0 then items[1] = {text = "no raids known yet - add one below", disabled = true} end
		K.Menu(self, items)
	end)
	P.raidBtn:SetPoint("TOPLEFT", 0, 0)
	P.pageList = K.List(P, 200, 400, 20, function(row, item)
		local up = X.UpNext(team())
		local isUp = up and up.raid == raidKey and up.boss == item.key
		local a = X.Assignment(team(), raidKey, item.key)
		local n = #(a.rows or {})
		row:SetLabel((isUp and "|cff33ff33>|r " or "") .. item.name .. (n > 0 and ("  |cff999999" .. n .. "|r") or ""))
		row:SetSelected(item.key == pageKey)
		row:SetScript("OnClick", function() pageKey = item.key rowOffset = 0 UI.Refresh(true) end)
	end)
	P.pageList:SetPoint("TOPLEFT", 0, -28)
	P.addBoss = K.Button(P, "Add boss...", 98, 20, function()
		local raid = currentRaid()
		if not raid then return end
		K.Ask("Boss name", "", false, function(v) v = X.Trim(v) if v ~= "" then X.AddCustomBoss(team(), raid.key, raid.name, v) end end, "Add")
	end)
	P.addRaid = K.Button(P, "Add raid...", 98, 20, function()
		K.Ask("Raid name", "", false, function(v) v = X.Trim(v) if v ~= "" then X.AddCustomRaid(team(), v) raidKey = X.KeyOf(v) end end, "Add")
	end)
	P.addBoss:SetPoint("TOPLEFT", 0, -434)
	P.addRaid:SetPoint("LEFT", P.addBoss, "RIGHT", 4, 0)

	-- main part
	local mx = 214
	-- the boss's picture from the game's encounter journal
	P.portrait = P:CreateTexture(nil, "ARTWORK")
	P.portrait:SetSize(56, 28)
	P.portrait:SetPoint("TOPLEFT", mx, 0)
	P.title = K.Label(P, "", "GameFontNormalLarge")
	P.title:SetPoint("TOPLEFT", mx, -2)
	P.title:SetWidth(260)
	P.title:SetWordWrap(false)
	P.upBtn = K.Button(P, "Make this up next", 130, 22, function()
		local raid = currentRaid()
		if raid and pageKey then X.SetUpNext(team(), raid.key, pageKey) end
	end)
	K.Tooltip(P.upBtn, "Up next", "Everyone with XNRT sees their own assignments and the note for this page on their reminder. After a kill the next boss becomes up next by itself.")
	P.postBtn = K.Button(P, "Post to raid chat", 120, 22, function()
		local raid = currentRaid()
		if raid and pageKey then X.PostLines(X.AssignmentLines(team(), raid.key, pageKey)) end
	end)
	P.copyBtn = K.Button(P, "Copy from...", 96, 22, function(self)
		local raid = currentRaid()
		local items = {}
		for _, r in ipairs(X.RaidList(team())) do
			for _, p in ipairs(pages(r)) do
				local a = X.Assignment(team(), r.key, p.key)
				if #(a.rows or {}) > 0 or (a.note or "") ~= "" then
					items[#items + 1] = {text = r.name .. ": " .. p.name, func = function() X.CopyAssignment(team(), r.key, p.key, raid.key, pageKey) end}
				end
			end
		end
		if #items == 0 then items[1] = {text = "nothing to copy yet", disabled = true} end
		K.Menu(self, items)
	end)
	P.copyBtn:SetPoint("TOPRIGHT", P, "TOPRIGHT", 0, 0)
	P.postBtn:SetPoint("RIGHT", P.copyBtn, "LEFT", -4, 0)
	P.upBtn:SetPoint("RIGHT", P.postBtn, "LEFT", -4, 0)

	P.head = K.Label(P, "|cff999999Mark     Assignment                             Players|r", "GameFontHighlightSmall")
	P.head:SetPoint("TOPLEFT", mx, -32)
	P.rows = {}
	for i = 1, ROWS do
		local row = CreateFrame("Frame", nil, P)
		row:SetSize(666, 22)
		row:SetPoint("TOPLEFT", mx, -48 - (i - 1) * 24)
		row.mark = K.Flat(row, 30, 20)
		row.mark:SetPoint("LEFT")
		row.mark.label:SetJustifyH("CENTER")
		row.task = K.Edit(row, 200)
		row.task:SetPoint("LEFT", row.mark, "RIGHT", 8, 0)
		row.taskText = K.Label(row, "")
		row.taskText:SetPoint("LEFT", row.mark, "RIGHT", 8, 0)
		row.taskText:SetWidth(200)
		row.who = K.Flat(row, 380, 20)
		row.who:SetPoint("LEFT", row.task, "RIGHT", 6, 0)
		row.del = K.Button(row, "x", 22, 20)
		row.del:SetPoint("LEFT", row.who, "RIGHT", 4, 0)
		row:Hide()
		P.rows[i] = row
	end
	P:EnableMouseWheel(true)
	P:SetScript("OnMouseWheel", function(_, delta) rowOffset = math.max(0, rowOffset - delta * 2) UI.Refresh(true) end)
	P.addRow = K.Button(P, "Add a row", 100, 20, function(self)
		local items = {{text = "Empty row", func = function() edit(function(d) d.rows[#d.rows + 1] = {task = "", mark = 0, who = {}} end) end}}
		for _, preset in ipairs(X.ROW_PRESETS) do
			items[#items + 1] = {text = X.MarkIcon(preset.mark) .. " " .. preset.task, func = function()
				edit(function(d) d.rows[#d.rows + 1] = {task = preset.task, mark = preset.mark or 0, who = {}} end)
			end}
		end
		K.Menu(self, items)
	end)
	P.addRow:SetPoint("TOPLEFT", mx, -48 - ROWS * 24 - 2)
	P.autoBtn = K.Button(P, "Auto-fill", 90, 20, function()
		local raid = currentRaid()
		if not raid or not pageKey then return end
		local n = X.AutoFill(team(), raid.key, pageKey)
		X.Print(n > 0 and ("filled " .. n .. " empty row" .. (n == 1 and "" or "s") .. " by role and class") or "no empty row could be filled (rows with players stay as they are)")
	end)
	P.autoBtn:SetPoint("LEFT", P.addRow, "RIGHT", 6, 0)
	K.Tooltip(P.autoBtn, "Auto-fill", "Fills the empty rows: tank rows with your tanks, heal rows with healers, curses with warlocks, decurse with mages and druids, interrupts with rogues and warriors ... Players come from the raid (else the sign-ups). Rows that already have players stay as they are.")
	P.seen = K.Label(P, "", "GameFontHighlightSmall")
	P.seen:SetPoint("LEFT", P.autoBtn, "RIGHT", 12, 0)
	P.seen:SetWidth(440)
	P.noteLabel = K.Label(P, "Note (everyone sees it on their reminder)", "GameFontNormalSmall")
	P.noteLabel:SetPoint("TOPLEFT", mx, -48 - ROWS * 24 - 28)
	P.note = K.TextArea(P, 666, 86, function(text)
		local raid, page = currentRaid(), pageKey
		X.Debounce("note", 1.5, function()
			if raid and page and canEdit() then X.EditAssignment(team(), raid.key, page, function(d) if d.note == text then return false end d.note = text end) end
		end)
	end)
	P.note:SetPoint("TOPLEFT", mx, -48 - ROWS * 24 - 42)
end

local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"
local WAITING = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12:12|t"
-- the players of a row: class icon and name; for leaders and officers a tick once the player pressed "Got it"
local function whoText(who, marks)
	if not who or #who == 0 then return "|cff777777click to add players|r" end
	local out = {}
	for _, n in ipairs(who) do
		if n == "*" then out[#out + 1] = "|cffffd100everyone|r"
		else
			local mark = ""
			if marks then
				if marks.seen[n] then mark = READY .. " " elseif marks.addon[n] then mark = WAITING .. " " end
			end
			out[#out + 1] = mark .. X.IconName(n, X.ClassOf(n))
		end
	end
	return table.concat(out, ", ")
end

local function refresh()
	local t = team()
	local editing = canEdit()
	if not t then
		P.title:SetText("|cff999999No raid team yet (Team tab)|r")
		return
	end
	local raid = currentRaid()
	P.raidBtn:SetText(raid and raid.name or "No raid")
	local list = pages(raid)
	if not pageKey then
		local up = X.UpNext(t)
		pageKey = (up and raid and up.raid == raid.key and up.boss) or X.GENERAL
	end
	P.pageList:SetItems(raid and list or {}, "Raids and bosses come from the game's journal and from your raid logs. Add your own below.")
	P.addBoss:SetShown(editing and raid ~= nil)
	P.addRaid:SetShown(editing)
	if not raid then
		P.title:SetText("")
		for _, row in ipairs(P.rows) do row:Hide() end
		return
	end
	local portrait = X.BossPortrait(raid.key, pageKey)
	P.portrait:SetTexture(portrait)
	P.portrait:SetShown(portrait ~= nil)
	P.title:ClearAllPoints()
	P.title:SetPoint("TOPLEFT", P.portrait, portrait and "TOPRIGHT" or "TOPLEFT", portrait and 8 or 0, -2)
	P.title:SetText(pageName(raid, pageKey))
	P.autoBtn:SetShown(editing)
	-- who has seen their assignments for this boss ("Got it" on the reminder)
	local marks
	if editing and X.S().assignmentCheck and pageKey ~= X.GENERAL and pageKey ~= X.TRASH then
	marks = {seen = {}, addon = {}}
	local total, seen, waiting = 0, 0, {}
	local assigned = X.AssignedPlayers(t, raid.key, pageKey)
	assigned[X.Me()] = nil -- your own "Got it" does not matter here
	for n in pairs(assigned) do
		local hasAddon = X.PeerVersion(n) ~= nil
		marks.addon[n] = hasAddon
		if X.HasAcked(t, raid.key, pageKey, n) then marks.seen[n] = true seen = seen + 1 total = total + 1
		elseif hasAddon then total = total + 1 waiting[#waiting + 1] = X.Short(n) end
	end
	table.sort(waiting)
	P.seen:SetText(total > 0 and (READY .. " seen by " .. seen .. " of " .. total .. (#waiting > 0 and ("  |cff999999waiting: " .. table.concat(waiting, ", ") .. "|r") or "")) or "")
	else
	P.seen:SetText("")
	end
	P.marks = marks
	P.upBtn:SetShown(editing)
	P.postBtn:SetShown(editing)
	P.copyBtn:SetShown(editing)
	P.addRow:SetShown(editing)
	local a = X.Assignment(t, raid.key, pageKey)
	local rows = a.rows or {}
	rowOffset = math.min(rowOffset, math.max(0, #rows - ROWS))
	for i, row in ipairs(P.rows) do
		local idx = i + rowOffset
		local r = rows[idx]
		if r then
			row:Show()
			row.mark:SetLabel(r.mark and r.mark > 0 and X.MarkIcon(r.mark, 16) or "|cff555555-|r")
			row.mark:SetScript("OnClick", function(self)
				if not editing then return end
				local items = {{text = "No mark", func = function() edit(function(d) d.rows[idx].mark = 0 end) end}}
				for m = 8, 1, -1 do items[#items + 1] = {text = X.MarkIcon(m) .. " " .. X.MARK_NAMES[m], func = function() edit(function(d) d.rows[idx].mark = m end) end} end
				K.Menu(self, items)
			end)
			row.task:SetShown(editing)
			row.taskText:SetShown(not editing)
			if not row.task:HasFocus() then row.task:SetText(r.task or "") end
			row.taskText:SetText("|cffffd100" .. (r.task or "") .. "|r")
			local save = function() local v = row.task:GetText() edit(function(d) if d.rows[idx] and d.rows[idx].task ~= v then d.rows[idx].task = v else return false end end) end
			row.task:SetScript("OnEnterPressed", function(self) self:ClearFocus() save() end)
			row.task:SetScript("OnEditFocusLost", save)
			row.who:SetLabel(whoText(r.who, P.marks))
			row.who:SetScript("OnClick", function(self, button)
				if not editing then return end
				if button == "RightButton" then edit(function(d) d.rows[idx].who = {} end) return end
				local include = {}
				for _, n in ipairs(r.who or {}) do include[n] = true end
				local items = UI.PlayerMenuItems(function(name)
					edit(function(d)
						local who = d.rows[idx].who or {}
						local at = X.Contains(who, name)
						if at then table.remove(who, at) else who[#who + 1] = name end
						d.rows[idx].who = who
					end)
				end, include)
				table.insert(items, 1, {text = "Everyone", checked = include["*"], func = function()
					edit(function(d) local who = d.rows[idx].who or {} local at = X.Contains(who, "*") if at then table.remove(who, at) else who[#who + 1] = "*" end d.rows[idx].who = who end)
				end})
				K.Menu(self, items)
			end)
			K.Tooltip(row.who, "Players", editing and "Click: add or remove a player. Right-click: clear." or nil)
			row.del:SetShown(editing)
			row.del:SetScript("OnClick", function() edit(function(d) table.remove(d.rows, idx) end) end)
		else
			row:Hide()
		end
	end
	if not P.note.edit:HasFocus() then P.note:SetText(a.note or "") end
	P.note:SetEnabled(editing)
end

UI.AddTab("assign", "Assignments", build, refresh)

-- Team tab: the raid's eight groups on the left (the raid as it is, or a saved layout; click two players to swap them,
-- sort by class order, save / apply layouts, split into two raids, a role per player), and on the right the raid log
-- (Start log / Stop log / Assign log) and the list of team names a log can be assigned to.
local ADDON, X = ...
local K, UI = X.K, X.UI

local P               -- the panel
local view = "raid"   -- "raid" or a layout name
local selected = nil  -- the first player clicked (name): players may move while one is selected
local pickedTeam = nil -- the team name picked in the list
-- the same for Start log (here and in the Raid tab)
function UI.PickedTeam()
	return pickedTeam and X.Contains(X.TeamNames(), pickedTeam) and pickedTeam or nil
end

local function canMove() return IsInRaid() and X.CanLead() end

local function currentLayout()
	if view == "raid" then return nil end
	return X.GetLayout(view)
end
local function groupsShown()
	if view == "raid" then return X.CurrentGroups() end
	local l = currentLayout()
	if not l then view = "raid" return X.CurrentGroups() end
	local g = {}
	for i = 1, 8 do g[i] = X.Copy(l.groups[i] or {}) end
	return g
end
-- changes the shown layout: fn(groups) changes a copy, which is saved
local function editLayout(fn)
	local l = currentLayout()
	if not l then return end
	local groups = {}
	for i = 1, 8 do groups[i] = X.Copy(l.groups[i] or {}) end
	fn(groups)
	X.SaveLayout(l.name, groups, X.UpdatedSplit(l.split, groups))
end
local function removeFrom(groups, name)
	for g = 1, 8 do
		local i = X.Contains(groups[g], name)
		if i then table.remove(groups[g], i) return g, i end
	end
end

-- [[ a player's menu ]] the role (for splitting the raid), and in a layout: take them out
local function playerMenu(slot, name)
	local items = {{text = X.Short(name), isTitle = true}}
	local set = X.RoleOf(name)
	for _, r in ipairs(X.ROLES) do
		items[#items + 1] = {text = X.ROLE_NAMES[r], checked = set == r, func = function() X.SetRole(name, r) end}
	end
	items[#items + 1] = {text = "No role set (the game or the class decides)", checked = set == nil, func = function() X.SetRole(name, nil) end}
	if view ~= "raid" then
		items[#items + 1] = {text = "Take out of this layout", func = function()
			editLayout(function(groups) removeFrom(groups, name) end)
			UI.Refresh(true)
		end}
	end
	K.Menu(slot, items)
end

local function slotClicked(slot, g, i, name, button)
	if button == "RightButton" then
		selected = nil
		if name then playerMenu(slot, name) end
		UI.Refresh(true)
		return
	end
	if view == "raid" and not canMove() then
		X.Print("you need to be raid leader or assistant to move players")
		return
	end
	if not selected then
		if name then
			selected = name
		elseif view ~= "raid" then
			-- an empty place in a layout: pick a raid member who is not in it yet
			local l = currentLayout()
			local inLayout = {}
			for h = 1, 8 do for _, n in ipairs(l and l.groups[h] or {}) do inLayout[n] = true end end
			local items = {{text = "Put into group " .. g, isTitle = true}}
			for _, m in ipairs(X.Raid()) do
				if not inLayout[m.name] then
					items[#items + 1] = {text = X.ColorName(m.name, m.class), func = function()
						editLayout(function(groups) if #groups[g] < 5 then table.insert(groups[g], m.name) end end)
						UI.Refresh(true)
					end}
				end
			end
			if #items == 1 then items[2] = {text = "everyone in the raid is in this layout", disabled = true} end
			K.Menu(slot, items)
		end
		UI.Refresh(true)
		return
	end
	local a = selected
	selected = nil
	if a == name then UI.Refresh(true) return end
	if view == "raid" then
		X.SwapInRaid(a, name, g)
	else
		editLayout(function(groups)
			local ga, ia, gb, ib
			for h = 1, 8 do
				local at = X.Contains(groups[h], a)
				if at then ga, ia = h, at end
				at = name and X.Contains(groups[h], name)
				if at then gb, ib = h, at end
			end
			if not ga then return end
			if ib then
				groups[ga][ia], groups[gb][ib] = name, a
			elseif not name and (ga == g or #groups[g] < 5) then
				table.remove(groups[ga], ia)
				table.insert(groups[g], a)
			end
		end)
	end
	UI.Refresh(true)
end

-- [[ class order editor ]]
local orderBox
local function openClassOrder(anchor)
	if not orderBox then
		orderBox = K.Panel(P, 190, 9 * 22 + 62, K.colors.bg)
		orderBox:SetFrameStrata("DIALOG")
		orderBox:EnableMouse(true)
		orderBox.title = K.Label(orderBox, "Class order inside groups", "GameFontNormal")
		orderBox.title:SetPoint("TOPLEFT", 8, -6)
		orderBox.rows = {}
		for i = 1, 9 do
			local row = CreateFrame("Frame", nil, orderBox)
			row:SetSize(176, 20)
			row:SetPoint("TOPLEFT", 8, -24 - (i - 1) * 22)
			row.label = K.Label(row, "")
			row.label:SetPoint("LEFT")
			row.up = K.Button(row, "Up", 40, 18)
			row.up:SetPoint("RIGHT", -48, 0)
			row.down = K.Button(row, "Down", 44, 18)
			row.down:SetPoint("RIGHT")
			orderBox.rows[i] = row
		end
		local reset = K.Button(orderBox, "Default", 70, 22, function() X.SetClassOrder(nil) orderBox.draw() end)
		reset:SetPoint("BOTTOMLEFT", 8, 8)
		local done = K.Button(orderBox, "Done", 70, 22, function() orderBox:Hide() UI.Refresh(true) end)
		done:SetPoint("BOTTOMRIGHT", -8, 8)
	end
	function orderBox.draw()
		local order = X.ClassOrder()
		for i, row in ipairs(orderBox.rows) do
			local c = order[i]
			row.label:SetText(i .. ". |cff" .. X.ClassHex(c) .. (X.CLASS_NAMES[c] or c) .. "|r")
			row.up:SetEnabled(i > 1)
			row.down:SetEnabled(i < #order)
			row.up:SetScript("OnClick", function() order[i], order[i - 1] = order[i - 1], order[i] X.SetClassOrder(order) orderBox.draw() end)
			row.down:SetScript("OnClick", function() order[i], order[i + 1] = order[i + 1], order[i] X.SetClassOrder(order) orderBox.draw() end)
		end
	end
	orderBox.draw()
	orderBox:ClearAllPoints()
	orderBox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
	orderBox:Show()
end

-- [[ the raid log line ]]
local function logText()
	local log = X.ActiveLog()
	local combat = X.IsCombatLogging and X.IsCombatLogging()
	local cl = "Combat log: " .. (combat and "|cff33ff33on|r" or "|cff999999off|r")
	if not log then
		return "|cff999999No log running.|r Press Start log when the raid begins.\n" .. cl
	end
	return "|cff33ff33Log running|r for " .. X.Clock(X.LogDuration(log)) .. (log.zone and ("  (" .. log.zone .. ")") or "") ..
		"\nTeam: " .. (log.team and ("|cffffd100" .. log.team .. "|r") or "|cff999999none yet - pick one below, then Assign log|r") ..
		"\n" .. cl
end

local function addTeam()
	local name = X.AddTeamName(P.teamBox:GetText())
	if name then
		pickedTeam = name
		P.teamBox:SetText("")
		P.teamBox:ClearFocus()
	end
	UI.Refresh(true)
end

-- [[ build ]]
local RX, RW = 648, 232 -- the right-hand column
local function build(panel)
	P = panel
	-- top bar
	P.viewBtn = K.Button(P, "View: the raid now", 150, 22, function(self)
		local items = {{text = "The raid now", func = function() view = "raid" selected = nil UI.Refresh(true) end, checked = view == "raid"}}
		for _, l in ipairs(X.Layouts()) do
			items[#items + 1] = {text = "Layout: " .. l.name, func = function() view = l.name selected = nil UI.Refresh(true) end, checked = view == l.name}
		end
		K.Menu(self, items)
	end)
	P.viewBtn:SetPoint("TOPLEFT", 0, 0)
	P.sortBtn = K.Button(P, "Sort by class", 100, 22, function()
		if view == "raid" then X.SortRaidGroups()
		else editLayout(function(groups) local s = X.SortedGroups(groups) for g = 1, 8 do groups[g] = s[g] end end) end
		UI.Refresh(true)
	end)
	P.sortBtn:SetPoint("LEFT", P.viewBtn, "RIGHT", 6, 0)
	K.Tooltip(P.sortBtn, "Sort by class", "Orders the players inside each group by the class order (nobody changes group). On the raid it moves players: you need raid leader or assistant. The player at the top of the raid list stays first in their group.")
	P.applyBtn = K.Button(P, "Apply to raid", 100, 22, function()
		if currentLayout() then X.ApplyLayout(view, false) end
		UI.Refresh(true)
	end)
	K.Tooltip(P.applyBtn, "Apply to raid", "Moves everyone in the raid into this layout's groups and order (raid leader or assistant). Players not in the layout stay where they are unless they must make room.")
	P.saveBtn = K.Button(P, "Save as layout", 110, 22, function()
		K.Ask("Name for this layout", X.FreeLayoutName(), false, function(name)
			name = X.Trim(name)
			local function save()
				if X.SaveLayout(name, X.CurrentGroups()) then view, selected = name, nil end
				UI.Refresh(true)
			end
			if not X.GetLayout(name) then save() return end
			UI.Confirm("There is a layout '" .. name .. "' already. Replace it?", "Replace", save, "Keep it", function()
				X.Print("the layout was not saved, '" .. name .. "' stays as it was")
			end)
		end, "Save")
	end)
	P.delBtn = K.Button(P, "Delete", 60, 22, function()
		local l = currentLayout()
		if not l then return end
		UI.Confirm("Delete the layout '" .. l.name .. "'?", "Delete", function()
			X.DeleteLayout(l.name)
			view = "raid"
			UI.Refresh(true)
		end)
	end)
	P.orderBtn = K.Button(P, "Class order", 86, 22, function(self) openClassOrder(self) end)

	-- the eight groups
	P.boxes = {}
	for g = 1, 8 do
		local box = K.Panel(P, 152, 120)
		local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
		box:SetPoint("TOPLEFT", col * 158, -32 - row * 126)
		box.title = K.Label(box, "Group " .. g, "GameFontNormalSmall")
		box.title:SetPoint("TOPLEFT", 6, -4)
		box.slots = {}
		for i = 1, 5 do
			local s = K.Flat(box, 144, 18, true)
			s:SetPoint("TOPLEFT", 4, -18 - (i - 1) * 20)
			s:SetScript("OnClick", function(self, button) slotClicked(self, g, i, self.name, button) end)
			box.slots[i] = s
		end
		P.boxes[g] = box
	end
	P.info = K.Label(P, "", "GameFontHighlightSmall")
	P.info:SetPoint("TOPLEFT", 0, -292)
	P.info:SetWidth(630)
	P.help = K.Label(P, "", "GameFontDisableSmall")
	P.help:SetPoint("TOPLEFT", 0, -310)
	P.help:SetWidth(630)
	-- splitting a 20-player raid into two 10-player raids
	P.splitBtn = K.Button(P, "Split into two raids...", 170, 22, function(self)
		local items = {{text = "Who leads the second raid?", isTitle = true}}
		local raid = X.Raid()
		table.sort(raid, function(a, b)
			if (a.rank or 0) ~= (b.rank or 0) then return (a.rank or 0) > (b.rank or 0) end
			return a.name < b.name
		end)
		for _, m in ipairs(raid) do
			if m.name ~= X.Me() then
				local tag = (m.rank == 2 and "  |cffffd100leader|r") or (m.rank == 1 and "  |cffaaaaaaassist|r") or ""
				items[#items + 1] = {text = X.ColorName(m.name, m.class) .. tag, func = function()
					view = X.SaveSplit(m.name) or view
					selected = nil
					UI.Refresh(true)
				end}
			end
		end
		if #items == 1 then items[2] = {text = "you are not in a raid", disabled = true} end
		K.Menu(self, items)
	end)
	P.splitBtn:SetPoint("TOPLEFT", 0, -346)
	K.Tooltip(P.splitBtn, "Split into two raids", "Makes a layout of two equally strong raids: tanks, healers and damage dealers spread evenly, classes spread, strength balanced from the fight reports in your logs. You stay in raid 1 (the first groups), the player you pick leads raid 2 (the groups after them). Roles: right-click a player.")
	P.stopBtn = K.Button(P, "Stop moving", 100, 22, function() X.StopMover() end)
	P.stopBtn:SetPoint("LEFT", P.splitBtn, "RIGHT", 8, 0)
	P.splitInfo = K.Label(P, "", "GameFontHighlightSmall")
	P.splitInfo:SetPoint("TOPLEFT", 0, -376)
	P.splitInfo:SetWidth(630)

	-- right side: the raid log
	P.logTitle = K.Label(P, "Raid log", "GameFontNormal")
	P.logTitle:SetPoint("TOPLEFT", RX, 0)
	P.logInfo = K.Label(P, "", "GameFontHighlightSmall")
	P.logInfo:SetPoint("TOPLEFT", RX, -18)
	P.logInfo:SetWidth(RW)
	P.startBtn = K.Button(P, "Start log", 72, 22, function() X.StartLog(UI.PickedTeam()) UI.Refresh(true) end)
	P.startBtn:SetPoint("TOPLEFT", RX, -66)
	K.Tooltip(P.startBtn, "Start log", "Starts a raid log on this computer: bosses, loot, who was there and how long. Also turns the game's combat log on (for Warcraft Logs). A team picked in the list below gets the log at once. It runs until you press Stop log, even if you leave the raid.")
	P.stopLogBtn = K.Button(P, "Stop log", 72, 22, function() X.StopLog() UI.Refresh(true) end)
	P.stopLogBtn:SetPoint("LEFT", P.startBtn, "RIGHT", 4, 0)
	P.assignBtn = K.Button(P, "Assign log", 80, 22, function()
		if pickedTeam then X.AssignLog(pickedTeam) end
		UI.Refresh(true)
	end)
	P.assignBtn:SetPoint("LEFT", P.stopLogBtn, "RIGHT", 4, 0)
	K.Tooltip(P.assignBtn, "Assign log", "Puts the running log under the team picked in the list. Everything since Start log counts for that team.")
	-- the duration ticks while the tab is open
	local since = 0
	P:SetScript("OnUpdate", function(_, dt)
		since = since + (dt or 0)
		if since < 1 then return end
		since = 0
		if X.ActiveLog() then P.logInfo:SetText(logText()) end
	end)

	-- right side: team names
	P.teamTitle = K.Label(P, "Teams", "GameFontNormal")
	P.teamTitle:SetPoint("TOPLEFT", RX, -100)
	P.teamHint = K.Label(P, "Pick a team, then Start log or Assign log.", "GameFontDisableSmall")
	P.teamHint:SetPoint("TOPLEFT", RX, -116)
	P.teamHint:SetWidth(RW)
	P.teamList = K.List(P, RW, 256, 18, function(row, item)
		row:SetLabel(item.text)
		row:SetSelected(pickedTeam == item.name)
		row:SetScript("OnClick", function()
			pickedTeam = item.name
			UI.Refresh(true)
		end)
	end)
	P.teamList:SetPoint("TOPLEFT", RX, -132)
	P.teamBox = K.Edit(P, 150, function() addTeam() end)
	P.teamBox:SetPoint("TOPLEFT", RX + 4, -396)
	P.addBtn = K.Button(P, "Add", 70, 22, addTeam)
	P.addBtn:SetPoint("TOPLEFT", RX + 162, -395)
	K.Tooltip(P.addBtn, "Add", "Type a team name (\"Xn raid\", \"PUG\") in the box and press Add.")
	P.renameBtn = K.Button(P, "Rename", 76, 22, function()
		local old = pickedTeam
		if not old then return end
		K.Ask("New name for '" .. old .. "' (its logs move along)", old, false, function(v)
			if X.RenameTeam(old, v) then pickedTeam = X.Trim(v) end
			UI.Refresh(true)
		end, "Rename")
	end)
	P.renameBtn:SetPoint("TOPLEFT", RX, -424)
	P.removeBtn = K.Button(P, "Remove", 76, 22, function()
		local name = pickedTeam
		if not name then return end
		local n = #X.Logs(name)
		if n == 0 then
			X.RemoveTeamName(name)
			pickedTeam = nil
			UI.Refresh(true)
			return
		end
		UI.Confirm("'" .. name .. "' is on " .. n .. " log" .. (n == 1 and "" or "s") .. ". Take the name off the list and off " ..
			(n == 1 and "that log (the log stays)?" or "those logs (the logs stay)?"), "Remove", function()
			X.RemoveTeamName(name, true)
			pickedTeam = nil
			UI.Refresh(true)
		end)
	end)
	P.removeBtn:SetPoint("LEFT", P.renameBtn, "RIGHT", 4, 0)
end

-- one player's place in a group
local function slotText(name, m, raidView, raidMap)
	local class = (m and m.class) or X.ClassOf(name)
	local role = X.SplitRole(name, raidMap)
	local text = X.ClassIcon(class, 14) .. " " .. X.ColorName(name, class)
	if role == "tank" or role == "healer" then text = text .. " " .. X.RoleIcon(role, 12) end
	if not raidView and not m then return X.ClassIcon(class, 14) .. " |cff777777" .. X.Short(name) .. "|r" end
	if m and not m.online then text = text .. " |cff777777offline|r" end
	if m and m.rank == 2 then text = text .. " |cffffd100L|r" elseif m and m.rank == 1 then text = text .. " |cffaaaaaaA|r" end
	return text
end

local function refresh()
	local raidMap = X.RaidByName()
	local inRaid = IsInRaid()
	local lead = canMove()
	if view ~= "raid" and not currentLayout() then view = "raid" end
	-- top bar: the buttons close up around the ones that are hidden
	P.viewBtn:SetText(view == "raid" and "View: the raid now" or ("Layout: " .. view))
	local layoutView = view ~= "raid"
	P.applyBtn:SetShown(layoutView)
	P.delBtn:SetShown(layoutView)
	P.saveBtn:SetShown(not layoutView and inRaid)
	P.sortBtn:SetEnabled(layoutView or lead)
	P.applyBtn:SetEnabled(lead)
	local last = P.sortBtn
	for _, b in ipairs({P.applyBtn, P.saveBtn, P.delBtn, P.orderBtn}) do
		if b == P.orderBtn or b:IsShown() then
			b:ClearAllPoints()
			b:SetPoint("LEFT", last, "RIGHT", 6, 0)
			last = b
		end
	end
	-- groups
	local groups = groupsShown()
	local present = false
	for g = 1, 8 do if selected and X.Contains(groups[g], selected) then present = true end end
	if not present then selected = nil end
	for g = 1, 8 do
		local box = P.boxes[g]
		for i = 1, 5 do
			local s = box.slots[i]
			local name = groups[g][i]
			s.name = name
			s:SetLabel(name and slotText(name, raidMap[name], view == "raid", raidMap) or "|cff444444-|r")
			s:SetSelected(name ~= nil and name == selected)
		end
	end
	-- info line
	if X.MoverWaitsFor() then
		P.info:SetText("|cffffd100Waiting to move players:|r in combat: " .. X.MoverWaitsFor() .. ". It goes on after the fight.")
	elseif X.MoverBusy() then
		P.info:SetText("|cffffd100Moving players...|r round " .. X.MoverRound() .. " (stops after " .. X.MOVER_MAX_ROUNDS .. " at most)")
	elseif view == "raid" then
		P.info:SetText(inRaid and (GetNumGroupMembers() .. " players in the raid") or "|cff999999You are not in a raid. Pick a layout to plan one.|r")
	else
		local count, missing = 0, 0
		for g = 1, 8 do for _, n in ipairs(groups[g]) do count = count + 1 if inRaid and not raidMap[n] then missing = missing + 1 end end end
		P.info:SetText("Layout '" .. view .. "': " .. count .. " players" .. (missing > 0 and (", |cffff7777" .. missing .. " not in the raid|r") or ""))
	end
	if view == "raid" then
		P.help:SetText(lead and "Click a player, then another player or an empty place: they swap. Right-click a player for their role (for splitting the raid)."
			or "Moving players needs raid leader or assistant. Right-click a player for their role (for splitting the raid).")
	else
		P.help:SetText("Click two places to swap them, or an empty place to add a raid member. Right-click: role, or take out. Apply to raid moves everyone (raid leader or assistant).")
	end
	P.stopBtn:SetShown(X.MoverBusy())
	P.splitBtn:SetShown(inRaid)
	local l = currentLayout()
	P.splitInfo:SetText(l and l.split and X.SplitText(l.split) or "")

	-- the raid log
	local log = X.ActiveLog()
	P.logInfo:SetText(logText())
	P.startBtn:SetEnabled(log == nil)
	P.stopLogBtn:SetEnabled(log ~= nil)
	-- team names
	local names = X.TeamNames()
	if pickedTeam and not X.Contains(names, pickedTeam) then pickedTeam = nil end
	P.assignBtn:SetEnabled(log ~= nil and pickedTeam ~= nil)
	P.renameBtn:SetEnabled(pickedTeam ~= nil)
	P.removeBtn:SetEnabled(pickedTeam ~= nil)
	local items = {}
	for _, name in ipairs(names) do
		local n = #X.Logs(name)
		local text = name .. (n > 0 and ("  |cff999999" .. n .. " log" .. (n == 1 and "" or "s") .. "|r") or "")
		if log and log.team == name then text = text .. "  |cff33ff33running|r" end
		items[#items + 1] = {name = name, text = text}
	end
	P.teamList:SetItems(items, "No teams yet. Type a name below and press Add.")
end

X.On("XNRT_LAYOUTS", function() UI.Refresh() end)
UI.AddTab("team", "Team", build, refresh)

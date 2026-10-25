-- Roster tab: the eight raid groups (the raid as it is, or a saved layout), click two players to swap them, sort every
-- group by the class order, save / apply layouts; on the right the team's members and the sign-ups.
local ADDON, X = ...
local K, UI = X.K, X.UI

local P -- the panel
local view = "raid"   -- "raid" or a layout name
local selected = nil  -- {g, i, name}
local picked = nil    -- a name picked in the right-hand list
local side = "members"

local function team() return X.Team() end
local function canEdit() local t = team() return t and X.IsLead(t) end

local function currentLayout()
	for _, l in ipairs(X.Layouts(team())) do if l.name == view then return l end end
	return nil
end
local function groupsShown()
	if view == "raid" then return X.CurrentGroups() end
	local l = currentLayout()
	if not l then view = "raid" return X.CurrentGroups() end
	local g = {}
	for i = 1, 8 do g[i] = X.Copy(l.groups[i] or {}) end
	return g
end

-- edits the shown layout: fn(groups) changes a copy
local function editLayout(fn)
	local l = currentLayout()
	if not l or not canEdit() then return end
	local groups = {}
	for i = 1, 8 do groups[i] = X.Copy(l.groups[i] or {}) end
	fn(groups)
	X.SaveLayout(team(), l.name, groups)
end
local function removeFrom(groups, name)
	for g = 1, 8 do
		local i = X.Contains(groups[g], name)
		if i then table.remove(groups[g], i) return g, i end
	end
end

local function slotClicked(g, i, name, button)
	if not canEdit() then return end
	if button == "RightButton" then
		if view ~= "raid" and name then editLayout(function(groups) removeFrom(groups, name) end) end
		selected = nil
		UI.Refresh(true)
		return
	end
	if view ~= "raid" and picked then
		-- put the picked player here (the one here goes where the picked one was, or out of the layout)
		local who = picked
		editLayout(function(groups)
			local fromG, fromI = removeFrom(groups, who)
			local here = groups[g][i]
			if here then
				groups[g][i] = who
				if fromG then table.insert(groups[fromG], math.min(fromI, #groups[fromG] + 1), here) end
			elseif #groups[g] < 5 then
				table.insert(groups[g], who)
			end
		end)
		picked = nil
		UI.Refresh(true)
		return
	end
	if not selected then
		if name then selected = {g = g, i = i, name = name} end
		UI.Refresh(true)
		return
	end
	local a = selected
	selected = nil
	if a.g == g and a.i == i then UI.Refresh(true) return end
	if view == "raid" then
		-- the raid as wanted: the two swapped (or the first moved into the empty slot)
		local groups = X.CurrentGroups()
		local ia = X.Contains(groups[a.g], a.name)
		if name then
			local ib = X.Contains(groups[g], name)
			groups[a.g][ia], groups[g][ib] = name, a.name
		else
			table.remove(groups[a.g], ia)
			table.insert(groups[g], a.name)
		end
		X.ApplyGroups(groups)
	else
		editLayout(function(groups)
			local ia = X.Contains(groups[a.g], a.name)
			if not ia then return end
			if name then
				local ib = X.Contains(groups[g], name)
				groups[a.g][ia], groups[g][ib] = name, a.name
			elseif #groups[g] < 5 then
				table.remove(groups[a.g], ia)
				table.insert(groups[g], a.name)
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
			row.up:SetPoint("RIGHT", -44, 0)
			row.down = K.Button(row, "Down", 44, 18)
			row.down:SetPoint("RIGHT")
			orderBox.rows[i] = row
		end
		local done = K.Button(orderBox, "Done", 70, 22, function() orderBox:Hide() end)
		done:SetPoint("BOTTOMRIGHT", -8, 8)
	end
	local function draw()
		local order = X.ClassOrder(team())
		for i, row in ipairs(orderBox.rows) do
			local c = order[i]
			row.label:SetText(i .. ". |cff" .. X.ClassHex(c) .. (X.CLASS_NAMES[c] or c) .. "|r")
			row.up:SetEnabled(i > 1 and canEdit())
			row.down:SetEnabled(i < #order and canEdit())
			row.up:SetScript("OnClick", function() order[i], order[i - 1] = order[i - 1], order[i] X.SetClassOrder(team(), order) draw() end)
			row.down:SetScript("OnClick", function() order[i], order[i + 1] = order[i + 1], order[i] X.SetClassOrder(team(), order) draw() end)
		end
	end
	draw()
	orderBox:ClearAllPoints()
	orderBox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
	orderBox:Show()
end

-- [[ build ]]
local function build(panel)
	P = panel
	-- top bar
	P.viewBtn = K.Button(P, "View: raid now", 170, 22, function(self)
		local items = {{text = "The raid now", func = function() view = "raid" selected = nil UI.Refresh(true) end, checked = view == "raid"}}
		for _, l in ipairs(X.Layouts(team())) do
			items[#items + 1] = {text = "Layout: " .. l.name, func = function() view = l.name selected = nil UI.Refresh(true) end, checked = view == l.name}
		end
		K.Menu(self, items)
	end)
	P.viewBtn:SetPoint("TOPLEFT", 0, 0)
	P.sortBtn = K.Button(P, "Sort groups by class", 150, 22, function()
		if view == "raid" then X.SortRaidGroups()
		else editLayout(function(groups) local s = X.SortedGroups(groups, team()) for g = 1, 8 do groups[g] = s[g] end end) end
	end)
	P.sortBtn:SetPoint("LEFT", P.viewBtn, "RIGHT", 6, 0)
	K.Tooltip(P.sortBtn, "Sort groups by class", "Orders the players inside each group by the class order (nobody changes group). In the raid view it moves players - you need to be raid leader or assistant.")
	P.applyBtn = K.Button(P, "Apply to raid", 110, 22, function()
		local l = currentLayout()
		if l then X.ApplyLayout(l, false) end
	end)
	P.applyBtn:SetPoint("LEFT", P.sortBtn, "RIGHT", 6, 0)
	K.Tooltip(P.applyBtn, "Apply to raid", "Moves everyone in the raid into this layout's groups and order. Players not in the layout stay where they are.")
	P.saveBtn = K.Button(P, "Save raid as layout", 140, 22, function()
		K.Ask("Name for this layout", "Layout " .. (#X.Layouts(team()) + 1), false, function(name)
			name = X.Trim(name)
			if name == "" then return end
			X.SaveLayout(team(), name, X.CurrentGroups())
			view = name
			UI.Refresh(true)
		end, "Save")
	end)
	P.saveBtn:SetPoint("LEFT", P.applyBtn, "RIGHT", 6, 0)
	P.newBtn = K.Button(P, "New layout", 90, 22, function()
		K.Ask("Name for the new layout", "", false, function(name)
			name = X.Trim(name)
			if name == "" then return end
			local groups = {}
			for g = 1, 8 do groups[g] = {} end
			X.SaveLayout(team(), name, groups)
			view = name
			UI.Refresh(true)
		end, "Create")
	end)
	P.newBtn:SetPoint("LEFT", P.saveBtn, "RIGHT", 6, 0)
	P.delBtn = K.Button(P, "Delete", 64, 22, function()
		local l = currentLayout()
		if not l then return end
		K.Ask("Delete layout '" .. l.name .. "'? Type yes:", "", false, function(v)
			if v:lower() == "yes" then X.DeleteLayout(team(), l.name) view = "raid" UI.Refresh(true) end
		end, "Delete")
	end)
	P.delBtn:SetPoint("LEFT", P.newBtn, "RIGHT", 6, 0)
	P.orderBtn = K.Button(P, "Class order", 90, 22, function(self) openClassOrder(self) end)
	P.orderBtn:SetPoint("LEFT", P.delBtn, "RIGHT", 6, 0)

	-- groups
	P.boxes = {}
	for g = 1, 8 do
		local box = K.Panel(P, 152, 120)
		local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
		box:SetPoint("TOPLEFT", col * 158, -32 - row * 126)
		box.title = K.Label(box, "Group " .. g, "GameFontNormalSmall")
		box.title:SetPoint("TOPLEFT", 6, -4)
		box.slots = {}
		for i = 1, 5 do
			local s = K.Flat(box, 144, 18)
			s:SetPoint("TOPLEFT", 4, -18 - (i - 1) * 20)
			s:SetScript("OnClick", function(self, button) slotClicked(g, i, self.name, button) end)
			box.slots[i] = s
		end
		P.boxes[g] = box
	end
	P.info = K.Label(P, "", "GameFontHighlightSmall")
	P.info:SetPoint("TOPLEFT", 0, -290)
	P.info:SetWidth(620)
	P.help = K.Label(P, "", "GameFontDisableSmall")
	P.help:SetPoint("TOPLEFT", 0, -312)
	P.help:SetWidth(620)
	P.stopBtn = K.Button(P, "Stop moving", 100, 20, function() X.StopMover() end)
	P.stopBtn:SetPoint("TOPLEFT", 0, -340)
	-- splitting a 20-player raid into two 10-player raids
	P.splitBtn = K.Button(P, "Split into two raids...", 170, 22, function(self)
		local t = team()
		local items = {{text = "Who leads the second raid?", isTitle = true}}
		local raid = X.Raid()
		table.sort(raid, function(a, b)
			local ra, rb = X.ROLE_RANK[X.Role(t, a.name)], X.ROLE_RANK[X.Role(t, b.name)]
			if ra ~= rb then return ra > rb end
			return a.name < b.name
		end)
		for _, m in ipairs(raid) do
			if m.name ~= X.Me() then
				local role = X.Role(t, m.name)
				items[#items + 1] = {text = X.ColorName(m.name, m.class) .. (role ~= "raider" and ("  |cff66ccff" .. role .. "|r") or ""), func = function()
					local name = X.SaveSplit(t, m.name)
					view = name
					selected = nil
					UI.Refresh(true)
				end}
			end
		end
		if #items == 1 then items[2] = {text = "you are not in a raid", disabled = true} end
		K.Menu(self, items)
	end)
	P.splitBtn:SetPoint("TOPLEFT", 0, -372)
	K.Tooltip(P.splitBtn, "Split into two raids", "Makes a layout of two equally strong raids: tanks, healers and damage dealers spread evenly, classes spread, strength balanced from the fight reports. You stay in raid 1 (groups 1-2), the player you pick leads raid 2 (groups 3-4). Apply it, then groups 3-4 leave and their leader invites them (Tools > Invites).")
	P.splitInfo = K.Label(P, "", "GameFontHighlightSmall")
	P.splitInfo:SetPoint("TOPLEFT", 0, -402)
	P.splitInfo:SetWidth(620)

	-- right side: members / sign-ups
	local rx = 640
	P.membersTab = K.Flat(P, 116, 20)
	P.membersTab:SetPoint("TOPLEFT", rx, -32)
	P.membersTab:SetLabel("Members")
	P.membersTab:SetScript("OnClick", function() side = "members" UI.Refresh(true) end)
	P.signupTab = K.Flat(P, 116, 20)
	P.signupTab:SetPoint("LEFT", P.membersTab, "RIGHT", 4, 0)
	P.signupTab:SetLabel("Sign-ups")
	P.signupTab:SetScript("OnClick", function() side = "signups" UI.Refresh(true) end)
	P.signupTitle = K.Label(P, "", "GameFontDisableSmall")
	P.signupTitle:SetPoint("TOPLEFT", rx, -56)
	P.signupTitle:SetWidth(236)
	P.list = K.List(P, 236, 322, 18, function(row, item)
		row:SetLabel(item.text)
		row:SetSelected(picked == item.name)
		row:SetScript("OnClick", function(_, button)
			if button == "RightButton" then
				if item.menu and canEdit() then K.Menu(row, item.menu()) end
				return
			end
			picked = (picked ~= item.name) and item.name or nil
			UI.Refresh(true)
		end)
	end)
	P.list:SetPoint("TOPLEFT", rx, -88)
	-- buttons under the list
	P.addMember = K.Button(P, "Add...", 76, 20, function()
		K.Ask("Add a player (name, class)", "", false, function(v)
			X.ImportMembers(team(), v)
		end, "Add")
	end)
	P.importMembers = K.Button(P, "Paste list...", 100, 20, function()
		K.Ask("One player per line: name, class, main (for alts), note", "", true, function(v)
			local n = X.ImportMembers(team(), v)
			X.Print(n .. " players added or changed")
		end, "Import")
	end)
	P.addMember:SetPoint("TOPLEFT", rx, -416)
	P.importMembers:SetPoint("LEFT", P.addMember, "RIGHT", 4, 0)
	P.calendarBtn = K.Button(P, "From calendar", 112, 20, function(self)
		local items = {}
		for _, e in ipairs(X.CalendarEvents()) do
			items[#items + 1] = {text = string.format("%02d/%02d %02d:%02d  %s", e.month or 0, e.day, e.hour, e.minute, e.title), func = function() X.ImportCalendarEvent(e) end}
		end
		if #items == 0 then items[1] = {text = "no events in the next two weeks", disabled = true} end
		K.Menu(self, items)
	end)
	P.pasteBtn = K.Button(P, "Paste...", 76, 20, function()
		K.Ask("Paste the sign-ups (one player per line; class and 'bench' / 'tentative' / 'absent' words are understood)", "", true, function(v)
			local n = X.ImportSignupText(v)
			if n then X.Print(n .. " sign-ups read") end
		end, "Read")
	end)
	P.inviteBtn = K.Button(P, "Invite", 64, 20, function(self)
		K.Menu(self, {
			{text = "Invite: yes", func = function() X.InviteNames(X.SignupNames({yes = true})) end},
			{text = "Invite: yes + maybe", func = function() X.InviteNames(X.SignupNames({yes = true, maybe = true})) end},
			{text = "Invite: yes + maybe + bench", func = function() X.InviteNames(X.SignupNames({yes = true, maybe = true, bench = true})) end},
		})
	end)
	P.layoutFromSignups = K.Button(P, "Make a layout from the sign-ups", 236, 20, function()
		local names = X.SignupNames({yes = true})
		local groups = X.AutoLayout(names, team())
		local s = X.Signups()
		local name = (s and s.title or "Sign-ups") .. " groups"
		X.SaveLayout(team(), name, groups)
		view = name
		UI.Refresh(true)
	end)
	P.calendarBtn:SetPoint("TOPLEFT", rx, -416)
	P.pasteBtn:SetPoint("LEFT", P.calendarBtn, "RIGHT", 4, 0)
	P.inviteBtn:SetPoint("LEFT", P.pasteBtn, "RIGHT", 4, 0)
	P.layoutFromSignups:SetPoint("TOPLEFT", rx, -440)
end

local function memberMenu(name)
	return function()
		local t = team()
		local m = X.Members(t)[name] or {}
		local items = {{text = X.Short(name), isTitle = true},
			{text = "Set main (this is an alt)...", func = function()
				K.Menu(P.list, UI.PlayerMenuItems(function(main) X.SetMember(t, name, {main = main, class = m.class or X.ClassOf(name)}) end))
			end},
			{text = "Note...", func = function() K.Ask("Note for " .. X.Short(name), m.note or "", false, function(v) X.SetMember(t, name, {note = X.Trim(v), class = m.class or X.ClassOf(name)}) end) end},
		}
		if m.main then items[#items + 1] = {text = "Not an alt any more", func = function() X.SetMember(t, name, {main = false}) end} end
		local roleItems = {}
		for _, r in ipairs({"tank", "healer", "dps"}) do
			roleItems[#roleItems + 1] = {text = X.ROLE_NAMES[r], checked = X.RoleOf(name, t) == r, func = function() X.SetMember(t, name, {role = r, class = m.class or X.ClassOf(name)}) end}
		end
		items[#items + 1] = {text = "Role (" .. X.ROLE_NAMES[X.RoleOf(name, t)] .. ")...", func = function() K.Menu(P.list, roleItems) end}
		local classItems = {}
		for _, c in ipairs(X.CLASSES) do classItems[#classItems + 1] = {text = "|cff" .. X.ClassHex(c) .. X.CLASS_NAMES[c] .. "|r", func = function() X.SetMember(t, name, {class = c}) end} end
		items[#items + 1] = {text = "Class...", func = function() K.Menu(P.list, classItems) end}
		items[#items + 1] = {text = "Remove from the team list", func = function() X.RemoveMember(t, name) end}
		return items
	end
end
local function signupMenu(name)
	return function()
		local items = {{text = X.Short(name), isTitle = true}}
		for _, s in ipairs({"yes", "maybe", "bench", "no"}) do
			items[#items + 1] = {text = X.STATUS_TEXT[s], func = function() X.SetSignupStatus(team(), name, s) end}
		end
		return items
	end
end

local function refresh()
	local t = team()
	local edit = canEdit()
	local raidMap = X.RaidByName()
	-- top bar
	P.viewBtn:SetText(view == "raid" and "View: the raid now" or ("Layout: " .. view))
	P.applyBtn:SetShown(view ~= "raid" and edit)
	P.delBtn:SetShown(view ~= "raid" and edit)
	-- the row of buttons closes up around the ones that are hidden
	P.saveBtn:ClearAllPoints()
	P.saveBtn:SetPoint("LEFT", (view ~= "raid" and edit) and P.applyBtn or (edit and P.sortBtn or P.viewBtn), "RIGHT", 6, 0)
	P.orderBtn:ClearAllPoints()
	P.orderBtn:SetPoint("LEFT", (view ~= "raid" and edit) and P.delBtn or (edit and P.newBtn or P.viewBtn), "RIGHT", 6, 0)
	for _, b in ipairs({P.sortBtn, P.saveBtn, P.newBtn}) do b:SetShown(edit) end
	-- groups
	local groups = groupsShown()
	for g = 1, 8 do
		local box = P.boxes[g]
		for i = 1, 5 do
			local s = box.slots[i]
			local name = groups[g][i]
			s.name = name
			if name then
				local m = raidMap[name]
				local class = (m and m.class) or X.ClassOf(name, t)
				local role = X.RoleOf(name, t)
				local text = X.ClassIcon(class, 14) .. " " .. X.ColorName(name, class) .. (role ~= "dps" and (" " .. X.RoleIcon(role, 12)) or "")
				if view ~= "raid" and not m then text = "|cff777777" .. X.Short(name) .. "|r" end
				if m and not m.online then text = text .. " |cff777777offline|r" end
				if m and m.rank == 2 then text = text .. " |cffffd100L|r" elseif m and m.rank == 1 then text = text .. " |cffaaaaaaA|r" end
				s:SetLabel(text)
			else
				s:SetLabel("|cff444444-|r")
			end
			s:SetSelected(selected and selected.g == g and selected.i == i)
		end
	end
	-- info line
	if X.MoverBusy() then
		P.info:SetText("|cffffd100Moving players...|r")
	elseif view == "raid" then
		P.info:SetText(IsInRaid() and (GetNumGroupMembers() .. " players in the raid") or "|cff999999You are not in a raid. Pick a layout to plan one.|r")
	else
		local count, missing = 0, 0
		for g = 1, 8 do for _, n in ipairs(groups[g]) do count = count + 1 if IsInRaid() and not raidMap[n] then missing = missing + 1 end end end
		P.info:SetText("Layout '" .. view .. "': " .. count .. " players" .. (missing > 0 and (", |cffff7777" .. missing .. " not in the raid|r") or ""))
	end
	P.stopBtn:SetShown(X.MoverBusy())
	P.splitBtn:SetShown(edit and IsInRaid())
	local l = view ~= "raid" and currentLayout()
	P.splitInfo:SetText(l and l.split and X.SplitText(l.split) or "")
	if not edit then
		P.help:SetText("You can look at everything; leaders and officers change it.")
	elseif view == "raid" then
		P.help:SetText("Click a player, then another player or an empty slot: they swap. You need raid leader or assistant to move players.")
	else
		P.help:SetText("Click two slots to swap them, right-click to take a player out. Pick a name on the right, then click a slot to put them there.")
	end
	-- right side
	P.membersTab:SetSelected(side == "members")
	P.signupTab:SetSelected(side == "signups")
	local items = {}
	if side == "members" then
		local names = {}
		local members = X.Members(t)
		for name in pairs(members) do names[#names + 1] = name end
		for name in pairs(raidMap) do if not members[name] then names[#names + 1] = name end end
		names = X.SortByClass(names, t, function(n) return (members[n] and members[n].class) or (raidMap[n] and raidMap[n].class) end)
		for _, name in ipairs(names) do
			local m = members[name] or {}
			local text = X.IconName(name, m.class or (raidMap[name] and raidMap[name].class))
			local role = X.RoleOf(name, t)
			if role ~= "dps" then text = text .. " " .. X.RoleIcon(role, 12) .. (role == "tank" and " |cffc69b6dtank|r" or " |cff33ff99healer|r") end
			if m.main then text = text .. " |cff999999alt of " .. X.Short(m.main) .. "|r" end
			if m.note then text = text .. " |cff777777" .. m.note .. "|r" end
			if raidMap[name] then text = "|cff33ff33+|r " .. text end
			items[#items + 1] = {name = name, text = text, menu = memberMenu(name)}
		end
		P.signupTitle:SetText("|cff33ff33+|r = in the raid. Right-click: role, main / alt, note, class.")
		P.list:SetItems(items, "No members yet - they are added when you raid together.")
	else
		local s = X.Signups(t)
		for _, v in ipairs(s and s.list or {}) do
			items[#items + 1] = {name = v.name, text = (X.STATUS_TEXT[v.status] or "") .. "  " .. X.ColorName(v.name, v.class or X.ClassOf(v.name, t)) .. (raidMap[v.name] and " |cff33ff33+|r" or ""), menu = signupMenu(v.name)}
		end
		local counts = {yes = 0, maybe = 0, bench = 0, no = 0}
		for _, v in ipairs(s and s.list or {}) do counts[v.status] = (counts[v.status] or 0) + 1 end
		P.signupTitle:SetText(s and ((s.title or "") .. "  " .. (s.when or "") .. "\n" .. counts.yes .. " yes, " .. counts.maybe .. " maybe, " .. counts.bench .. " bench, " .. counts.no .. " no") or "")
		P.list:SetItems(items, "No sign-ups. Read them from a calendar event or paste a list.")
	end
	local mem = side == "members"
	P.addMember:SetShown(mem and edit)
	P.importMembers:SetShown(mem and edit)
	P.calendarBtn:SetShown(not mem and edit)
	P.pasteBtn:SetShown(not mem and edit)
	P.inviteBtn:SetShown(not mem and edit)
	P.layoutFromSignups:SetShown(not mem and edit)
end

UI.AddTab("roster", "Roster", build, refresh)

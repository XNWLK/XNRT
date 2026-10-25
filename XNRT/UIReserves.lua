-- Reserves tab (soft reserve): pick the raid, click items of its loot list to reserve them (up to the team's number),
-- see everyone's reserves. Leaders and officers set the number, lock and clear. And the panel next to the loot window:
-- reserved items of an open corpse, give one to its reserver or roll among several.
local ADDON, X = ...
local K, UI = X.K, X.UI

local P
local raidKey

local function team() return X.Team() end
local function canEdit() local t = team() return t and X.IsLead(t) end
local function currentRaid()
	local list = X.RaidList(team())
	if not raidKey then
		local name, kind = GetInstanceInfo()
		local r = kind == "raid" and X.RaidForInstance(name)
		local up = X.UpNext(team())
		raidKey = (r and r.key) or (up and up.raid) or (list[1] and list[1].key)
	end
	for _, r in ipairs(list) do if r.key == raidKey then return r end end
	return list[1]
end
local function myItems(t, rk)
	if X.pendingReserve and X.pendingReserve.raid == rk then return X.pendingReserve.items, true end
	return X.Reserves(t, rk).list[X.Me()] or {}, false
end
local function itemLine(it)
	return X.ItemIcon(it.id, 14) .. " " .. X.ItemText({item = it.id, name = it.name or (it.id and ("item " .. it.id)), q = it.q or 4})
end

local function build(panel)
	P = panel
	P.raidBtn = K.Button(P, "Raid", 200, 22, function(self)
		local items = {}
		for _, r in ipairs(X.RaidList(team())) do
			items[#items + 1] = {text = r.name, checked = r.key == raidKey, func = function() raidKey = r.key UI.Refresh(true) end}
		end
		if #items == 0 then items[1] = {text = "no raids known yet", disabled = true} end
		K.Menu(self, items)
	end)
	P.raidBtn:SetPoint("TOPLEFT", 0, 0)
	P.status = K.Label(P, "", "GameFontHighlightSmall")
	P.status:SetPoint("LEFT", P.raidBtn, "RIGHT", 10, 0)
	P.status:SetWidth(330)
	P.maxBtn = K.Button(P, "", 110, 22, function(self)
		local items = {}
		for n = 1, 3 do items[#items + 1] = {text = n .. " per player", func = function() X.SetReserveRules(team(), currentRaid().key, {max = n}) end} end
		K.Menu(self, items)
	end)
	P.lockBtn = K.Button(P, "", 90, 22, function()
		local r = X.Reserves(team(), currentRaid().key)
		X.SetReserveRules(team(), currentRaid().key, {locked = not r.locked})
	end)
	P.clearBtn = K.Button(P, "Clear all", 80, 22, function()
		K.Ask("Clear every reserve for this raid? Type yes:", "", false, function(v)
			if v:lower() == "yes" then X.SetReserveRules(team(), currentRaid().key, {clear = true}) end
		end, "Clear")
	end)
	P.clearBtn:SetPoint("TOPRIGHT", 0, 0)
	P.lockBtn:SetPoint("RIGHT", P.clearBtn, "LEFT", -4, 0)
	P.maxBtn:SetPoint("RIGHT", P.lockBtn, "LEFT", -4, 0)
	-- the raid's loot
	local lw = 540
	P.lootTitle = K.Label(P, "Loot of this raid - click an item to reserve it (again to take it back)", "GameFontNormalSmall")
	P.lootTitle:SetPoint("TOPLEFT", 0, -32)
	P.loot = K.List(P, lw, UI.H - 110, 18, function(row, item)
		row:SetCols(item.c1, item.c2, item.c3)
		row:SetSelected(item.mine)
		row:SetScript("OnClick", function()
			local t = team()
			if t then X.ToggleReserve(t, currentRaid().key, item.item) UI.Refresh(true) end
		end)
		row:SetScript("OnEnter", function(self)
			if item.item.id and GameTooltip.SetHyperlink then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetHyperlink("item:" .. item.item.id)
				GameTooltip:Show()
			end
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, {{"Item", 260}, {"Boss", 130}, {"Reserved by", 140}})
	P.loot:SetPoint("TOPLEFT", 0, -64)
	P.addItem = K.Button(P, "Reserve an item not in the list...", 230, 20, function()
		K.Ask("Item name (or shift-click it in here)", "", false, function(text)
			text = X.Trim(text)
			if text == "" then return end
			local id = tonumber(text:match("item:(%d+)"))
			X.ToggleReserve(team(), currentRaid().key, {id = id, name = text:match("%[(.-)%]") or text})
			UI.Refresh(true)
		end, "Reserve")
	end)
	P.addItem:SetPoint("BOTTOMLEFT", 0, 0)
	-- mine and everyone's
	local rx = lw + 14
	P.mineTitle = K.Label(P, "My reserves", "GameFontNormal")
	P.mineTitle:SetPoint("TOPLEFT", rx, -32)
	P.mine = K.Label(P, "", "GameFontHighlightSmall")
	P.mine:SetPoint("TOPLEFT", rx, -52)
	P.mine:SetWidth(UI.W - rx)
	P.allTitle = K.Label(P, "Everyone's reserves", "GameFontNormal")
	P.allTitle:SetPoint("TOPLEFT", rx, -112)
	P.all = K.List(P, UI.W - rx, UI.H - 160, 18, function(row, item) row:SetCols(item.c1, item.c2) end,
		{{"Player", 120}, {"Items", UI.W - rx - 128}})
	P.all:SetPoint("TOPLEFT", rx, -144)
end

local function refresh()
	local t = team()
	if not t then P.status:SetText("|cff999999No raid team yet (Team tab)|r") return end
	local raid = currentRaid()
	P.raidBtn:SetText(raid and raid.name or "No raid")
	local edit = canEdit()
	P.maxBtn:SetShown(edit and raid ~= nil)
	P.lockBtn:SetShown(edit and raid ~= nil)
	P.clearBtn:SetShown(edit and raid ~= nil)
	if not raid then P.loot:SetItems({}, "No raid known yet.") return end
	local r = X.Reserves(t, raid.key)
	local max = r.max or 2
	P.status:SetText("Up to |cffffffff" .. max .. "|r item" .. (max == 1 and "" or "s") .. " per player.  " .. (r.locked and "|cffff7777Locked|r" or "|cff33ff33Open|r"))
	P.maxBtn:SetText("Max: " .. max)
	P.lockBtn:SetText(r.locked and "Unlock" or "Lock")
	local mine, pending = myItems(t, raid.key)
	local items = {}
	for _, it in ipairs(X.RaidLoot(raid.key, t)) do
		local by = X.ReservedBy(t, raid.key, it)
		local isMine = false
		for _, m in ipairs(mine) do if (m.id and m.id == it.id) or (m.name and m.name == it.name) then isMine = true end end
		local names = {}
		for _, n in ipairs(by) do names[#names + 1] = X.ColorName(n, X.ClassOf(n)) end
		items[#items + 1] = {item = it, mine = isMine, c1 = itemLine(it), c2 = "|cff999999" .. (it.boss or "") .. "|r", c3 = table.concat(names, ", ")}
	end
	P.loot:SetItems(items, "The game's journal has no loot list for this raid yet, and nothing has dropped in your logs. Use the button below to reserve by name.")
	local mineText = {}
	for _, m in ipairs(mine) do mineText[#mineText + 1] = itemLine(m) end
	P.mine:SetText((#mineText > 0 and table.concat(mineText, "\n") or "|cff999999none yet|r") ..
		(pending and "\n|cffffd100sent to the raid leader...|r" or ""))
	local all = {}
	for name, list in pairs(r.list or {}) do
		local parts = {}
		for _, it in ipairs(list) do parts[#parts + 1] = itemLine(it) end
		all[#all + 1] = {name = name, c1 = X.IconName(name, X.ClassOf(name)), c2 = table.concat(parts, ", ")}
	end
	table.sort(all, function(a, b) return a.name < b.name end)
	P.all:SetItems(all, "Nobody has reserved anything yet.")
end
UI.AddTab("reserves", "Reserves", build, refresh)

-- [[ next to the loot window ]] reserved items in the corpse: give one to its reserver, or roll among several
local panel
local function buildPanel()
	panel = K.Panel(UIParent, 300, 60, K.colors.bg)
	_G.XNRTReservePanel = panel
	panel:SetFrameStrata("DIALOG")
	panel:EnableMouse(true)
	panel.title = K.Label(panel, "|cffffd100Soft reserved|r", "GameFontNormal")
	panel.title:SetPoint("TOPLEFT", 8, -6)
	panel.rows = {}
end
function UI.UpdateReservePanel()
	local t = team()
	local list = t and X.ReservedInLoot(t) or {}
	if #list == 0 or not X.MasterLooterIsMe() then if panel then panel:Hide() end return end
	if not panel then buildPanel() end
	for _, row in ipairs(panel.rows) do row:Hide() end
	local y = -26
	for i, e in ipairs(list) do
		local row = panel.rows[i]
		if not row then
			row = CreateFrame("Frame", nil, panel)
			row:SetSize(284, 44)
			row.label = K.Label(row, "", "GameFontHighlightSmall")
			row.label:SetPoint("TOPLEFT", 0, 0)
			row.label:SetWidth(284)
			row.buttons = {}
			for b = 1, 3 do
				local btn = K.Button(row, "", 90, 18)
				btn:SetPoint("TOPLEFT", (b - 1) * 94, -16)
				row.buttons[b] = btn
			end
			row.roll = K.Button(row, "Roll among them", 120, 18)
			panel.rows[i] = row
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 8, y)
		row.label:SetText(X.ItemIcon(e.id, 14) .. " " .. X.ItemText({item = e.id, name = e.name, q = e.q}) .. "  |cff999999reserved by " .. #e.by .. "|r")
		for b, btn in ipairs(row.buttons) do
			local who = e.by[b]
			btn:SetShown(who ~= nil)
			if who then
				btn:SetText(X.Short(who))
				btn:SetScript("OnClick", function() X.GiveSlotTo(e.slot, who) end)
			end
		end
		row.roll:SetShown(#e.by > 1)
		row.roll:ClearAllPoints()
		row.roll:SetPoint("TOPLEFT", math.min(#e.by, 3) * 94, -16)
		row.roll:SetScript("OnClick", function()
			local winner = X.RollAmong(e.by, e.name)
			X.GiveSlotTo(e.slot, winner)
		end)
		row:Show()
		y = y - 46
	end
	panel:SetHeight(-y + 4)
	panel:ClearAllPoints()
	if LootFrame and LootFrame:IsShown() then panel:SetPoint("TOPLEFT", LootFrame, "TOPRIGHT", 8, 0) else panel:SetPoint("LEFT", UIParent, "LEFT", 360, 60) end
	panel:Show()
end
X.On("LOOT_OPENED", function() X.After(0.2, UI.UpdateReservePanel) end)
X.On("LOOT_SLOT_CLEARED", function() X.After(0.1, UI.UpdateReservePanel) end)
X.On("LOOT_CLOSED", function() if panel then panel:Hide() end end)

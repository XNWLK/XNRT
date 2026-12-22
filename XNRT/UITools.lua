-- Tools tab: buff and consumable checks, pull / break timers and mouseover marks, ground markers, loot rules, lockouts,
-- who has XNRT, settings. The ground marker buttons live in their own small window (secure buttons must never be inside the main
-- window, or it could not be opened or closed during combat).
local ADDON, X = ...
local K, UI = X.K, X.UI

local P
local sub = "checks"
local SUBS = {{"checks", "Buffs & consumables"}, {"marks", "Timers & marks"}, {"ground", "Ground markers"}, {"loot", "Loot rules"},
	{"locks", "Lockouts"}, {"versions", "Who has XNRT"}, {"settings", "Settings"}}

-- [[ ground markers ]] the game's eight world markers, numbered like the game (WORLD_MARKER1..8): `icon` = the raid
-- target icon the game shows for it
X.GROUND_MARKERS = {
	{name = "Blue square", icon = 6, color = {0, 0.44, 0.87}},
	{name = "Green triangle", icon = 4, color = {0.12, 1, 0}},
	{name = "Purple diamond", icon = 3, color = {0.64, 0.21, 0.93}},
	{name = "Red cross", icon = 7, color = {1, 0.13, 0.13}},
	{name = "Yellow star", icon = 1, color = {1, 1, 0}},
	{name = "Orange circle", icon = 2, color = {1, 0.5, 0.25}},
	{name = "Silver moon", icon = 5, color = {0.67, 0.67, 0.87}},
	{name = "White skull", icon = 8, color = {1, 1, 1}},
}
-- key bindings (Bindings.xml): one per marker, and one to clear them all
_G.BINDING_HEADER_XNRTGROUND = "XNRT ground markers"
for i, m in ipairs(X.GROUND_MARKERS) do
	_G["BINDING_NAME_CLICK XNRTGroundMarker" .. i .. ":LeftButton"] = "Place ground marker: " .. m.name
end
_G["BINDING_NAME_CLICK XNRTGroundMarkerClear:LeftButton"] = "Clear all ground markers"
function X.GroundBindingKey(i)
	local key = GetBindingKey and GetBindingKey("CLICK XNRTGroundMarker" .. (i == "clear" and "Clear" or i) .. ":LeftButton")
	return X.Plain(key)
end
function X.GroundMarkerText(i, size)
	local m = X.GROUND_MARKERS[i]
	return X.MarkIcon(m.icon, size) .. " " .. m.name
end

local bar -- the ground marker window (built out of combat only)
local wantShown -- shown / hidden asked for during combat: done after it
local function placeBar()
	local pos = X.S().groundPos
	bar:ClearAllPoints()
	if pos and pos[1] then bar:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else bar:SetPoint("CENTER", 0, -200) end
end
function X.BuildGroundMarkers()
	if bar then return bar end
	if InCombatLockdown() then return nil end
	bar = CreateFrame("Frame", "XNRTGroundMarkers", UIParent, "BackdropTemplate")
	bar:SetSize(8 * 28 + 34 + 12, 38)
	K.Backdrop(bar, K.colors.bg)
	bar:SetFrameStrata("MEDIUM")
	bar:SetClampedToScreen(true)
	bar:EnableMouse(true)
	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function(self)
		if X.S().groundLocked or InCombatLockdown() then return end
		self:StartMoving()
	end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		X.S().groundPos = {p, rp, x, y}
	end)
	bar.buttons = {}
	for i, m in ipairs(X.GROUND_MARKERS) do
		local b = CreateFrame("Button", "XNRTGroundMarker" .. i, bar, "SecureActionButtonTemplate")
		b:SetSize(26, 26)
		b:SetPoint("LEFT", 6 + (i - 1) * 28, 0)
		b:RegisterForClicks("AnyUp", "AnyDown")
		b:SetAttribute("type", "worldmarker")
		b:SetAttribute("marker", tostring(i))
		b:SetAttribute("action1", "set")
		b:SetAttribute("action2", "clear")
		local bg = b:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(m.color[1], m.color[2], m.color[3], 0.3)
		local icon = b:CreateTexture(nil, "ARTWORK")
		icon:SetSize(20, 20)
		icon:SetPoint("CENTER")
		icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. m.icon)
		local hi = b:CreateTexture(nil, "HIGHLIGHT")
		hi:SetAllPoints()
		hi:SetColorTexture(1, 1, 1, 0.2)
		K.Tooltip(b, X.GroundMarkerText(i), "Left-click: place it. Right-click: remove it.\nIn a raid only the raid leader and assistants can place ground markers.")
		bar.buttons[i] = b
	end
	local clear = CreateFrame("Button", "XNRTGroundMarkerClear", bar, "SecureActionButtonTemplate")
	clear:SetSize(30, 26)
	clear:SetPoint("LEFT", 6 + 8 * 28 + 2, 0)
	clear:RegisterForClicks("AnyUp", "AnyDown")
	clear:SetAttribute("type", "macro")
	clear:SetAttribute("macrotext", (SLASH_CLEAR_WORLD_MARKER1 or "/cwm") .. " all")
	local cbg = clear:CreateTexture(nil, "BACKGROUND")
	cbg:SetAllPoints()
	cbg:SetColorTexture(1, 1, 1, 0.08)
	clear.label = K.Label(clear, "Clear", "GameFontHighlightSmall", "CENTER")
	clear.label:SetPoint("CENTER")
	local chi = clear:CreateTexture(nil, "HIGHLIGHT")
	chi:SetAllPoints()
	chi:SetColorTexture(1, 1, 1, 0.2)
	K.Tooltip(clear, "Clear all ground markers", "Removes all eight.")
	bar.clear = clear
	placeBar()
	bar:Hide()
	return bar
end
function X.GroundMarkersShown() return bar ~= nil and bar:IsShown() end
-- shows or hides the ground marker window (not during combat: then it happens right after)
function X.ShowGroundMarkers(on)
	X.S().groundShown = on and true or false
	if InCombatLockdown() then
		wantShown = on and true or false
		X.Print("the ground marker window " .. (on and "opens" or "closes") .. " after combat")
		return false
	end
	if not X.BuildGroundMarkers() then return false end
	bar:SetShown(on)
	if UI.Refresh then UI.Refresh(true) end
	return true
end
X.On("PLAYER_LOGIN", function()
	if InCombatLockdown() then return end
	X.BuildGroundMarkers()
	if X.S().groundShown then bar:Show() end
end)
X.On("PLAYER_REGEN_ENABLED", function()
	if not bar then
		X.BuildGroundMarkers()
		if bar and X.S().groundShown then bar:Show() end
	end
	if wantShown ~= nil and bar then bar:SetShown(wantShown) wantShown = nil end
end)
-- who may place them, in plain words
local function groundStatus()
	if not IsInGroup() then return "|cffffd100You are not in a group.|r In a raid only the raid leader and assistants can place ground markers." end
	if not IsInRaid() then return "|cff33ff33In a party everyone can place ground markers.|r" end
	if X.CanLead() then return "|cff33ff33You are raid leader or assistant: you can place ground markers.|r" end
	return "|cffff7777You can't place ground markers now:|r in a raid only the raid leader and assistants can. Ask for assistant."
end

local function build(panel)
	P = panel
	P.subs = {}
	local x = 0
	for _, s in ipairs(SUBS) do
		local b = K.Flat(P, 122, 20)
		b:SetPoint("TOPLEFT", x, 0)
		b:SetLabel(s[2])
		b.label:SetJustifyH("CENTER")
		b:SetScript("OnClick", function() sub = s[1] UI.Refresh(true) end)
		P.subs[s[1]] = b
		x = x + 126
	end
	local function page(key)
		local f = CreateFrame("Frame", nil, P)
		f:SetPoint("TOPLEFT", 0, -28)
		f:SetSize(UI.W, UI.H - 28)
		P[key] = f
		return f
	end
	-- [[ checks ]]
	local c = page("checks")
	c.ready = K.Button(c, "Ready check", 110, 22, function() C_PartyInfo.DoReadyCheck() end)
	c.ready:SetPoint("TOPLEFT", 0, 0)
	c.buffs = K.Button(c, "Buff check", 100, 22, function() X.BuffCheck() end)
	c.buffs:SetPoint("LEFT", c.ready, "RIGHT", 4, 0)
	c.post = K.Button(c, "Post missing buffs", 130, 22, function() X.PostBuffCheck() end)
	c.post:SetPoint("LEFT", c.buffs, "RIGHT", 4, 0)
	K.Tooltip(c.post, "Post missing buffs", "Writes in raid chat (party chat in a party) who is missing what, and who could not be checked. If the last check is old, XNRT makes a new one first.")
	c.onReady = K.Check(c, "Buff check on every ready check (when I am raid leader or assistant)", function(v) X.S().buffCheckOnReady = v end)
	c.onReady:SetPoint("LEFT", c.post, "RIGHT", 10, 0)
	c.buffList = K.List(c, 430, UI.H - 82, 18, function(row, item) row:SetLabel(item.text) end)
	c.buffList:SetPoint("TOPLEFT", 0, -28)
	c.note = K.Label(c, "Checks made while a log runs are kept in that log (the last 12).", "GameFontDisableSmall")
	c.note:SetPoint("TOPLEFT", 0, -28 - (UI.H - 82) - 4)
	c.cons = K.Button(c, "Ask everyone's consumables", 190, 22, function() X.AskConsumables() end)
	c.cons:SetPoint("TOPLEFT", 440, -28)
	c.consEdit = K.Button(c, "Items to count...", 120, 22, function()
		K.Ask("Items to count, one per line (part of the name is enough)", table.concat(X.ConsumableList(), "\n"), true, function(v)
			local list = {}
			for line in v:gmatch("[^\r\n]+") do line = X.Trim(line) if line ~= "" and #list < 20 then list[#list + 1] = line end end
			X.SetConsumableList(list)
		end, "Save")
	end)
	c.consEdit:SetPoint("LEFT", c.cons, "RIGHT", 4, 0)
	c.consList = K.List(c, UI.W - 440, UI.H - 92, 18, function(row, item) row:SetLabel(item.text) end)
	c.consList:SetPoint("TOPLEFT", 440, -56)

	-- [[ timers and mouseover marks ]]
	local r = page("marks")
	local y = 0
	local function heading(text) local l = K.Label(r, text, "GameFontNormal") l:SetPoint("TOPLEFT", 0, y) y = y - 22 return l end
	heading("Pull and break timers")
	local bx = 0
	for _, s in ipairs({{"Pull 10", function() X.Pull(10) end}, {"Pull 15", function() X.Pull(15) end}, {"Break 5 min", function() X.Break(5) end},
		{"Break 10 min", function() X.Break(10) end}, {"Break 15 min", function() X.Break(15) end}, {"Stop break", function() X.Break(0) end}}) do
		local b = K.Button(r, s[1], 96, 22, s[2])
		b:SetPoint("TOPLEFT", bx, y)
		bx = bx + 100
	end
	r.timerNote = K.Label(r, "Pull timers and breaks need raid leader or assistant in a raid.", "GameFontDisableSmall")
	r.timerNote:SetPoint("TOPLEFT", 0, y - 28)
	y = y - 62
	heading("Mouseover marking")
	r.markText = K.Label(r, "")
	r.markText:SetPoint("TOPLEFT", 0, y)
	r.markText:SetWidth(UI.W)
	r.markMod = K.Button(r, "", 220, 20, function(self)
		local items = {{text = "Mark while holding", isTitle = true}}
		for _, m in ipairs({{"ALT", "Alt"}, {"CTRL", "Ctrl"}, {"SHIFT", "Shift"}, {"NONE", "None of these (only your key binding)"}}) do
			items[#items + 1] = {text = m[2], checked = X.S().markModifier == m[1], func = function() X.S().markModifier = m[1] UI.Refresh(true) end}
		end
		K.Menu(self, items)
	end)
	r.markMod:SetPoint("TOPLEFT", 0, y - 40)
	K.Tooltip(r.markMod, "Mark while holding", "Click: pick Alt, Ctrl or Shift. A key of your own works too: Esc > Options > Key Bindings > AddOns > XNRT, \"Hold: mark enemies under the mouse\".")
	r.markOrder = K.Button(r, "Mark order...", 110, 20, function(self) UI.OpenMarkOrder(self) end)
	r.markOrder:SetPoint("LEFT", r.markMod, "RIGHT", 4, 0)

	-- [[ ground markers ]]
	local g = page("ground")
	g.help = K.Label(g, "Ground markers are the eight coloured markers you put on the floor. XNRT shows them in a small window of " ..
		"their own: left-click a marker to place it, right-click to remove it, \"Clear\" removes all of them.", "GameFontHighlightSmall")
	g.help:SetPoint("TOPLEFT", 0, 0)
	g.help:SetWidth(UI.W - 20)
	g.status = K.Label(g, "", "GameFontHighlightSmall")
	g.status:SetPoint("TOPLEFT", 0, -36)
	g.status:SetWidth(UI.W - 20)
	g.toggle = K.Button(g, "", 220, 22, function() X.ShowGroundMarkers(not X.GroundMarkersShown()) end)
	g.toggle:SetPoint("TOPLEFT", 0, -62)
	g.lock = K.Check(g, "Lock the window in place (unlocked: drag it by its edge)", function(v) X.S().groundLocked = v end)
	g.lock:SetPoint("LEFT", g.toggle, "RIGHT", 12, 0)
	g.keysTitle = K.Label(g, "Key bindings", "GameFontNormal")
	g.keysTitle:SetPoint("TOPLEFT", 0, -100)
	g.keysHelp = K.Label(g, "Set them in the game: Esc > Options > Key Bindings > AddOns > XNRT ground markers. " ..
		"A key places the marker where your mouse points.", "GameFontDisableSmall")
	g.keysHelp:SetPoint("TOPLEFT", 0, -120)
	g.keysHelp:SetWidth(UI.W - 20)
	g.rows = {}
	for i = 1, 9 do
		local l = K.Label(g, "", "GameFontHighlightSmall")
		l:SetPoint("TOPLEFT", 10, -144 - (i - 1) * 22)
		l:SetWidth(UI.W - 40)
		g.rows[i] = l
	end
	g.combat = K.Label(g, "The window can only be opened, closed or moved outside combat (the game's rule for these buttons).", "GameFontDisableSmall")
	g.combat:SetPoint("TOPLEFT", 0, -144 - 9 * 22 - 10)
	g.combat:SetWidth(UI.W - 20)

	-- [[ loot rules ]]
	local lr = page("loot")
	lr.enabled = K.Check(lr, "Use these rules when I open a corpse", function(v) X.S().lootRules.enabled = v UI.Refresh(true) end)
	lr.enabled:SetPoint("TOPLEFT", 0, 0)
	lr.raidOnly = K.Check(lr, "Only inside raids", function(v) X.S().lootRules.raidOnly = v end)
	lr.raidOnly:SetPoint("TOPLEFT", 300, 0)
	lr.help = K.Label(lr, "While the loot window is open XNRT hands out one item after the other by these rules. Hold Shift to pause it. " ..
		"Master loot: items of the loot threshold and better go to anyone in the raid, only while you are the master looter; " ..
		"cheaper items can only go to you. Coins and legendary items are left alone.", "GameFontDisableSmall")
	lr.help:SetPoint("TOPLEFT", 0, -26)
	lr.help:SetWidth(UI.W - 20)
	lr.rows = {}
	local function pickPlayer(q, anchor)
		local items = UI.PlayerMenuItems(function(name) X.SetLootRule(q, "player", name) UI.Refresh(true) end)
		items[#items + 1] = {text = "Type a name...", func = function()
			K.Ask("Give " .. X.QUALITY_NAMES[q] .. " items to (First Last)", (X.S().lootRules[q] or {}).who or "", false, function(v)
				local name = X.Full(v)
				if name then X.SetLootRule(q, "player", name) UI.Refresh(true) end
			end)
		end}
		K.Menu(anchor, items)
	end
	for q = 0, X.LOOT_RULE_TOP do
		local row = CreateFrame("Frame", nil, lr)
		row:SetSize(540, 26)
		row:SetPoint("TOPLEFT", 0, -68 - q * 28)
		row.label = K.Label(row, "|cff" .. X.QUALITY_HEX[q] .. X.QUALITY_NAMES[q] .. "|r", "GameFontNormal")
		row.label:SetPoint("LEFT", 4, 0)
		row.label:SetWidth(100)
		row.act = K.Button(row, "", 250, 22, function(self)
			local now = (X.S().lootRules[q] or {}).act
			K.Menu(self, {
				{text = X.LOOT_ACTIONS.leave, checked = now == "leave", func = function() X.SetLootRule(q, "leave") UI.Refresh(true) end},
				{text = X.LOOT_ACTIONS.me, checked = now == "me", func = function() X.SetLootRule(q, "me") UI.Refresh(true) end},
				{text = X.LOOT_ACTIONS.player .. "...", checked = now == "player", func = function() pickPlayer(q, self) end},
			})
		end)
		row.act:SetPoint("LEFT", 110, 0)
		row.who = K.Label(row, "")
		row.who:SetPoint("LEFT", row.act, "RIGHT", 10, 0)
		row.who:SetWidth(170)
		lr.rows[q] = row
	end
	local ry = -68 - (X.LOOT_RULE_TOP + 1) * 28
	lr.allMe = K.Button(lr, "Everything to me", 140, 22, function() for q = 0, X.LOOT_RULE_TOP do X.SetLootRule(q, "me") end UI.Refresh(true) end)
	lr.allMe:SetPoint("TOPLEFT", 0, ry - 4)
	lr.allLeave = K.Button(lr, "Leave everything", 140, 22, function() for q = 0, X.LOOT_RULE_TOP do X.SetLootRule(q, "leave") end UI.Refresh(true) end)
	lr.allLeave:SetPoint("LEFT", lr.allMe, "RIGHT", 6, 0)
	lr.status = K.Label(lr, "", "GameFontHighlightSmall")
	lr.status:SetPoint("TOPLEFT", 0, ry - 34)
	lr.status:SetWidth(540)
	-- what happened at the last corpses
	lr.newsTitle = K.Label(lr, "What the rules did", "GameFontNormal")
	lr.newsTitle:SetPoint("TOPLEFT", 560, -68)
	lr.news = K.List(lr, UI.W - 560, 180, 18, function(row, item) row:SetLabel(item.text) end)
	lr.news:SetPoint("TOPLEFT", 560, -88)
	lr.debug = K.Button(lr, "Explain this corpse", 150, 20, function() X.LootDebug() end)
	lr.debug:SetPoint("TOPLEFT", 560, -274)
	K.Tooltip(lr.debug, "Explain this corpse", "With a corpse open: writes in the chat what the game tells XNRT about each item (the same as /xnrt lootdebug).")
	-- the group's loot settings (group leader): method, master looter, threshold down to grey
	local gy = ry - 80
	lr.groupTitle = K.Label(lr, "Loot settings of the group", "GameFontNormal")
	lr.groupTitle:SetPoint("TOPLEFT", 0, gy)
	lr.groupNote = K.Label(lr, "", "GameFontDisableSmall")
	lr.groupNote:SetPoint("LEFT", lr.groupTitle, "RIGHT", 10, 0)
	local function later() X.After(0.6, function() UI.Refresh(true) end) X.After(2, function() UI.Refresh(true) end) end
	lr.methodLabel = K.Label(lr, "Loot method", "GameFontHighlightSmall")
	lr.methodLabel:SetPoint("TOPLEFT", 0, gy - 28)
	lr.method = K.Button(lr, "", 170, 22, function(self)
		local items = {}
		local now = X.CurrentLootMethod()
		for _, m in ipairs(X.LootMethods()) do
			items[#items + 1] = {text = X.LOOT_METHOD_NAMES[m], checked = now == m, func = function()
				X.SetLootMethod(m, m == 2 and (X.MasterLooterName() or X.Me()) or nil, m == 2 and X.S().lootRules.threshold or nil)
				later()
			end}
		end
		K.Menu(self, items)
	end)
	lr.method:SetPoint("TOPLEFT", 90, gy - 24)
	lr.masterLabel = K.Label(lr, "Master looter", "GameFontHighlightSmall")
	lr.masterLabel:SetPoint("LEFT", lr.method, "RIGHT", 16, 0)
	lr.master = K.Button(lr, "", 190, 22, function(self)
		K.Menu(self, UI.PlayerMenuItems(function(name) X.SetLootMethod(2, name, X.S().lootRules.threshold) later() end))
	end)
	lr.master:SetPoint("LEFT", lr.masterLabel, "RIGHT", 8, 0)
	lr.thresholdLabel = K.Label(lr, "Threshold", "GameFontHighlightSmall")
	lr.thresholdLabel:SetPoint("TOPLEFT", 0, gy - 56)
	lr.thresholdButtons = {}
	for q = 0, 4 do
		local b = K.Button(lr, "", 96, 22, function()
			if X.SetThreshold(q) then X.S().lootRules.threshold = q end
			later()
		end)
		b:SetPoint("TOPLEFT", 90 + q * 100, gy - 52)
		lr.thresholdButtons[q] = b
	end
	for q = 0, 1 do
		K.Tooltip(lr.thresholdButtons[q], X.QUALITY_NAMES[q], "The game's own menu stops at " .. X.QUALITY_NAMES[2] .. ". " .. X.QUALITY_NAMES[0] .. " and " ..
			X.QUALITY_NAMES[1] .. " have not been tried in the game yet.")
	end
	lr.thresholdWarn = K.Label(lr, "|cffffd100" .. X.QUALITY_NAMES[0] .. " and " .. X.QUALITY_NAMES[1] .. " as threshold have not been tried in the game yet.|r", "GameFontHighlightSmall")
	lr.thresholdWarn:SetPoint("TOPLEFT", 0, gy - 82)

	-- [[ lockouts ]] who is saved to which raid (every XNRT user shares the lockouts of all characters of their account)
	local lk = page("locks")
	lk.help = K.Label(lk, "Each player with XNRT shares the raid lockouts of every character of their account it has seen, alts included. " ..
		"Players without XNRT show a question mark. Sharing yours can be turned off under Settings.", "GameFontDisableSmall")
	lk.help:SetPoint("TOPLEFT", 0, 0)
	lk.help:SetWidth(UI.W - 140)
	lk.ask = K.Button(lk, "Refresh mine", 110, 20, function() X.Try(RequestRaidInfo) end)
	lk.ask:SetPoint("TOPRIGHT", 0, 2)
	lk.list = K.List(lk, UI.W, UI.H - 80, 18, function(row, item) row:SetCols(item.c1, item.c2, item.c3, item.c4, item.c5) end,
		{{"Player", 240}, {"", 160}, {"", 160}, {"", 160}, {"", 150}})
	lk.list:SetPoint("TOPLEFT", 0, -44)

	-- [[ versions ]]
	local v = page("versions")
	v.ask = K.Button(v, "Ask again", 100, 22, function() X.AskVersions() end)
	v.ask:SetPoint("TOPLEFT", 0, 0)
	v.text = K.Label(v, "")
	v.text:SetPoint("LEFT", v.ask, "RIGHT", 10, 0)
	v.list = K.List(v, 500, UI.H - 64, 18, function(row, item) row:SetLabel(item.text) end)
	v.list:SetPoint("TOPLEFT", 0, -28)

	-- [[ settings ]] the ones without a switch on another page, each with a sentence below it
	local st = page("settings")
	local sy = 0
	local function setting(control, x, text)
		control:SetPoint("TOPLEFT", x, sy)
		local note = K.Label(st, text, "GameFontDisableSmall")
		note:SetPoint("TOPLEFT", 26, sy - 24)
		note:SetWidth(UI.W - 60)
		sy = sy - 66
		return note
	end
	st.quality = K.Button(st, "", 220, 22, function(self)
		local items = {{text = "Loot to log", isTitle = true}}
		for q = 2, 4 do
			items[#items + 1] = {text = "|cff" .. X.QUALITY_HEX[q] .. X.QUALITY_NAMES[q] .. "|r and better", checked = X.S().lootQuality == q,
				func = function() X.S().lootQuality = q UI.Refresh(true) end}
		end
		K.Menu(self, items)
	end)
	setting(st.quality, 26, "What a running log writes down when somebody loots it, and so what the Loot tab lists. Counts for loot from now on.")
	st.locks = K.Check(st, "Share my raid lockouts", function(on)
		X.S().shareLockouts = on
		if on then X.ShareLockouts() end
	end)
	setting(st.locks, 0, "Players in your group who have XNRT see which raids your characters are saved to, alts included. Turned off, they get nothing new; what they have already stays until those raids reset.")
	st.combat = K.Check(st, "Start log also turns the combat log on", function(on) X.S().combatLog = on UI.Refresh(true) end)
	setting(st.combat, 0, "The game then writes the file that you upload to Warcraft Logs, until Stop log. A change counts from the next Start log.")
	st.advanced = K.Check(st, "With the advanced combat log", function(on) X.S().advancedLog = on end)
	setting(st.advanced, 0, "Turns the game's own Advanced Combat Logging option on too, for more detail on Warcraft Logs. XNRT never turns that option off.")
	st.remind = K.Check(st, "Remind me to start a log", function(on) X.S().remindLog = on end)
	setting(st.remind, 0, "Says it in chat when a raid begins and no raid log is running: once per raid, only you see it.")
end

-- [[ mark order ]] the eight marks: ticked ones are used, in this order; Up / Down move them
local markBox
function UI.OpenMarkOrder(anchor)
	if not markBox then
		markBox = K.Panel(P, 230, 8 * 24 + 62, K.colors.bg)
		markBox:SetFrameStrata("DIALOG")
		markBox:EnableMouse(true)
		markBox.title = K.Label(markBox, "Mark order (ticked marks are used)", "GameFontNormal")
		markBox.title:SetPoint("TOPLEFT", 8, -6)
		markBox.rows = {}
		for i = 1, 8 do
			local row = CreateFrame("Frame", nil, markBox)
			row:SetSize(214, 22)
			row:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 24)
			row.use = K.Check(row, "")
			row.use:SetPoint("LEFT")
			row.label = K.Label(row, "")
			row.label:SetPoint("LEFT", row.use, "RIGHT", 4, 0)
			row.up = K.Button(row, "Up", 40, 18)
			row.up:SetPoint("RIGHT", -48, 0)
			row.down = K.Button(row, "Down", 46, 18)
			row.down:SetPoint("RIGHT")
			markBox.rows[i] = row
		end
		local done = K.Button(markBox, "Done", 70, 22, function() markBox:Hide() end)
		done:SetPoint("BOTTOMRIGHT", -8, 8)
	end
	local function draw()
		-- used marks in their order, then the unused ones
		local used = X.S().markOrder
		local all = {}
		for _, m in ipairs(used) do all[#all + 1] = m end
		for m = 8, 1, -1 do if not X.Contains(all, m) then all[#all + 1] = m end end
		local function save(list)
			local order = {}
			for _, m in ipairs(list) do if X.Contains(used, m) or m == list.add then order[#order + 1] = m end end
			if list.remove then local at = X.Contains(order, list.remove) if at then table.remove(order, at) end end
			if #order == 0 then return end -- at least one mark
			X.S().markOrder = order
			draw()
			UI.Refresh(true)
		end
		for i, row in ipairs(markBox.rows) do
			local m = all[i]
			local on = X.Contains(used, m) ~= nil
			row.use:SetChecked(on)
			row.label:SetText(X.MarkIcon(m, 16) .. " " .. (on and "|cffffffff" or "|cff777777") .. X.MARK_NAMES[m] .. "|r")
			row.use:SetScript("OnClick", function()
				local list = X.Copy(all)
				if on then list.remove = m else list.add = m end
				save(list)
			end)
			row.up:SetEnabled(on and i > 1)
			row.down:SetEnabled(on and i < #used)
			row.up:SetScript("OnClick", function() local list = X.Copy(all) list[i], list[i - 1] = list[i - 1], list[i] save(list) end)
			row.down:SetScript("OnClick", function() local list = X.Copy(all) list[i], list[i + 1] = list[i + 1], list[i] save(list) end)
		end
	end
	draw()
	markBox:ClearAllPoints()
	markBox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
	markBox:Show()
end

-- [[ drawing each sub-tab ]]
local function drawChecks()
	local c = P.checks
	c.onReady:SetChecked(X.S().buffCheckOnReady)
	local items = {}
	local res = X.lastBuffCheck
	if res then
		local count = X.BuffCheckCounts(res.list)
		for _, e in ipairs(res.list) do
			if e.offline then items[#items + 1] = {text = X.IconName(e.name, e.class) .. "  |cff999999not checked, offline|r"}
			elseif e.unknown then items[#items + 1] = {text = X.IconName(e.name, e.class) .. "  |cff999999not checked, can't see their buffs right now|r"}
			elseif #e.missing > 0 then items[#items + 1] = {text = X.IconName(e.name, e.class) .. "  |cffff7777" .. table.concat(e.missing, ", ") .. "|r"} end
		end
		local notChecked = #count.offline + #count.unknown
		if #res.list > 0 then
			table.insert(items, 1, {text = "|cff" .. (count.ready > 0 and "33ff33" or "999999") .. count.ready .. " of " .. #res.list .. " have everything|r" ..
				(notChecked > 0 and ("  |cffffd100" .. notChecked .. " not checked|r") or "") ..
				"  |cff999999(" .. date("%H:%M", X.Now() - math.floor(GetTime() - res.t)) .. ")|r"})
		end
	end
	c.buffList:SetItems(items, (IsInGroup() and "" or "You are not in a group. ") .. "Press Buff check (outside combat): flask, food and the class buffs your raid can give.")
	-- one line per item: who has how many, then who has none
	local rows = {}
	local names = X.Keys(X.consumables)
	for _, item in ipairs(X.ConsumableList()) do
		local have, none = {}, {}
		for _, n in ipairs(names) do
			local v = X.consumables[n].counts[item] or 0
			if v > 0 then have[#have + 1] = X.ColorName(n, X.ClassOf(n)) .. " |cffffffff" .. v .. "|r" else none[#none + 1] = X.Short(n) end
		end
		rows[#rows + 1] = {text = "|T" .. X.ConsumableIcon(item) .. ":16:16|t |cffffd100" .. item .. "|r"}
		rows[#rows + 1] = {text = "   " .. (#have > 0 and table.concat(have, ", ") or "|cff777777nobody|r") .. (#none > 0 and ("   |cffff7777none: " .. table.concat(none, ", ") .. "|r") or "")}
	end
	c.consList:SetItems(#names > 0 and rows or {}, "Everyone with XNRT counts these in their bags and answers.")
end

local function drawMarks()
	local r = P.marks
	local key = GetBindingKey and X.Plain(GetBindingKey("XNRT_MARK"))
	local mod = ({ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift"})[X.S().markModifier]
	local order, held = {}, {}
	for _, m in ipairs(X.S().markOrder) do order[#order + 1] = X.MarkIcon(m) end
	for _, k in ipairs({mod or false, key or false}) do if k then held[#held + 1] = "|cffffd100" .. k .. "|r" end end
	r.markText:SetText((#held > 0 and ("Hold " .. table.concat(held, " or ") .. " and move") or
		"|cffffd100No key picked yet:|r pick one with the button below. Then hold it and move") ..
		" the mouse over enemies: they get " .. table.concat(order, " ") .. " in that order. It starts over after combat.")
	r.markMod:SetText("Mark while holding: " .. (#held > 0 and table.concat(held, " or ") or "pick a key"))
end

local function drawGround()
	local g = P.ground
	g.status:SetText(groundStatus())
	g.toggle:SetText(X.GroundMarkersShown() and "Hide the ground marker window" or "Show the ground marker window")
	g.lock:SetChecked(X.S().groundLocked)
	for i = 1, 9 do
		local key = X.GroundBindingKey(i <= 8 and i or "clear")
		local what = i <= 8 and X.GroundMarkerText(i, 16) or "Clear all ground markers"
		g.rows[i]:SetText(what .. "   " .. (key and ("|cffffd100" .. key .. "|r") or "|cff777777no key yet|r"))
	end
end

local function drawLoot()
	local lr = P.loot
	local rules = X.S().lootRules
	lr.enabled:SetChecked(rules.enabled)
	lr.raidOnly:SetChecked(rules.raidOnly)
	for q = 0, X.LOOT_RULE_TOP do
		local r = rules[q] or {act = "leave"}
		local row = lr.rows[q]
		row.act:SetText(r.act == "player" and "Give to a player" or (X.LOOT_ACTIONS[r.act] or X.LOOT_ACTIONS.leave))
		row.who:SetText(r.act == "player" and (r.who and X.ColorName(r.who, X.ClassOf(r.who)) or "|cffff7777pick a player|r") or "")
	end
	local threshold = X.Plain(X.Try(GetLootThreshold))
	local method = X.CurrentLootMethod()
	local lowest = X.LowestGivenQuality()
	local parts = {}
	if not IsInGroup() then parts[#parts + 1] = "You are not in a group: \"Give to me\" picks items up, giving to others needs master loot."
	else
		parts[#parts + 1] = "Loot method now: |cffffffff" .. (method == 2 and ("master loot" .. (X.MasterLooterIsMe() and " (you)" or " (someone else) - only \"Give to me\" works, for items below the threshold")) or
			((X.LOOT_METHOD_NAMES[method or -1] or "?"):lower() .. " - only \"Give to me\" works" .. (method == 0 and "" or ", for items below the threshold"))) .. "|r."
		parts[#parts + 1] = "Loot threshold: |cff" .. X.QUALITY_HEX[threshold or 2] .. (X.QUALITY_NAMES[threshold or 2] or "?") .. "|r."
		if lowest and threshold and lowest < threshold then
			parts[#parts + 1] = "|cffff7777Your rules give " .. X.QUALITY_NAMES[lowest] .. " items to a player, but the threshold is " ..
				X.QUALITY_NAMES[threshold] .. ": those can only go to you.|r"
		end
	end
	if not rules.enabled then parts[#parts + 1] = "|cff999999The rules are off.|r" end
	lr.status:SetText(table.concat(parts, "  "))
	local news = {}
	for _, n in ipairs(X.lootRuleNews) do news[#news + 1] = {text = "|cff999999" .. date("%H:%M", n.t) .. "|r " .. n.text} end
	lr.news:SetItems(news, "Nothing yet. Problems show here (bags full, too far away ...).")
	local leader = IsInGroup() and UnitIsGroupLeader("player")
	lr.groupNote:SetText(not IsInGroup() and "(you are not in a group)" or (leader and "" or "(only the group leader can change these)"))
	lr.method:SetText(method and X.LOOT_METHOD_NAMES[method] or "?")
	lr.method:SetEnabled(leader)
	local ml = method == 2
	lr.masterLabel:SetShown(ml)
	lr.master:SetShown(ml)
	local who = X.MasterLooterName()
	lr.master:SetText(who and X.Short(who) or "pick a player")
	lr.master:SetEnabled(leader)
	for q, b in pairs(lr.thresholdButtons) do
		b:SetText((threshold == q and "> " or "") .. "|cff" .. X.QUALITY_HEX[q] .. X.QUALITY_NAMES[q] .. "|r" .. (threshold == q and " <" or ""))
		b:SetEnabled(leader)
		b:SetShown(ml)
	end
	lr.thresholdLabel:SetShown(ml)
	lr.thresholdWarn:SetShown(ml)
end

local function drawLocks()
	local lk = P.locks
	local locks = X.Lockouts()
	-- the raids anyone is saved to (four at most)
	local raids = {}
	for _, list in pairs(locks) do for _, l in ipairs(list) do if not X.Contains(raids, l.raid) then raids[#raids + 1] = l.raid end end end
	table.sort(raids)
	for c = 1, 4 do lk.list.headers[c + 1]:SetText(raids[c] and ("|cff999999" .. raids[c] .. "|r") or "") end
	-- players: the raid first, then anyone else with lockouts
	local names, seen = {}, {}
	local function add(n) if n and not seen[n] then seen[n] = true names[#names + 1] = n end end
	local raid = X.Raid()
	table.sort(raid, function(a, b) return a.name < b.name end)
	for _, m in ipairs(raid) do add(m.name) end
	local others = X.Keys(locks)
	for _, n in ipairs(others) do add(n) end
	local items = {}
	local now = X.Now()
	for _, n in ipairs(names) do
		local known = locks[n] ~= nil or (XNRTDB.lockouts and XNRTDB.lockouts[n]) or X.PeerVersion(n) ~= nil
		local cells = {}
		for c = 1, 4 do
			local raidName = raids[c]
			if not raidName then cells[c] = ""
			else
				local l = X.LockFor(n, raidName)
				if l then
					local days = math.floor((l.ends - now) / 86400)
					local hours = math.floor(((l.ends - now) % 86400) / 3600)
					cells[c] = "|cffff7777saved " .. l.done .. "/" .. l.total .. "|r |cff777777" .. (days > 0 and (days .. "d ") or "") .. hours .. "h|r"
				elseif known then cells[c] = "|cff33ff33free|r"
				else cells[c] = "|cff777777?|r" end
			end
		end
		items[#items + 1] = {c1 = X.IconName(n, X.ClassOf(n)), c2 = cells[1], c3 = cells[2], c4 = cells[3], c5 = cells[4]}
	end
	lk.list:SetItems(items, "No lockouts known yet.")
end

local function drawVersions()
	local v = P.versions
	local items = {}
	local have, total = 0, 0
	for _, m in ipairs(X.Raid()) do
		total = total + 1
		local ver = X.PeerVersion(m.name)
		if ver then have = have + 1 end
		items[#items + 1] = {text = X.IconName(m.name, m.class) .. "  " .. (ver and ("|cff33ff33" .. ver .. "|r" .. (ver ~= X.VERSION and "  |cffffd100different version|r" or "")) or "|cffff7777no XNRT seen|r")}
	end
	v.text:SetText(total > 0 and (have .. " of " .. total .. " have XNRT  |cff999999(yours: " .. X.VERSION .. ")|r") or "You are not in a group.")
	v.list:SetItems(items)
end

local function drawSettings()
	local st, s = P.settings, X.S()
	local q = s.lootQuality or 4
	st.quality:SetText("Loot to log: " .. X.QUALITY_NAMES[q] .. " and better")
	st.locks:SetChecked(s.shareLockouts)
	st.combat:SetChecked(s.combatLog)
	st.advanced:SetChecked(s.advancedLog)
	st.advanced:SetEnabled(s.combatLog)
	st.remind:SetChecked(s.remindLog)
	st.advanced.label:SetText((s.combatLog and "" or "|cff888888") .. "With the advanced combat log" .. (s.combatLog and "" or "|r"))
end

local DRAW = {checks = drawChecks, marks = drawMarks, ground = drawGround, loot = drawLoot, locks = drawLocks, versions = drawVersions, settings = drawSettings}
local function refresh()
	for key, b in pairs(P.subs) do b:SetSelected(key == sub) end
	for key in pairs(DRAW) do P[key]:SetShown(key == sub) end
	DRAW[sub]()
end
UI.AddTab("tools", "Tools", build, refresh)
-- the Tools tab's sub-pages by key ("checks", "marks", "ground", "loot", "locks", "versions", "settings")
function UI.ToolsPage(key) sub = key if UI.Select then UI.Select("tools") end end

X.On("XNRT_LOOTRULES", function() UI.Refresh() end)
UI.slash.lootdebug = function() X.LootDebug() end
UI.slash.ground = function() X.ShowGroundMarkers(not X.GroundMarkersShown()) end

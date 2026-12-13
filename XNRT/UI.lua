-- The XNRT window: tabs Roster, Assignments, Raid, History, Tools, Team. Plus the small frames: "up next" reminder,
-- break timer, summon list, minimap button, slash commands, key bindings.
local ADDON, X = ...
local K = X.K
local UI = {tabs = {}, order = {}}
X.UI = UI

local W, H = 900, 590
UI.W, UI.H = W - 20, H - 70 -- content area

-- a tab: build(panel) once, refresh(panel) whenever something changed while it is shown
function UI.AddTab(key, title, build, refresh)
	UI.tabs[key] = {key = key, title = title, build = build, refresh = refresh}
	UI.order[#UI.order + 1] = key
end

local frame
local function selectTab(key)
	UI.current = key
	for _, k in ipairs(UI.order) do
		local tab = UI.tabs[k]
		local on = k == key
		tab.button:SetSelected(on)
		if on and not tab.panel then
			tab.panel = CreateFrame("Frame", nil, frame.content)
			tab.panel:SetAllPoints(frame.content)
			tab.build(tab.panel)
		end
		if tab.panel then tab.panel:SetShown(on) end
	end
	XNRTDB.settings.tab = key
	UI.Refresh(true)
end
UI.Select = selectTab

function UI.Refresh(now)
	if not frame or not frame:IsShown() then return end
	local function run()
		local team = X.Team()
		local role = team and X.MyRole(team) or nil
		frame.title:SetText("|cff8f6cffXNRT|r  " .. (team and ("|cffffd100" .. X.TeamName(team) .. "|r") or "|cff999999no raid team|r") ..
			(role and ("   |cff999999you: " .. role .. "|r") or ""))
		local tab = UI.tabs[UI.current]
		if tab and tab.panel and tab.refresh then
			local ok, err = pcall(tab.refresh, tab.panel)
			if not ok then X.OnError(err) end
		end
	end
	if now then run() else X.Debounce("ui", 0.15, run) end
end
for _, e in ipairs({"XNRT_DOC", "XNRT_TEAM", "XNRT_LOG", "XNRT_PEERS", "XNRT_SUMMONS", "XNRT_BUFFCHECK", "XNRT_CONSUMABLES",
	"XNRT_MOVER", "XNRT_BREAK", "GROUP_ROSTER_UPDATE", "XNRT_INVITES", "PARTY_LOOT_METHOD_CHANGED", "XNRT_ACKS", "XNRT_LOCKOUTS", "XNRT_RESERVES"}) do
	X.On(e, function() UI.Refresh() end)
end

local function build()
	frame = CreateFrame("Frame", "XNRTFrame", UIParent, "BackdropTemplate")
	frame:SetSize(W, H)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	K.Backdrop(frame, K.colors.bg)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		XNRTDB.settings.window = {p, rp, x, y}
	end)
	local pos = XNRTDB.settings.window
	if pos and pos[1] then frame:ClearAllPoints() frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
	tinsert(UISpecialFrames, "XNRTFrame")
	frame:SetScript("OnHide", function() K.CloseMenu() end)
	frame:SetScript("OnShow", function() UI.Refresh(true) end)

	frame.title = K.Label(frame, "", "GameFontNormal")
	frame.title:SetPoint("TOPLEFT", 12, -10)
	local close = K.Button(frame, "X", 24, 20, function() frame:Hide() end)
	close:SetPoint("TOPRIGHT", -6, -6)

	local x = 10
	for _, key in ipairs(UI.order) do
		local tab = UI.tabs[key]
		local b = K.Flat(frame, 118, 22)
		b:SetPoint("TOPLEFT", x, -32)
		b:SetLabel(tab.title)
		b.label:SetJustifyH("CENTER")
		b:SetScript("OnClick", function() selectTab(key) end)
		tab.button = b
		x = x + 122
	end
	frame.content = CreateFrame("Frame", nil, frame)
	frame.content:SetPoint("TOPLEFT", 10, -60)
	frame.content:SetPoint("BOTTOMRIGHT", -10, 10)
	frame:Hide()
end

function UI.Toggle(tab)
	if not frame then build() end
	if frame:IsShown() and (not tab or tab == UI.current) then frame:Hide() return end
	frame:Show()
	selectTab(tab or UI.current or XNRTDB.settings.tab or (X.Team() and "roster" or "team"))
end
function XNRT_Toggle() UI.Toggle() end
function XNRT_AskSummon() X.AskSummon(not X.summons[X.Me()]) end
BINDING_HEADER_XNRT = "XNRT"
BINDING_NAME_XNRT_TOGGLE = "Open or close the XNRT window"
BINDING_NAME_XNRT_MARK = "Hold: mark enemies under the mouse"
BINDING_NAME_XNRT_SUMMON = "Ask for a summon (again: take it back)"

-- [[ shared bits for the tabs ]]
-- a raid / boss / player name list for pop-up menus
function UI.PlayerMenuItems(onPick, include)
	local items = {}
	local seen = {}
	local raid = X.Raid()
	if #raid > 0 then items[#items + 1] = {text = "In the raid", isTitle = true} end
	table.sort(raid, function(a, b) return a.name < b.name end)
	for _, m in ipairs(raid) do
		seen[m.name] = true
		items[#items + 1] = {text = X.ColorName(m.name, m.class), func = function() onPick(m.name) end, checked = include and include[m.name]}
	end
	local others = {}
	for name in pairs(X.Members()) do if not seen[name] then others[#others + 1] = name end end
	table.sort(others)
	if #others > 0 then items[#items + 1] = {text = "Team members", isTitle = true} end
	for _, name in ipairs(others) do
		items[#items + 1] = {text = X.ColorName(name, X.ClassOf(name)), func = function() onPick(name) end, checked = include and include[name]}
	end
	return items
end

-- [[ "up next" reminder ]] your assignments and the note for the next boss
local reminder
local function buildReminder()
	reminder = K.Panel(UIParent, 270, 60, K.colors.bg)
	_G.XNRTReminder = reminder
	reminder:SetPoint("TOPRIGHT", -220, -200)
	reminder:SetFrameStrata("MEDIUM")
	reminder:EnableMouse(true)
	reminder:SetMovable(true)
	reminder:SetClampedToScreen(true)
	reminder:RegisterForDrag("LeftButton")
	reminder:SetScript("OnDragStart", function(self) if not XNRTDB.settings.reminder.locked then self:StartMoving() end end)
	reminder:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		XNRTDB.settings.reminder.pos = {p, rp, x, y}
	end)
	local pos = XNRTDB.settings.reminder.pos
	if pos and pos[1] then reminder:ClearAllPoints() reminder:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
	-- the boss's picture from the game's encounter journal
	reminder.portrait = reminder:CreateTexture(nil, "ARTWORK")
	reminder.portrait:SetSize(64, 32)
	reminder.portrait:SetPoint("TOPLEFT", 6, -4)
	reminder.title = K.Label(reminder, "", "GameFontNormal")
	reminder.title:SetPoint("TOPLEFT", 8, -6)
	reminder.title:SetPoint("RIGHT", -24, 0)
	reminder.body = K.Label(reminder, "", "GameFontHighlightSmall")
	reminder.body:SetPoint("TOPLEFT", 8, -40)
	reminder.body:SetWidth(254)
	reminder.body:SetJustifyV("TOP")
	local hide = K.Button(reminder, "-", 18, 16, function() XNRTDB.settings.reminder.shown = false UI.UpdateReminder() X.Print("reminder hidden - /xnrt reminder shows it again") end)
	hide:SetPoint("TOPRIGHT", -4, -4)
	K.Tooltip(hide, "Hide the reminder", "/xnrt reminder shows it again")
	-- "Got it": tells the raid leader you have seen your assignments for this boss
	reminder.gotIt = K.Button(reminder, "Got it", 70, 18, function()
		local team, up = X.Team(), X.UpNext(X.Team())
		if team and up then X.Ack(team, up.raid, up.boss) end
		UI.UpdateReminder()
	end)
	reminder.gotIt:SetPoint("BOTTOMRIGHT", -6, 6)
	reminder.seen = K.Label(reminder, "|cff33ff33seen|r", "GameFontHighlightSmall")
	reminder.seen:SetPoint("BOTTOMRIGHT", -8, 8)
end
function UI.UpdateReminder()
	local team = X.Team()
	local up = team and X.UpNext(team)
	local show = XNRTDB and XNRTDB.settings.reminder.shown and up and IsInGroup()
	if not show then if reminder then reminder:Hide() end return end
	if not reminder then buildReminder() end
	local raid = X.FindRaid(up.raid, team)
	local bossName = up.boss
	for _, b in ipairs(raid and raid.bosses or {}) do if b.key == up.boss then bossName = b.name end end
	if up.boss == X.GENERAL then bossName = "Whole raid" elseif up.boss == X.TRASH then bossName = "Trash" end
	local portrait = X.BossPortrait(up.raid, up.boss)
	reminder.portrait:SetTexture(portrait)
	reminder.portrait:SetShown(portrait ~= nil)
	reminder.title:ClearAllPoints()
	reminder.title:SetPoint("TOPLEFT", portrait and 76 or 8, -6)
	reminder.title:SetPoint("RIGHT", -24, 0)
	reminder.title:SetText("Up next:\n|cffffffff" .. bossName .. "|r")
	local lines = {}
	local mine = X.MyAssignments(team, up.raid, up.boss)
	for _, job in ipairs(mine) do
		local others = {}
		for _, n in ipairs(job.with or {}) do if n ~= X.Me() then others[#others + 1] = X.Short(n) end end
		lines[#lines + 1] = X.MarkIcon(job.mark) .. " |cffffd100" .. (job.task or "") .. "|r" ..
			(#others > 0 and (" |cff999999with " .. table.concat(others, ", ") .. "|r") or "") .. (job.page and (" |cff777777(" .. job.page .. ")|r") or "")
	end
	if #lines == 0 then lines[1] = "|cff999999no assignment for you|r" end
	local note = X.Assignment(team, up.raid, up.boss).note
	if note and note ~= "" then lines[#lines + 1] = " " lines[#lines + 1] = note end
	reminder.body:SetText(table.concat(lines, "\n"))
	local asked = up.check and #mine > 0 and X.S().assignmentCheck
	local acked = asked and X.HasAcked(team, up.raid, up.boss, X.Me())
	reminder.gotIt:SetShown(asked and not acked)
	reminder.seen:SetShown(acked)
	reminder:SetHeight(48 + reminder.body:GetStringHeight() + (asked and 22 or 0))
	reminder:Show()
end
X.On("XNRT_DOC", function(_, key) if key == "next" or key:sub(1, 2) == "a:" then X.Debounce("reminder", 0.3, UI.UpdateReminder) end end)
X.On("XNRT_ACKS", function() X.Debounce("reminder", 0.1, UI.UpdateReminder) end)

-- [[ pull reminder ]] when a boss is pulled, your assignment for it shows big in the middle of the screen for a few
-- seconds (setting "pullFlash")
local flash
function UI.FlashAssignments(raidKey, bossKey)
	local team = X.Team()
	if not team or not X.S().pullFlash then return end
	local mine = X.MyAssignments(team, raidKey, bossKey)
	if #mine == 0 then return end
	if not flash then
		flash = CreateFrame("Frame", "XNRTPullFlash", UIParent)
		flash:SetSize(600, 120)
		flash:SetPoint("TOP", 0, -170)
		flash:SetFrameStrata("HIGH")
		flash.text = flash:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
		flash.text:SetPoint("TOP")
		flash.text:SetWidth(600)
		flash.text:SetJustifyH("CENTER")
		flash:SetScript("OnUpdate", function(self, elapsed)
			self.left = (self.left or 0) - elapsed
			if self.left <= 0 then self:Hide() return end
			self:SetAlpha(math.min(1, self.left / 1))
		end)
	end
	local lines = {}
	for _, job in ipairs(mine) do lines[#lines + 1] = X.MarkIcon(job.mark, 28) .. " " .. (job.task or "") end
	flash.text:SetText(table.concat(lines, "\n"))
	flash.left = 5
	flash:SetAlpha(1)
	flash:Show()
end
X.On("ENCOUNTER_START", function(encID, name)
	encID, name = X.Plain(encID), X.Plain(name)
	local team = X.Team()
	if not team then return end
	local raid, boss = X.BossByEncounter(encID)
	if not boss and name then
		for _, r in ipairs(X.RaidList(team)) do
			for _, b in ipairs(r.bosses) do if b.name == name then raid, boss = r, b end end
		end
	end
	if raid and boss then UI.FlashAssignments(raid.key, boss.key) return end
	local up = X.UpNext(team)
	if up then UI.FlashAssignments(up.raid, up.boss) end
end)
X.On("GROUP_ROSTER_UPDATE", function() X.Debounce("reminder", 1, UI.UpdateReminder) end)
X.On("XNRT_TEAM", function() X.Debounce("reminder", 0.3, UI.UpdateReminder) end)

-- [[ break timer ]]
local breakBar
X.On("XNRT_BREAK", function()
	if not breakBar then
		breakBar = K.Panel(UIParent, 200, 28, K.colors.bg)
		breakBar:SetPoint("TOP", 0, -140)
		breakBar.text = K.Label(breakBar, "", "GameFontNormalLarge", "CENTER")
		breakBar.text:SetPoint("CENTER")
		breakBar:SetScript("OnUpdate", function(self)
			local left = X.breakEnds and (X.breakEnds - GetTime())
			if not left or left <= 0 then X.breakEnds = nil self:Hide() return end
			self.text:SetText("Break  " .. X.Clock(left))
		end)
	end
	breakBar:SetShown(X.breakEnds ~= nil)
end)

-- [[ summon list ]] warlocks: click a name = target that player and cast Ritual of Summoning (secure buttons, so the
-- list is only changed outside combat; it lives in its own frame so the main window never becomes protected)
local summon
local SUMMON_ROWS = 8
local function buildSummon()
	summon = K.Panel(UIParent, 220, 40 + SUMMON_ROWS * 20, K.colors.bg)
	_G.XNRTSummonFrame = summon
	summon:SetPoint("LEFT", 40, 80)
	summon:SetFrameStrata("MEDIUM")
	summon:EnableMouse(true)
	summon:SetMovable(true)
	summon:RegisterForDrag("LeftButton")
	summon:SetScript("OnDragStart", summon.StartMoving)
	summon:SetScript("OnDragStop", summon.StopMovingOrSizing)
	summon.title = K.Label(summon, "Summons", "GameFontNormal")
	summon.title:SetPoint("TOPLEFT", 8, -6)
	local close = K.Button(summon, "X", 18, 16, function() if not InCombatLockdown() then summon:Hide() UI.Refresh() end end)
	close:SetPoint("TOPRIGHT", -4, -4)
	summon.rows = {}
	for i = 1, SUMMON_ROWS do
		local b = CreateFrame("Button", "XNRTSummonButton" .. i, summon, "SecureActionButtonTemplate,BackdropTemplate")
		b:SetSize(204, 18)
		b:SetPoint("TOPLEFT", 8, -24 - (i - 1) * 20)
		K.Backdrop(b, K.colors.row, {0, 0, 0, 0})
		b:RegisterForClicks("AnyUp", "AnyDown")
		b:SetAttribute("useOnKeyDown", false)
		b:SetAttribute("type", "macro")
		b.label = K.Label(b, "")
		b.label:SetPoint("LEFT", 4, 0)
		b:Hide()
		summon.rows[i] = b
	end
	summon.empty = K.Label(summon, "nobody needs a summon", "GameFontDisableSmall")
	summon.empty:SetPoint("TOPLEFT", 10, -28)
end
function UI.UpdateSummons(open)
	if InCombatLockdown() then return end
	local isLock = select(2, UnitClass("player")) == "WARLOCK"
	local list = X.SummonList()
	if not summon then
		if not (open or (isLock and #list > 0 and list[1].asked)) then return end
		buildSummon()
	end
	for i, b in ipairs(summon.rows) do
		local e = list[i]
		if e then
			b.label:SetText(X.ColorName(e.name, e.class) .. (e.asked and "  |cff33ff33asked|r" or ("  |cff999999" .. (e.zone or "") .. "|r")))
			b:SetAttribute("macrotext", "/target " .. e.unit .. "\n/cast Ritual of Summoning")
			b:Show()
		else
			b:Hide()
		end
	end
	summon.empty:SetShown(#list == 0)
	if open or (isLock and #list > 0 and list[1].asked) then summon:Show() end
end
function UI.SummonsShown() return summon ~= nil and summon:IsShown() end
-- show / hide (the list holds secure buttons: the game only lets it change outside combat)
function UI.ToggleSummons()
	if InCombatLockdown() then X.Print("the summon list can only be shown or hidden outside combat") return end
	if UI.SummonsShown() then summon:Hide() else UI.UpdateSummons(true) end
	UI.Refresh()
end
X.On("XNRT_SUMMONS", function() UI.UpdateSummons(false) end)
X.On("PLAYER_REGEN_ENABLED", function() if summon and summon:IsShown() then UI.UpdateSummons(false) end end)

-- [[ minimap button ]]
local mm
local function placeMinimap()
	local angle = math.rad(XNRTDB.settings.minimap.angle or 200)
	local r = (Minimap:GetWidth() or 140) / 2 + 5
	mm:ClearAllPoints()
	mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end
function UI.UpdateMinimap()
	if not Minimap then return end
	if not mm then
		mm = CreateFrame("Button", "XNRTMinimapButton", Minimap)
		mm:SetSize(31, 31)
		mm:SetFrameStrata("MEDIUM")
		mm:SetFrameLevel(8)
		mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		mm:RegisterForDrag("LeftButton")
		mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
		local bg = mm:CreateTexture(nil, "BACKGROUND")
		bg:SetSize(20, 20)
		bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
		bg:SetPoint("TOPLEFT", 7, -5)
		local icon = mm:CreateTexture(nil, "ARTWORK")
		icon:SetSize(17, 17)
		icon:SetTexture("Interface\\Icons\\Achievement_Boss_Onyxia")
		icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		icon:SetPoint("TOPLEFT", 7, -6)
		local border = mm:CreateTexture(nil, "OVERLAY")
		border:SetSize(53, 53)
		border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
		border:SetPoint("TOPLEFT")
		mm:SetScript("OnClick", function(_, button)
			if button == "RightButton" then
				XNRTDB.settings.reminder.shown = not XNRTDB.settings.reminder.shown
				UI.UpdateReminder()
			else
				UI.Toggle()
			end
		end)
		mm:SetScript("OnDragStart", function(self)
			self:SetScript("OnUpdate", function()
				local cx, cy = Minimap:GetCenter()
				local scale = Minimap:GetEffectiveScale()
				local x, y = GetCursorPosition()
				XNRTDB.settings.minimap.angle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
				placeMinimap()
			end)
		end)
		mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
		K.Tooltip(mm, "XNRT", "Left-click: open the window\nRight-click: show / hide the up-next reminder\nDrag: move this button")
	end
	placeMinimap()
	mm:SetShown(not XNRTDB.settings.minimap.hide)
end

-- [[ slash commands ]]
local HELP = {
	"/xnrt - open the window",
	"/xnrt summon - ask for a summon (again: take it back)",
	"/xnrt pull [seconds] - pull timer   /xnrt break [minutes] - break (0 stops it)",
	"/xnrt sort - sort raid groups by class order",
	"/xnrt check - buff check   /xnrt ready - ready check",
	"/xnrt reminder - show the up-next reminder   /xnrt summons - show / hide the summon list",
	"/xnrt log - start a raid log here   /xnrt end - end the raid log",
	"/xnrt minimap - show / hide the minimap button",
}
SLASH_XNRT1 = "/xnrt"
SlashCmdList.XNRT = function(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "" then UI.Toggle()
	elseif cmd == "summon" then XNRT_AskSummon()
	elseif cmd == "summons" then UI.ToggleSummons()
	elseif cmd == "pull" then X.Pull(rest ~= "" and rest or 10)
	elseif cmd == "break" then X.Break(rest ~= "" and rest or 5)
	elseif cmd == "sort" then X.SortRaidGroups()
	elseif cmd == "check" then X.BuffCheck() for _, l in ipairs(X.BuffCheckLines()) do X.Print(l) end
	elseif cmd == "ready" then C_PartyInfo.DoReadyCheck()
	elseif cmd == "reminder" then XNRTDB.settings.reminder.shown = true UI.UpdateReminder()
	elseif cmd == "log" then X.StartLogHere()
	elseif cmd == "end" then X.EndRaid("ended by hand")
	elseif cmd == "comm" then X.CommReport()
	elseif cmd == "minimap" then XNRTDB.settings.minimap.hide = not XNRTDB.settings.minimap.hide UI.UpdateMinimap()
	elseif cmd == "debug" then XNRTDB.settings.debug = not XNRTDB.settings.debug X.Print("debug " .. (XNRTDB.settings.debug and "on" or "off"))
	else for _, l in ipairs(HELP) do X.Print(l) end end
end

X.On("PLAYER_LOGIN", function()
	UI.UpdateMinimap()
	X.After(5, UI.UpdateReminder)
end)

-- The XNRT window: tabs Team, Raid, Loot, History, Tools (and Test, for now). Plus the break timer, minimap button,
-- slash commands and key bindings.
local ADDON, X = ...
local K = X.K
local UI = {tabs = {}, order = {}}
X.UI = UI

local W, H = 900, 590
UI.W, UI.H = W - 20, H - 70 -- content area

-- a tab: build(panel) once, refresh(panel) whenever something changed while it is shown. The tabs show in this order,
-- whatever order their files load in.
UI.ORDER = {team = 1, raid = 2, loot = 3, history = 4, tools = 5, test = 6}
function UI.AddTab(key, title, build, refresh)
	UI.tabs[key] = {key = key, title = title, build = build, refresh = refresh}
	UI.order[#UI.order + 1] = key
	table.sort(UI.order, function(a, b) return (UI.ORDER[a] or 99) < (UI.ORDER[b] or 99) end)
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
		local log = X.ActiveLog()
		frame.title:SetText("|cff8f6cffXNRT|r  " .. (log and ("|cff33ff33log running|r " .. X.Clock(X.LogDuration(log)) ..
			(log.team and ("  |cffffd100" .. log.team .. "|r") or "  |cff999999no team yet|r")) or "|cff999999no log running|r"))
		local tab = UI.tabs[UI.current]
		if tab and tab.panel and tab.refresh then
			local ok, err = pcall(tab.refresh, tab.panel)
			if not ok then X.OnError(err) end
		end
	end
	if now then run() else X.Debounce("ui", 0.15, run) end
end
for _, e in ipairs({"XNRT_LOG", "XNRT_LOOT", "XNRT_TEAMS", "XNRT_ROLES", "XNRT_PEERS", "XNRT_BUFFCHECK", "XNRT_CONSUMABLES",
	"XNRT_MOVER", "XNRT_LAYOUTS", "XNRT_BREAK", "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "XNRT_LOCKOUTS"}) do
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
		local b = K.Flat(frame, 110, 22)
		b:SetPoint("TOPLEFT", x, -32)
		b:SetLabel(tab.title)
		b.label:SetJustifyH("CENTER")
		b:SetScript("OnClick", function() selectTab(key) end)
		tab.button = b
		x = x + 114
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
	selectTab(tab or UI.current or (UI.tabs[XNRTDB.settings.tab or ""] and XNRTDB.settings.tab) or "team")
end
function XNRT_Toggle() UI.Toggle() end
BINDING_HEADER_XNRT = "XNRT"
BINDING_NAME_XNRT_TOGGLE = "Open or close the XNRT window"
BINDING_NAME_XNRT_MARK = "Hold: mark enemies under the mouse"

-- [[ shared bits for the tabs ]]
-- the players of the raid for pop-up menus
function UI.PlayerMenuItems(onPick, include)
	local items = {}
	local raid = X.Raid()
	if #raid > 0 then items[#items + 1] = {text = "In the raid", isTitle = true} end
	table.sort(raid, function(a, b) return a.name < b.name end)
	for _, m in ipairs(raid) do
		items[#items + 1] = {text = X.ColorName(m.name, m.class), func = function() onPick(m.name) end, checked = include and include[m.name]}
	end
	return items
end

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
			if not left or left <= 0 then self:Hide() return end -- Tools.lua says that it is over
			self.text:SetText("Break  " .. X.Clock(left))
		end)
	end
	breakBar:SetShown(X.breakEnds ~= nil)
end)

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
		mm:SetScript("OnClick", function() UI.Toggle() end)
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
		K.Tooltip(mm, "XNRT", "Click: open the window\nDrag: move this button")
	end
	placeMinimap()
	mm:SetShown(not XNRTDB.settings.minimap.hide)
end

-- [[ slash commands ]]
local HELP = {
	"/xnrt - open the window",
	"/xnrt start - start a log   /xnrt stop - stop the log",
	"/xnrt pull [seconds] - pull timer   /xnrt break [minutes] - break (0 stops it)",
	"/xnrt sort - sort raid groups by class order (/xnrt sort stop: stop moving players)   /xnrt ground - show / hide the ground markers",
	"/xnrt lootdebug - what the loot window and the loot rules see (to find problems)",
	"/xnrt usable <item link or id> - can this character use that item? (what Only show loot I can use sees)",
	"/xnrt check - buff check   /xnrt ready - ready check",
	"/xnrt comm - what XNRT sends and receives (to find problems)",
	"/xnrt minimap - show / hide the minimap button",
}
-- other files add their own: UI.slash.word = function(rest) ... end
UI.slash = {}
SLASH_XNRT1 = "/xnrt"
SlashCmdList.XNRT = function(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "" then UI.Toggle()
	elseif UI.slash[cmd] then UI.slash[cmd](rest)
	elseif cmd == "start" then X.StartLog()
	elseif cmd == "stop" then X.StopLog()
	elseif cmd == "pull" then X.Pull(rest ~= "" and rest or 10)
	elseif cmd == "break" then X.Break(rest ~= "" and rest or 5)
	elseif cmd == "sort" then if rest:lower() == "stop" then X.StopMover() else X.SortRaidGroups() end
	elseif cmd == "check" then X.BuffCheck() for _, l in ipairs(X.BuffCheckLines()) do X.Print(l) end
	elseif cmd == "ready" then C_PartyInfo.DoReadyCheck()
	elseif cmd == "comm" then X.CommReport()
	elseif cmd == "usable" then X.UsableReport(rest)
	elseif cmd == "minimap" then XNRTDB.settings.minimap.hide = not XNRTDB.settings.minimap.hide UI.UpdateMinimap()
	elseif cmd == "debug" then XNRTDB.settings.debug = not XNRTDB.settings.debug X.Print("debug " .. (XNRTDB.settings.debug and "on" or "off"))
	else for _, l in ipairs(HELP) do X.Print(l) end end
end

X.On("PLAYER_LOGIN", function()
	UI.UpdateMinimap()
end)

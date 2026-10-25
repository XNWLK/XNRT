-- Team tab: create the raid team, roles (only leaders change them), and settings.
local ADDON, X = ...
local K, UI = X.K, X.UI

local P
local function team() return X.Team() end

local function build(panel)
	P = panel
	P.head = K.Label(P, "", "GameFontNormalLarge")
	P.head:SetPoint("TOPLEFT", 0, -2)
	P.info = K.Label(P, "", "GameFontHighlightSmall")
	P.info:SetPoint("TOPLEFT", 0, -26)
	P.info:SetWidth(430)
	P.create = K.Button(P, "Create my raid team", 170, 24, function()
		K.Ask("Name of your raid team", "", false, function(v)
			v = X.Trim(v)
			if v == "" then return end
			X.CreateTeam(v)
			UI.Refresh(true)
		end, "Create")
	end)
	P.create:SetPoint("TOPLEFT", 0, -110)
	P.rename = K.Button(P, "Rename", 80, 20, function()
		local t = team()
		K.Ask("New name of the team", X.TeamName(t), false, function(v)
			v = X.Trim(v)
			if v ~= "" then X.EditDoc(t, "team", function(d) d.name = v end) end
		end, "Rename")
	end)
	P.rename:SetPoint("TOPLEFT", 0, -70)
	P.switch = K.Button(P, "Switch team", 100, 20, function(self)
		local items = {}
		for _, t in ipairs(X.Teams()) do
			items[#items + 1] = {text = X.TeamName(t) .. "  |cff999999(" .. X.Short((X.Doc(t, "team") or {}).owner) .. ")|r", checked = t == team(), func = function() X.SetActiveTeam(t.id) end}
		end
		K.Menu(self, items)
	end)
	P.switch:SetPoint("LEFT", P.rename, "RIGHT", 4, 0)
	P.newTeam = K.Button(P, "Another team...", 110, 20, function() P.create:Click() end)
	P.newTeam:SetPoint("LEFT", P.switch, "RIGHT", 4, 0)
	P.rolesTitle = K.Label(P, "Roles", "GameFontNormal")
	P.rolesTitle:SetPoint("TOPLEFT", 0, -100)
	P.rolesHelp = K.Label(P, "", "GameFontDisableSmall")
	P.rolesHelp:SetPoint("TOPLEFT", 0, -118)
	P.rolesHelp:SetWidth(430)
	P.roles = K.List(P, 430, UI.H - 170, 18, function(row, item)
		row:SetLabel(item.text)
		row:SetScript("OnClick", function(self)
			local t = team()
			if not X.CanEdit(t, "team") or item.owner then return end
			K.Menu(self, {
				{text = X.Short(item.name), isTitle = true},
				{text = "Leader", checked = item.role == "leader", func = function() X.SetRole(t, item.name, "leader") end},
				{text = "Officer", checked = item.role == "officer", func = function() X.SetRole(t, item.name, "officer") end},
				{text = "Raider", checked = item.role == "raider", func = function() X.SetRole(t, item.name, "raider") end},
			})
		end)
	end)
	P.roles:SetPoint("TOPLEFT", 0, -150)

	-- settings
	local sx = 460
	local y = -2
	local function line(h) local at = y y = y - (h or 26) return at end
	P.setTitle = K.Label(P, "Settings (only for you)", "GameFontNormalLarge")
	P.setTitle:SetPoint("TOPLEFT", sx, line(30))
	P.quality = K.Button(P, "", 250, 22, function(self)
		local items = {}
		for _, q in ipairs({{2, "uncommon (green)"}, {3, "rare (blue)"}, {4, "epic (purple)"}, {5, "legendary"}}) do
			items[#items + 1] = {text = "|cff" .. X.QUALITY_HEX[q[1]] .. q[2] .. "|r", checked = X.S().lootQuality == q[1], func = function() X.S().lootQuality = q[1] UI.Refresh(true) end}
		end
		K.Menu(self, items)
	end)
	P.quality:SetPoint("TOPLEFT", sx, line())
	K.Tooltip(P.quality, "Logged loot", "Only matters for whoever records the raid (the raid leader, or an officer).")
	P.reminderShown = K.Check(P, "Show the up-next reminder (your assignments for the next boss)", function(v) X.S().reminder.shown = v UI.UpdateReminder() end)
	P.reminderShown:SetPoint("TOPLEFT", sx, line())
	P.reminderLocked = K.Check(P, "Lock the reminder in place", function(v) X.S().reminder.locked = v end)
	P.reminderLocked:SetPoint("TOPLEFT", sx, line())
	P.minimap = K.Check(P, "Minimap button", function(v) X.S().minimap.hide = not v UI.UpdateMinimap() end)
	P.minimap:SetPoint("TOPLEFT", sx, line())
	P.recent = K.Button(P, "", 250, 22, function(self)
		local items = {}
		for _, n in ipairs({5, 10, 15, 25, 50}) do items[#items + 1] = {text = n .. " raids", checked = X.S().historyRecent == n, func = function() X.S().historyRecent = n UI.Refresh(true) end} end
		K.Menu(self, items)
	end)
	P.recent:SetPoint("TOPLEFT", sx, line())
	K.Tooltip(P.recent, "History you get by yourself", "The newest raid logs are sent to you when you join the raid. Older ones: History tab, 'Load older raids'.")
	P.combatLog = K.Check(P, "Combat log for Warcraft Logs while a raid log runs (/combatlog)", function(v) X.S().combatLog = v X.UpdateCombatLog() end)
	P.combatLog:SetPoint("TOPLEFT", sx, line())
	K.Tooltip(P.combatLog, "Combat log", "Leaders and officers: when a raid log starts (also with 'Start a log here') the game writes its combat log to Logs\\WoWCombatLog*.txt for the Warcraft Logs uploader; it stops when the raid is over.")
	P.advancedLog = K.Check(P, "Turn on Advanced Combat Logging for it (Warcraft Logs needs it)", function(v) X.S().advancedLog = v end)
	P.advancedLog:SetPoint("TOPLEFT", sx, line())
	P.shareLocks = K.Check(P, "Share my characters' raid lockouts with the raid", function(v) X.S().shareLockouts = v if v then X.ShareLockouts() end end)
	P.shareLocks:SetPoint("TOPLEFT", sx, line())
	P.ackCheck = K.Check(P, "Assignment check: raiders confirm theirs with \"Got it\"", function(v) X.S().assignmentCheck = v UI.UpdateReminder() end)
	P.ackCheck:SetPoint("TOPLEFT", sx, line())
	K.Tooltip(P.ackCheck, "Assignment check", "Leaders and officers: when you make a boss up next, raiders get a \"Got it\" button on their reminder, and the Assignments page shows who has pressed it. Raiders: turn this off to hide the button.")
	P.pullFlash = K.Check(P, "Show my assignment big on screen when a boss is pulled", function(v) X.S().pullFlash = v end)
	P.pullFlash:SetPoint("TOPLEFT", sx, line())
	P.debug = K.Check(P, "Debug messages", function(v) X.S().debug = v end)
	P.debug:SetPoint("TOPLEFT", sx, line(30))
	P.about = K.Label(P, "", "GameFontDisableSmall")
	P.about:SetPoint("TOPLEFT", sx, line(70))
	P.about:SetWidth(420)
	P.forget = K.Button(P, "Remove this team from my XNRT", 230, 22, function()
		local t = team()
		if not t then return end
		K.Ask("Remove '" .. X.TeamName(t) .. "' and its history from your XNRT? Type yes:", "", false, function(v)
			if v:lower() == "yes" then X.DeleteTeam(t.id) UI.Refresh(true) end
		end, "Remove")
	end)
	P.forget:SetPoint("TOPLEFT", sx, line())
end

local function refresh()
	local t = team()
	P.create:SetShown(t == nil)
	P.rename:SetShown(t ~= nil and X.CanEdit(t, "team"))
	P.switch:SetShown(#X.Teams() > 1)
	P.newTeam:SetShown(t ~= nil)
	P.rolesTitle:SetShown(t ~= nil)
	P.rolesHelp:SetShown(t ~= nil)
	P.roles:SetShown(t ~= nil)
	P.forget:SetShown(t ~= nil)
	if not t then
		P.head:SetText("No raid team")
		P.info:SetText("Raid leaders: create your team here - you become its leader.\n\nEveryone else: nothing to do. When you are in a raid with a team's leader, " ..
			"you join their team by yourself and see the assignments, the raid log and the history.")
	else
		local d = X.Doc(t, "team") or {}
		P.head:SetText(X.TeamName(t))
		P.info:SetText("Created by " .. X.Short(d.owner) .. ".  You are |cffffd100" .. X.MyRole(t) .. "|r.")
		P.rolesHelp:SetText(X.CanEdit(t, "team") and "Click a player to make them leader, officer or raider. Officers edit assignments, layouts, sign-ups and the raid log; raiders only look." or
			"Leaders change roles. Officers edit assignments, layouts, sign-ups and the raid log; raiders only look.")
		local names = {}
		local seen = {}
		local function add(n) if n and not seen[n] then seen[n] = true names[#names + 1] = n end end
		add(d.owner)
		for n in pairs(d.roles or {}) do add(n) end
		for n in pairs(X.Members(t)) do add(n) end
		for _, m in ipairs(X.Raid()) do add(m.name) end
		local items = {}
		for _, n in ipairs(names) do
			local role = X.Role(t, n)
			items[#items + 1] = {name = n, role = role, owner = n == d.owner,
				text = (role == "leader" and "|cffff9933leader|r " or role == "officer" and "|cff66ccffofficer|r " or "|cff777777raider|r ") ..
					X.IconName(n, X.ClassOf(n, t)) .. (n == d.owner and " |cff999999(created the team)|r" or "")}
		end
		table.sort(items, function(a, b)
			local ra, rb = X.ROLE_RANK[a.role], X.ROLE_RANK[b.role]
			if ra ~= rb then return ra > rb end
			return a.name < b.name
		end)
		P.roles:SetItems(items)
	end
	local qn = {[2] = "uncommon", [3] = "rare", [4] = "epic", [5] = "legendary"}
	P.quality:SetText("Log loot: " .. (qn[X.S().lootQuality] or "epic") .. " and better")
	P.reminderShown:SetChecked(X.S().reminder.shown)
	P.reminderLocked:SetChecked(X.S().reminder.locked)
	P.minimap:SetChecked(not X.S().minimap.hide)
	P.recent:SetText("History sent to me by itself: " .. X.S().historyRecent .. " raids")
	P.debug:SetChecked(X.S().debug)
	P.shareLocks:SetChecked(X.S().shareLockouts)
	P.ackCheck:SetChecked(X.S().assignmentCheck)
	P.pullFlash:SetChecked(X.S().pullFlash)
	P.combatLog:SetChecked(X.S().combatLog)
	P.advancedLog:SetChecked(X.S().advancedLog)
	P.about:SetText("XNRT " .. X.VERSION .. "\n\nEverything XNRT shares goes only to the players in your raid group, never to guild or public chat. " ..
		"Changes made during a boss fight are sent when the fight is over (the game holds addon messages then).\n\n/xnrt help lists the commands.")
end

UI.AddTab("team", "Team", build, refresh)

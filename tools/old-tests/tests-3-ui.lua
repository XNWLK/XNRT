-- XNRT test scenes, part 3: the window. Every tab opens and redraws without errors for a leader and a raider, and the
-- main buttons do what they say. (The stand-in frames accept any method, so this proves the window's own logic runs;
-- tools/check-api.js proves the methods exist in the Forever client.)
local function A(p) return p.X end

local function journal()
	W.journal = {{name = "Barrow Deeps", map = 2900, bosses = {{name = "Grave Warden", enc = 3001}, {name = "Lady Mournwhisper", enc = 3002}}}}
end

T.scene("ui: every tab for a leader and a raider", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Tor:WARRIOR", "Mo:MAGE"})
	journal()
	W.items[16900] = {name = "Stormrage Cover", q = 4}
	local xn, tor = ps[1], ps[3]
	local X = A(xn)
	-- before a team exists
	xn.env.SlashCmdList.XNRT("")
	X.UI.Select("team")
	W.advance(1)
	T.ok("no team: create button", W.findButton(xn, "Create my raid team") ~= nil)
	local team = X.CreateTeam("Night Shift")
	X.SetRole(team, "Ann-Stormreach", "officer")
	W.makeGroup({"Xn", "Ann", "Tor", "Mo"})
	W.advance(15)
	-- a raid with a log, assignments, sign-ups
	for _, p in ipairs(ps) do p.instance = {name = "Barrow Deeps", id = 2900, size = 10, map = 2900} p.zone = "Barrow Deeps" W.fire(p, "ZONE_CHANGED_NEW_AREA") end
	W.advance(10)
	X.AddRow(team, "barrow-deeps", "grave-warden", "Main tank", 8, {"Tor-Stormreach"})
	X.SetUpNext(team, "barrow-deeps", "grave-warden")
	W.advance(5)
	local rem = tor.env.XNRTReminder
	T.ok("Tor's reminder is shown", rem and rem:IsShown())
	T.ok("Tor's reminder names his job", rem and W.screen(tor, rem):find("Main tank", 1, true) ~= nil, rem and W.screen(tor, rem))
	X.ImportSignupText("Ann priest\nTor warrior\nMo mage bench")
	X.SaveLayout(team, "Thursday", X.AutoLayout({"Xn-Stormreach", "Ann-Stormreach", "Tor-Stormreach", "Mo-Stormreach"}, team))
	for _, p in ipairs(ps) do p.combat = true end
	W.encounter = {id = 3001}
	W.fireGroup("ENCOUNTER_START", 3001, "Grave Warden", 9, 4)
	W.advance(60)
	W.encounter = nil
	W.fireGroup("ENCOUNTER_END", 3001, "Grave Warden", 9, 4, 1)
	for _, p in ipairs(ps) do p.combat = false W.fire(p, "PLAYER_REGEN_ENABLED") end
	W.fireGroup("CHAT_MSG_LOOT", "Mo receives loot: " .. W.link(16900) .. ".", "Mo")
	W.advance(20)
	for _, who in ipairs({xn, tor}) do
		local Y = A(who)
		if not who.env.XNRTFrame or not who.env.XNRTFrame:IsShown() then who.env.SlashCmdList.XNRT("") end
		for _, tab in ipairs({"roster", "assign", "raid", "history", "tools", "team"}) do
			Y.UI.Select(tab)
			W.advance(0.5)
		end
		T.ok(who.short .. ": the window is open", who.env.XNRTFrame:IsShown())
	end
	-- after the kill the reminder moved on to the next boss
	T.ok("Tor's reminder: next boss after the kill", W.screen(tor, rem):find("Lady Mournwhisper", 1, true) ~= nil, W.screen(tor, rem))
	-- raiders see no edit buttons
	A(tor).UI.Select("roster")
	W.advance(0.5)
	T.check("Tor has no sort button", W.findButton(tor, "Sort groups by class"), nil)
	A(xn).UI.Select("roster")
	W.advance(0.5)
	T.ok("Xn has the sort button", W.findButton(xn, "Sort groups by class") ~= nil)
	-- the raid tab shows the kill and the loot
	A(xn).UI.Select("raid")
	W.advance(0.5)
	local screen = W.screen(xn, xn.env.XNRTFrame)
	T.ok("raid tab: boss", screen:find("Grave Warden", 1, true) ~= nil)
	T.ok("raid tab: loot", screen:find("Stormrage Cover", 1, true) ~= nil)
	-- history: players view
	A(xn).UI.Select("history")
	W.click(xn, "Players")
	W.advance(0.5)
	T.ok("history: players listed", W.screen(xn, xn.env.XNRTFrame):find("Mo", 1, true) ~= nil)
	-- tools: buff check button
	A(xn).UI.Select("tools")
	W.click(xn, "Buff check")
	W.advance(0.5)
	T.ok("buff check ran", A(xn).lastBuffCheck ~= nil)
	W.click(xn, "Who has XNRT")
	W.advance(0.5)
	T.ok("versions: 4 of 4", W.screen(xn, xn.env.XNRTFrame):find("4 of 4 have XNRT", 1, true) ~= nil, W.screen(xn, xn.env.XNRTFrame):match("%d of %d[^\n]*"))
	-- slash commands
	for _, cmd in ipairs({"help", "summon", "summons", "check", "reminder", "minimap", "minimap", "sort"}) do xn.env.SlashCmdList.XNRT(cmd) end
	W.advance(5)
end)

-- XNRT test scenes, part 6: raid logs made from Warcraft Logs reports by Xn's WCL analyzer page (xnwlk.github.io/WCL).
-- WCL_CODE = the code the page made of a made-up report (tools/fixtures/wcl-raid.txt; the page's tools/check-xnrt.mjs
-- writes it and runs these scenes with its newest code). The report: Hyjal Summit, 7 players, Bandit Lord (wipe, kill),
-- Old Shade (kill, without Hex Qt), Twin Seer (wipe, kill); Hex Qt left after the first boss and came back for the last.
local A = T.X

local function open(p, tab)
	if not (p.env.XNRTFrame and p.env.XNRTFrame:IsShown()) then p.env.SlashCmdList.XNRT("") end
	A(p).UI.Select(tab)
	W.advance(0.5)
end
local function shows(p, text) return W.screen(p, p.env.XNRTFrame):find(text, 1, true) ~= nil end
local function dialog(p, text)
	local d = p.env.XNRTDialog
	if d.area:IsShown() then d.area:SetText(text) else d.line:SetText(text) end
	d.ok:Click()
	W.advance(0.5)
end
local START = 1796000000

T.scene("wcl: a Warcraft Logs report imported as a raid log", function()
	T.ok("the code is there (tools/fixtures/wcl-raid.txt)", type(WCL_CODE) == "string" and WCL_CODE:find("^XNRTLOG1:") ~= nil)
	if type(WCL_CODE) ~= "string" then return end
	local ps = T.world({"Xn Xn:WARLOCK"})
	local xn, X = ps[1], A(ps[1])
	-- through the History tab, as Xn does it
	open(xn, "history")
	W.click(xn, "Import a log code...")
	dialog(xn, WCL_CODE)
	T.check("one log", #X.Logs(), 1)
	local log = X.Logs()[1]
	if not log then return end
	T.check("from Warcraft Logs", log.by, "Warcraft Logs")
	T.check("the report's code kept", log.wcl, "XnrtRaid12345678")
	T.check("zone", log.zone, "Hyjal Summit")
	T.check("started", log.started, START)
	T.check("stopped", log.stopped, START + 1300)
	T.check("no team yet", log.team, nil)
	T.check("kills", log.kills, 3)
	T.check("not running", X.ActiveLog(), nil)
	-- bosses
	T.check("bosses", #log.bosses, 3)
	local b = log.bosses[1]
	T.check("boss name", b.name, "Bandit Lord")
	T.check("encounter id", b.id, 3337)
	T.check("pulls", b.pulls, 2)
	T.check("wipes", b.wipes, 1)
	T.check("killed at", b.killed, START + 520)
	T.check("kill took", b.dur, 120)
	T.check("tries", #b.tries, 2)
	T.check("second try a kill", b.tries[2].k, true)
	T.check("first try a wipe", b.tries[1].k, nil)
	T.check("its fight reports", table.concat(b.reps, ","), "1,2")
	T.check("Old Shade: one pull", log.bosses[2].pulls, 1)
	-- fight reports
	T.check("reports", #log.reps, 5)
	local wipe = log.reps[1]
	T.check("a wipe", wipe.kill, false)
	T.check("died first", wipe.first and wipe.first.name, "Bear Spec")
	T.check("died after", wipe.first and wipe.first.t, 30)
	T.check("deaths of Bear", wipe.players["Bear Spec"].x, 1)
	T.check("class in the report", wipe.players["Amon Raa"].c, "WARLOCK")
	T.check("interrupts (the demon's for its owner)", log.reps[2].players["Amon Raa"].i, 1)
	T.check("dispels", log.reps[3].players["Sesori Sesori"].di, 2)
	T.check("Hex not at Old Shade", log.reps[3].players["Hex Qt"], nil)
	-- History numbers
	local attended, raids, present, kills, minutes = X.Attendance(nil, "Hex Qt")
	T.check("Hex: raids", attended .. "/" .. raids, "1/1")
	T.check("Hex: kills present for", present .. "/" .. kills, "2/3")
	T.check("Hex: minutes (gone in between)", minutes, 12)
	local _, _, present2, _, minutes2 = X.Attendance(nil, "Amon Raa")
	T.check("Amon: kills present for", present2, 3)
	T.check("Amon: minutes", minutes2, 20)
	T.check("players in History", #X.HistoryPlayers(), 7)
	local seen = false
	for _, n in ipairs(X.HistoryPlayers()) do if n == "Ïneffective Holyshock" then seen = true end end
	T.ok("a name with an accent", seen)
	local trend = X.PlayerTrend("Amon Raa")
	T.check("trend: one point per kill", #trend, 3)
	T.check("trend: damage per second with the demon", trend[1] and math.floor(trend[1].dps + 0.5), 430)
	T.check("trend: oldest first", trend[1] and trend[1].boss, "Bandit Lord")
	T.check("trend: healer", math.floor(X.PlayerTrend("Sesori Sesori")[1].hps + 0.5), 300)
	T.check("trend of Hex: two kills", #X.PlayerTrend("Hex Qt"), 2)
	-- the Raid tab
	T.check("shown in the Raid tab", X.UI.current, "raid")
	T.ok("Raid tab: from Warcraft Logs", shows(xn, "from Warcraft Logs"))
	T.ok("Raid tab: not 'logged by Warcraft Logs'", not shows(xn, "logged by"))
	T.ok("Raid tab: Bandit Lord", shows(xn, "Bandit Lord"))
	-- the same report again: kept once
	local again, note = X.ImportLogCode(WCL_CODE)
	T.check("twice", note, "you have this raid log already")
	T.ok("the copy I have", again == log)
	T.check("still one log", #X.Logs(), 1)
	-- a team on it, then the report grew (a newer code of it): replaced, the team stays
	X.AssignLog("Xn raid", log)
	log.stopped = log.stopped - 600
	local newer, note2 = X.ImportLogCode(WCL_CODE)
	T.check("grew", note2, "updated: this code has more of that raid than the copy you had")
	T.check("team kept", newer and newer.team, "Xn raid")
	T.check("stop of the newer copy", newer and newer.stopped, START + 1300)
	T.check("still one", #X.Logs(), 1)
	T.check("team attendance", select(2, X.Attendance("Xn raid", "Hex Qt")), 1)
end)

T.scene("wcl: the game's own log of the same night is pointed out", function()
	if type(WCL_CODE) ~= "string" then return end
	local ps = T.world({"Ann Lee:PRIEST"})
	local ann, Y = ps[1], A(ps[1])
	open(ann, "raid")
	ann.env.XNRTDB.logs.mine = {id = "mine", started = START + 30, stopped = START + 1280, by = "Ann Lee", zone = "Hyjal Summit",
		bosses = {}, reps = {}, loot = {}, att = {["Ann Lee"] = {c = "PRIEST", j = START + 30, l = START + 1280, m = 20, k = 3}}, kills = 3}
	ann.env.XNRTDB.logs.older = {id = "older", started = START - 7 * 86400, stopped = START - 7 * 86400 + 7200, by = "Ann Lee",
		bosses = {}, reps = {}, loot = {}, att = {}, kills = 0}
	local log, note = Y.ImportLogCode(WCL_CODE)
	T.ok("added", log ~= nil and log.wcl == "XnrtRaid12345678")
	T.ok("says so", note and note:find("You also have a log of this raid from the game", 1, true) ~= nil, note)
	T.ok("names that log", note and note:find("History counts both", 1, true) ~= nil, note)
	T.check("three logs", #Y.Logs(), 3)
	-- the other way round is no import; an unrelated older night says nothing
	local ps2 = T.world({"Bob Ray:MAGE"})
	local Z = A(ps2[1])
	local _, quiet = Z.ImportLogCode(WCL_CODE)
	T.check("nothing to say", quiet, nil)
	-- a log of the game with the same start and by is another log than the Warcraft Logs one; an empty wcl is dropped
	local other = {started = START, stopped = START + 600, by = "Warcraft Logs", wcl = "", bosses = {}, reps = {}, loot = {}, att = {}, kills = 0}
	local got, note3 = Z.ImportLogCode(Z.ExportLogCode(other))
	T.ok("another log", got ~= nil and got.wcl == nil, note3)
	T.check("two logs now", #Z.Logs(), 2)
end)

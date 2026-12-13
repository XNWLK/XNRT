-- XNRT test scenes, part 5: the Raid tab, the History tab, exports and raid log codes, and the tools (marks, break).
local A = T.X

-- opens a player's XNRT window on a tab
local function open(p, tab)
	if not (p.env.XNRTFrame and p.env.XNRTFrame:IsShown()) then p.env.SlashCmdList.XNRT("") end
	A(p).UI.Select(tab)
	W.advance(0.5)
end
local function screen(p) return W.screen(p, p.env.XNRTFrame) end
local function shows(p, text) return screen(p):find(text, 1, true) ~= nil end
local function dialog(p, text)
	local d = p.env.XNRTDialog
	if d.area:IsShown() then d.area:SetText(text) else d.line:SetText(text) end
	d.ok:Click()
	W.advance(0.5)
end
-- clicks the entry of the open pop-up menu that holds `text`
local function pick(p, text)
	for _, f in ipairs(p.frames) do
		if f.kind == "Button" and f.parent and f.parent.buttons and f:IsVisible() and f.label and tostring(f.label.text or ""):find(text, 1, true) then
			f:Click()
			W.advance(0.2)
			return
		end
	end
	error("no menu entry '" .. text .. "' for " .. p.short)
end
-- a meter session for the next boss fight: rows {name, class, damage, healing, died at}
local sessionId = 0
local function meter(boss, dur, rows)
	W.meter = W.meter or {sessions = {}}
	sessionId = sessionId + 1
	local s = {id = sessionId, name = boss, dur = dur, [0] = {}, [2] = {}, [9] = {}}
	for _, r in ipairs(rows) do
		s[0][#s[0] + 1] = {r[1], r[2], r[3] or 0}
		if r[4] then s[2][#s[2] + 1] = {r[1], r[2], r[4]} end
		if r[5] then s[9][#s[9] + 1] = {r[1], r[2], 1, 0, r[5]} end
	end
	W.meter.sessions[#W.meter.sessions + 1] = s
end

-- a night in Hyjal Summit: Rage Winterchill (a wipe, then a kill) and a looted robe
local function night(ps, X)
	W.makeGroup(T.names(ps))
	W.advance(3)
	T.enter(ps, T.HYJAL)
	local log = X.StartLog()
	W.advance(10 * 60)
	meter("Rage Winterchill", 80, {{"Xn Xn", "WARLOCK", 80000}, {"Ann Lee", "PRIEST", 1000, 60000, 61}, {"Bob Ray", "MAGE", 50000, nil, 42}})
	T.boss(ps, 3337, "Rage Winterchill", false, 80)
	W.advance(60)
	meter("Rage Winterchill", 150, {{"Xn Xn", "WARLOCK", 300000}, {"Ann Lee", "PRIEST", 2000, 250000}, {"Bob Ray", "MAGE", 280000}})
	T.boss(ps, 3337, "Rage Winterchill", true, 150)
	W.advance(10)
	T.loot("Xn Xn", 30000)
	W.advance(2)
	return log
end

T.scene("raid tab: the running log with bosses, attempts, fight reports, loot with owner and answer, attendance", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	local xn, X = ps[1], A(ps[1])
	local log = night(ps, X)
	T.check("two reports", #log.reps, 2)
	-- the robe went to Ann, who answered "Other: pvp"; a test drop is marked
	local robe = log.loot[1]
	robe.winner = "Ann Lee"
	robe.out = true
	robe.answers = {["Ann Lee"] = {c = "other", x = "pvp"}, ["Bob Ray"] = {c = "bis"}}
	X.LootChanged(log)
	X.AddLoot(log, {item = 30002, name = "Ashen Greatsword", q = 4, who = "Xn Xn", test = true})
	open(xn, "raid")
	T.ok("shows the running log", shows(xn, "running"))
	T.ok("its raid", shows(xn, "Hyjal Summit"))
	T.ok("no team yet", shows(xn, "Team: |cff999999none"))
	T.ok("duration", shows(xn, "Duration"))
	T.ok("the boss", shows(xn, "Rage Winterchill"))
	T.ok("two reports listed", shows(xn, "2 reports"))
	T.ok("the robe", shows(xn, "Robe of Unseen Whispers"))
	T.ok("Ann has it now", W.findButton(xn, "Robe of Unseen Whispers") and W.screen(xn, W.findButton(xn, "Robe of Unseen Whispers")):find("Ann Lee", 1, true) ~= nil)
	T.ok("with her answer", shows(xn, "Other: pvp"))
	T.ok("the test drop is marked", shows(xn, "(test)"))
	T.ok("attendance with minutes", shows(xn, " min"))
	T.ok("Bob in the attendance", shows(xn, "Bob Ray"))
	T.ok("the timeline", shows(xn, "started "))
	-- the attempts and the wipe's report: who died first
	W.click(xn, "Rage Winterchill")
	W.advance(0.2)
	T.ok("attempts menu: the wipe", W.findButton(xn, "Wipe 1") ~= nil)
	T.ok("attempts menu: the kill", W.findButton(xn, "Kill") ~= nil)
	pick(xn, "Wipe 1")
	W.advance(0.2)
	T.ok("report: died first", shows(xn, "Died first"))
	T.ok("report: Bob died first", screen(xn):find("Died first:|r [^\n]*Bob Ray") ~= nil)
	T.ok("report: damage tab", shows(xn, "80,000"))
	W.click(xn, "Healing")
	W.advance(0.2)
	T.ok("report: healing tab", shows(xn, "60,000"))
	W.click(xn, "Deaths")
	W.advance(0.2)
	T.ok("report: deaths with the time", shows(xn, "at 0:42"))
	W.click(xn, "Back")
	W.advance(0.2)
	T.ok("back to the log", not shows(xn, "Died first"))
	-- a team for the log from the tab: a new name, then another, then none
	W.click(xn, "Team: ")
	pick(xn, "A new team name...")
	dialog(xn, "Xn raid")
	T.check("team assigned from the tab", log.team, "Xn raid")
	T.ok("shown", shows(xn, "Team: |cffffd100Xn raid"))
	X.AddTeamName("Sesori raid 1")
	W.advance(0.5)
	W.click(xn, "Team: ")
	pick(xn, "Sesori raid 1")
	W.advance(0.5)
	T.check("team changed", log.team, "Sesori raid 1")
	W.click(xn, "Team: ")
	pick(xn, "No team")
	W.advance(0.5)
	T.check("team taken off", log.team, nil)
	T.ok("still running", X.ActiveLog() == log)
end)

T.scene("raid tab: pick a past log, delete with a confirm", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	local xn, X = ps[1], A(ps[1])
	local old = night(ps, X)
	X.AssignLog("Xn raid")
	X.StopLog()
	T.leave(ps)
	W.advance(24 * 3600)
	local now = X.StartLog()
	W.advance(60)
	open(xn, "raid")
	T.ok("the running log by default", shows(xn, "running") and shows(xn, "no raid"))
	T.ok("its boss list is empty", shows(xn, "No boss pulled yet."))
	W.click(xn, "Log: ")
	W.advance(0.2)
	pick(xn, "Hyjal Summit")
	W.advance(0.5)
	T.ok("the past log", shows(xn, "Rage Winterchill"))
	T.ok("stopped", shows(xn, "stopped"))
	T.ok("its team", shows(xn, "Xn raid"))
	T.ok("its duration", shows(xn, X.Clock(old.stopped - old.started)))
	-- delete: Cancel keeps it, yes deletes it
	W.click(xn, "Delete log")
	W.advance(0.2)
	T.ok("asks first", xn.env.XNRTConfirm:IsShown() and W.screen(xn, xn.env.XNRTConfirm):find("cannot be undone", 1, true) ~= nil)
	W.click(xn, "Cancel")
	T.check("cancel keeps it", #X.Logs(), 2)
	W.click(xn, "Delete log")
	W.click(xn, "Yes, delete it")
	W.advance(0.5)
	T.check("deleted", #X.Logs(), 1)
	T.check("the old one is gone", X.GetLog(old.id), nil)
	T.ok("back to the running log", shows(xn, "No boss pulled yet."))
	-- the running log itself: it stops
	W.click(xn, "Delete log")
	T.ok("says it is running", W.screen(xn, xn.env.XNRTConfirm):find("still running", 1, true) ~= nil)
	W.click(xn, "Yes, delete it")
	W.advance(0.5)
	T.check("no logs", #X.Logs(), 0)
	T.check("nothing running", X.ActiveLog(), nil)
	T.ok("combat log off", not xn.combatLogging)
	T.ok("empty page", shows(xn, "No raid log yet."))
	T.ok("import offered", W.findButton(xn, "Import a log code...") ~= nil)
	T.ok("now unused", now ~= nil)
end)

-- three nights of "Xn raid" and one "PUG", Bob's damage going up every kill
local function season(ps, X)
	W.meter = {sessions = {}}
	W.makeGroup(T.names(ps))
	W.advance(3)
	local logs = {}
	for n = 1, 4 do
		T.enter(ps, T.HYJAL)
		local log = X.StartLog()
		X.AssignLog(n == 4 and "PUG" or "Xn raid")
		for k = 1, 2 do
			W.advance(5 * 60)
			local step = (n - 1) * 2 + k
			meter("Boss " .. k, 100, {{"Xn Xn", "WARLOCK", 80000}, {"Bob Ray", "MAGE", 50000 + step * 10000}, {"Ann Lee", "PRIEST", 1000, 90000}})
			T.boss(ps, 4000 + k, "Boss " .. k, true, 100)
			W.advance(10)
		end
		if n == 1 then
			T.loot("Bob Ray", 30000)
			W.advance(1)
			log.loot[1].answers = {["Bob Ray"] = {c = "bis"}}
		elseif n == 2 then
			T.loot("Xn Xn", 30002)
			W.advance(1)
			log.loot[1].winner = "Bob Ray"
			log.loot[1].answers = {["Bob Ray"] = {c = "upgrade"}, ["Ann Lee"] = {c = "pass"}}
		end
		log.prep = {{t = X.Now(), kind = "buffs", missing = n == 1 and {["Bob Ray"] = "Arcane Intellect, Flask"} or {}}}
		W.advance(60)
		X.StopLog()
		T.leave(ps)
		W.advance(24 * 3600)
		logs[n] = log
		if n == 3 then W.leave("Ann Lee") W.advance(1) end
	end
	return logs
end

T.scene("history: team filter, raids, players with loot, answers, preparation and trend", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Bob Ray:MAGE", "Ann Lee:PRIEST"})
	local xn, X = ps[1], A(ps[1])
	local logs = season(ps, X)
	T.check("four logs", #X.Logs(), 4)
	T.check("three of Xn raid", #X.Logs("Xn raid"), 3)
	local best = X.MostImproved("Xn raid")
	T.check("Bob improved most", best[1] and best[1].name, "Bob Ray")
	open(xn, "history")
	T.ok("all raids", shows(xn, "4 raids. Click one"))
	T.ok("the PUG raid listed", shows(xn, "PUG"))
	W.click(xn, "Team: ")
	pick(xn, "Xn raid")
	W.advance(0.5)
	T.ok("filtered", shows(xn, "3 raids of Xn raid"))
	T.ok("PUG not listed", not shows(xn, "PUG"))
	-- a raid opens in the Raid tab
	W.click(xn, "Hyjal Summit")
	W.advance(0.5)
	T.check("Raid tab open", X.UI.current, "raid")
	T.ok("the newest Xn raid night", shows(xn, os.date("%d.%m.", logs[3].started)) and shows(xn, "Boss 2"))
	-- players
	open(xn, "history")
	W.click(xn, "Players")
	W.advance(0.5)
	T.ok("still filtered", shows(xn, "players in 3 raids of Xn raid"))
	W.click(xn, "Bob Ray")
	W.advance(0.5)
	T.ok("Bob's attendance", shows(xn, "Raids |cffffffff3/3"))
	T.ok("Bob's minutes", shows(xn, "Time in raids"))
	T.ok("Bob's robe", shows(xn, "Robe of Unseen Whispers"))
	T.ok("answered BiS", shows(xn, "BiS"))
	T.ok("the sword given to him", shows(xn, "Ashen Greatsword"))
	T.ok("answered Upgrade", shows(xn, "Upgrade"))
	T.ok("looted by Xn", shows(xn, "looted by Xn Xn"))
	T.ok("two items", shows(xn, "Items they got: 2"))
	T.ok("preparation", shows(xn, "missing Arcane Intellect 1x, Flask 1x"))
	T.ok("trend chart for everyone", shows(xn, "Damage per second, last 6 kills"))
	T.ok("most improved", shows(xn, "Most improved (last 3 kills against the 3 before): Bob Ray"))
	W.click(xn, "Ann Lee")
	W.advance(0.5)
	T.ok("Ann: a healer chart", shows(xn, "Healing per second"), screen(xn))
	T.ok("Ann always ready", shows(xn, "always ready"))
	-- the PUG night: Ann was not there
	W.click(xn, "Team: ")
	pick(xn, "PUG")
	W.advance(0.5)
	T.ok("PUG: 2 players", shows(xn, "2 players in 1 raid of PUG"))
	T.ok("Ann not in the PUG", W.findButton(xn, "Ann Lee") == nil)
	-- all teams again
	W.click(xn, "Team: ")
	pick(xn, "All teams")
	W.advance(0.5)
	T.ok("everyone again", shows(xn, "3 players in 4 raids"))
	T.check("Bob's items in every log", #X.LootOf(nil, "Bob Ray"), 2)
end)

T.scene("history: export text for Discord and spreadsheets", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Bob Ray:MAGE", "Ann Lee:PRIEST"})
	local X = A(ps[1])
	local logs = season(ps, X)
	local text = X.ExportLog(logs[2])
	T.ok("title", text:find("**Hyjal Summit", 1, true) ~= nil, text)
	T.ok("team", text:find("Xn raid", 1, true) ~= nil)
	T.ok("boss", text:find("Boss 1", 1, true) ~= nil)
	T.ok("owner and answer", text:find("Bob Ray%s+Ashen Greatsword.-Upgrade") ~= nil, text)
	T.ok("attendance with minutes", text:find("Ann Lee%s+%d+ min") ~= nil, text)
	T.ok("no colour codes", text:find("|c", 1, true) == nil)
	local csv = X.ExportLog(logs[2], "csv")
	T.ok("csv header", csv:find("^type,date,raid,team,name,detail,boss,player,answer") ~= nil)
	T.ok("csv loot line", csv:find("loot,[^\n]*Ashen Greatsword,,Boss 2,Bob Ray,Upgrade") ~= nil, csv)
	local att = X.ExportAttendance("Xn raid")
	T.ok("attendance: Bob 3/3", att:find("Bob Ray%s+3/3%s+100%%") ~= nil, att)
	local attCsv = X.ExportAttendance(nil, "csv")
	T.ok("attendance csv: Ann 3 of 4", attCsv:find("Ann Lee,3,4,75,") ~= nil, attCsv)
	local loot = X.ExportLoot("Xn raid")
	T.ok("loot: BiS answer", loot:find("Robe of Unseen Whispers.-BiS") ~= nil, loot)
	T.check("loot of PUG: none", select(2, X.ExportLoot("PUG", "csv"):gsub("\n", "")), 0)
	-- test drops are left out
	X.AddLoot(logs[1], {item = 30001, name = "Bracers of the Test", q = 4, who = "Xn Xn", test = true})
	T.ok("test drop not exported", X.ExportLog(logs[1]):find("Bracers of the Test", 1, true) == nil)
	-- the buttons
	open(ps[1], "history")
	W.click(ps[1], "Export")
	pick(ps[1], "All loot (Discord)")
	W.advance(0.2)
	T.ok("export window", ps[1].env.XNRTDialog:IsShown() and W.screen(ps[1], ps[1].env.XNRTDialog):find("Ashen Greatsword", 1, true) ~= nil)
end)

-- a log code around any table (to try what the import refuses)
local function codeOf(X, t)
	local body = X.Ser(t)
	local sum = 0
	for i = 1, #body do sum = (sum * 31 + body:byte(i)) % 16777213 end
	local B = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local function ch(k) return B:sub(k + 1, k + 1) end
	local out = {}
	for i = 1, #body, 3 do
		local a, b, c = body:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		out[#out + 1] = ch(math.floor(n / 262144) % 64) .. ch(math.floor(n / 4096) % 64) .. (b and ch(math.floor(n / 64) % 64) or "=") .. (c and ch(n % 64) or "=")
	end
	return "XNRTLOG1:" .. sum .. ":" .. table.concat(out)
end

T.scene("history: a log shared as a code, imported by another player", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	local xn, ann, X, Y = ps[1], ps[2], A(ps[1]), A(ps[2])
	-- Ann logs her own night too, it keeps running through the import
	local mine = Y.StartLog()
	local log = night(ps, X)
	X.AssignLog("Xn raid")
	log.loot[1].winner = "Bob Ray"
	log.loot[1].answers = {["Bob Ray"] = {c = "bis"}}
	local code = X.ExportLogCode(log)
	T.ok("a code", code and code:find("^XNRTLOG1:%d+:") ~= nil)
	-- refused
	T.check("not a code", select(2, Y.ImportLogCode("hello")), "that is not an XNRT raid log code")
	T.check("cut off", select(2, Y.ImportLogCode(code:sub(1, #code - 20))), "the code is damaged or cut off - copy all of it")
	T.check("an old 0.2 code", select(2, Y.ImportLogCode(codeOf(X, {tm = "t1", key = "log:1", doc = {data = {}}}))), "this code was made by an older XNRT (0.2) and cannot be read any more")
	T.check("no raid log inside", select(2, Y.ImportLogCode(codeOf(X, {log = {started = "yesterday"}}))), "the code does not hold a raid log")
	T.check("nothing added", #Y.Logs(), 1)
	-- through the History tab
	open(ann, "history")
	W.click(ann, "Import a log code...")
	dialog(ann, code)
	T.check("added", #Y.Logs(), 2)
	T.ok("her own log still runs", Y.ActiveLog() == mine)
	local got
	for _, l in ipairs(Y.Logs()) do if l ~= mine then got = l end end
	T.ok("the imported log is not running", got and got.stopped ~= nil and Y.ActiveLog() ~= got)
	T.check("its team", got and got.team, "Xn raid")
	T.check("its boss", got and got.bosses[1].name, "Rage Winterchill")
	T.check("its reports", got and #got.reps, 2)
	T.check("who has the robe", got and Y.LootOwner(got.loot[1]), "Bob Ray")
	T.check("Bob's answer", got and got.loot[1].answers["Bob Ray"].c, "bis")
	T.check("shown in the Raid tab", Y.UI.current, "raid")
	T.ok("Raid tab: logged by Xn", shows(ann, "logged by Xn Xn"))
	T.ok("Raid tab: Bob has the robe", W.screen(ann, W.findButton(ann, "Robe of Unseen Whispers")):find("Bob Ray", 1, true) ~= nil)
	T.ok("Ann's history counts it", Y.Attendance("Xn raid", "Bob Ray") == 1)
	-- twice: kept once
	local again, note = Y.ImportLogCode(code)
	T.check("the same log twice", note, "you have this raid log already")
	T.check("still two logs", #Y.Logs(), 2)
	-- Xn's own code back into his logs: nothing changes
	T.check("my own log", select(2, X.ImportLogCode(code)), "you have this raid log already")
	T.check("Xn still has one log", #X.Logs(), 1)
	-- shared again after the raid: the newer copy replaces the one that was cut short
	W.advance(30 * 60)
	X.StopLog()
	local _, note2 = Y.ImportLogCode(X.ExportLogCode(log))
	T.check("updated", note2, "updated: this code has more of that raid than the copy you had")
	T.check("still two", #Y.Logs(), 2)
	T.check("now with the real stop", (function() for _, l in ipairs(Y.Logs()) do if l.started == log.started then return l.stopped end end end)(), log.stopped)
	T.ok("Ann's log still runs", Y.ActiveLog() == mine)
	T.ok("the copy I have", again ~= nil)
end)

T.scene("history: tools still work: mouseover marks, pull and break need lead in a raid", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	W.makeGroup(T.names(ps))
	W.advance(3)
	local X, Y, Z = A(ps[1]), A(ps[2]), A(ps[3])
	X.Break(5)
	W.advance(2)
	T.ok("Ann sees the leader's break", Y.breakEnds ~= nil)
	X.Break(0)
	W.advance(2)
	T.check("stopped", Y.breakEnds, nil)
	Z.Break(5)
	W.advance(2)
	T.check("Bob is no lead: no break", Y.breakEnds, nil)
	W.group.assist["Bob Ray"] = true
	Z.Break(5)
	W.advance(2)
	T.ok("an assist may", Y.breakEnds ~= nil)
	Y.Pull(10)
	T.check("Ann may not pull", ps[2].countdown, nil)
	X.Pull(10)
	T.check("the leader pulls", ps[1].countdown, 10)
	W.npcs = {["Ghoul A"] = {guid = "C-1"}, ["Ghoul B"] = {guid = "C-2"}}
	ps[2].env.XNRT_MarkKey(true)
	ps[2].mouseover = "Ghoul A" W.fire(ps[2], "UPDATE_MOUSEOVER_UNIT")
	T.check("Ann may not mark in a raid", W.npcs["Ghoul A"].mark, nil)
	ps[1].env.XNRT_MarkKey(true)
	ps[1].mouseover = "Ghoul A" W.fire(ps[1], "UPDATE_MOUSEOVER_UNIT")
	ps[1].mouseover = "Ghoul B" W.fire(ps[1], "UPDATE_MOUSEOVER_UNIT")
	ps[1].mouseover = "Ghoul A" W.fire(ps[1], "UPDATE_MOUSEOVER_UNIT")
	T.check("first: skull", W.npcs["Ghoul A"].mark, 8)
	T.check("second: cross", W.npcs["Ghoul B"].mark, 7)
end)

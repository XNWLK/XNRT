-- XNRT test scenes, part 8: the account sync. Deleting a log leaves a note (XNRTDB.deletedLogs) so the sync between
-- your WoW accounts (tools/sync-accounts.js + .lua) does not bring it back; and the sync's merge itself, run on the saved
-- data of three players who stand in for three accounts of one person.
local A = T.X

-- tools/sync-accounts.lua, found from where the checks run
local function syncFile()
	for _, f in ipairs({"tools/sync-accounts.lua", "sync-accounts.lua", "../tools/sync-accounts.lua", "C:/Claude/XNRT/tools/sync-accounts.lua"}) do
		local chunk = loadfile(f)
		if chunk then return chunk end
	end
end
-- runs the sync over the players' saved data like the desktop button does over the accounts' XNRT.lua files, and
-- gives each player the file it wrote (read back from the text)
local function sync(ps, labels)
	local chunk = syncFile()
	assert(chunk, "tools/sync-accounts.lua not found (run the checks from the XNRT folder)")
	ACCTS = {}
	for i, p in ipairs(ps) do ACCTS[i] = {label = labels[i], db = p.env.XNRTDB} end
	NOW = A(ps[1]).Now()
	chunk()
	for i, p in ipairs(ps) do
		local env = {}
		assert(load(SYNC.out[i], "=" .. labels[i], "t", env))()
		p.env.XNRTDB = env.XNRTDB
	end
	return SYNC.report
end
local function logs(p)
	local out = {}
	for _, log in pairs(p.env.XNRTDB.logs) do out[#out + 1] = log end
	table.sort(out, function(a, b) return a.id < b.id end)
	return out
end
local function find(p, by, started)
	for _, log in pairs(p.env.XNRTDB.logs) do
		if log.by == by and log.started == started then return log end
	end
end
local function n(t) local c = 0 for _ in pairs(t or {}) do c = c + 1 end return c end

T.scene("account sync: deleting a log leaves a note with its time, start, recorder and report code", function()
	local ps = T.world({"Xn Xn:WARLOCK"})
	local X = A(ps[1])
	local log = X.StartLog()
	W.advance(600)
	X.StopLog()
	local id = log.id
	W.advance(60)
	X.DeleteLog(id)
	local db = ps[1].env.XNRTDB
	T.check("the log is gone", db.logs[id], nil)
	local note = db.deletedLogs and db.deletedLogs[id]
	T.ok("a note for it", type(note) == "table")
	T.check("when", note and note.t, X.Now())
	T.check("its start", note and note.started, log.started)
	T.check("its recorder", note and note.by, "Xn Xn")
	T.check("no report code", note and note.wcl, nil)
	-- the running log: deleted too, with a note, and nothing runs any more
	W.advance(5)
	local run = X.StartLog()
	X.DeleteLog(run.id)
	T.check("nothing runs", X.ActiveLog(), nil)
	T.ok("the running log's note", db.deletedLogs[run.id] ~= nil)
	-- a log that does not exist leaves nothing
	X.DeleteLog("nope")
	T.check("no note for an unknown id", db.deletedLogs.nope, nil)
end)

T.scene("account sync: logs to every account, running logs stay put, deleted logs stay deleted, 0.2 data upgraded", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Tyrant Devilsaur:WARLOCK", "Ironhide Devilsaur:WARLOCK"})
	local xn, ty, ir = ps[1], ps[2], ps[3]
	local X, Y = A(xn), A(ty)
	-- Xn Xn and Tyrant Devilsaur start a log in the same second: the same id, but two different raids
	local l1 = X.StartLog()
	local l3 = Y.StartLog()
	T.check("the same id on both", l1.id, l3.id)
	X.AddLoot(l1, {item = 30000, name = "Ashen Greatsword", q = 4, who = "Xn Xn"})
	-- Tyrant gets a code of Xn's log while it still runs (it ends at its last event there)
	W.advance(300)
	local early = X.ExportLogCode(l1)
	W.advance(300)
	X.AddLoot(l1, {item = 30002, name = "Robe of Unseen Whispers", q = 4, who = "Xn Xn"})
	X.StopLog()
	X.AssignLog("Xn Raid", l1)
	Y.StopLog()
	Y.AssignLog("Tyrant Raid", l3)
	Y.ImportLogCode(early)
	T.check("Tyrant has two logs", n(ty.env.XNRTDB.logs), 2)
	-- a second log of Xn's, shared to Tyrant, then deleted on Xn Xn's account
	W.advance(3600)
	local l2 = X.StartLog()
	W.advance(600)
	X.StopLog()
	Y.ImportLogCode(X.ExportLogCode(l2))
	X.DeleteLog(l2.id)
	-- and a log running on Xn Xn's account now
	W.advance(600)
	local r = X.StartLog()
	X.AddLoot(r, {item = 30004, name = "Running Item", q = 4, who = "Xn Xn"})
	-- Ironhide's account still has data of XNRT 0.2
	ir.env.XNRTDB = {version = 1, teams = {old = {}}, settings = {tab = "roster", pullFlash = true, debug = false},
		chars = {["Ironhide Devilsaur"] = {t = X.Now(), locks = {{raid = "The Barrow Deeps", ends = X.Now() + 86400, done = 5, total = 8}}}},
		lockouts = {}}
	local xnSettings = xn.env.XNRTDB.settings.lootQuality
	local report = sync(ps, {"ASCFIGHTER", "wow1", "wow2"})
	T.ok("a line per account", #report >= 3, table.concat(report, " | "))

	-- every account: Xn's log, Tyrant's log, never the deleted one
	for i, p in ipairs(ps) do
		local a = find(p, "Xn Xn", l1.started)
		T.ok("account " .. i .. ": Xn's log", a ~= nil)
		T.check("account " .. i .. ": the whole log won (both items)", a and #a.loot, 2)
		T.check("account " .. i .. ": its team", a and a.team, "Xn Raid")
		T.ok("account " .. i .. ": Tyrant's log", find(p, "Tyrant Devilsaur", l3.started) ~= nil)
		T.check("account " .. i .. ": the deleted log is not there", find(p, "Xn Xn", l2.started), nil)
		T.ok("account " .. i .. ": the note of the deleted log", n(p.env.XNRTDB.deletedLogs) == 1)
		T.ok("account " .. i .. ": the team names", #p.env.XNRTDB.teamNames == 2)
		T.ok("account " .. i .. ": Ironhide's lockout", p.env.XNRTDB.lockouts["Ironhide Devilsaur"] and
			#p.env.XNRTDB.lockouts["Ironhide Devilsaur"].locks == 1)
		T.ok("account " .. i .. ": Ironhide among the characters", p.env.XNRTDB.chars["Ironhide Devilsaur"] ~= nil)
	end
	-- the running log: still running on Xn's account as it was, nowhere else
	local db1 = xn.env.XNRTDB
	T.check("still the running log", db1.active, r.id)
	T.ok("it still runs", db1.logs[r.id] and db1.logs[r.id].stopped == nil and #db1.logs[r.id].loot == 1)
	T.check("three logs on Xn's account (two + the running one)", n(db1.logs), 3)
	T.check("not on Tyrant's account", find(ty, "Xn Xn", r.started), nil)
	T.check("two logs on Tyrant's account", n(ty.env.XNRTDB.logs), 2)
	-- the same id: Tyrant's log took another id on Xn's account
	T.ok("Xn's log keeps its id at home", db1.logs[l1.id] and db1.logs[l1.id].by == "Xn Xn")
	local l3x = find(xn, "Tyrant Devilsaur", l3.started)
	T.ok("Tyrant's log has another id there", l3x and l3x.id ~= l1.id and db1.logs[l3x.id] == l3x)
	-- settings and other per-account data untouched
	T.check("settings untouched", db1.settings.lootQuality, xnSettings)
	-- 0.2 data turned into 0.3 like the addon does
	local db3 = ir.env.XNRTDB
	T.check("version 3", db3.version, 3)
	T.check("0.2 teams gone", db3.teams, nil)
	T.check("0.2 setting gone", db3.settings.pullFlash, nil)
	T.check("0.3 setting kept", db3.settings.debug, false)
	T.check("two logs on Ironhide's account", n(db3.logs), 2)

	-- the addon reads the synced file: History counts both logs, the running log still runs
	T.check("History on Ironhide's account", #A(ir).Logs(), 2)
	T.check("Xn's running log", X.ActiveLog() and X.ActiveLog().id, r.id)

	-- [[ next sync ]] nothing changed: nothing to update
	report = sync(ps, {"ASCFIGHTER", "wow1", "wow2"})
	T.ok("nothing updated", table.concat(report, "\n"):find("[1-9]%d* updated") == nil, table.concat(report, " | "))
	-- a loot item removed on Tyrant's account and a team set on Ironhide's: both go everywhere, though the other copies
	-- had more loot
	local tl1 = find(ty, "Xn Xn", l1.started)
	table.remove(tl1.loot, 1)
	find(ir, "Tyrant Devilsaur", l3.started).team = "Alt Raid"
	W.advance(60)
	sync(ps, {"ASCFIGHTER", "wow1", "wow2"})
	for i, p in ipairs(ps) do
		T.check("account " .. i .. ": the removed item stays removed", #find(p, "Xn Xn", l1.started).loot, 1)
		T.check("account " .. i .. ": the new team", find(p, "Tyrant Devilsaur", l3.started).team, "Alt Raid")
	end
	-- Xn stops the running log: it syncs now
	X.StopLog()
	sync(ps, {"ASCFIGHTER", "wow1", "wow2"})
	T.ok("the stopped log reaches Tyrant", find(ty, "Xn Xn", r.started) ~= nil)
	T.ok("and Ironhide", find(ir, "Xn Xn", r.started) ~= nil)

	-- deleted on Ironhide's account: gone everywhere at the next sync
	A(ir).DeleteLog(find(ir, "Tyrant Devilsaur", l3.started).id)
	W.advance(60)
	sync(ps, {"ASCFIGHTER", "wow1", "wow2"})
	for i, p in ipairs(ps) do
		T.check("account " .. i .. ": Tyrant's log deleted", find(p, "Tyrant Devilsaur", l3.started), nil)
	end
	T.check("Tyrant's own log is gone at home too", n(ty.env.XNRTDB.logs), 2)
end)

T.scene("account sync: a deleted log imported again later lives again", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Tyrant Devilsaur:WARLOCK"})
	local xn, ty = ps[1], ps[2]
	local X, Y = A(xn), A(ty)
	local l = X.StartLog()
	W.advance(600)
	X.StopLog()
	local code = X.ExportLogCode(l)
	sync(ps, {"one", "two"})
	T.ok("on both", find(ty, "Xn Xn", l.started) ~= nil)
	-- deleted on Tyrant's account, synced: gone on both
	Y.DeleteLog(find(ty, "Xn Xn", l.started).id)
	W.advance(60)
	sync(ps, {"one", "two"})
	T.check("gone on Xn's account", find(xn, "Xn Xn", l.started), nil)
	-- imported again on Tyrant's account after that
	W.advance(60)
	local back = Y.ImportLogCode(code)
	T.ok("imported again", back ~= nil and back.imported > ty.env.XNRTDB.deletedLogs[next(ty.env.XNRTDB.deletedLogs)].t)
	sync(ps, {"one", "two"})
	T.ok("back on Tyrant's account", find(ty, "Xn Xn", l.started) ~= nil)
	T.ok("and on Xn's", find(xn, "Xn Xn", l.started) ~= nil)
	T.check("the note is gone", n(xn.env.XNRTDB.deletedLogs), 0)
end)

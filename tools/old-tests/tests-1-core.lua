-- XNRT test scenes, run by tools/test.js inside the stand-in world (tools/world.lua).
T = {results = {}, pass = 0, fail = 0}
local function eq(a, b) return a == b end
function T.check(title, got, expect)
	if eq(got, expect) then T.pass = T.pass + 1
	else T.fail = T.fail + 1 T.results[#T.results + 1] = "FAIL " .. title .. "\n  expected: " .. tostring(expect) .. "\n  got:      " .. tostring(got) end
end
function T.ok(title, cond, detail) T.check(title .. (detail and (" (" .. tostring(detail) .. ")") or ""), cond and true or false, true) end
function T.scene(title, fn)
	if FILTER ~= "" and not title:find(FILTER, 1, true) then return end
	local before = #W.errors
	local started = os.clock()
	local ok, e = xpcall(fn, function(m) return debug.traceback(m, 2) end)
	T.times = T.times or {}
	T.times[#T.times + 1] = string.format("%6.1fs  %s", os.clock() - started, title)
	if not ok then T.fail = T.fail + 1 T.results[#T.results + 1] = "FAIL " .. title .. ": " .. tostring(e) end
	if HOSTUP then HOSTUP.walk() end
	if #W.errors > before then
		T.fail = T.fail + 1
		local lines = {}
		for i = before + 1, math.min(#W.errors, before + 5) do lines[#lines + 1] = "  " .. W.errors[i] end
		T.results[#T.results + 1] = "FAIL " .. title .. ": Lua errors\n" .. table.concat(lines, "\n")
	end
end
function T.report()
	local out = table.concat(T.results, "\n")
	if os.getenv and os.getenv("XNRT_TIMES") then out = table.concat(T.times or {}, "\n") .. "\n" .. out end
	return (out ~= "" and out .. "\n" or "") .. (T.fail == 0 and "OK" or "FAIL") .. ": " .. T.pass .. " checks passed, " .. T.fail .. " failed" ..
		" (" .. W.sent .. " addon messages, " .. (W.bytes or 0) .. " bytes)"
end
-- a fresh world for a scene: players = {"Xn:WARLOCK", "Ann:PRIEST", "Pug:MAGE:-" (no XNRT), ...}
function T.world(list)
	W.timers, W.players, W.order, W.group, W.encounter, W.npcs, W.meter, W.calendar = {}, {}, {}, nil, nil, nil, nil, nil
	W.regional = T.regional or false
	local ps = {}
	for i, spec in ipairs(list) do
		local name, class, none = spec:match("^(.-):(%u+)(:?%-?)$")
		ps[i] = W.newPlayer(name, class, {noAddon = none == ":-"})
	end
	return ps
end
-- the addon table of a player
local function A(p) return p.X end

-- [[ serializer ]]
T.scene("serializer round trip", function()
	local ps = T.world({"Xn:WARLOCK"})
	local X = A(ps[1])
	local t = {a = 1, b = "two|cffff0000x|r:9", c = {1, 2, 3, {d = true, e = false}}, [5] = -3.25, long = string.rep("x", 600)}
	local back = X.Deser(X.Ser(t))
	T.check("string with | and :", back.b, t.b)
	T.check("nested list", back.c[4].d, true)
	T.check("false", back.c[4].e, false)
	T.check("decimal", back[5], -3.25)
	T.check("long string", #back.long, 600)
	T.check("broken text gives nil", (X.Deser("ts3:abcn1")), nil)
	T.check("trailing data gives nil", (X.Deser("n1;n2;")), nil)
end)

-- [[ team and sync ]]
T.scene("sync: leader creates a team, raiders join it in the raid", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE", "Cid:WARRIOR"})
	local xn, ann, bob, cid = ps[1], ps[2], ps[3], ps[4]
	local team = A(xn).CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(15)
	T.ok("Ann knows the team", A(ann).GetTeam(team.id) ~= nil)
	T.ok("Bob knows the team", A(bob).GetTeam(team.id) ~= nil)
	T.check("Ann is a raider", A(ann).MyRole(A(ann).GetTeam(team.id)), "raider")
	T.check("Xn is the leader", A(ann).Role(A(ann).GetTeam(team.id), "Xn-Stormreach"), "leader")
	T.check("Cid (not in the group) knows nothing", A(cid).GetTeam(team.id), nil)
	-- Xn makes Ann an officer
	A(xn).SetRole(team, "Ann-Stormreach", "officer")
	W.advance(5)
	T.check("Bob sees Ann as officer", A(bob).Role(A(bob).GetTeam(team.id), "Ann-Stormreach"), "officer")
	-- Ann (officer) writes assignments, Bob sees them
	local annTeam = A(ann).GetTeam(team.id)
	T.ok("Ann may edit assignments", A(ann).EditDoc(annTeam, "a:test:boss1", function(d) d.note = "stack left" end))
	W.advance(5)
	T.check("Bob sees Ann's note", (A(bob).Doc(A(bob).GetTeam(team.id), "a:test:boss1") or {}).note, "stack left")
	T.check("Xn sees Ann's note", (A(xn).Doc(team, "a:test:boss1") or {}).note, "stack left")
	-- Bob (raider) cannot edit
	local bobTeam = A(bob).GetTeam(team.id)
	T.check("Bob may not edit", A(bob).EditDoc(bobTeam, "a:test:boss1", function(d) d.note = "hacked" end), false)
	-- Ann (officer) cannot change roles
	T.check("Ann may not change roles", A(ann).SetRole(annTeam, "Bob-Stormreach", "officer"), false)
	-- Cid joins later and receives everything
	W.join("Cid")
	W.advance(20)
	local cidTeam = A(cid).GetTeam(team.id)
	T.ok("Cid joined the team later", cidTeam ~= nil)
	T.check("Cid has the note", cidTeam and (A(cid).Doc(cidTeam, "a:test:boss1") or {}).note, "stack left")
	T.check("Cid sees Ann as officer", cidTeam and A(cid).Role(cidTeam, "Ann-Stormreach"), "officer")
end)

T.scene("sync: forged documents are refused", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST", "Bob:MAGE"})
	local xn, ann, bob = ps[1], ps[2], ps[3]
	local team = A(xn).CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann", "Bob"})
	W.advance(15)
	-- Bob sends a team document that makes him a leader, and one that claims to be from Xn
	local X = A(bob)
	local bt = X.GetTeam(team.id)
	X.Send({k = "D", tm = team.id, key = "team", rev = 99, by = "Bob-Stormreach", t = 1, d = {name = "x", owner = "Xn-Stormreach", roles = {["Bob-Stormreach"] = "leader"}}})
	X.Send({k = "D", tm = team.id, key = "team", rev = 98, by = "Xn-Stormreach", t = 1, d = {name = "x", owner = "Xn-Stormreach", roles = {["Bob-Stormreach"] = "leader"}}})
	X.Send({k = "D", tm = team.id, key = "a:test:b", rev = 5, by = "Bob-Stormreach", t = 1, d = {note = "bob"}})
	-- a new team claiming Ann's group, sent by a non-member
	W.advance(5)
	T.check("Ann still sees Bob as raider", A(ann).Role(A(ann).GetTeam(team.id), "Bob-Stormreach"), "raider")
	T.check("Ann ignored Bob's assignment", A(ann).Doc(A(ann).GetTeam(team.id), "a:test:b"), nil)
	T.check("the team kept its name", A(ann).TeamName(A(ann).GetTeam(team.id)), "Night Shift")
end)

T.scene("sync: messages wait while the game blocks them (boss fight)", function()
	local ps = T.world({"Xn:WARLOCK", "Ann:PRIEST"})
	local xn, ann = ps[1], ps[2]
	local team = A(xn).CreateTeam("Night Shift")
	W.makeGroup({"Xn", "Ann"})
	W.advance(15)
	W.encounter = {id = 1}
	A(xn).EditDoc(team, "a:test:boss2", function(d) d.note = string.rep("long note ", 80) end)
	W.advance(10)
	T.check("nothing arrives during the fight", A(ann).Doc(A(ann).GetTeam(team.id), "a:test:boss2"), nil)
	W.encounter = nil
	W.fireAll("ENCOUNTER_END", 1, "Boss", 9, 10, 1)
	W.advance(10)
	T.check("it arrives after the fight", #((A(ann).Doc(A(ann).GetTeam(team.id), "a:test:boss2") or {}).note or ""), 800)
end)

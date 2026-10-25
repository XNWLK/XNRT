-- The demo raid for the browser preview: made-up players, made-up boss names (Forever's raid bosses are not public yet)
-- and made-up numbers. It runs XNRT's real code; only the world around it is pretend. Not part of the addon.
local function A(p) return p.X end
-- WoW: Forever names: first name + surname, unique in the region, no realm
W.regional = true
local SURNAMES = {Xn = "Duskweaver", Ann = "Vale", Tor = "Ironside", Mo = "Frostwick", Sha = "Rainwalker", Gorak = "Stonefist",
	Lyra = "Dawnsong", Fenn = "Oakheart", Mia = "Emberlyn", Wil = "Grimsby", Rook = "Shadeborn", Hawk = "Talonrest", Tika = "Tidecaller",
	Sel = "Brightwater", Vex = "Hollowmere", Nyx = "Quillfeather", Oak = "Barkhide", Zed = "Arcwright", Brim = "Hammerfall",
	Arro = "Swiftwind", Xnalt = "Duskweaver", Kael = "Sunstrider", Dorn = "Blackanvil"}
local FIRST = {Xnalt = "Xani"}
local function full(n) return (FIRST[n] or n) .. (SURNAMES[n] and (" " .. SURNAMES[n]) or "") end

W.journal = {
	-- boss pictures: real journal pictures stand in for the made-up bosses
	{name = "Hyjal Summit", map = 3100, bosses = {
		{name = "Frostwarden Rhaal", enc = 3101, portrait = "rage-winterchill", loot = {30001, 30002, 30015}},
		{name = "The Ashen Colossus", enc = 3102, portrait = "ragnaros", loot = {30003, 30004, 30007}},
		{name = "Kaz'thul the Corruptor", enc = 3103, portrait = "kazrogal", loot = {30005, 30006, 30008}},
		{name = "Sentinel Thalira", enc = 3104, portrait = "azgalor", loot = {30016, 30007}},
		{name = "Grovewarden Elune'ras", enc = 3105, portrait = "cenarius", loot = {30009}},
		{name = "The Burning Heart", enc = 3106, portrait = "archimonde", loot = {30017, 30007}}}},
	{name = "Barrow Deeps", map = 2900, bosses = {
		{name = "Grave Warden", enc = 3001, portrait = "anetheron", loot = {30014}}, {name = "Lady Mournwhisper", enc = 3002, loot = {30013}},
		{name = "The Hollow King", enc = 3003}}},
	{name = "Onyxia's Lair", map = 249, bosses = {{name = "Onyxia", enc = 1084, portrait = "onyxia", loot = {30010, 30011, 30012}}}},
}
local ITEMS = {
	[30001] = {"Frostwarden's Mantle", 4, "inv_shoulder_23"}, [30002] = {"Ring of Glacial Will", 4, "inv_jewelry_ring_15"},
	[30003] = {"Ashen Colossus Core", 4, "inv_misc_orb_05"}, [30004] = {"Cinderplate Gauntlets", 4, "inv_gauntlets_29"},
	[30005] = {"Corruptor's Crooked Staff", 4, "inv_staff_13"}, [30006] = {"Felstained Robe", 4, "inv_chest_cloth_05"},
	[30007] = {"Hyjal Tier Token: Hands", 4, "inv_misc_desecrated_clothglove"}, [30008] = {"Sash of the Night Sentinel", 4, "inv_belt_13"},
	[30009] = {"Blade of Burning Roots", 5, "inv_sword_39"}, [30010] = {"Onyxia Hide Backpack", 4, "inv_misc_bag_10_black"},
	[30011] = {"Head of Onyxia", 4, "inv_misc_head_dragon_01"}, [30012] = {"Dragonslayer's Signet", 4, "inv_jewelry_ring_14"},
	[30013] = {"Mournwhisper Veil", 4, "inv_helmet_29"}, [30014] = {"Barrow Tier Token: Head", 4, "inv_misc_desecrated_clothhelm"},
	[30015] = {"Shard of the Frozen Throne", 4, "inv_weapon_shortblade_25"}, [30016] = {"Wand of the Moonguard", 4, "inv_wand_07"},
	[30017] = {"Heart of the Burning Grove", 4, "inv_misc_orb_05"},
	-- consumables with their real icon names (the preview shows the game's icons for these)
	[13444] = {"Major Mana Potion", 1, "inv_potion_76"}, [13446] = {"Major Healing Potion", 1, "inv_potion_54"},
	[13457] = {"Greater Fire Protection Potion", 1, "inv_potion_24"}, [13512] = {"Flask of Supreme Power", 1, "inv_potion_41"},
	[13511] = {"Flask of Distilled Wisdom", 1, "inv_potion_97"}, [6265] = {"Soul Shard", 1, "inv_misc_gem_amethyst_02"},
	[5512] = {"Healthstone", 1, "inv_stone_04"}, [5634] = {"Free Action Potion", 1, "inv_potion_04"},
	[3387] = {"Limited Invulnerability Potion", 1, "inv_potion_62"},
}
for id, it in pairs(ITEMS) do W.items[id] = {name = it[1], q = it[2], icon = it[3]} end

-- 20 players; the first five have XNRT
local SPECS = {
	{"Xn", "WARLOCK"}, {"Ann", "PRIEST"}, {"Tor", "WARRIOR"}, {"Mo", "MAGE"}, {"Sha", "SHAMAN"},
	{"Gorak", "WARRIOR"}, {"Lyra", "PRIEST"}, {"Fenn", "DRUID"}, {"Mia", "MAGE"}, {"Wil", "WARLOCK"},
	{"Rook", "ROGUE"}, {"Hawk", "HUNTER"}, {"Tika", "SHAMAN"}, {"Sel", "PRIEST"}, {"Vex", "WARLOCK"},
	{"Nyx", "ROGUE"}, {"Oak", "DRUID"}, {"Zed", "MAGE"}, {"Brim", "WARRIOR"}, {"Arro", "HUNTER"},
}
DEMO = {players = {}}
for i, s in ipairs(SPECS) do
	DEMO.players[i] = W.newPlayer(full(s[1]), s[2], {noAddon = i > 5})
end
local ps = DEMO.players
local xn, ann, tor = ps[1], ps[2], ps[3]
local X = A(xn)

-- the team
local team = X.CreateTeam("Night Shift")
X.SetRole(team, full("Ann"), "officer")
-- a raid group in no particular order (the sort button tidies it)
local order = {"Xn", "Gorak", "Mo", "Lyra", "Rook", "Ann", "Tor", "Wil", "Hawk", "Fenn", "Sha", "Mia", "Nyx", "Sel", "Vex",
	"Tika", "Zed", "Oak", "Brim", "Arro"}
for i, n in ipairs(order) do order[i] = full(n) end
W.makeGroup(order)
W.advance(25)
X.SetMember(team, full("Gorak"), {class = "WARRIOR", note = "main tank"})
X.SetMember(team, full("Tor"), {class = "WARRIOR", note = "off tank"})
X.SetMember(team, full("Xnalt"), {class = "MAGE", main = full("Xn")})
X.SetMember(team, full("Wil"), {class = "WARLOCK", note = "soulstones"})

-- [[ two past raids ]]
local now = X.Now()
local day = 86400
local function att(names, kills)
	local t = {}
	for _, n in ipairs(names) do
		local class
		for _, s in ipairs(SPECS) do if s[1] == n then class = s[2] end end
		t[full(n)] = {c = class, j = 0, l = 0, k = kills, s = 20}
	end
	return t
end
local everyone = {}
for _, s in ipairs(SPECS) do everyone[#everyone + 1] = s[1] end
local function past(key, raid, started, bosses, loot, missing, bench, total)
	local names = {}
	for _, n in ipairs(everyone) do if not missing[n] then names[#names + 1] = n end end
	local kills = 0
	for _, b in ipairs(bosses) do if b.killed then kills = kills + 1 end end
	X.EditDoc(team, key, function(log)
		log.id = key:sub(5)
		log.raid, log.raidKey, log.size, log.started = raid, X.KeyOf(raid), 20, started
		log.firstPull = started + 600
		log.bosses = bosses
		local last = 0
		for _, b in ipairs(bosses) do if b.killed and b.killed > last then last = b.killed end end
		log.lastKill = last
		log.ended = last + 600
		log.cleared = kills == total
		log.total = total
		log.recorder = full("Xn")
		log.loot = loot
		log.att = att(names, kills)
		log.kills = kills
		log.snaps = 30
		log.bench = bench
	end)
	X.EditDoc(team, "logindex", function(d) d.list = d.list or {} table.insert(d.list, {key = key, raid = raid, started = started}) end)
end
local t1 = now - 7 * day - 3 * 3600
past("log:demo-hyjal-week1", "Hyjal Summit", t1, {
	{name = "Frostwarden Rhaal", id = 3101, pulls = 1, wipes = 0, killed = t1 + 1500, dur = 241},
	{name = "The Ashen Colossus", id = 3102, pulls = 3, wipes = 2, killed = t1 + 3900, dur = 305},
	{name = "Kaz'thul the Corruptor", id = 3103, pulls = 2, wipes = 1, killed = t1 + 5600, dur = 352},
	{name = "Sentinel Thalira", id = 3104, pulls = 4, wipes = 4},
}, {
	{t = t1 + 1600, item = 30001, name = "Frostwarden's Mantle", q = 4, who = full("Vex"), boss = "Frostwarden Rhaal", how = "master loot"},
	{t = t1 + 1610, item = 30002, name = "Ring of Glacial Will", q = 4, who = full("Lyra"), boss = "Frostwarden Rhaal", how = "master loot"},
	{t = t1 + 4000, item = 30004, name = "Cinderplate Gauntlets", q = 4, who = full("Gorak"), boss = "The Ashen Colossus", how = "master loot"},
	{t = t1 + 4010, item = 30007, name = "Hyjal Tier Token: Hands", q = 4, who = full("Xn"), boss = "The Ashen Colossus", how = "master loot"},
	{t = t1 + 5700, item = 30005, name = "Corruptor's Crooked Staff", q = 4, who = full("Mia"), boss = "Kaz'thul the Corruptor", how = "master loot"},
	{t = t1 + 5710, item = 30006, name = "Felstained Robe", q = 4, who = full("Sel"), boss = "Kaz'thul the Corruptor", how = "master loot", note = "disenchanted"},
}, {Arro = true, Zed = true}, {full("Arro")}, 6)
local t2 = now - 14 * day - 3 * 3600
past("log:demo-onyxia-week0", "Onyxia's Lair", t2, {
	{name = "Onyxia", id = 1084, pulls = 2, wipes = 1, killed = t2 + 2400, dur = 412},
}, {
	{t = t2 + 2500, item = 30011, name = "Head of Onyxia", q = 4, who = full("Gorak"), boss = "Onyxia", how = "master loot"},
	{t = t2 + 2510, item = 30012, name = "Dragonslayer's Signet", q = 4, who = full("Tika"), boss = "Onyxia", how = "master loot"},
	{t = t2 + 2520, item = 30010, name = "Onyxia Hide Backpack", q = 4, who = full("Hawk"), boss = "Onyxia", how = "free for all"},
}, {Oak = true}, {}, 1)

-- [[ sign-ups, a layout, assignments ]]
X.ImportSignupText([[Xn Duskweaver - Warlock
Ann Vale - Priest - Healer
Tor Ironside warrior tank
Gorak Stonefist warrior tank
Brim Hammerfall warrior tentative
Lyra Dawnsong priest
Sel Brightwater priest
Fenn Oakheart druid
Oak Barkhide druid
Mo Frostwick mage
Mia Emberlyn mage
zed arcwright mage late
Wil Grimsby warlock
Vex Hollowmere warlock
Sha Rainwalker shaman
Tika Tidecaller shaman
Rook Shadeborn rogue
Nyx Quillfeather rogue
Hawk Talonrest hunter
Arro Swiftwind hunter bench
Kael Sunstrider mage absent
Dorn Blackanvil warrior bench]], "Thursday - Hyjal Summit")
local yes = X.SignupNames({yes = true, maybe = true})
X.SaveLayout(team, "Thursday groups", X.AutoLayout(yes, team))

local hy = "hyjal-summit"
X.AddRow(team, hy, X.GENERAL, "Curse of the Elements", 0, {full("Xn")})
X.AddRow(team, hy, X.GENERAL, "Curse of Recklessness", 0, {full("Vex")})
X.AddRow(team, hy, X.GENERAL, "Soulstone", 0, {full("Wil")})
X.AddRow(team, hy, X.GENERAL, "Healthstones", 0, {full("Xn"), full("Wil")})
X.AddRow(team, hy, X.GENERAL, "Decurse", 0, {full("Mo"), full("Mia"), full("Zed")})
X.EditAssignment(team, hy, X.GENERAL, function(d) d.note = "Flask + food on every boss. World buffs are not needed." end)
X.AddRow(team, hy, X.TRASH, "Kill", 8, {"*"})
X.AddRow(team, hy, X.TRASH, "Sheep / Sap", 5, {full("Mo"), full("Rook")})
X.AddRow(team, hy, X.TRASH, "Off tank", 7, {full("Tor")})
local boss4 = "sentinel-thalira"
X.AddRow(team, hy, boss4, "Main tank", 8, {full("Gorak")})
X.AddRow(team, hy, boss4, "Off tank (adds)", 7, {full("Tor"), full("Brim")})
X.AddRow(team, hy, boss4, "Main tank heals", 0, {full("Lyra"), full("Fenn")})
X.AddRow(team, hy, boss4, "Off tank heals", 0, {full("Ann")})
X.AddRow(team, hy, boss4, "Raid heals", 0, {full("Sel"), full("Oak"), full("Sha"), full("Tika")})
X.AddRow(team, hy, boss4, "Interrupts", 0, {full("Rook"), full("Nyx"), full("Gorak")})
X.AddRow(team, hy, boss4, "Banish the Moonguard", 3, {full("Wil")})
X.AddRow(team, hy, boss4, "Kite the wisps", 0, {full("Hawk")})
X.EditAssignment(team, hy, boss4, function(d)
	d.note = "Tank her facing the trees. At 50% the Moonguard spawns: banish it, everyone else stays on the boss.\nSpread out for Starfall - 10 yards apart."
end)
local boss1 = "frostwarden-rhaal"
X.AddRow(team, hy, boss1, "Main tank", 8, {full("Gorak")})
X.AddRow(team, hy, boss1, "Raid heals", 0, {full("Ann"), full("Sel"), full("Oak")})
X.EditAssignment(team, hy, boss1, function(d) d.note = "Frost resistance gear for the tanks." end)
W.advance(10)

-- [[ tonight's raid ]]
for _, p in ipairs(ps) do p.instance = {name = "Hyjal Summit", id = 3100, size = 20, map = 3100} p.zone = "Hyjal Summit" end
ps[12].zone = "Orgrimmar" ps[12].instance = nil -- Hawk is still in town (shows on the summon list)
for _, p in ipairs(ps) do W.fire(p, "ZONE_CHANGED_NEW_AREA") end
W.advance(10)
local function combat(on) for _, p in ipairs(ps) do p.combat = on W.fire(p, on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED") end end
local function boss(enc, name, kill, seconds)
	combat(true)
	W.encounter = {id = enc}
	W.fireGroup("ENCOUNTER_START", enc, name, 9, 20)
	W.advance(seconds)
	W.encounter = nil
	W.fireGroup("ENCOUNTER_END", enc, name, 9, 20, kill and 1 or 0)
	combat(false)
	W.advance(5)
end
local function loot(who, id) W.fireGroup("CHAT_MSG_LOOT", full(who) .. " receives loot: " .. W.link(id) .. ".", full(who)) end
W.meter = {sessions = {}}
W.advance(240)
ps[6].combat = true W.advance(3) ps[6].combat = false -- the first trash pull
W.advance(900)
local function dmg(scale, dur)
	local rows = {}
	local base = {Xn = 1040, Vex = 990, Wil = 960, Mo = 1010, Mia = 980, Zed = 940, Rook = 890, Nyx = 860, Hawk = 760, Arro = 740, Gorak = 420, Tor = 450, Brim = 430}
	for n, v in pairs(base) do
		local class
		for _, s in ipairs(SPECS) do if s[1] == n then class = s[2] end end
		rows[#rows + 1] = {n, class, math.floor(v * scale * (dur or 180)), math.floor(v * scale)}
	end
	return rows
end
W.meter.sessions[1] = {id = 1, name = "Frostwarden Rhaal", dur = 228,
	[0] = dmg(1, 228), [2] = {{"Ann", "PRIEST", 210000, 920}, {"Lyra", "PRIEST", 198000, 868}, {"Sel", "PRIEST", 176000, 771}, {"Oak", "DRUID", 160000, 701},
		{"Fenn", "DRUID", 150000, 657}, {"Sha", "SHAMAN", 141000, 618}, {"Tika", "SHAMAN", 133000, 583}},
	[5] = {{"Rook", "ROGUE", 6}, {"Nyx", "ROGUE", 5}, {"Gorak", "WARRIOR", 3}}, [6] = {{"Mo", "MAGE", 9}, {"Mia", "MAGE", 7}},
	[8] = {{"Brim", "WARRIOR", 24000}, {"Zed", "MAGE", 9100}, {"Hawk", "HUNTER", 3000}}, [9] = {{"Zed", "MAGE", 1}}}
boss(3101, "Frostwarden Rhaal", true, 228)
loot("Wil", 30001) loot("Sel", 30002)
W.advance(780)
W.meter.sessions[#W.meter.sessions + 1] = {id = 10, name = "The Ashen Colossus", dur = 142, [0] = dmg(0.8, 142), [2] = W.meter.sessions[1][2],
	[8] = {{"Brim", "WARRIOR", 41000}, {"Zed", "MAGE", 22000}, {"Rook", "ROGUE", 18000}},
	[9] = {{"Zed", "MAGE", 1, 0, 38}, {"Rook", "ROGUE", 1, 0, 64}, {"Hawk", "HUNTER", 1, 0, 101}}}
boss(3102, "The Ashen Colossus", false, 142)
W.advance(200)
W.meter.sessions[#W.meter.sessions + 1] = {id = 11, name = "The Ashen Colossus", dur = 296, [0] = dmg(0.97, 296), [2] = W.meter.sessions[1][2], [5] = W.meter.sessions[1][5], [9] = {}}
boss(3102, "The Ashen Colossus", true, 296)
loot("Gorak", 30003) loot("Xn", 30007)
W.advance(900)
W.meter.sessions[#W.meter.sessions + 1] = {id = 12, name = "Kaz'thul the Corruptor", dur = 331, [0] = dmg(1.03, 331), [2] = W.meter.sessions[1][2], [6] = {{"Ann", "PRIEST", 14}, {"Sel", "PRIEST", 11}}, [9] = {{"Rook", "ROGUE", 1}, {"Brim", "WARRIOR", 1}}}
boss(3103, "Kaz'thul the Corruptor", true, 331)
loot("Mia", 30005) loot("Nyx", 30008)
W.advance(120)

-- [[ the older raids' fight reports (trends) and buff checks (preparation) ]]
local reportN = 0
local function pastReport(logKey, bossName, t, scale, improving)
	reportN = reportN + 1
	local players = {}
	local base = {Xn = 1040, Vex = 990, Wil = 960, Mo = 1010, Mia = 980, Zed = 940, Rook = 890, Nyx = 860, Hawk = 760, Arro = 740, Gorak = 420, Tor = 450, Brim = 430}
	for n, v in pairs(base) do
		local class
		for _, sp in ipairs(SPECS) do if sp[1] == n then class = sp[2] end end
		local mult = scale * ((improving[n] and improving[n]) or 1)
		players[full(n)] = {c = class, d = math.floor(v * mult * 240)}
	end
	for _, h in ipairs({{"Ann", 900}, {"Lyra", 860}, {"Sel", 770}, {"Oak", 700}, {"Fenn", 650}, {"Sha", 610}, {"Tika", 580}}) do
		local class
		for _, sp in ipairs(SPECS) do if sp[1] == h[1] then class = sp[2] end end
		players[full(h[1])] = {c = class, h = math.floor(h[2] * scale * 240)}
	end
	local key = "rep:" .. logKey:sub(5) .. ":" .. reportN
	X.EditDoc(team, key, function(d) d.boss = bossName d.dur = 240 d.t = t d.kill = true d.players = players end, true)
	X.EditDoc(team, logKey, function(l) for _, b in ipairs(l.bosses or {}) do if b.name == bossName then b.reps = b.reps or {} b.reps[#b.reps + 1] = key end end end)
end
pastReport("log:demo-onyxia-week0", "Onyxia", t2 + 2400, 0.86, {Mia = 0.74, Zed = 0.9, Rook = 0.86})
pastReport("log:demo-hyjal-week1", "Frostwarden Rhaal", t1 + 1500, 0.9, {Mia = 0.8, Zed = 0.93, Rook = 0.9})
pastReport("log:demo-hyjal-week1", "The Ashen Colossus", t1 + 3900, 0.88, {Mia = 0.84, Zed = 0.95, Rook = 0.92})
pastReport("log:demo-hyjal-week1", "Kaz'thul the Corruptor", t1 + 5600, 0.92, {Mia = 0.88, Zed = 0.97, Rook = 0.95})
for _, key in ipairs({"log:demo-onyxia-week0", "log:demo-hyjal-week1"}) do
	X.EditDoc(team, key, function(l)
		l.prep = {{t = l.started + 300, kind = "buffs", missing = {[full("Rook")] = "Flask, Food", [full("Oak")] = "Flask", [full("Hawk")] = "Flask"}}}
	end)
end

-- [[ lockouts ]] the five with XNRT share theirs (and an alt's)
for i = 1, 5 do ps[i].saved = {{"Hyjal Summit", 4 * 86400 + 7200, 3, 6}} end
ps[2].saved[2] = {"Barrow Deeps", 4 * 86400 + 7200, 8, 8}
xn.env.XNRTDB.chars[full("Xnalt")] = {locks = {{raid = "Onyxia's Lair", ends = X.Now() + 2 * 86400, done = 1, total = 1}}}
for i = 1, 5 do ps[i].env.RequestRaidInfo() end
W.advance(15)

-- [[ before the next boss ]]
local AURAS = {"Well Fed", "Arcane Brilliance", "Prayer of Fortitude", "Gift of the Wild"}
for i, p in ipairs(ps) do
	p.auras = {}
	for _, a in ipairs(AURAS) do p.auras[#p.auras + 1] = a end
	if i % 4 ~= 0 then table.insert(p.auras, 1, (p.class == "PRIEST" or p.class == "DRUID" or p.class == "SHAMAN") and "Flask of Distilled Wisdom" or "Flask of Supreme Power") end
end
ps[11].auras = {"Arcane Brilliance"} -- Rook forgot everything
ps[17].auras = {"Well Fed", "Prayer of Fortitude"}
xn.bags = {{id = 6265, count = 28}, {id = 13444, count = 6}, {id = 13512, count = 3}, {id = 5512, count = 1}}
ann.bags = {{id = 13444, count = 9}, {id = 13511, count = 2}, {id = 13446, count = 4}}
tor.bags = {{id = 13446, count = 10}, {id = 13457, count = 5}, {id = 5634, count = 2}}
ps[4].bags = {{id = 13444, count = 4}, {id = 13512, count = 1}}
ps[5].bags = {{id = 13444, count = 2}}
X.BuffCheck()
X.AskConsumables()
A(ps[5]).AskSummon(true) -- Sha needs a summon
W.advance(10)

-- a saved split into two 10-player raids (Ann leads raid 2), master loot with example loot rules
X.SetMember(team, full("Gorak"), {class = "WARRIOR", note = "main tank", role = "tank"})
X.SetMember(team, full("Tor"), {class = "WARRIOR", note = "off tank", role = "tank"})
X.SetMember(team, full("Fenn"), {class = "DRUID", role = "healer"})
X.SetMember(team, full("Oak"), {class = "DRUID", role = "healer"})
X.SetMember(team, full("Sha"), {class = "SHAMAN", role = "healer"})
X.SetMember(team, full("Tika"), {class = "SHAMAN", role = "healer"})
X.SaveSplit(team, full("Ann"))
W.masterLooter = full("Xn")
W.lootThreshold = 2
local rules = X.S().lootRules
rules.enabled = true
X.SetLootRule(0, "leave") X.SetLootRule(1, "leave")
X.SetLootRule(2, "player", full("Tika")) X.SetLootRule(3, "me") X.SetLootRule(4, "leave") X.SetLootRule(5, "leave")
W.advance(5)

-- [[ soft reserves ]] (sent by the raiders to Xn, who records)
local function reserve(p, ids)
	local tt = A(p).GetTeam(team.id)
	for _, id in ipairs(ids) do A(p).ToggleReserve(tt, "hyjal-summit", {id = id, name = W.items[id].name}) W.advance(3) end
end
X.ToggleReserve(team, "hyjal-summit", {id = 30009, name = W.items[30009].name})
X.ToggleReserve(team, "hyjal-summit", {id = 30016, name = W.items[30016].name})
reserve(ann, {30002, 30016})
reserve(tor, {30009, 30004})
reserve(ps[4], {30005, 30002})
reserve(ps[5], {30017})
W.advance(10)
-- Ann and Tor pressed "Got it" for the boss up next; Mo has not yet
local up = X.UpNext(team)
if up then
	A(ann).Ack(A(ann).GetTeam(team.id), up.raid, up.boss)
	A(tor).Ack(A(tor).GetTeam(team.id), up.raid, up.boss)
	W.advance(5)
end

-- open the window for the three players you can look through
for _, p in ipairs({xn, ann, tor}) do
	p.env.SlashCmdList.XNRT("")
	A(p).UI.Select("roster")
end
W.advance(2)
DEMO.viewers = {xn = xn, ann = ann, tor = tor}

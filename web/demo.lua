-- The demo raid for the browser preview: made-up players, made-up boss names (Forever's raid bosses are not public yet)
-- and made-up numbers. It runs XNRT's real code; only the world around it is pretend. Not part of the addon.
-- Xn leads a 20-player raid in Hyjal Summit (master looter), Ann is his assist, Tor is a raider. Xn and Ann each keep
-- their own raid log (logs live on each computer); Tor does not log. Xn has two older nights of "Xn raid" and one of
-- "Sesori raid 1" in his history.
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
local CLASS = {}
for _, s in ipairs(SPECS) do CLASS[s[1]] = s[2] end
CLASS.Kael, CLASS.Dorn = "MAGE", "WARRIOR"
DEMO = {players = {}}
for i, s in ipairs(SPECS) do
	DEMO.players[i] = W.newPlayer(full(s[1]), s[2], {noAddon = i > 5})
	-- the version in XNRT.toc (web/preview.js passes it; the stand-in client would say 0.1.0)
	if i <= 5 and XNRT_VERSION and XNRT_VERSION ~= "" then DEMO.players[i].X.VERSION = XNRT_VERSION end
end
local ps = DEMO.players
local xn, ann, tor = ps[1], ps[2], ps[3]
local X = A(xn)
local day = 86400

-- [[ the raid group ]] in no particular order (the sort button tidies it); Xn leads and is master looter, Ann assists
local order = {"Xn", "Gorak", "Mo", "Lyra", "Rook", "Ann", "Tor", "Wil", "Hawk", "Fenn", "Sha", "Mia", "Nyx", "Sel", "Vex",
	"Tika", "Zed", "Oak", "Brim"} -- Arro comes late (joins after the first boss)
for i, n in ipairs(order) do order[i] = full(n) end
W.makeGroup(order)
W.group.assist[full("Ann")] = true
W.lootMethod, W.masterLooter, W.lootThreshold = 2, full("Xn"), 2
W.rosterChanged()
W.advance(25)

-- [[ Xn's own lists ]] team names, roles (for the split)
for _, n in ipairs({"Xn raid", "Sesori raid 1", "Sesori raid 2", "PUG"}) do X.AddTeamName(n) end
for _, r in ipairs({{"Gorak", "tank"}, {"Tor", "tank"}, {"Brim", "tank"}, {"Ann", "healer"}, {"Lyra", "healer"}, {"Sel", "healer"},
	{"Fenn", "healer"}, {"Oak", "healer"}, {"Sha", "healer"}, {"Tika", "healer"}}) do
	X.SetRole(full(r[1]), r[2])
end
A(ann).AddTeamName("Xn raid")
A(ann).AddTeamName("Barrow alts")

-- [[ two older nights of "Xn raid" and one of "Sesori raid 1" ]] written straight into Xn's saved logs, in the shape
-- Log.lua keeps them (the night itself is played below with the real code)
local now = X.Now()
local DPS = {Xn = 1040, Vex = 990, Wil = 960, Mo = 1010, Mia = 980, Zed = 940, Rook = 890, Nyx = 860, Hawk = 760, Arro = 740,
	Gorak = 420, Tor = 450, Brim = 430}
local HPS = {Ann = 900, Lyra = 860, Sel = 770, Oak = 700, Fenn = 650, Sha = 610, Tika = 580}
-- a fight report: everyone's damage / healing for `dur` seconds; `better` = {name = factor} (who is improving)
local function report(boss, id, t, dur, kill, names, scale, better)
	local players = {}
	for _, n in ipairs(names) do
		local f = scale * ((better and better[n]) or 1)
		local p = {c = CLASS[n]}
		if DPS[n] then p.d = math.floor(DPS[n] * f * dur) end
		if HPS[n] then p.h = math.floor(HPS[n] * f * dur) p.d = math.floor(40 * dur) end
		p.dt = math.floor((CLASS[n] == "WARRIOR" and 2600 or 300) * dur * (kill and 1 or 1.4))
		players[full(n)] = p
	end
	local rep = {boss = boss, id = id, dur = dur, t = t, kill = kill, players = players}
	if not kill then
		local who = names[#names]
		players[full(who)].x = 1
		players[full(who)].dt2 = math.floor(dur * 0.4)
		rep.first = {name = full(who), t = players[full(who)].dt2}
	end
	return rep
end
-- night = {team, zone, ago (days), bosses = {{name, id, tries = {seconds, kill?}...}}, loot = {{id, who, winner, answers}},
-- missing = {names}, scale, better, prep}
local function pastNight(night)
	local started = now - night.ago * day - 4 * 3600
	local names = {}
	for _, n in ipairs(night.players) do if not (night.missing or {})[n] then names[#names + 1] = n end end
	local log = {id = os.date("%Y%m%d-%H%M%S", started), team = night.team, zone = night.zone, by = full("Xn"), started = started,
		bosses = {}, reps = {}, loot = {}, att = {}, kills = 0}
	local t = started + 15 * 60
	for _, b in ipairs(night.bosses) do
		local entry = {name = b.name, id = b.id, pulls = 0, wipes = 0, tries = {}, reps = {}}
		for _, try in ipairs(b.tries) do
			t = t + 8 * 60
			local s, e = t, t + try[1]
			t = e
			entry.pulls = entry.pulls + 1
			entry.tries[#entry.tries + 1] = {s = s, e = e, k = try[2] or nil}
			log.reps[#log.reps + 1] = report(b.name, b.id, e, try[1], try[2] == true, names, night.scale, night.better)
			entry.reps[#entry.reps + 1] = #log.reps
			if try[2] then
				entry.killed, entry.dur = e, try[1]
				log.kills = log.kills + 1
			else
				entry.wipes = entry.wipes + 1
			end
		end
		log.bosses[#log.bosses + 1] = entry
		for _, l in ipairs(night.loot) do
			if l.boss == b.name then
				local it = W.items[l[1]]
				local e = {t = t + 60, item = l[1], name = it.name, q = it.q, link = W.link(l[1]), who = full(l[2]), boss = b.name}
				if l.winner then e.winner, e.out, e.by = full(l.winner), true, full("Xn") end
				if l.answers then
					e.answers = {}
					for n, a in pairs(l.answers) do e.answers[full(n)] = {c = a[1], x = a[2]} end
				end
				log.loot[#log.loot + 1] = e
			end
		end
	end
	log.stopped = t + 20 * 60
	local minutes = math.floor((log.stopped - started) / 60)
	for _, n in ipairs(names) do
		local late = (night.late or {})[n] or 0
		log.att[full(n)] = {c = CLASS[n], j = started + late * 60, l = log.stopped, m = minutes - late, k = log.kills}
	end
	local missing = {}
	for n, what in pairs(night.prep or {}) do missing[full(n)] = what end
	log.prep = {{t = started + 10 * 60, kind = "buffs", missing = missing}}
	xn.env.XNRTDB.logs[log.id] = log
	return log
end
local HYJAL20 = {}
for _, s in ipairs(SPECS) do HYJAL20[#HYJAL20 + 1] = s[1] end
pastNight({team = "Xn raid", zone = "Hyjal Summit", ago = 14, players = HYJAL20, missing = {Oak = true}, late = {Zed = 35},
	scale = 0.82, better = {Mia = 0.74, Zed = 0.88, Rook = 0.86},
	bosses = {
		{name = "Frostwarden Rhaal", id = 3101, tries = {{198}, {262, true}}},
		{name = "The Ashen Colossus", id = 3102, tries = {{171}, {140}, {318, true}}},
		{name = "Kaz'thul the Corruptor", id = 3103, tries = {{210}, {190}}},
	},
	loot = {
		{30001, "Xn", boss = "Frostwarden Rhaal", winner = "Vex", answers = {Vex = {"bis"}, Wil = {"upgrade"}}},
		{30015, "Xn", boss = "Frostwarden Rhaal", winner = "Rook", answers = {Rook = {"bis"}, Nyx = {"bis"}, Mo = {"pass"}}},
		{30004, "Xn", boss = "The Ashen Colossus", winner = "Gorak", answers = {Gorak = {"bis"}, Tor = {"upgrade"}, Brim = {"offspec"}}},
		{30007, "Xn", boss = "The Ashen Colossus", winner = "Xn", answers = {Xn = {"upgrade"}, Mia = {"upgrade"}}},
	},
	prep = {Rook = "Flask, Food", Mia = "Flask", Hawk = "Flask"}})
pastNight({team = "Xn raid", zone = "Hyjal Summit", ago = 7, players = HYJAL20, missing = {Arro = true},
	scale = 0.9, better = {Mia = 0.84, Zed = 0.95, Rook = 0.92},
	bosses = {
		{name = "Frostwarden Rhaal", id = 3101, tries = {{241, true}}},
		{name = "The Ashen Colossus", id = 3102, tries = {{150}, {305, true}}},
		{name = "Kaz'thul the Corruptor", id = 3103, tries = {{230}, {352, true}}},
		{name = "Sentinel Thalira", id = 3104, tries = {{120}, {164}, {201}, {188}}},
	},
	loot = {
		{30002, "Xn", boss = "Frostwarden Rhaal", winner = "Lyra", answers = {Lyra = {"bis"}, Ann = {"upgrade"}, Sel = {"upgrade"}}},
		{30003, "Xn", boss = "The Ashen Colossus", winner = "Ann", answers = {Ann = {"bis"}, Sha = {"offspec"}}},
		{30007, "Xn", boss = "The Ashen Colossus", winner = "Wil", answers = {Wil = {"bis"}, Mo = {"upgrade"}}},
		{30005, "Xn", boss = "Kaz'thul the Corruptor", winner = "Mia", answers = {Mia = {"bis"}, Mo = {"bis"}, Xn = {"other", "pvp"}}},
		{30006, "Xn", boss = "Kaz'thul the Corruptor", winner = "Sel", answers = {Sel = {"offspec"}}},
	},
	prep = {Rook = "Flask", Oak = "Flask", Hawk = "Food"}})
pastNight({team = "Sesori raid 1", zone = "Barrow Deeps", ago = 10,
	players = {"Xn", "Ann", "Tor", "Mo", "Sha", "Gorak", "Lyra", "Rook", "Vex", "Hawk"},
	scale = 0.95, better = {Rook = 0.9},
	bosses = {
		{name = "Grave Warden", id = 3001, tries = {{188, true}}},
		{name = "Lady Mournwhisper", id = 3002, tries = {{120}, {244, true}}},
		{name = "The Hollow King", id = 3003, tries = {{296, true}}},
	},
	loot = {
		{30014, "Xn", boss = "Grave Warden", winner = "Vex", answers = {Vex = {"bis"}, Xn = {"bis"}}},
		{30013, "Xn", boss = "Lady Mournwhisper", winner = "Ann", answers = {Ann = {"upgrade"}, Lyra = {"upgrade"}}},
	},
	prep = {Hawk = "Flask"}})

-- [[ lockouts ]] the five with XNRT share theirs (and an alt's)
for i = 1, 5 do ps[i].saved = {{"Hyjal Summit", 4 * 86400 + 7200, 3, 6}} end
ps[2].saved[2] = {"Barrow Deeps", 4 * 86400 + 7200, 3, 3}
xn.env.XNRTDB.chars[full("Xnalt")] = {locks = {{raid = "Onyxia's Lair", ends = X.Now() + 2 * 86400, done = 1, total = 1}}}
for i = 1, 5 do ps[i].env.RequestRaidInfo() end
W.advance(15)

-- [[ tonight ]] everyone enters Hyjal Summit; Xn and Ann each start their own log, Tor does not log
for _, p in ipairs(ps) do p.instance = {name = "Hyjal Summit", id = 3100, size = 20, map = 3100} p.zone = "Hyjal Summit" end
for _, p in ipairs(ps) do W.fire(p, "ZONE_CHANGED_NEW_AREA") W.fire(p, "PLAYER_ENTERING_WORLD", false, false) end
W.advance(5)
X.StartLog()
X.AssignLog("Xn raid")
A(ann).StartLog()
A(ann).AssignLog("Xn raid")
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
-- the loot line every group member sees; master loot puts the epics into Xn's bags first
local function loot(who, id)
	for _, n in ipairs(W.members()) do
		local p = W.players[n]
		local text = (p.name == full(who)) and ("You receive loot: " .. W.link(id) .. ".") or (full(who) .. " receives loot: " .. W.link(id) .. ".")
		W.fire(p, "CHAT_MSG_LOOT", text, full(who))
	end
	W.give(W.players[full(who)], id)
end
-- the game's damage meter for the next fight (Log.lua reads it after the fight)
W.meter = {sessions = {}}
local function meter(name, dur, scale, extra)
	local s = {id = #W.meter.sessions + 1, name = name, dur = dur, [0] = {}, [2] = {}}
	for n, v in pairs(DPS) do s[0][#s[0] + 1] = {full(n), CLASS[n], math.floor(v * scale * dur), math.floor(v * scale)} end
	for n, v in pairs(HPS) do s[2][#s[2] + 1] = {full(n), CLASS[n], math.floor(v * scale * dur), math.floor(v * scale)} end
	for k, v in pairs(extra or {}) do
		s[k] = {}
		for _, r in ipairs(v) do s[k][#s[k] + 1] = {full(r[1]), CLASS[r[1]], r[2], 0, r[3]} end
	end
	W.meter.sessions[#W.meter.sessions + 1] = s
end
W.advance(14 * 60)
meter("Frostwarden Rhaal", 228, 1, {[5] = {{"Rook", 6}, {"Nyx", 5}, {"Gorak", 3}}, [6] = {{"Mo", 9}, {"Mia", 7}},
	[8] = {{"Brim", 24000}, {"Zed", 9100}, {"Hawk", 3000}}, [9] = {{"Zed", 1, 190}}})
boss(3101, "Frostwarden Rhaal", true, 228)
loot("Wil", 30001) loot("Sel", 30002)
W.advance(60)
W.join(full("Arro")) -- Arro arrives late
W.advance(12 * 60)
meter("The Ashen Colossus", 142, 0.8, {[8] = {{"Brim", 41000}, {"Zed", 22000}, {"Rook", 18000}},
	[9] = {{"Zed", 1, 38}, {"Rook", 1, 64}, {"Hawk", 1, 101}}})
boss(3102, "The Ashen Colossus", false, 142)
W.advance(4 * 60)
meter("The Ashen Colossus", 296, 0.97, {[5] = {{"Rook", 4}, {"Nyx", 4}}})
boss(3102, "The Ashen Colossus", true, 296)
loot("Xn", 30003) loot("Xn", 30007)
W.advance(15 * 60)
meter("Kaz'thul the Corruptor", 331, 1.03, {[6] = {{"Ann", 14}, {"Sel", 11}}, [9] = {{"Rook", 1, 250}, {"Brim", 1, 301}}})
boss(3103, "Kaz'thul the Corruptor", true, 331)
loot("Xn", 30005) loot("Xn", 30008)
W.advance(60)

-- [[ handing out loot ]] the tier token: given out, answered, assigned to Mo and traded to him
local log = X.ActiveLog()
local function entryOf(id) for _, e in ipairs(log.loot) do if e.item == id then return e end end end
local token = entryOf(30007)
local it = X.GiveOut(token, log)
W.advance(2)
A(ps[4]).Answer(it.u, "bis")
A(ps[5]).Answer(it.u, "offspec")
X.Answer(it.u, "upgrade")
W.advance(2)
X.AssignLoot(token, full("Mo"), log)
W.advance(2)
W.acceptTrade()
W.advance(2)
-- the staff: given out, answers coming in; Tor has not answered yet (his popup is open)
local staff = entryOf(30005)
it = X.GiveOut(staff, log)
W.advance(2)
A(ps[4]).Answer(it.u, "bis")
A(ann).Answer(it.u, "offspec")
A(ps[5]).Answer(it.u, "upgrade")
X.Answer(it.u, "other", "pvp")
local staffU = it.u
W.advance(3)

-- [[ before the next boss ]] buff check and consumables
local AURAS = {"Well Fed", "Arcane Brilliance", "Prayer of Fortitude", "Gift of the Wild"}
for i, p in ipairs(ps) do
	p.auras = {}
	for _, a in ipairs(AURAS) do p.auras[#p.auras + 1] = a end
	if i % 4 ~= 0 then table.insert(p.auras, 1, (p.class == "PRIEST" or p.class == "DRUID" or p.class == "SHAMAN") and "Flask of Distilled Wisdom" or "Flask of Supreme Power") end
end
ps[11].auras = {"Arcane Brilliance"} -- Rook forgot everything
ps[17].auras = {"Well Fed", "Prayer of Fortitude"}
xn.bags = {{id = 6265, count = 28}, {id = 13444, count = 6}, {id = 13512, count = 3}, {id = 5512, count = 1}, {id = 30003, count = 1},
	{id = 30005, count = 1}, {id = 30008, count = 1}}
ann.bags = {{id = 13444, count = 9}, {id = 13511, count = 2}, {id = 13446, count = 4}}
tor.bags = {{id = 13446, count = 10}, {id = 13457, count = 5}, {id = 5634, count = 2}}
ps[4].bags = {{id = 13444, count = 4}, {id = 13512, count = 1}, {id = 30007, count = 1}}
ps[5].bags = {{id = 13444, count = 2}}
X.BuffCheck()
X.AskConsumables()
W.advance(10)

-- [[ layouts ]] "Thursday groups" by class order and a split into two 10-player raids (Ann leads raid 2)
local names = {}
for _, s in ipairs(SPECS) do names[#names + 1] = full(s[1]) end
X.SaveLayout("Thursday groups", X.AutoLayout(names))
X.SaveSplit(full("Ann"))
-- loot rules: uncommon to Tika (she disenchants), rare to me, the rest by hand
local rules = X.LootRules()
rules.enabled = true
X.SetLootRule(0, "leave") X.SetLootRule(1, "leave")
X.SetLootRule(2, "player", full("Tika")) X.SetLootRule(3, "me") X.SetLootRule(4, "leave") X.SetLootRule(5, "leave")
W.advance(5)

-- open the window for the three players you can look through
for _, p in ipairs({xn, ann, tor}) do
	p.env.SlashCmdList.XNRT("")
	A(p).UI.LootSelect(staffU) -- the Loot tab opens on the staff, with its answers
	A(p).UI.Select("team")
end
W.advance(2)
DEMO.viewers = {xn = xn, ann = ann, tor = tor}

-- XNRT test scenes, part 13: "Only show loot I can use" (setting lootUsableOnly, on by default). An item given out that
-- my character cannot use (armor type, weapon type, shield / relic, "Classes: ..." on the tooltip) opens no popup for
-- me: XNRT passes for me with the note "can't use". Unknown items always show; "My answer" still opens it by hand.
local A = T.X

-- made-up items with their type (class 4 = armor, 2 = weapon, 15 = miscellaneous) and tooltip class lines
local ITEMS = {
	[31001] = {name = "Robe of the Test", q = 4, class = 4, sub = 1, loc = "INVTYPE_ROBE"},
	[31002] = {name = "Leather Tunic of the Test", q = 4, class = 4, sub = 2, loc = "INVTYPE_CHEST"},
	[31003] = {name = "Mail Legguards of the Test", q = 4, class = 4, sub = 3, loc = "INVTYPE_LEGS"},
	[31004] = {name = "Plate Helm of the Test", q = 4, class = 4, sub = 4, loc = "INVTYPE_HEAD"},
	[31005] = {name = "Cloak of the Test", q = 4, class = 4, sub = 1, loc = "INVTYPE_CLOAK"},
	[31006] = {name = "Ring of the Test", q = 4, class = 4, sub = 0, loc = "INVTYPE_FINGER"},
	[31007] = {name = "Dagger of the Test", q = 4, class = 2, sub = 15, loc = "INVTYPE_WEAPON"},
	[31008] = {name = "Wand of the Test", q = 4, class = 2, sub = 19, loc = "INVTYPE_RANGEDRIGHT"},
	[31009] = {name = "Token of the Fighters", q = 4, class = 15, sub = 0, loc = "", classes = "Mage, Paladin, Warrior"},
	[31010] = {name = "Token of the Casters", q = 4, class = 15, sub = 0, loc = "", classes = "|cff8788eeWarlock|r, |cffffffffPriest|r, Druid"},
	[31011] = {name = "Shield of the Test", q = 4, class = 4, sub = 6, loc = "INVTYPE_SHIELD"},
	[31012] = {name = "Greataxe of the Test", q = 4, class = 2, sub = 1, loc = "INVTYPE_2HWEAPON"},
	[31017] = {name = "Hatchet of the Test", q = 4, class = 2, sub = 0, loc = "INVTYPE_WEAPON"},
	[31018] = {name = "Halberd of the Test", q = 4, class = 2, sub = 6, loc = "INVTYPE_2HWEAPON"},
	[31013] = {name = "Unseen Token", q = 4, class = 15, sub = 0, loc = "", classes = "Mage", uncached = true},
	[31014] = {name = "Mage Crown of the Test", q = 4, class = 4, sub = 1, loc = "INVTYPE_HEAD", classes = "Mage"},
	[31015] = {name = "Totem of the Test", q = 4, class = 4, sub = 9, loc = "INVTYPE_RELIC"},
	-- the Test tab's fake drops 5 and 6 (Loot.lua X.TEST_ITEMS)
	[278207] = {name = "Ironoak Breastplate", q = 4, class = 4, sub = 4, loc = "INVTYPE_CHEST"},
	[279032] = {name = "Corrupted Helm of the Sentinel", q = 4, class = 15, sub = 0, loc = "", classes = "Paladin, Rogue, Priest"},
	-- a real Forever token (Xn's picture, 2026-12-20): "Classes: Paladin, Rogue, Priest", red when you cannot use it
	[31016] = {name = "Corrupted Helm of the Sentinel", q = 4, class = 15, sub = 0, loc = "", classes = "|cffff2020Paladin, Rogue, Priest|r"},
}
for id, it in pairs(ITEMS) do W.items[id] = it end

-- Xn Xn (warlock) leads and gives out; Wil (warlock), Sha (shaman), War (warrior), Rog (rogue)
local function group()
	local ps = T.world({"Xn Xn:WARLOCK", "Wil Dark:WARLOCK", "Sha Storm:SHAMAN", "War Steel:WARRIOR", "Rog Shade:ROGUE"})
	W.resetLoot()
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.short end
	W.makeGroup(names, true)
	W.advance(15)
	return ps
end
local function give(xn, id)
	local it = W.items[id]
	local out = A(xn).GiveOut({item = id, name = it and it.name or ("Mystery " .. id), q = 4, link = it and W.link(id) or nil})
	W.advance(3)
	return out.u
end
local function popped(p, u) return A(p).Contains(A(p).lootPopup, u) ~= nil end
local function answer(p, u, name)
	local it = A(p).lootSession[u]
	local a = it and it.a and it.a[name or p.name]
	return a and (a.c .. (a.x and (" / " .. a.x) or "")) or nil
end
local function has(s, text) return tostring(s or ""):find(text, 1, true) ~= nil end
local function openTab(p, tab)
	if not p.env.XNRTFrame or not p.env.XNRTFrame:IsShown() then p.env.SlashCmdList.XNRT("") end
	A(p).UI.Select(tab)
	W.advance(0.5)
end
local function tick(p, text)
	local c = W.findButton(p, text)
	if not c then error("no tick box '" .. text .. "' for " .. p.short) end
	c:SetChecked(not c:GetChecked())
	c:Click()
	W.advance(0.2)
end
-- every item given out to p: which opened a popup ("show") and which passed by itself ("pass")
local function sees(p, us, id) return popped(p, us[id]) and "show" or (answer(p, us[id]) == "pass / can't use" and "pass" or "?") end

T.scene("usable: Forever's weapons - rogues use one-handed axes, druids polearms", function()
	local function can(class)
		local ps = T.world({"Xn Xn:" .. class})
		W.advance(2)
		local out = {}
		for i, id in ipairs({31017, 31012, 31018}) do out[i] = tostring(A(ps[1]).CanUseItem(id)) end
		return table.concat(out, " ")
	end
	-- one-handed axe, two-handed axe, polearm
	T.check("rogue", can("ROGUE"), "true false false")
	T.check("druid", can("DRUID"), "false false true")
	T.check("warrior", can("WARRIOR"), "true true true")
	T.check("paladin", can("PALADIN"), "true true true")
	T.check("hunter", can("HUNTER"), "true true true")
	T.check("shaman", can("SHAMAN"), "true true false")
	T.check("priest", can("PRIEST"), "false false false")
	T.check("mage", can("MAGE"), "false false false")
	T.check("warlock", can("WARLOCK"), "false false false")
end)

T.scene("usable: on by default - a warlock sees only what a warlock can use; the automatic pass reaches everyone", function()
	local ps = group()
	local xn, wil, sha, war, rog = ps[1], ps[2], ps[3], ps[4], ps[5]
	T.check("on by default", A(wil).S().lootUsableOnly, true)
	local us = {}
	for _, id in ipairs({31001, 31002, 31003, 31004, 31005, 31006, 31007, 31008, 31009, 31010, 31011, 31012, 31014, 31015}) do us[id] = give(xn, id) end
	us[31999] = give(xn, 31999) -- an item the game does not know at all
	us[31013] = give(xn, 31013) -- a token not cached yet: its "Classes:" line is not there (and never comes)
	-- (31999 and 31013 wait for their data first - at most 3 s - and then show: tests-14-usable-wait.lua)
	W.advance(1.5)
	-- Wil the warlock
	T.check("warlock: cloth robe", sees(wil, us, 31001), "show")
	T.check("warlock: leather", sees(wil, us, 31002), "pass")
	T.check("warlock: mail", sees(wil, us, 31003), "pass")
	T.check("warlock: plate", sees(wil, us, 31004), "pass")
	T.check("warlock: cloak", sees(wil, us, 31005), "show")
	T.check("warlock: ring", sees(wil, us, 31006), "show")
	T.check("warlock: dagger", sees(wil, us, 31007), "show")
	T.check("warlock: wand", sees(wil, us, 31008), "show")
	T.check("warlock: token for Mage, Paladin, Warrior", sees(wil, us, 31009), "pass")
	T.check("warlock: token for Warlock, Priest, Druid (coloured names)", sees(wil, us, 31010), "show")
	T.check("warlock: shield", sees(wil, us, 31011), "pass")
	T.check("warlock: two-handed axe", sees(wil, us, 31012), "pass")
	T.check("warlock: cloth crown with Classes: Mage", sees(wil, us, 31014), "pass")
	T.check("warlock: totem", sees(wil, us, 31015), "pass")
	T.check("warlock: unknown item shows", sees(wil, us, 31999), "show")
	T.check("warlock: token not cached yet shows", sees(wil, us, 31013), "show")
	-- the giver (a warlock too) gets the same for his own popup
	T.check("Xn's own popup: leather passes", sees(xn, us, 31002), "pass")
	T.check("Xn's own popup: robe shows", sees(xn, us, 31001), "show")
	-- the automatic pass reached the giver and the others
	T.check("Xn sees Wil's pass with the note", answer(xn, us[31004], "Wil Dark"), "pass / can't use")
	T.check("War sees it too", answer(war, us[31004], "Wil Dark"), "pass / can't use")
	T.check("Wil did not answer what he can use", answer(xn, us[31001], "Wil Dark"), nil)
	-- the others
	T.check("rogue: leather", sees(rog, us, 31002), "show")
	T.check("rogue: cloth robe", sees(rog, us, 31001), "show")
	T.check("rogue: mail", sees(rog, us, 31003), "pass")
	T.check("rogue: dagger", sees(rog, us, 31007), "show")
	T.check("rogue: wand", sees(rog, us, 31008), "pass")
	T.check("shaman: shield", sees(sha, us, 31011), "show")
	T.check("shaman: totem", sees(sha, us, 31015), "show")
	T.check("shaman: two-handed axe", sees(sha, us, 31012), "show")
	T.check("warrior: token for Mage, Paladin, Warrior", sees(war, us, 31009), "show")
	T.check("warrior: token for casters", sees(war, us, 31010), "pass")
	T.check("warrior: wand", sees(war, us, 31008), "pass")
	-- the giver's Loot tab: every row is there, Wil is not in "No answer yet" for an item he passed, and the note shows
	openTab(xn, "loot")
	T.check("the giver's list is not filtered", #A(xn).LootRows(), 16)
	A(xn).UI.LootSelect(us[31004])
	local s = W.screen(xn, xn.env.XNRTFrame)
	T.ok("the note shows in the answers", has(s, "can't use"), s)
	T.ok("Wil is not waited for", not has(s:match("No answer yet:[^\n]*") or "", "Wil Dark"), s:match("No answer yet:[^\n]*"))
	-- Wil's Loot tab lists everything too
	T.check("Wil's list is not filtered", #A(wil).LootRows(), 16)
end)

T.scene("usable: every armor type a class can wear, by level", function()
	local ps = group()
	local xn, wil, sha, war, rog = ps[1], ps[2], ps[3], ps[4], ps[5]
	sha.level, war.level = 35, 30
	local us = {}
	for _, id in ipairs({31001, 31002, 31003, 31004, 31011}) do us[id] = give(xn, id) end
	T.check("shaman 35: cloth", sees(sha, us, 31001), "show")
	T.check("shaman 35: leather", sees(sha, us, 31002), "show")
	T.check("shaman 35: no mail yet", sees(sha, us, 31003), "pass")
	T.check("warrior 30: cloth", sees(war, us, 31001), "show")
	T.check("warrior 30: leather", sees(war, us, 31002), "show")
	T.check("warrior 30: mail", sees(war, us, 31003), "show")
	T.check("warrior 30: no plate yet", sees(war, us, 31004), "pass")
	T.check("warrior 30: shield", sees(war, us, 31011), "show")
	T.check("rogue: no plate", sees(rog, us, 31004), "pass")
	-- level 60
	sha.level, war.level = 60, 60
	local us2 = {}
	for _, id in ipairs({31001, 31002, 31003, 31004, 31011}) do us2[id] = give(xn, id) end
	T.check("shaman 60: leather still", sees(sha, us2, 31002), "show")
	T.check("shaman 60: mail", sees(sha, us2, 31003), "show")
	T.check("shaman 60: no plate", sees(sha, us2, 31004), "pass")
	T.check("warrior 60: cloth", sees(war, us2, 31001), "show")
	T.check("warrior 60: leather", sees(war, us2, 31002), "show")
	T.check("warrior 60: mail", sees(war, us2, 31003), "show")
	T.check("warrior 60: plate", sees(war, us2, 31004), "show")
	T.check("warrior 60: shield", sees(war, us2, 31011), "show")
	T.check("warlock 60: still only cloth", sees(wil, us2, 31002) .. sees(wil, us2, 31003) .. sees(wil, us2, 31004), "passpasspass")
end)

T.scene("usable: the tick box, off shows everything, My answer, no second automatic answer, /reload, Test tab items", function()
	local ps = group()
	local xn, wil, war = ps[1], ps[2], ps[4]
	-- the tick box in Wil's Loot tab (he is no giver: it is his own popup)
	openTab(wil, "loot")
	local box = W.findButton(wil, "Only show loot I can use")
	T.ok("Wil has the tick box", box ~= nil and box:IsEnabled())
	T.ok("ticked", box and box:GetChecked())
	T.ok("the hint says what happens", has(W.screen(wil, wil.env.XNRTFrame), "pass by themselves"))
	tick(wil, "Only show loot I can use")
	T.check("off", A(wil).S().lootUsableOnly, false)
	local plate = give(xn, 31004)
	T.ok("off: the plate helm shows", popped(wil, plate))
	T.check("off: no automatic answer", answer(wil, plate), nil)
	-- Wil answers it by hand (offspec, say); then turns it on again: that answer stays
	A(wil).Answer(plate, "offspec")
	W.advance(2)
	tick(wil, "Only show loot I can use")
	T.check("on again", A(wil).S().lootUsableOnly, true)
	-- the setting is kept over a /reload, and items answered already are not answered again
	local sent = A(xn).lootSession[plate].a["Wil Dark"].t
	local leather = give(xn, 31002)
	T.check("leather: passed by itself", answer(wil, leather), "pass / can't use")
	local passedAt = A(xn).lootSession[leather].a["Wil Dark"].t
	W.advance(5)
	local wil2 = W.reload(wil)
	T.check("the setting stays after a /reload", A(wil2).S().lootUsableOnly, true)
	W.advance(15)
	T.check("after the reload the plate helm keeps the hand answer", answer(xn, plate, "Wil Dark"), "offspec")
	T.check("its time did not change", A(xn).lootSession[plate].a["Wil Dark"].t, sent)
	T.check("the leather keeps the one automatic pass", A(xn).lootSession[leather].a["Wil Dark"].t, passedAt)
	T.ok("no popups came back for them", not popped(wil2, plate) and not popped(wil2, leather))
	-- "My answer" still opens the popup for an item passed by itself
	openTab(wil2, "loot")
	A(wil2).UI.LootSelect(leather)
	W.click(wil2, "My answer")
	T.ok("My answer opens it", popped(wil2, leather))
	W.advance(1)
	local f = A(wil2).UI.lootPopup
	local row
	for _, r in ipairs(f.rows) do if r:IsShown() and r.u == leather then row = r end end
	T.ok("the row says the answer now", row and has(row.from:GetText(), "can't use"), row and row.from:GetText())
	row.bis:Click()
	W.advance(2)
	T.check("Wil's new answer reaches Xn", answer(xn, leather, "Wil Dark"), "bis")
	-- Test tab items follow the same rule: drop 5 is Ironoak Breastplate (plate), drop 6 the Sentinel helm token
	for _ = 1, 4 do A(xn).FakeDrop() end
	local fake = A(xn).FakeDrop()
	T.check("fake drop 5", fake.n or fake.name, "Ironoak Breastplate")
	A(xn).GiveOut(fake)
	W.advance(3)
	local u = fake.u
	T.check("Xn (warlock) passes on it by himself", answer(xn, u), "pass / can't use")
	T.ok("no popup for Xn", not popped(xn, u))
	T.check("Wil too", answer(wil2, u), "pass / can't use")
	T.ok("War gets the popup", popped(war, u))
	local crown = A(xn).FakeDrop()
	T.check("fake drop 6", crown.n or crown.name, "Corrupted Helm of the Sentinel")
	A(xn).GiveOut(crown)
	W.advance(3)
	T.check("the Sentinel token: War passes (Classes: Paladin, Rogue, Priest)", answer(war, crown.u), "pass / can't use")
	T.check("and so does Wil", answer(wil2, crown.u), "pass / can't use")
end)

T.scene("usable: the real Forever token line 'Classes: Paladin, Rogue, Priest'", function()
	local ps = group()
	local xn, wil, sha, war, rog = ps[1], ps[2], ps[3], ps[4], ps[5]
	local u = give(xn, 31016)
	T.check("warlock passes it", answer(wil, u), "pass / can't use")
	T.check("shaman passes it", answer(sha, u), "pass / can't use")
	T.check("warrior passes it", answer(war, u), "pass / can't use")
	T.ok("rogue sees it", popped(rog, u))
	T.check("rogue has not answered", answer(rog, u), nil)
end)

for id in pairs(ITEMS) do W.items[id] = nil end

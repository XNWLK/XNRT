-- Tools tab: ready / buff check, consumables, timers, invites, summons, mouseover marking, version check.
local ADDON, X = ...
local K, UI = X.K, X.UI

local P
local sub = "checks"
local SUBS = {{"checks", "Buffs & consumables"}, {"raid", "Timers, invites, marks"}, {"loot", "Loot rules"}, {"locks", "Lockouts"}, {"versions", "Who has XNRT"}}

local function team() return X.Team() end
local function canEdit() local t = team() return t and X.IsLead(t) end

local function build(panel)
	P = panel
	P.subs = {}
	local x = 0
	for _, s in ipairs(SUBS) do
		local b = K.Flat(P, 168, 20)
		b:SetPoint("TOPLEFT", x, 0)
		b:SetLabel(s[2])
		b:SetScript("OnClick", function() sub = s[1] UI.Refresh(true) end)
		P.subs[s[1]] = b
		x = x + 172
	end
	-- [[ checks ]]
	local c = CreateFrame("Frame", nil, P)
	c:SetPoint("TOPLEFT", 0, -28)
	c:SetSize(UI.W, UI.H - 28)
	P.checks = c
	c.ready = K.Button(c, "Ready check", 110, 22, function() C_PartyInfo.DoReadyCheck() end)
	c.ready:SetPoint("TOPLEFT", 0, 0)
	c.buffs = K.Button(c, "Buff check", 100, 22, function() X.BuffCheck() end)
	c.buffs:SetPoint("LEFT", c.ready, "RIGHT", 4, 0)
	c.post = K.Button(c, "Post missing buffs", 130, 22, function() X.PostLines(X.BuffCheckLines()) end)
	c.post:SetPoint("LEFT", c.buffs, "RIGHT", 4, 0)
	c.onReady = K.Check(c, "Buff check on every ready check (leaders and officers)", function(v) X.S().buffCheckOnReady = v end)
	c.onReady:SetPoint("LEFT", c.post, "RIGHT", 10, 0)
	c.buffList = K.List(c, 430, UI.H - 64, 18, function(row, item) row:SetLabel(item.text) end)
	c.buffList:SetPoint("TOPLEFT", 0, -28)
	c.cons = K.Button(c, "Ask everyone's consumables", 190, 22, function() X.AskConsumables() end)
	c.cons:SetPoint("TOPLEFT", 440, -28)
	c.consEdit = K.Button(c, "Items to count...", 120, 22, function()
		K.Ask("Items to count, one per line (part of the name is enough)", table.concat(X.ConsumableList(), "\n"), true, function(v)
			local list = {}
			for line in v:gmatch("[^\r\n]+") do line = X.Trim(line) if line ~= "" and #list < 20 then list[#list + 1] = line end end
			X.EditDoc(team(), "cons", function(d) d.items = list end)
		end, "Save")
	end)
	c.consEdit:SetPoint("LEFT", c.cons, "RIGHT", 4, 0)
	c.consList = K.List(c, UI.W - 440, UI.H - 92, 18, function(row, item) row:SetLabel(item.text) end)
	c.consList:SetPoint("TOPLEFT", 440, -56)

	-- [[ timers, invites, marks, summons ]]
	local r = CreateFrame("Frame", nil, P)
	r:SetPoint("TOPLEFT", 0, -28)
	r:SetSize(UI.W, UI.H - 28)
	P.raid = r
	local y = 0
	local function heading(text) local l = K.Label(r, text, "GameFontNormal") l:SetPoint("TOPLEFT", 0, y) y = y - 22 return l end
	heading("Pull and break timers")
	local bx = 0
	for _, s in ipairs({{"Pull 10", function() X.Pull(10) end}, {"Pull 15", function() X.Pull(15) end}, {"Break 5 min", function() X.Break(5) end},
		{"Break 10 min", function() X.Break(10) end}, {"Break 15 min", function() X.Break(15) end}, {"Stop break", function() X.Break(0) end}}) do
		local b = K.Button(r, s[1], 96, 22, s[2])
		b:SetPoint("TOPLEFT", bx, y)
		bx = bx + 100
	end
	y = y - 34
	heading("Invites")
	r.invSignups = K.Button(r, "Invite sign-ups (yes)", 160, 22, function() X.InviteNames(X.SignupNames({yes = true})) end)
	r.invSignups:SetPoint("TOPLEFT", 0, y)
	r.invLayout = K.Button(r, "Invite a layout...", 140, 22, function(self)
		local items = {}
		local function invite(l, from, to)
			local names = {}
			for g = from, to do for _, n in ipairs(l.groups[g] or {}) do names[#names + 1] = n end end
			X.InviteNames(names)
		end
		for _, l in ipairs(X.Layouts(team())) do
			items[#items + 1] = {text = l.name .. (l.split and ": everyone" or ""), func = function() invite(l, 1, 8) end}
			-- a split raid: each raid leader invites their half
			if l.split then
				items[#items + 1] = {text = "   " .. l.name .. ": raid 1 (groups 1-2)", func = function() invite(l, 1, 2) end}
				items[#items + 1] = {text = "   " .. l.name .. ": raid 2 (groups 3-4)", func = function() invite(l, 3, 4) end}
			end
		end
		if #items == 0 then items[1] = {text = "no layouts yet (Roster tab)", disabled = true} end
		K.Menu(self, items)
	end)
	r.invLayout:SetPoint("LEFT", r.invSignups, "RIGHT", 4, 0)
	y = y - 28
	r.autoInv = K.Check(r, "Invite players who whisper me", function(v) X.S().invite.enabled = v end)
	r.autoInv:SetPoint("TOPLEFT", 0, y)
	r.keyword = K.Edit(r, 80, function(text) text = X.Trim(text) if text ~= "" then X.S().invite.keyword = text end end)
	r.keyword:SetPoint("TOPLEFT", 230, y)
	r.who = K.Button(r, "", 170, 20, function(self)
		local opts = {{"guild", "guild members"}, {"signups", "players on the sign-ups"}, {"anyone", "anyone"}}
		local items = {}
		for _, o in ipairs(opts) do items[#items + 1] = {text = o[2], checked = X.S().invite.who == o[1], func = function() X.S().invite.who = o[1] UI.Refresh(true) end} end
		K.Menu(self, items)
	end)
	r.who:SetPoint("LEFT", r.keyword, "RIGHT", 8, 0)
	r.invNote = K.Label(r, "|cff999999Works outside instances (inside, the game hides whispers from addons). Needs raid leader or assistant in a group.|r")
	r.invNote:SetPoint("TOPLEFT", 0, y - 22)
	y = y - 56
	heading("Summons")
	r.needSummon = K.Button(r, "I need a summon", 130, 22, function() X.AskSummon(true) end)
	r.needSummon:SetPoint("TOPLEFT", 0, y)
	r.noSummon = K.Button(r, "I'm here", 90, 22, function() X.AskSummon(false) end)
	r.noSummon:SetPoint("LEFT", r.needSummon, "RIGHT", 4, 0)
	r.openSummon = K.Button(r, "Show the summon list", 150, 22, function() X.UI.ToggleSummons() end)
	r.openSummon:SetPoint("LEFT", r.noSummon, "RIGHT", 4, 0)
	r.summonText = K.Label(r, "")
	r.summonText:SetPoint("TOPLEFT", 0, y - 28)
	r.summonText:SetWidth(UI.W)
	y = y - 62
	heading("Mouseover marking")
	r.markText = K.Label(r, "")
	r.markText:SetPoint("TOPLEFT", 0, y)
	r.markText:SetWidth(UI.W)
	r.markMod = K.Button(r, "", 220, 20, function(self)
		local items = {}
		for _, m in ipairs({{"NONE", "key binding only"}, {"ALT", "hold Alt"}, {"CTRL", "hold Ctrl"}, {"SHIFT", "hold Shift"}}) do
			items[#items + 1] = {text = m[2], checked = X.S().markModifier == m[1], func = function() X.S().markModifier = m[1] UI.Refresh(true) end}
		end
		K.Menu(self, items)
	end)
	r.markMod:SetPoint("TOPLEFT", 0, y - 34)
	r.markOrder = K.Button(r, "Mark order...", 110, 20, function(self) UI.OpenMarkOrder(self) end)
	r.markOrder:SetPoint("LEFT", r.markMod, "RIGHT", 4, 0)

	-- [[ loot rules ]]
	local lr = CreateFrame("Frame", nil, P)
	lr:SetPoint("TOPLEFT", 0, -28)
	lr:SetSize(UI.W, UI.H - 28)
	P.loot = lr
	lr.enabled = K.Check(lr, "Use these rules when I open a corpse", function(v) X.S().lootRules.enabled = v UI.Refresh(true) end)
	lr.enabled:SetPoint("TOPLEFT", 0, 0)
	lr.raidOnly = K.Check(lr, "Only inside raids", function(v) X.S().lootRules.raidOnly = v end)
	lr.raidOnly:SetPoint("TOPLEFT", 300, 0)
	lr.help = K.Label(lr, "Master loot: items of the loot threshold and better go to anyone in the raid; cheaper items can only be picked up by you. " ..
		"Without master loot, \"Give to me\" picks the item up. Coins are left alone.", "GameFontDisableSmall")
	lr.help:SetPoint("TOPLEFT", 0, -28)
	lr.help:SetWidth(UI.W - 20)
	lr.rows = {}
	for q = 0, 5 do
		local row = CreateFrame("Frame", nil, lr)
		row:SetSize(UI.W, 26)
		row:SetPoint("TOPLEFT", 0, -60 - q * 30)
		row.label = K.Label(row, "|cff" .. X.QUALITY_HEX[q] .. X.QUALITY_NAMES[q] .. "|r", "GameFontNormal")
		row.label:SetPoint("LEFT", 4, 0)
		row.label:SetWidth(100)
		row.act = K.Button(row, "", 260, 22, function(self)
			K.Menu(self, {
				{text = X.LOOT_ACTIONS.leave, checked = (X.S().lootRules[q] or {}).act == "leave", func = function() X.SetLootRule(q, "leave") UI.Refresh(true) end},
				{text = X.LOOT_ACTIONS.me, checked = (X.S().lootRules[q] or {}).act == "me", func = function() X.SetLootRule(q, "me") UI.Refresh(true) end},
				{text = X.LOOT_ACTIONS.player .. "...", checked = (X.S().lootRules[q] or {}).act == "player", func = function()
					K.Menu(self, UI.PlayerMenuItems(function(name) X.SetLootRule(q, "player", name) UI.Refresh(true) end))
				end},
			})
		end)
		row.act:SetPoint("LEFT", 110, 0)
		row.who = K.Label(row, "")
		row.who:SetPoint("LEFT", row.act, "RIGHT", 10, 0)
		lr.rows[q] = row
	end
	lr.allMe = K.Button(lr, "Everything to me", 140, 22, function() for q = 0, 5 do X.SetLootRule(q, "me") end UI.Refresh(true) end)
	lr.allMe:SetPoint("TOPLEFT", 0, -60 - 6 * 30 - 6)
	lr.allLeave = K.Button(lr, "Leave everything", 140, 22, function() for q = 0, 5 do X.SetLootRule(q, "leave") end UI.Refresh(true) end)
	lr.allLeave:SetPoint("LEFT", lr.allMe, "RIGHT", 6, 0)
	lr.threshold = K.Label(lr, "", "GameFontHighlightSmall")
	lr.threshold:SetPoint("TOPLEFT", 0, -60 - 7 * 30 - 8)
	lr.threshold:SetWidth(UI.W - 20)
	-- the group's loot settings (group leader): method, master looter, threshold down to grey
	local gy = -60 - 7 * 30 - 34
	lr.groupTitle = K.Label(lr, "Loot settings of the group", "GameFontNormal")
	lr.groupTitle:SetPoint("TOPLEFT", 0, gy)
	lr.groupNote = K.Label(lr, "", "GameFontDisableSmall")
	lr.groupNote:SetPoint("LEFT", lr.groupTitle, "RIGHT", 10, 0)
	local function later() X.After(0.6, function() UI.Refresh(true) end) end
	lr.methodLabel = K.Label(lr, "Loot method", "GameFontHighlightSmall")
	lr.methodLabel:SetPoint("TOPLEFT", 0, gy - 28)
	lr.method = K.Button(lr, "", 170, 22, function(self)
		local items = {}
		local now = X.CurrentLootMethod()
		for _, m in ipairs(X.LootMethods()) do
			items[#items + 1] = {text = X.LOOT_METHOD_NAMES[m], checked = now == m, func = function() X.SetLootMethod(m, m == 2 and (X.MasterLooterName() or X.Me()) or nil) later() end}
		end
		K.Menu(self, items)
	end)
	lr.method:SetPoint("TOPLEFT", 90, gy - 24)
	lr.masterLabel = K.Label(lr, "Master looter", "GameFontHighlightSmall")
	lr.masterLabel:SetPoint("LEFT", lr.method, "RIGHT", 16, 0)
	lr.master = K.Button(lr, "", 190, 22, function(self)
		K.Menu(self, UI.PlayerMenuItems(function(name) X.SetLootMethod(2, name) later() end))
	end)
	lr.master:SetPoint("LEFT", lr.masterLabel, "RIGHT", 8, 0)
	lr.thresholdLabel = K.Label(lr, "Threshold", "GameFontHighlightSmall")
	lr.thresholdLabel:SetPoint("TOPLEFT", 0, gy - 56)
	lr.thresholdButtons = {}
	for q = 0, 4 do
		local b = K.Button(lr, "", 96, 22, function() X.SetThreshold(q) later() end)
		b:SetPoint("TOPLEFT", 90 + q * 100, gy - 52)
		lr.thresholdButtons[q] = b
	end
	K.Tooltip(lr.thresholdButtons[0], "Grey and white", "The game's own menu stops at green; XNRT can set grey or white too (the same as typing the command).")

	-- [[ lockouts ]] who is saved to which raid (every XNRT user shares the lockouts of all characters of their account)
	local lk = CreateFrame("Frame", nil, P)
	lk:SetPoint("TOPLEFT", 0, -28)
	lk:SetSize(UI.W, UI.H - 28)
	P.locks = lk
	lk.help = K.Label(lk, "Each player with XNRT shares the raid lockouts of every character of their account it has seen, alts included. " ..
		"Players without XNRT show a question mark.", "GameFontDisableSmall")
	lk.help:SetPoint("TOPLEFT", 0, 0)
	lk.help:SetWidth(UI.W - 140)
	lk.ask = K.Button(lk, "Refresh mine", 110, 20, function() X.Try(RequestRaidInfo) end)
	lk.ask:SetPoint("TOPRIGHT", 0, 2)
	lk.raids = {}
	lk.list = K.List(lk, UI.W, UI.H - 80, 18, function(row, item) row:SetCols(item.c1, item.c2, item.c3, item.c4, item.c5) end,
		{{"Player", 240}, {"", 160}, {"", 160}, {"", 160}, {"", 150}})
	lk.list:SetPoint("TOPLEFT", 0, -44)

	-- [[ versions ]]
	local v = CreateFrame("Frame", nil, P)
	v:SetPoint("TOPLEFT", 0, -28)
	v:SetSize(UI.W, UI.H - 28)
	P.versions = v
	v.ask = K.Button(v, "Ask again", 100, 22, function() X.AskVersions() end)
	v.ask:SetPoint("TOPLEFT", 0, 0)
	v.text = K.Label(v, "")
	v.text:SetPoint("LEFT", v.ask, "RIGHT", 10, 0)
	v.list = K.List(v, 500, UI.H - 64, 18, function(row, item) row:SetLabel(item.text) end)
	v.list:SetPoint("TOPLEFT", 0, -28)
end

-- [[ mark order ]] the eight marks: ticked ones are used, in this order; Up / Down move them
local markBox
function UI.OpenMarkOrder(anchor)
	if not markBox then
		markBox = K.Panel(P, 230, 8 * 24 + 62, K.colors.bg)
		markBox:SetFrameStrata("DIALOG")
		markBox:EnableMouse(true)
		markBox.title = K.Label(markBox, "Mark order (ticked marks are used)", "GameFontNormal")
		markBox.title:SetPoint("TOPLEFT", 8, -6)
		markBox.rows = {}
		for i = 1, 8 do
			local row = CreateFrame("Frame", nil, markBox)
			row:SetSize(214, 22)
			row:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 24)
			row.use = K.Check(row, "")
			row.use:SetPoint("LEFT")
			row.label = K.Label(row, "")
			row.label:SetPoint("LEFT", row.use, "RIGHT", 4, 0)
			row.up = K.Button(row, "Up", 40, 18)
			row.up:SetPoint("RIGHT", -48, 0)
			row.down = K.Button(row, "Down", 46, 18)
			row.down:SetPoint("RIGHT")
			markBox.rows[i] = row
		end
		local done = K.Button(markBox, "Done", 70, 22, function() markBox:Hide() end)
		done:SetPoint("BOTTOMRIGHT", -8, 8)
	end
	local function draw()
		-- used marks in their order, then the unused ones
		local used = X.S().markOrder
		local all = {}
		for _, m in ipairs(used) do all[#all + 1] = m end
		for m = 8, 1, -1 do if not X.Contains(all, m) then all[#all + 1] = m end end
		local function save(list)
			local order = {}
			for _, m in ipairs(list) do if X.Contains(used, m) or m == list.add then order[#order + 1] = m end end
			if list.remove then local at = X.Contains(order, list.remove) if at then table.remove(order, at) end end
			if #order == 0 then return end -- at least one mark
			X.S().markOrder = order
			draw()
			UI.Refresh(true)
		end
		for i, row in ipairs(markBox.rows) do
			local m = all[i]
			local on = X.Contains(used, m) ~= nil
			row.use:SetChecked(on)
			row.label:SetText(X.MarkIcon(m, 16) .. " " .. (on and "|cffffffff" or "|cff777777") .. X.MARK_NAMES[m] .. "|r")
			row.use:SetScript("OnClick", function()
				local list = X.Copy(all)
				if on then list.remove = m else list.add = m end
				save(list)
			end)
			row.up:SetEnabled(on and i > 1)
			row.down:SetEnabled(on and i < #used)
			row.up:SetScript("OnClick", function() local list = X.Copy(all) list[i], list[i - 1] = list[i - 1], list[i] save(list) end)
			row.down:SetScript("OnClick", function() local list = X.Copy(all) list[i], list[i + 1] = list[i + 1], list[i] save(list) end)
		end
	end
	draw()
	markBox:ClearAllPoints()
	markBox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
	markBox:Show()
end

local function refresh()
	for key, b in pairs(P.subs) do b:SetSelected(key == sub) end
	P.checks:SetShown(sub == "checks")
	P.raid:SetShown(sub == "raid")
	P.versions:SetShown(sub == "versions")
	P.loot:SetShown(sub == "loot")
	P.locks:SetShown(sub == "locks")
	local edit = canEdit()
	if sub == "checks" then
		local c = P.checks
		c.onReady:SetChecked(X.S().buffCheckOnReady)
		c.consEdit:SetShown(edit)
		local items = {}
		local res = X.lastBuffCheck
		if res then
			local ok = 0
			for _, e in ipairs(res.list) do
				if e.offline then items[#items + 1] = {text = X.IconName(e.name, e.class) .. "  |cff777777offline|r"}
				elseif e.unknown then items[#items + 1] = {text = X.IconName(e.name, e.class) .. "  |cff999999can't see their buffs right now|r"}
				elseif #e.missing > 0 then items[#items + 1] = {text = X.IconName(e.name, e.class) .. "  |cffff7777" .. table.concat(e.missing, ", ") .. "|r"}
				else ok = ok + 1 end
			end
			table.insert(items, 1, {text = "|cff33ff33" .. ok .. " have everything|r  |cff999999(" .. date("%H:%M", X.Now() - math.floor(GetTime() - res.t)) .. ")|r"})
		end
		c.buffList:SetItems(items, "Press Buff check (outside combat): flask, food and the class buffs your raid can give.")
		-- one line per item: who has how many, then who has none
		local list = X.ConsumableList()
		local rows = {}
		local names = X.Keys(X.consumables)
		for _, item in ipairs(list) do
			local have, none = {}, {}
			for _, n in ipairs(names) do
				local v = X.consumables[n].counts[item] or 0
				if v > 0 then have[#have + 1] = X.ColorName(n, X.ClassOf(n)) .. " |cffffffff" .. v .. "|r" else none[#none + 1] = X.Short(n) end
			end
			rows[#rows + 1] = {text = "|T" .. X.ConsumableIcon(item) .. ":16:16|t |cffffd100" .. item .. "|r"}
			rows[#rows + 1] = {text = "   " .. (#have > 0 and table.concat(have, ", ") or "|cff777777nobody|r") .. (#none > 0 and ("   |cffff7777none: " .. table.concat(none, ", ") .. "|r") or "")}
		end
		c.consList:SetItems(#names > 0 and rows or {}, "Everyone with XNRT counts these in their bags and answers.")
	elseif sub == "raid" then
		local r = P.raid
		r.autoInv:SetChecked(X.S().invite.enabled)
		if not r.keyword:HasFocus() then r.keyword:SetText(X.S().invite.keyword or "inv") end
		local whoText = {guild = "guild members", signups = "players on the sign-ups", anyone = "anyone"}
		r.who:SetText("from: " .. (whoText[X.S().invite.who] or "guild members"))
		local list = X.SummonList()
		local parts = {}
		for _, e in ipairs(list) do parts[#parts + 1] = X.IconName(e.name, e.class) .. (e.asked and " |cff33ff33asked|r" or " |cff999999elsewhere|r") end
		r.summonText:SetText(#parts > 0 and table.concat(parts, ",  ") or "|cff999999Nobody needs a summon.|r")
		r.openSummon:SetText(UI.SummonsShown() and "Hide the summon list" or "Show the summon list")
		local key = GetBindingKey and GetBindingKey("XNRT_MARK")
		local order = {}
		for _, m in ipairs(X.S().markOrder) do order[#order + 1] = X.MarkIcon(m) end
		r.markText:SetText("Hold " .. (key and ("|cffffd100" .. key .. "|r") or "the key you bind to 'Hold: mark enemies under the mouse' (Key Bindings > AddOns > XNRT)") ..
			" and move the mouse over enemies: they get " .. table.concat(order, " ") .. " in that order. It starts over after combat.")
		local modText = {NONE = "key binding only", ALT = "or hold Alt", CTRL = "or hold Ctrl", SHIFT = "or hold Shift"}
		r.markMod:SetText(modText[X.S().markModifier] or "key binding only")
	elseif sub == "locks" then
		local lk = P.locks
		local t = team()
		local locks = X.Lockouts()
		-- the raids: the journal's first ones plus any raid somebody is saved to (four at most)
		local raids = {}
		for _, list in pairs(locks) do for _, l in ipairs(list) do if not X.Contains(raids, l.raid) then raids[#raids + 1] = l.raid end end end
		for _, r in ipairs(X.RaidList(t)) do if #raids < 4 and not X.Contains(raids, r.name) then raids[#raids + 1] = r.name end end
		table.sort(raids)
		for c = 1, 4 do lk.list.headers[c + 1]:SetText(raids[c] and ("|cff999999" .. raids[c] .. "|r") or "") end
		-- players: raid members, team members, anyone with lockouts; alts under their main
		local names, seen = {}, {}
		local function add(n) if n and not seen[n] then seen[n] = true names[#names + 1] = n end end
		for _, m in ipairs(X.Raid()) do add(m.name) end
		for n in pairs(t and X.Members(t) or {}) do add(n) end
		for n in pairs(locks) do add(n) end
		-- by main, the main first, then its alts
		table.sort(names, function(a, b)
			local ma, mb = X.MainOf(a, t), X.MainOf(b, t)
			if ma ~= mb then return ma < mb end
			local altA, altB = a ~= ma and 1 or 0, b ~= mb and 1 or 0
			if altA ~= altB then return altA < altB end
			return a < b
		end)
		local items = {}
		local now = X.Now()
		for _, n in ipairs(names) do
			local known = locks[n] ~= nil or (XNRTDB.lockouts and XNRTDB.lockouts[n]) or X.PeerVersion(n) ~= nil
			local cells = {}
			for c = 1, 4 do
				local raid = raids[c]
				if not raid then cells[c] = ""
				else
					local l = X.LockFor(n, raid)
					if l then
						local days = math.floor((l.ends - now) / 86400)
						local hours = math.floor(((l.ends - now) % 86400) / 3600)
						cells[c] = "|cffff7777saved " .. l.done .. "/" .. l.total .. "|r |cff777777" .. (days > 0 and (days .. "d ") or "") .. hours .. "h|r"
					elseif known then cells[c] = "|cff33ff33free|r"
					else cells[c] = "|cff777777?|r" end
				end
			end
			local isAlt = X.MainOf(n, t) ~= n
			items[#items + 1] = {c1 = (isAlt and "    " or "") .. X.IconName(n, X.ClassOf(n, t)) .. (isAlt and " |cff777777alt|r" or ""),
				c2 = cells[1], c3 = cells[2], c4 = cells[3], c5 = cells[4]}
		end
		lk.list:SetItems(items, "No lockouts known yet.")
	elseif sub == "loot" then
		local lr = P.loot
		local rules = X.S().lootRules
		lr.enabled:SetChecked(rules.enabled)
		lr.raidOnly:SetChecked(rules.raidOnly)
		for q = 0, 5 do
			local r = rules[q] or {act = "leave"}
			local row = lr.rows[q]
			row.act:SetText(r.act == "player" and "Give to a player" or (X.LOOT_ACTIONS[r.act] or X.LOOT_ACTIONS.leave))
			row.who:SetText(r.act == "player" and (r.who and X.ColorName(r.who, X.ClassOf(r.who)) or "|cffff7777pick a player|r") or "")
		end
		local threshold = X.Try(GetLootThreshold)
		local method = X.Try(C_PartyInfo.GetLootMethod)
		local lowest = X.LowestGivenQuality()
		lr.threshold:SetText("Loot method now: |cffffffff" .. (method == 2 and "master loot" .. (X.MasterLooterIsMe() and " (you)" or " (someone else)") or "not master loot") ..
			"|r.   Loot threshold: |cff" .. X.QUALITY_HEX[threshold or 2] .. (X.QUALITY_NAMES[threshold or 2] or "?") .. "|r." ..
			((lowest and threshold and lowest < threshold) and ("  |cffff7777Your rules give " .. X.QUALITY_NAMES[lowest] .. " items to players, but the threshold is " ..
				X.QUALITY_NAMES[threshold] .. ".|r") or ""))
		local leader = IsInGroup() and UnitIsGroupLeader("player")
		lr.groupNote:SetText(not IsInGroup() and "(you are not in a group)" or (leader and "" or "(only the group leader can change these)"))
		lr.method:SetText(method and X.LOOT_METHOD_NAMES[method] or "?")
		lr.method:SetEnabled(leader)
		local ml = method == 2
		lr.masterLabel:SetShown(ml)
		lr.master:SetShown(ml)
		local who = X.MasterLooterName()
		lr.master:SetText(who and X.Short(who) or "pick a player")
		lr.master:SetEnabled(leader)
		for q, b in pairs(lr.thresholdButtons) do
			b:SetText((threshold == q and "> " or "") .. "|cff" .. X.QUALITY_HEX[q] .. X.QUALITY_NAMES[q] .. "|r" .. (threshold == q and " <" or ""))
			b:SetEnabled(leader)
		end
		lr.thresholdLabel:SetShown(ml)
		for _, b in pairs(lr.thresholdButtons) do b:SetShown(ml) end
	else
		local v = P.versions
		local items = {}
		local have, total = 0, 0
		for _, m in ipairs(X.Raid()) do
			total = total + 1
			local ver = X.PeerVersion(m.name)
			if ver then have = have + 1 end
			items[#items + 1] = {text = X.IconName(m.name, m.class) .. "  " .. (ver and ("|cff33ff33" .. ver .. "|r" .. (ver ~= X.VERSION and "  |cffffd100different version|r" or "")) or "|cffff7777no XNRT seen|r")}
		end
		v.text:SetText(total > 0 and (have .. " of " .. total .. " have XNRT  |cff999999(yours: " .. X.VERSION .. ")|r") or "You are not in a group.")
		v.list:SetItems(items)
	end
end

UI.AddTab("tools", "Tools", build, refresh)

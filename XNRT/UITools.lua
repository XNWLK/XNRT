-- Tools tab: ready / buff check, consumables, timers, invites, summons, mouseover marking, version check.
local ADDON, X = ...
local K, UI = X.K, X.UI

local P
local sub = "checks"
local SUBS = {{"checks", "Buffs & consumables"}, {"raid", "Timers, invites, marks"}, {"versions", "Who has XNRT"}}

local function team() return X.Team() end
local function canEdit() local t = team() return t and X.IsLead(t) end

local function build(panel)
	P = panel
	P.subs = {}
	local x = 0
	for _, s in ipairs(SUBS) do
		local b = K.Flat(P, 170, 20)
		b:SetPoint("TOPLEFT", x, 0)
		b:SetLabel(s[2])
		b:SetScript("OnClick", function() sub = s[1] UI.Refresh(true) end)
		P.subs[s[1]] = b
		x = x + 174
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
		for _, l in ipairs(X.Layouts(team())) do
			items[#items + 1] = {text = l.name, func = function()
				local names = {}
				for g = 1, 8 do for _, n in ipairs(l.groups[g] or {}) do names[#names + 1] = n end end
				X.InviteNames(names)
			end}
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
				if e.offline then items[#items + 1] = {text = X.ColorName(e.name, e.class) .. "  |cff777777offline|r"}
				elseif e.unknown then items[#items + 1] = {text = X.ColorName(e.name, e.class) .. "  |cff999999can't see their buffs right now|r"}
				elseif #e.missing > 0 then items[#items + 1] = {text = X.ColorName(e.name, e.class) .. "  |cffff7777" .. table.concat(e.missing, ", ") .. "|r"}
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
		for _, e in ipairs(list) do parts[#parts + 1] = X.ColorName(e.name, e.class) .. (e.asked and " |cff33ff33asked|r" or " |cff999999elsewhere|r") end
		r.summonText:SetText(#parts > 0 and table.concat(parts, ",  ") or "|cff999999Nobody needs a summon.|r")
		r.openSummon:SetText(UI.SummonsShown() and "Hide the summon list" or "Show the summon list")
		local key = GetBindingKey and GetBindingKey("XNRT_MARK")
		local order = {}
		for _, m in ipairs(X.S().markOrder) do order[#order + 1] = X.MarkIcon(m) end
		r.markText:SetText("Hold " .. (key and ("|cffffd100" .. key .. "|r") or "the key you bind to 'Hold: mark enemies under the mouse' (Key Bindings > AddOns > XNRT)") ..
			" and move the mouse over enemies: they get " .. table.concat(order, " ") .. " in that order. It starts over after combat.")
		local modText = {NONE = "key binding only", ALT = "or hold Alt", CTRL = "or hold Ctrl", SHIFT = "or hold Shift"}
		r.markMod:SetText(modText[X.S().markModifier] or "key binding only")
	else
		local v = P.versions
		local items = {}
		local have, total = 0, 0
		for _, m in ipairs(X.Raid()) do
			total = total + 1
			local ver = X.PeerVersion(m.name)
			if ver then have = have + 1 end
			items[#items + 1] = {text = X.ColorName(m.name, m.class) .. "  " .. (ver and ("|cff33ff33" .. ver .. "|r" .. (ver ~= X.VERSION and "  |cffffd100different version|r" or "")) or "|cffff7777no XNRT seen|r")}
		end
		v.text:SetText(total > 0 and (have .. " of " .. total .. " have XNRT  |cff999999(yours: " .. X.VERSION .. ")|r") or "You are not in a group.")
		v.list:SetItems(items)
	end
end

UI.AddTab("tools", "Tools", build, refresh)

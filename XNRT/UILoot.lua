-- The Loot tab and the loot popup.
-- Loot tab: the loot of the running log (else the newest log) and every item given out in this session; pick one to
-- see who answered what. Raid leader (assists too when the raid leader ticks "Assists can give out and
-- assign", Loot.lua X.CanGiveLoot): "Give out" (popup to everyone with XNRT), "Give out all" (every item not given
-- out or assigned yet, at once), "Assign" (pick a player), "Trade" (try the trade with the winner again). Everyone: "My
-- answer" opens the popup again to change the answer; "Remove" takes the item off my own list (Loot.lua X.RemoveLoot;
-- an open item I gave out closes the raid's popups); "Hide assigned" hides the rows with a winner (saved); "Only show
-- loot I can use" (saved, on by default): items my character cannot use open no popup and pass by themselves (Loot.lua).
-- The popup is its own window: one row per item given out, BiS / Upgrade / Offspec / Other (needs a text); closing a
-- row (X) or "Pass all" (asks "Are you sure?" first) counts as pass. It hangs by its top edge (top middle; drag moves
-- it, right-click on the title puts it back) and its buttons take no clicks for half a second after it shows or its
-- rows change.
local ADDON, X = ...
local K, UI = X.K, X.UI
local WAIT_NAMES = 8 -- names in "No answer yet"; the rest is in its tooltip
local S = {} -- the tab's state: panel parts, selection (selE = log entry, selU = item id)

-- [[ shared bits ]]
local function itemString(link)
	if type(link) ~= "string" then return type(link) == "number" and "item:" .. link or nil end
	return link:match("|H(item:[^|]+)|h") or (link:find("^item:") and link) or nil
end
-- the game's tooltip of an item on mouse-over; getLink(frame) gives its link, or its id when there is no link yet
local function itemTip(frame, getLink)
	frame:SetScript("OnEnter", function(self)
		local link = itemString(getLink(self))
		if not link then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetHyperlink then X.Try(GameTooltip.SetHyperlink, GameTooltip, link) end
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function iconOf(id)
	local icon = id and C_Item.GetItemIconByID and X.Plain(X.Try(C_Item.GetItemIconByID, id))
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function nameOf(v)
	return X.ItemText({name = v.name or (v.id and ("item " .. v.id)) or "?", q = v.q}) .. (v.test and " |cff999999(test)|r" or "")
end
local function who(name)
	if not name then return "" end
	return X.ColorName(name, X.ClassOf(name))
end
-- a tooltip made when the mouse comes (fn returns title, text); shows on a greyed-out button too, to say why
local function liveTip(frame, fn)
	frame:SetMotionScriptsWhileDisabled(true)
	frame:SetScript("OnEnter", function(self)
		local title, text = fn(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(title)
		if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
-- " Only the raid leader." - red when I may not
local function giversLine()
	local text = " Only " .. X.LootGiversText() .. "."
	return X.CanGiveLoot() and text or ("|cffff7777" .. text .. "|r")
end
-- answers of an item, best first: {{name, c, x}}
local function sortedAnswers(answers)
	local out = {}
	for name, a in pairs(answers or {}) do out[#out + 1] = {name = name, c = a.c, x = a.x} end
	table.sort(out, function(a, b)
		local ra, rb = X.CHOICE_RANK[a.c] or 9, X.CHOICE_RANK[b.c] or 9
		if ra ~= rb then return ra < rb end
		return a.name < b.name
	end)
	return out
end
-- everyone online with XNRT: {name}, in the raid's order
local function withXNRT()
	local out = {}
	for _, m in ipairs(X.Raid()) do
		if m.name == X.Me() or (m.online and X.peers and X.peers[m.name]) then out[#out + 1] = m.name end
	end
	return out
end
-- how many answered, and who of `have` (see above) did not yet
local function answersOf(v, have)
	local n, wait = 0, {}
	for _ in pairs(v.answers or {}) do n = n + 1 end
	for _, name in ipairs(have) do if not (v.answers or {})[name] then wait[#wait + 1] = name end end
	return n, wait
end
local function statusOf(v, have)
	if v.nobody then return "|cff999999-> nobody|r" end
	if v.winner then
		return "|cff33ff33->|r " .. who(v.winner) .. (v.traded and " |cff999999traded|r" or v.toTrade and " |cffffd100to trade|r" or "")
	end
	if v.out then
		if v.over then return "|cff999999raid over|r" end
		local n, wait = answersOf(v, have)
		return "|cffffd100given out|r " .. n .. " / " .. (n + #wait)
	end
	return ""
end

-- [[ the Loot tab ]]
local function selected()
	for _, r in ipairs(S.rows or {}) do
		if (S.selE and r.e == S.selE) or (S.selU and r.u == S.selU) then return r end
	end
	return nil
end
local function pick(r)
	S.selE, S.selU = r and r.e, r and (r.u or (r.it and r.it.u))
	UI.Refresh(true)
end

-- the players to pick from for Assign: those who answered first (with their answer), then the rest of the group
local function assignMenu(anchor, r, v)
	local items = {}
	local answered = sortedAnswers(v.answers)
	local done = {}
	if #answered > 0 then items[#items + 1] = {text = "Answered", isTitle = true} end
	for _, a in ipairs(answered) do
		done[a.name] = true
		items[#items + 1] = {text = who(a.name) .. "  " .. X.ChoiceText(a.c) .. (a.x and ("  " .. a.x) or ""),
			func = function() X.AssignLoot(r.e or r.it, a.name, r.log) end}
	end
	local rest = {}
	for _, n in ipairs(X.GroupNames()) do if not done[n] then rest[#rest + 1] = n end end
	if #rest == 0 and not done[X.Me()] then rest[1] = X.Me() end
	table.sort(rest)
	if #rest > 0 then items[#items + 1] = {text = "In the group", isTitle = true} end
	for _, n in ipairs(rest) do
		items[#items + 1] = {text = who(n), func = function() X.AssignLoot(r.e or r.it, n, r.log) end}
	end
	items[#items + 1] = {text = "|cff999999Nobody (disenchant / bank)|r", func = function() X.AssignNobody(r.e or r.it) end}
	K.Menu(anchor, items)
end

-- "Remove": asks first, then the selection moves to the next row (else the one before, else none)
local function sameRow(a, b)
	return (a.e ~= nil and a.e == b.e) or (a.u ~= nil and a.u == b.u)
end
local function askRemove(r)
	local v = X.LootView(r)
	local kind = X.LootRemoveKind(r)
	local text = "Remove " .. nameOf(v) .. " from the loot list?\n"
	if kind == "open" then text = text .. "It is still open for the raid - their popups close too."
	elseif kind == "openOther" then text = text .. "Only your list changes - it stays open for the raid."
	elseif kind == "assigned" then text = text .. "It is assigned already: only your list changes, nobody else's."
	else text = text .. "Only your own list changes." end
	local f = UI.Confirm(text, "Remove", function()
		local rows, at = S.rows or {}, nil
		for i, x in ipairs(rows) do if sameRow(x, r) then at = i break end end
		local nextRow = at and (rows[at + 1] or rows[at - 1]) or nil
		X.RemoveLoot(r)
		pick(nextRow)
	end)
	-- room for the longer text (item names wrap)
	if f and f.text and f.text.GetStringHeight then f:SetHeight(math.max(110, math.ceil(f.text:GetStringHeight()) + 64)) end
end

local function build(p)
	S.panel = p
	S.title = K.Label(p, "", "GameFontNormal")
	S.title:SetPoint("TOPLEFT", 4, -4)
	S.title:SetWidth(410)
	local add = K.Button(p, "Add item", 100, 22, function()
		K.Ask2("Add an item by hand", {"Item", "", "Shift-click an item into the first box, or type its name or item id."},
			{"Looted by", X.Me()}, function(text, looter)
				if not X.AddLootByHand(text, looter) then X.Print("no item added: type or shift-click an item") end
			end, "Add")
	end)
	add:SetPoint("TOPLEFT", 420, -2)
	K.Tooltip(add, "Add item", "An item that was not picked up by the log: shift-click it into the box or type it.")

	S.list = K.List(p, 520, 424, 20, function(row, r)
		local v = X.LootView(r)
		row:SetCols(X.ItemIcon(v.id, 16) .. " " .. nameOf(v), v.boss or "", who(v.who), statusOf(v, S.have or {}))
		row:SetSelected((S.selE and r.e == S.selE) or (S.selU ~= nil and r.u == S.selU))
		row:SetScript("OnClick", function() pick(r) end)
		itemTip(row, function() return v.link or v.id end)
	end, {{"Item", 200}, {"Boss", 100}, {"Looted by", 96}, {"Status", 120}})
	-- below the three rows above it (title, tick boxes + "Give out all", "Only show loot I can use"); its column names
	-- sit just above it
	S.list:SetPoint("TOPLEFT", 0, -92)

	-- above the picked item (the strip between the top and the item panel, x 530 to 880)
	S.say = K.Check(p, "Say assigned loot in raid chat", function(v) X.S().announceAssign = v end)
	S.say:SetPoint("TOPLEFT", 530, -2)
	liveTip(S.say, function()
		local text = "When you press Assign, one line goes to raid chat (party chat in a party): \"[Item] has been assigned to Name for BiS\" - the button they pressed, or their Other text. Only you send it. If the game blocks addon chat (boss fights), the line is sent when it allows again."
		if IsInGroup() and not X.CanGiveLoot() then text = text .. "\n|cffff7777Only for " .. X.LootGiversText() .. ": you cannot assign loot here.|r" end
		return "Say assigned loot in raid chat", text
	end)

	-- the picked item
	local d = K.Panel(p, 350, 490)
	d:SetPoint("TOPLEFT", 530, -26)
	S.detail = d
	S.icon = CreateFrame("Button", nil, d)
	S.icon:SetSize(36, 36)
	S.icon:SetPoint("TOPLEFT", 8, -8)
	S.iconTex = S.icon:CreateTexture(nil, "ARTWORK")
	S.iconTex:SetAllPoints()
	itemTip(S.icon, function()
		local r = selected()
		local v = r and X.LootView(r)
		return v and (v.link or v.id)
	end)
	S.name = K.Label(d, "", "GameFontNormal")
	S.name:SetPoint("TOPLEFT", 52, -10)
	S.name:SetWidth(290)
	S.sub = K.Label(d, "", "GameFontDisableSmall")
	S.sub:SetPoint("TOPLEFT", 52, -28)
	S.sub:SetWidth(290)

	-- five buttons in one row: 68 + 58 + 52 + 78 + 60 + 4 gaps of 4 = 332, from x 8 to 340 (the panel is 350 wide)
	S.give = K.Button(d, "Give out", 68, 22, function()
		local r = selected()
		if r then X.GiveOut(r.e or r.it, r.log) end
	end)
	-- below the two lines the "looted by ... given out by ..." line can take
	S.give:SetPoint("TOPLEFT", 8, -58)
	liveTip(S.give, function() return "Give out", "Sends a popup with this item to everyone in the group who has XNRT." .. giversLine() end)
	S.assign = K.Button(d, "Assign", 58, 22, function(self)
		local r = selected()
		if r then assignMenu(self, r, X.LootView(r)) end
	end)
	S.assign:SetPoint("LEFT", S.give, "RIGHT", 4, 0)
	liveTip(S.assign, function() return "Assign", "Gives the item to a player: the popups close and the winner goes into the raid log. Then a trade opens if the item is in your bags and the player is close." .. giversLine() end)
	S.trade = K.Button(d, "Trade", 52, 22, function()
		local r = selected()
		if r and r.u then X.TradeLoot(r.u) end
	end)
	S.trade:SetPoint("LEFT", S.assign, "RIGHT", 4, 0)
	K.Tooltip(S.trade, "Trade", "Opens a trade with the winner and puts the item in (you accept it yourself).")
	S.mine = K.Button(d, "My answer", 78, 22, function()
		local r = selected()
		if r and r.u then X.ShowLootPopup(r.u) end
	end)
	S.mine:SetPoint("LEFT", S.trade, "RIGHT", 4, 0)
	K.Tooltip(S.mine, "My answer", "Opens the popup again to change your answer (until the item is assigned).")
	S.remove = K.Button(d, "Remove", 60, 22, function()
		local r = selected()
		if r then askRemove(r) end
	end)
	S.remove:SetPoint("LEFT", S.mine, "RIGHT", 4, 0)
	K.Tooltip(S.remove, "Remove", "Takes the item off your loot list (asks first). Only your own list and log change; if you gave it out and it is not assigned yet, the raid's popups close too.")
	S.state = K.Label(d, "", "GameFontHighlightSmall")
	S.state:SetPoint("TOPLEFT", 8, -86)
	S.state:SetWidth(334)

	S.answers = K.List(d, 334, 282, 18, function(row, a)
		row:SetCols(who(a.name), X.ChoiceText(a.c), a.x or "")
	end, {{"Player", 130}, {"Answer", 70}, {"Note", 130}})
	S.answers:SetPoint("TOPLEFT", 8, -118)
	S.waiting = K.Label(d, "", "GameFontDisableSmall")
	S.waiting:SetPoint("TOPLEFT", 8, -406)
	S.waiting:SetWidth(334)
	-- the mouse over it lists every name
	S.waitTip = CreateFrame("Frame", nil, d)
	S.waitTip:SetPoint("TOPLEFT", 8, -404)
	S.waitTip:SetSize(334, 50)
	S.waitTip:EnableMouse(true)
	S.waitTip:SetScript("OnEnter", function(self)
		if #(S.waitNames or {}) == 0 then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("No answer yet: " .. #S.waitNames)
		GameTooltip:AddLine(table.concat(S.waitNames, ", "), 1, 1, 1, true)
		GameTooltip:Show()
	end)
	S.waitTip:SetScript("OnLeave", function() GameTooltip:Hide() end)
	S.help = K.Label(d, "Give out: a popup to everyone with XNRT. Their answers show here for everyone. Assign: the item goes to the player you pick.", "GameFontDisableSmall")
	S.help:SetPoint("BOTTOMLEFT", 8, 8)
	S.help:SetWidth(334)

	-- the second row above the list: two tick boxes and "Give out all" (made last, so the test scenes' click on "Give out" finds the item panel's button first)
	S.hide = K.Check(p, "Hide assigned", function(v)
		X.S().lootHideAssigned = v
		UI.Refresh(true)
	end)
	S.hide:SetPoint("TOPLEFT", 0, -26)
	K.Tooltip(S.hide, "Hide assigned", "Hides the items that have a winner, so a long list stays short. Untick to see them again.")
	S.assists = K.Check(p, "Assists can give out and assign", function(v)
		X.SetLootAssists(v)
		UI.Refresh(true)
	end)
	S.assists:SetPoint("TOPLEFT", 126, -26)
	liveTip(S.assists, function()
		local text = "Off: only the raid leader can give out, assign and close items for the raid. On: the raid's assists too.\nEveryone with XNRT in the raid follows the raid leader's choice."
		if not X.CanSetLootAssists() then text = text .. "\n|cffff7777Only the raid leader can change it.|r" end
		return "Assists can give out and assign", text
	end)
	S.giveAll = K.Button(p, "Give out all", 122, 22, function()
		local n = X.GiveOutAll(S.rows)
		if n > 0 then X.Print(n .. " item" .. (n > 1 and "s" or "") .. " given out") end
	end)
	S.giveAll:SetPoint("TOPLEFT", 398, -26)
	liveTip(S.giveAll, function()
		local text = "Gives out every item you looted or added by hand that is not given out or assigned yet, all at once: everyone with XNRT gets them in their popup. Items others looted, and items of an older log, are given out one by one."
		if X.CanGiveLoot() and (S.openCount or 0) == 0 then text = text .. "\n|cffff7777Nothing left to give out.|r"
		elseif X.CanGiveLoot() then text = text .. "\nNow: " .. S.openCount .. " item" .. (S.openCount > 1 and "s" or "") .. "." end
		return "Give out all", text .. giversLine()
	end)
	-- the third row: my own popup (everyone, not only the givers). Its own row: the second one has no room left for it
	-- with the game's font.
	S.usable = K.Check(p, "Only show loot I can use", function(v)
		X.S().lootUsableOnly = v
		UI.Refresh(true)
	end)
	S.usable:SetPoint("TOPLEFT", 0, -48)
	K.Tooltip(S.usable, "Only show loot I can use", "On: an item your class cannot wear or use opens no loot popup for you (armor types you cannot wear, weapons you cannot learn, shields, librams / idols / totems of other classes, tokens and set items for other classes). XNRT passes on it for you with the note \"can't use\", so the giver sees why.\nItems the game cannot tell about always show. \"My answer\" still opens the popup for any item.")
	S.usableHint = K.Label(p, "", "GameFontDisableSmall")
	-- at a fixed spot (the label's frame is wider than its text): after the label's text in the game's font
	S.usableHint:SetPoint("LEFT", S.usable, "LEFT", 176, 0)
	S.usableHint:SetWidth(340)
	S.usableHint:SetWordWrap(false)
end

local function sameSel(r)
	return (S.selE ~= nil and r.e == S.selE) or (S.selU ~= nil and r.u == S.selU)
end
local function refresh(p)
	local all, log = X.LootRows()
	local hide = X.S().lootHideAssigned and true or false
	local rows, hidden = all, 0
	if hide then
		rows = {}
		for _, x in ipairs(all) do
			local v = X.LootView(x)
			if v.winner or v.nobody then hidden = hidden + 1 else rows[#rows + 1] = x end
		end
	end
	S.rows, S.have = rows, withXNRT()
	-- the picked row was just hidden (assigned): the row now in its place, else the last one, else none
	if hide and (S.selE or S.selU) and not selected() then
		local wasHidden = false
		for _, x in ipairs(all) do if sameSel(x) then wasHidden = true break end end
		if wasHidden then
			local nxt = S.selAt and (rows[S.selAt] or rows[#rows]) or nil
			S.selE, S.selU = nxt and nxt.e, nxt and (nxt.u or (nxt.it and nxt.it.u))
		end
	end
	S.say:SetChecked(X.S().announceAssign and true or false)
	local maySay = X.CanGiveLoot() or not IsInGroup()
	S.say:SetEnabled(maySay)
	S.say.label:SetText(maySay and "Say assigned loot in raid chat" or "|cff888888Say assigned loot in raid chat|r")
	local usable = X.S().lootUsableOnly == true
	S.usable:SetChecked(usable)
	S.usableHint:SetText(usable and "items you cannot use pass by themselves (\"can't use\")" or "every item given out opens your popup")
	S.hide:SetChecked(hide)
	S.hide.label:SetText("Hide assigned" .. ((hide and hidden > 0) and ("  |cff999999(" .. hidden .. ")|r") or ""))
	-- the assists tick box: my own choice when I lead (or am not in a group), else the raid leader's, greyed out
	local mayChange = X.CanSetLootAssists()
	if mayChange then S.assists:SetChecked(X.S().lootAssists == true) else S.assists:SetChecked(X.LootAssistsOn()) end
	S.assists:SetEnabled(mayChange)
	S.assists.label:SetText(mayChange and "Assists can give out and assign" or "|cff888888Assists can give out and assign|r")
	local giver = X.CanGiveLoot()
	S.openCount = #X.LootOpenRows(rows)
	S.giveAll:SetEnabled(giver and S.openCount > 0)
	S.giveAll:SetText("Give out all" .. (S.openCount > 0 and (" (" .. S.openCount .. ")") or ""))
	if X.ActiveLog() then
		S.title:SetText("Loot of the running log: " .. X.LogTitle(log))
	elseif log then
		S.title:SetText("Loot of the last log: " .. X.LogTitle(log) .. "  |cff999999(no log running)|r")
	else
		S.title:SetText("Loot given out in this session  |cff999999(no raid log)|r")
	end
	if #rows == 0 and hidden > 0 then
		S.list:SetItems(rows, "All " .. hidden .. " item" .. (hidden > 1 and "s are" or " is") .. " assigned - untick \"Hide assigned\" to see them.")
	else
		S.list:SetItems(rows, "No loot yet. Epic items you loot while a log runs show here; \"Add item\" adds one by hand.")
	end
	local r = selected()
	S.selAt = nil
	for i, x in ipairs(rows) do if x == r then S.selAt = i break end end
	local lead = giver
	if not r then
		S.iconTex:SetTexture(nil)
		S.name:SetText("|cff999999Pick an item on the left.|r")
		S.sub:SetText("")
		S.state:SetText("")
		S.answers:SetItems({})
		S.waiting:SetText("")
		S.waitNames = nil
		for _, b in ipairs({S.give, S.assign, S.trade, S.mine, S.remove}) do b:SetEnabled(false) end
		return
	end
	local v = X.LootView(r)
	S.iconTex:SetTexture(iconOf(v.id))
	S.name:SetText(nameOf(v))
	S.sub:SetText("looted by " .. who(v.who) .. (v.boss and ("  -  " .. v.boss) or "") .. (v.by and ("  -  given out by " .. who(v.by)) or ""))
	local it = v.u and X.lootSession[v.u]
	S.give:SetEnabled(lead and not v.winner and not v.nobody)
	S.assign:SetEnabled(lead)
	S.trade:SetEnabled(it ~= nil and it.w ~= nil and it.w ~= X.Me() and not it.traded and X.LootMyOwn(it) and X.LootInBags(it.i))
	S.mine:SetEnabled(X.LootIsOpen(it))
	S.remove:SetEnabled(true)
	local state
	if v.winner then state = "Assigned to " .. who(v.winner) .. (v.traded and "  |cff999999(traded)|r" or (v.toTrade and "  |cffffd100(to trade)|r" or ""))
	elseif v.nobody then state = "Goes to nobody (disenchant / bank)."
	elseif v.out and v.over then state = "Given out in a raid that is over for you."
	elseif v.out then state = "Given out - waiting for answers."
	elseif lead then state = "Not given out yet."
	else state = "Not given out yet - " .. X.LootGiversText() .. " gives items out." end
	S.state:SetText(state)
	local answers = sortedAnswers(v.answers)
	S.answers:SetItems(answers, v.out and "No answers yet." or "")
	-- who has XNRT and has not answered yet
	S.waitNames = nil
	if X.LootIsOpen(it) then
		local _, wait = answersOf(v, S.have)
		for i, n in ipairs(wait) do wait[i] = who(n) end
		S.waitNames = wait
		local text = table.concat(wait, ", ", 1, math.min(#wait, WAIT_NAMES))
		if #wait > WAIT_NAMES then text = text .. " |cffffffff+" .. (#wait - WAIT_NAMES) .. " more|r" end
		-- just joined or reloaded: who has XNRT is not known yet
		local settled = not X.PeersSettled or X.PeersSettled()
		S.waiting:SetText(#wait > 0 and ("No answer yet: " .. text) or settled and "Everyone with XNRT has answered."
			or "Still finding out who has XNRT...")
	else
		S.waiting:SetText("")
	end
end

UI.AddTab("loot", "Loot", build, refresh)
-- item names and icons arrive later than the item link when the game has not seen the item yet
X.On("GET_ITEM_INFO_RECEIVED", function() X.Debounce("lootinfo", 0.5, function() UI.Refresh() X.Fire("XNRT_LOOT_POPUP") end) end)
-- for tests and other tabs
function UI.LootSelect(u) S.selE, S.selU = nil, u UI.Refresh(true) end
function UI.LootSelectEntry(e) S.selE, S.selU = e, e and e.u UI.Refresh(true) end
function UI.LootSelected() local r = selected() return r and X.LootView(r) or nil end

-- [[ the popup ]]
-- It hangs by its top edge (top middle of the screen, or where it was dragged to), so new rows only grow it downward
-- and nothing moves under the mouse. For GUARD seconds after it shows and after its rows change, the answer buttons
-- and "Pass all" take no clicks: a click meant for the old row cannot hit a new item or "Pass all".
local MAX_ROWS = 5
local ROW_H = 64
local TOP_Y = -30 -- the default spot: top middle, this far below the top of the screen
local GUARD = 0.5
local popup
local notes = {} -- [u] = the text typed for that item: it belongs to the item, not to the row
local guardGen = 0 -- each guard gets a number; only the newest one's timer gives the buttons back

-- the answer buttons of every row and "Pass all" on or off; Other also needs a text
local function setAnswerButtons(on)
	popup.guard = not on
	popup.passAll:SetEnabled(on)
	for _, row in ipairs(popup.rows) do
		row.bis:SetEnabled(on)
		row.upgrade:SetEnabled(on)
		row.offspec:SetEnabled(on)
		row.close:SetEnabled(on)
		row.other:SetEnabled(on and X.Trim(row.text:GetText() or "") ~= "")
	end
end
local function guardPopup()
	guardGen = guardGen + 1
	local g = guardGen
	setAnswerButtons(false)
	C_Timer.After(GUARD, function() if g == guardGen then setAnswerButtons(true) end end)
end

-- [[ Pass all asks first ]] in the title bar, no dialog: "Pass all" turns into "Pass on all 3 items - are you sure?"
-- Yes / No. Yes and No take no clicks for GUARD seconds (a double-click on Pass all cannot hit Yes). It goes back to
-- "Pass all" with No, after ASK_TIME seconds without an answer, when the rows change and when the popup hides.
local POPUP_TITLE = "|cff8f6cffXNRT|r  Loot is given out - what is it for you?"
local ASK_TIME = 5
local askGen = 0
local function endAsk()
	if not popup or not popup.asking then return end
	askGen = askGen + 1
	popup.asking, popup.askGuard = nil, nil
	popup.ask:Hide()
	popup.yes:Hide()
	popup.no:Hide()
	popup.passAll:Show()
	popup.title:SetText(POPUP_TITLE)
end
UI.EndPassAllAsk = endAsk
local function askPassAll(list)
	askGen = askGen + 1
	local g = askGen
	popup.asking = list
	popup.title:SetText("|cff8f6cffXNRT|r")
	popup.ask:SetText(#list > 1 and ("Pass on all " .. #list .. " items - are you sure?") or "Pass on this item - are you sure?")
	popup.passAll:Hide()
	popup.ask:Show()
	popup.yes:Show()
	popup.no:Show()
	popup.askGuard = true
	popup.yes:SetEnabled(false)
	popup.no:SetEnabled(false)
	C_Timer.After(GUARD, function()
		if g ~= askGen then return end
		popup.askGuard = nil
		popup.yes:SetEnabled(true)
		popup.no:SetEnabled(true)
	end)
	C_Timer.After(ASK_TIME, function() if g == askGen then endAsk() end end)
end

-- the saved spot {left, top} is in UIParent units (the popup's own scale may differ)
local function popupScale()
	local ui = UIParent:GetEffectiveScale()
	return (ui and ui > 0) and (popup:GetEffectiveScale() / ui) or 1
end
local function placePopup()
	popup:ClearAllPoints()
	local pos = X.S().lootPopupPos
	if type(pos) == "table" and tonumber(pos[1]) and tonumber(pos[2]) then
		local s = popupScale()
		popup:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1] / s, pos[2] / s)
	else
		popup:SetPoint("TOP", UIParent, "TOP", 0, TOP_Y)
	end
end
-- after a drag the client anchors the window its own way (often by its CENTER): hang it by its top-left corner again
local function dropPopup()
	popup:StopMovingOrSizing()
	local left, top = popup:GetLeft(), popup:GetTop()
	if left and top then
		local s = popupScale()
		X.S().lootPopupPos = {math.floor(left * s + 0.5), math.floor(top * s + 0.5)}
	end
	placePopup()
end
local function resetPopup()
	X.S().lootPopupPos = nil
	placePopup()
end
UI.ResetLootPopupPos = resetPopup

local function popupRow(i)
	local row = K.Panel(popup, 470, ROW_H - 4)
	row:SetPoint("TOPLEFT", 6, -30 - (i - 1) * ROW_H)
	row.icon = CreateFrame("Button", nil, row)
	row.icon:SetSize(36, 36)
	row.icon:SetPoint("TOPLEFT", 6, -6)
	row.tex = row.icon:CreateTexture(nil, "ARTWORK")
	row.tex:SetAllPoints()
	itemTip(row.icon, function() return row.link end)
	row.name = K.Label(row, "", "GameFontNormal")
	row.name:SetPoint("TOPLEFT", 48, -6)
	row.name:SetWidth(380)
	row.name:SetWordWrap(false)
	row.from = K.Label(row, "", "GameFontDisableSmall")
	row.from:SetPoint("TOPLEFT", 48, -21)
	row.from:SetWidth(380)
	-- the note goes along with whatever is pressed (a function: row.text is made below)
	local function answer(c) if row.u and not popup.guard then X.Answer(row.u, c, row.text:GetText()) end end
	local NOTE = "If you typed a note, it goes along with your answer."
	row.close = K.Button(row, "X", 22, 20, function() answer("pass") end)
	row.close:SetPoint("TOPRIGHT", -4, -4)
	K.Tooltip(row.close, "Close", "Closing counts as pass.")
	row.bis = K.Button(row, "BiS", 50, 20, function() answer("bis") end)
	row.bis:SetPoint("BOTTOMLEFT", 48, 5)
	K.Tooltip(row.bis, "BiS", NOTE)
	row.upgrade = K.Button(row, "Upgrade", 70, 20, function() answer("upgrade") end)
	row.upgrade:SetPoint("LEFT", row.bis, "RIGHT", 4, 0)
	K.Tooltip(row.upgrade, "Upgrade", NOTE)
	row.offspec = K.Button(row, "Offspec", 70, 20, function() answer("offspec") end)
	row.offspec:SetPoint("LEFT", row.upgrade, "RIGHT", 4, 0)
	K.Tooltip(row.offspec, "Offspec", NOTE)
	row.text = K.Edit(row, 116)
	row.text:SetPoint("LEFT", row.offspec, "RIGHT", 10, 0)
	row.text:SetMaxLetters(60)
	row.other = K.Button(row, "Other", 60, 20, function() answer("other") end)
	row.other:SetPoint("LEFT", row.text, "RIGHT", 4, 0)
	row.other:SetEnabled(false)
	K.Tooltip(row.other, "Other", "For anything else: type a note into the box first (for example \"pvp\").")
	-- Other stays greyed out until something is typed
	row.text:SetScript("OnTextChanged", function(self)
		if row.u then notes[row.u] = self:GetText() end
		row.other:SetEnabled(not popup.guard and X.Trim(self:GetText() or "") ~= "")
	end)
	row.text:SetScript("OnEnterPressed", function(self)
		-- only ends the typing: the note goes with the button pressed next
		self:ClearFocus()
	end)
	-- (hooks OnTextChanged: after the SetScript above)
	if K.Hint then K.Hint(row.text, "note, if you like") end
	return row
end
local function buildPopup()
	popup = K.Panel(UIParent, 482, 100, K.colors.bg)
	popup:SetFrameStrata("DIALOG")
	popup:EnableMouse(true)
	popup:SetMovable(true)
	popup:SetClampedToScreen(true)
	popup:RegisterForDrag("LeftButton")
	popup:SetScript("OnDragStart", function() popup:StartMoving() end)
	popup:SetScript("OnDragStop", dropPopup)
	popup.rows = {}
	placePopup()
	-- the title bar: drag to move, right-click puts it back to the top middle
	popup.bar = CreateFrame("Frame", nil, popup)
	popup.bar:SetPoint("TOPLEFT", 0, 0)
	popup.bar:SetPoint("TOPRIGHT", -92, 0)
	popup.bar:SetHeight(28)
	popup.bar:EnableMouse(true)
	popup.bar:RegisterForDrag("LeftButton")
	popup.bar:SetScript("OnDragStart", function() popup:StartMoving() end)
	popup.bar:SetScript("OnDragStop", dropPopup)
	popup.bar:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then resetPopup() end end)
	K.Tooltip(popup.bar, "Loot popup", "Drag to move it. Right-click: back to the top middle.")
	popup.title = K.Label(popup, POPUP_TITLE, "GameFontNormal")
	popup.title:SetPoint("TOPLEFT", 10, -9)
	popup.passAll = K.Button(popup, "Pass all", 80, 20, function()
		if popup.guard then return end
		-- the rows fill up again with every answer: take the items first
		local shown = {}
		for _, row in ipairs(popup.rows) do
			if row:IsShown() and row.u then shown[#shown + 1] = row.u end
		end
		if #shown == 0 then return end
		askPassAll(shown)
	end)
	popup.passAll:SetPoint("TOPRIGHT", -6, -5)
	K.Tooltip(popup.passAll, "Pass all", "Passes on every item shown here (asks first).")
	-- the question in place of "Pass all": "Pass on all 3 items - are you sure?" Yes / No
	popup.no = K.Button(popup, "No", 40, 20, function()
		if popup.askGuard then return end
		endAsk()
	end)
	popup.no:SetPoint("TOPRIGHT", -6, -5)
	popup.yes = K.Button(popup, "Yes", 40, 20, function()
		if popup.askGuard or not popup.asking then return end
		-- the items shown when Pass all was pressed that still wait for my answer (assigned, removed or answered
		-- meanwhile: left alone)
		local list = popup.asking
		endAsk()
		for _, u in ipairs(list) do
			if X.Contains(X.lootPopup, u) then X.Answer(u, "pass") end
		end
	end)
	popup.yes:SetPoint("RIGHT", popup.no, "LEFT", -4, 0)
	popup.ask = K.Label(popup, "", "GameFontNormal")
	popup.ask:SetPoint("RIGHT", popup.yes, "LEFT", -8, 0)
	popup.ask:SetJustifyH("RIGHT")
	popup.yes:Hide()
	popup.no:Hide()
	popup.ask:Hide()
	popup:SetScript("OnHide", function() endAsk() end)
	popup.more = K.Label(popup, "", "GameFontDisableSmall")
	UI.lootPopup = popup
end
local function refreshPopup()
	local queue = X.lootPopup
	-- items that were assigned or answered meanwhile go away
	for i = #queue, 1, -1 do
		local it = X.lootSession[queue[i]]
		if not X.LootIsOpen(it) then table.remove(queue, i) end
	end
	for u in pairs(notes) do if not X.Contains(queue, u) then notes[u] = nil end end
	if #queue == 0 then
		if popup then
			endAsk()
			for _, row in ipairs(popup.rows) do
				row.u = nil -- (the next popup fills the row anew, its note too)
				if row.text:HasFocus() then row.text:ClearFocus() end
			end
			popup:Hide()
		end
		return
	end
	if not popup then buildPopup() end
	-- just shown, or a row shows another item (or a row came or went): guard the buttons
	local changed = not popup:IsShown()
	local shown = math.min(#queue, MAX_ROWS)
	-- the item being typed for, and where in its text the cursor is
	local typing, cursor
	for _, row in ipairs(popup.rows) do
		if row:IsShown() and row.u and row.text:HasFocus() then typing, cursor = row.u, row.text:GetCursorPosition() end
	end
	for i = 1, MAX_ROWS do
		local u = queue[i]
		local row = popup.rows[i]
		local before = row and row:IsShown() and row.u or nil
		if before ~= u then changed = true end
		if u then
			if not row then row = popupRow(i) popup.rows[i] = row end
			local it = X.lootSession[u]
			if row.u ~= u then
				if row.text:HasFocus() then row.text:ClearFocus() end
				row.u = u
				-- changing my answer: the note I gave before is in the box again
				local old = it.a and it.a[X.Me()]
				local note = notes[u] or (old and old.c ~= "pass" and old.x) or ""
				row.text:SetText(note)
				row.other:SetEnabled(not popup.guard and X.Trim(note) ~= "")
			end
			row.link = it.l or it.i
			row.tex:SetTexture(iconOf(it.i))
			row.name:SetText(nameOf({name = it.n, id = it.i, q = it.q, test = it.test}))
			local mine = it.a and it.a[X.Me()]
			row.from:SetText("from " .. who(it.by) .. (mine and ("   your answer now: " .. X.ChoiceText(mine.c) .. (mine.x and (" " .. mine.x) or "")) or ""))
			row:Show()
		elseif row then
			row.u = nil
			if row.text:HasFocus() then row.text:ClearFocus() end
			row:Hide()
		end
	end
	for _, row in ipairs(popup.rows) do
		if typing and row.u == typing and not row.text:HasFocus() then
			row.text:SetFocus()
			if cursor then row.text:SetCursorPosition(cursor) end
		end
	end
	local more = #queue - shown
	popup.more:ClearAllPoints()
	popup.more:SetPoint("TOPLEFT", 10, -30 - shown * ROW_H)
	popup.more:SetText(more > 0 and (more .. " more item" .. (more > 1 and "s" or "") .. " waiting - they show when you answer these") or "")
	popup:SetHeight(34 + shown * ROW_H + (more > 0 and 16 or 0))
	popup:Show()
	-- rows changed: the buttons are guarded again and a Pass all question goes back to "Pass all"
	if changed then endAsk() guardPopup() end
end
UI.RefreshLootPopup = refreshPopup
X.On("XNRT_LOOT_POPUP", refreshPopup)
X.On("XNRT_LOOT", function() if popup and popup:IsShown() then refreshPopup() end end)

-- XNRT test scenes, part 18: the shared window pieces (menus that stay on the screen, dialogs that wrap, tooltips on
-- greyed-out buttons, hints in text boxes, picked rows), the honest buff check, mouseover marking and the settings page.
local A = T.X
local Frame = W.Frame

-- the mouse on a button like in the game: a greyed-out one only answers when SetMotionScriptsWhileDisabled(true) was set
function Frame:SetMotionScriptsWhileDisabled(on) self.motionWhileDisabled = on and true or false end
local function hover(p, f)
	p.env.GameTooltip.lines = {}
	if f.disabled and not f.motionWhileDisabled then return "" end
	local add = Frame.AddLine
	Frame.AddLine = function(self, text) self.lines[#self.lines + 1] = tostring(text) end
	f.scripts.OnEnter(f)
	Frame.AddLine = add
	return table.concat(p.env.GameTooltip.lines, "\n")
end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "#")) end
local function open(p, tab)
	p.env.SlashCmdList.XNRT("")
	A(p).UI.Select(tab)
end
local function screen(p) return plain(W.screen(p, p.env.XNRTFrame)) end
local function said(p) return table.concat(p.said or {}, "\n") end
local function leaderOf(n, class)
	local ps = T.world(T.raidOf(n, {"Xn Xn:" .. (class or "WARLOCK")}, 1))
	W.makeGroup(T.names(ps))
	W.advance(3)
	return ps[1], ps
end

-- [[ menus ]]
local function menuOf(p)
	for _, f in ipairs(p.frames) do if f.buttons and f.scripts.OnMouseWheel and f.shown then return f end end
end
local function linesOf(m)
	local out = {}
	for _, b in ipairs(m.buttons) do if b.shown then out[#out + 1] = plain(b.label.text) end end
	return out
end
-- a menu of n entries on a button whose top edge is `top` below the top of the screen
local function menuAt(p, n, top, left)
	local X = A(p)
	local b = X.K.Button(p.env.UIParent, "anchor", 150, 22)
	b:SetPoint("TOPLEFT", left or 200, -top)
	local items, picked = {}, {}
	for i = 1, n do items[i] = {text = "entry " .. i .. ".", func = function() picked[#picked + 1] = i end} end
	X.K.Menu(b, items)
	return menuOf(p), b, picked
end
local function inside(m)
	return m:GetBottom() >= 0 and m:GetTop() <= W.SCREEN_H and m:GetLeft() >= 0 and m:GetRight() <= W.SCREEN_W
end
local function apart(m, b) return m:GetTop() <= b:GetBottom() or m:GetBottom() >= b:GetTop() end

T.scene("menu: stays on the screen, never over its button, every entry reachable by wheel and by click", function()
	local p = T.world({"Xn Xn:WARLOCK"})[1]
	local tall = W.SCREEN_H
	for _, h in ipairs({768, 480}) do
		W.SCREEN_H = h
		p.env.UIParent.h = h
		for _, n in ipairs({4, 21, 26, 27, 41}) do
			for _, top in ipairs({20, 240, h - 60}) do
				for _, how in ipairs({"wheel", "click"}) do
					local title = n .. " entries, button " .. top .. " down of " .. h .. ", " .. how
					local m, b = menuAt(p, n, top)
					local seen, count = {}, 0
					for turn = 1, 40 do
						T.ok(title .. ": on the screen", inside(m), m:GetTop() .. " / " .. m:GetBottom())
						T.ok(title .. ": beside its button", apart(m, b))
						local list = linesOf(m)
						for _, t in ipairs(list) do
							local i = t:match("^entry (%d+)%.$")
							if i and not seen[i] then seen[i] = true count = count + 1 end
						end
						if not list[#list]:find("more (mouse wheel or click)", 1, true) then break end
						if how == "wheel" then m.scripts.OnMouseWheel(m, -1)
						else for k = #m.buttons, 1, -1 do if m.buttons[k].shown then m.buttons[k]:Click() break end end end
					end
					T.check(title .. ": entries seen", count, n)
				end
			end
		end
	end
	W.SCREEN_H = tall
end)

T.scene("menu: the more lines scroll and keep it open, an entry closes it, the right edge counts", function()
	local p = T.world({"Xn Xn:WARLOCK"})[1]
	local m, _, picked = menuAt(p, 41, 20)
	local list = linesOf(m)
	T.check("26 lines", #list, 26)
	T.check("the last one says how many are left", list[26], "... 16 more (mouse wheel or click)")
	m.scripts.OnMouseWheel(m, 1)
	T.check("the wheel up at the top changes nothing", linesOf(m)[1], "entry 1.")
	m.buttons[26]:Click()
	T.ok("still open", m.shown)
	T.check("what is above", linesOf(m)[1], "... 16 more above")
	T.check("the last entry", linesOf(m)[#linesOf(m)], "entry 41.")
	m.buttons[1]:Click()
	T.check("back at the top", linesOf(m)[1], "entry 1.")
	m.buttons[3]:Click()
	T.check("picked", picked[1], 3)
	T.ok("closed", not m.shown)
	-- a button at the right edge
	m = menuAt(p, 5, 100, W.SCREEN_W - 60)
	T.ok("not over the right edge", inside(m), m:GetRight())
end)

T.scene("menu: Split into two raids shows all 40 names on a 768 high screen", function()
	local p, ps = leaderOf(40)
	open(p, "team")
	W.click(p, "Split into two raids")
	local m, seen = menuOf(p), {}
	T.ok("(stand-in) the button has a place in the window", W.rect(W.findButton(p, "Split into two raids")) ~= nil)
	for _ = 1, 20 do
		T.ok("on the screen", inside(m), m:GetBottom())
		for _, t in ipairs(linesOf(m)) do seen[t] = true end
		m.scripts.OnMouseWheel(m, -1)
	end
	local all = 0
	for t in pairs(seen) do for i = 2, #ps do if t:find(ps[i].short, 1, true) == 1 then all = all + 1 break end end end
	T.check("every other player", all, 39)
end)

-- [[ dialogs ]]
T.scene("dialog: a long question wraps and the box and the buttons go down with it", function()
	local p = T.world({"Xn Xn:WARLOCK"})[1]
	local X = A(p)
	local old = Frame.GetStringHeight
	-- 6 a letter, 12 a line, wrapped in the label's width (none set: one long line)
	Frame.GetStringHeight = function(f)
		local w = f.w ~= 100 and f.w or 100000
		return math.max(1, math.ceil(#plain(f.text) * 6 / w)) * 12
	end
	local d = X.K.Ask("Name for this layout", "Layout 1", false, function() end)
	local h1, y1 = d.h, d.line.points[1].y
	T.check("one line: as before", h1 .. " " .. y1, "100 -36")
	X.K.Ask(string.rep("long question ", 14), "", false, function() end)
	local text = d.title:GetStringHeight()
	T.ok("the title has a width", d.title.w <= 400 and d.title.w > 300, d.title.w)
	T.ok("the box is below the title", -d.line.points[1].y >= 10 + text, d.line.points[1].y)
	T.ok("the dialog has room for box and buttons", d.h >= -d.line.points[1].y + 20 + 10 + 32, d.h)
	X.K.Ask(string.rep("long question ", 14), "", true, function() end)
	T.ok("text area below the title", -d.area.points[1].y >= 10 + text, d.area.points[1].y)
	T.ok("and inside the dialog", d.h >= -d.area.points[1].y + 230 + 32, d.h)
	X.K.Ask("Short", "", false, function() end)
	T.check("small again", d.h, 100)
	Frame.GetStringHeight = old
end)

-- [[ tooltips and hints ]]
T.scene("tooltip: a greyed-out button says what it does", function()
	local p = leaderOf(5)
	local X = A(p)
	local b = X.K.Button(p.env.UIParent, "Other", 60, 20)
	X.K.Tooltip(b, "Other", "Type something into the box first.")
	T.ok("enabled", hover(p, b):find("Type something", 1, true) ~= nil)
	b:SetEnabled(false)
	T.ok("greyed out", hover(p, b):find("Type something", 1, true) ~= nil)
	-- a real one: Assign log without a log
	open(p, "team")
	local assign = W.findButton(p, "Assign log")
	T.ok("Assign log is grey", assign.disabled)
	T.ok("and explains itself", hover(p, assign):find("Puts the running log under the team", 1, true) ~= nil)
	-- a plain frame has no such method in the game
	local plainFrame = setmetatable({scripts = {}, SetScript = Frame.SetScript}, {})
	T.ok("a frame without the method is fine", pcall(X.K.Tooltip, plainFrame, "Title", "Text"))
end)

T.scene("hint: grey text in an empty box, gone while something is typed", function()
	local p = T.world({"Xn Xn:WARLOCK"})[1]
	local X = A(p)
	local e, calls = X.K.Edit(p.env.UIParent, 116), 0
	e:SetScript("OnTextChanged", function() calls = calls + 1 end)
	local hint = X.K.Hint(e, "note, e.g. pvp")
	T.ok("shown in the empty box", hint.shown)
	T.check("its text", hint.text, "note, e.g. pvp")
	e:SetText("pvp") e.scripts.OnTextChanged(e, true)
	T.ok("gone while typing", not hint.shown)
	T.check("the box's own script still runs", calls, 1)
	e:SetText("") e.scripts.OnTextChanged(e, true)
	T.ok("back when empty", hint.shown)
end)

-- [[ picked rows ]]
local function luminance(r, g, b)
	local function f(c) return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
	return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
end
T.scene("picked row: names stay readable, tabs keep their purple", function()
	local p = T.world({"Xn Xn:WARLOCK"})[1]
	local X = A(p)
	local set = Frame.SetBackdropColor
	Frame.SetBackdropColor = function(self, r, g, b, a) self.back = {r, g, b, a} end
	local list = X.K.List(p.env.UIParent, 200, 100, 18, function(row, item) row:SetLabel(item) row:SetSelected(item == "b") end)
	list:SetItems({"a", "b"})
	local tab = X.K.Flat(p.env.UIParent, 100, 20)
	tab:SetSelected(true)
	Frame.SetBackdropColor = set
	local c = list.rows[2].back
	T.check("the background is solid", c[4], 1)
	for _, hex in ipairs({"a335ee", "8788ee"}) do -- epic, Warlock
		local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
		local contrast = (luminance(r, g, b) + 0.05) / (luminance(c[1], c[2], c[3]) + 0.05)
		T.ok("contrast of " .. hex, contrast >= 3, contrast)
	end
	T.ok("bright left edge on the picked row", list.rows[2].edge and list.rows[2].edge.shown)
	T.ok("none on the other", not list.rows[1].edge)
	list:SetItems({"b", "a"})
	T.ok("it moves with the pick", list.rows[1].edge.shown and not list.rows[2].edge.shown)
	T.check("tabs as before", table.concat(tab.back, " "), table.concat(X.K.colors.sel, " "))
end)

-- [[ buff check ]]
local ALL = {"Flask of Supreme Power", "Well Fed", "Power Word: Fortitude", "Arcane Intellect", "Mark of the Wild", "Blessing of Kings"}
local function buffed(ps) for _, p in ipairs(ps) do p.auras = {} for i, a in ipairs(ALL) do p.auras[i] = a end end end

T.scene("buffs: offline and unreadable players are never ready", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Fox:ROGUE"})
	W.makeGroup(T.names(ps))
	W.advance(3)
	buffed(ps)
	local xn, X = ps[1], A(ps[1])
	X.BuffCheck()
	T.check("all checked, all ready", table.concat(X.BuffCheckLines(), "\n"), "Buff check: everyone has everything")
	ps[3].online, ps[4].combat = false, true
	X.BuffCheck()
	local lines = table.concat(X.BuffCheckLines(), "\n")
	T.ok("not everyone", not lines:find("everyone", 1, true), lines)
	T.ok("how many were checked", lines:find("the 2 checked have everything", 1, true) ~= nil, lines)
	T.ok("who is offline", lines:find("Not checked, offline (1): Bob Ray", 1, true) ~= nil, lines)
	T.ok("who was not readable", lines:find("Not checked, buffs not readable (1): Cat Fox", 1, true) ~= nil, lines)
	-- on screen
	open(xn, "tools")
	X.UI.ToolsPage("checks")
	T.ok("screen: counts", screen(xn):find("2 of 4 have everything  2 not checked", 1, true) ~= nil, screen(xn))
	T.ok("screen: Bob", screen(xn):find("not checked, offline", 1, true) ~= nil)
	-- posted
	W.click(xn, "Post missing buffs")
	W.advance(3)
	T.ok("posted: Bob and Cat", said(xn):find("RAID: Not checked, offline (1): Bob Ray", 1, true) ~= nil and said(xn):find("Cat Fox", 1, true) ~= nil, said(xn))
	T.ok("posted: not everyone", not said(xn):find("everyone", 1, true))
	-- an error while reading (the game hides something): not read, instead of "misses everything"
	ps[4].combat = false
	local real = xn.env.C_UnitAuras.GetAuraDataByIndex
	xn.env.C_UnitAuras.GetAuraDataByIndex = function(u, ...) if u == "raid2" then error("secret value") end return real(u, ...) end
	X.BuffCheck()
	T.ok("Ann could not be read", X.lastBuffCheck.list[2].unknown and #X.lastBuffCheck.list[2].missing == 0)
	xn.env.C_UnitAuras.GetAuraDataByIndex = real
	-- too far away: the game shows no buffs of theirs; next to me without a buff they do miss everything
	ps[2].auras, ps[2].farAway = {}, true
	X.BuffCheck()
	T.ok("Ann is far away: not checked", X.lastBuffCheck.list[2].unknown and #X.lastBuffCheck.list[2].missing == 0)
	ps[2].farAway = nil
	X.BuffCheck()
	T.ok("Ann is here without buffs", not X.lastBuffCheck.list[2].unknown and #X.lastBuffCheck.list[2].missing > 0)
	buffed(ps)
	-- nobody
	for _, p in ipairs(ps) do p.combat = true end
	X.BuffCheck()
	T.ok("nobody checked", X.BuffCheckLines()[1]:find("nobody could be checked", 1, true) ~= nil)
	W.group = nil
	X.BuffCheck()
	T.check("no group", X.BuffCheckLines()[1], "Buff check: you are not in a group")
end)

T.scene("buffs: posting makes a new check when the last one is old", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	W.makeGroup(T.names(ps))
	W.advance(3)
	buffed(ps)
	ps[3].auras = {}
	local xn, X = ps[1], A(ps[1])
	X.BuffCheck()
	W.advance(5)
	buffed(ps)
	X.PostBuffCheck() W.advance(3)
	T.ok("a check from just now is posted as it is", said(xn):find("Missing Flask: Bob Ray", 1, true) ~= nil, said(xn))
	xn.said = {}
	W.advance(60)
	X.PostBuffCheck() W.advance(3)
	T.check("an old one is made again: Bob has his buffs", said(xn), "RAID: Buff check: everyone has everything")
	-- in combat the buffs are hidden: nothing old is posted, the last check stays
	xn.said = {}
	W.advance(60)
	T.combat(ps, true)
	local before = X.lastBuffCheck
	T.ok("in combat: not posted", not X.PostBuffCheck())
	W.advance(3)
	T.check("nothing said", said(xn), "")
	T.ok("the last check stays", X.lastBuffCheck == before)
end)

T.scene("buffs: long name lists are cut into lines the game accepts", function()
	local p, ps = leaderOf(40)
	local X = A(p)
	X.BuffCheck()
	X.PostBuffCheck()
	W.advance(10)
	local names = 0
	for _, line in ipairs(p.said) do
		local text = line:gsub("^RAID: ", "")
		T.ok("at most 255 bytes", #text <= 255, #text)
		if text:find("^Missing Flask: ") then for _ in text:gmatch("Xn Xn") do names = names + 1 end for _ in text:gmatch("P%d+ Test") do names = names + 1 end end
	end
	T.check("every name is there", names, #ps)
end)

T.scene("buffs: Spirit only counts while somebody has it, and only for those who need it", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Fox:ROGUE", "Dan Orc:WARRIOR"})
	W.makeGroup(T.names(ps))
	W.advance(3)
	buffed(ps)
	local X = A(ps[1])
	X.BuffCheck()
	T.check("nobody has it: nobody is blamed", X.BuffCheckLines()[1], "Buff check: everyone has everything")
	table.insert(ps[2].auras, "Divine Spirit")
	X.BuffCheck()
	T.check("the priest has it: Warlock and Mage miss it, Rogue and Warrior do not", X.BuffCheckLines()[1], "Missing Spirit: Xn Xn, Bob Ray")
	for _, p in ipairs(ps) do table.insert(p.auras, "Prayer of Spirit") end
	X.BuffCheck()
	T.check("all have it", X.BuffCheckLines()[1], "Buff check: everyone has everything")
end)

T.scene("buffs: History counts only checks a player was really in", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE", "Cat Fox:ROGUE"})
	W.makeGroup({"Xn Xn", "Ann Lee", "Bob Ray"})
	W.advance(3)
	buffed(ps)
	local X = A(ps[1])
	local log = X.StartLog()
	X.BuffCheck()
	ps[3].online = false
	X.BuffCheck()
	T.check("saved: who was checked", (log.prep[2].checked or {})["Ann Lee"], true)
	T.check("saved: Bob was not", (log.prep[2].checked or {})["Bob Ray"], nil)
	-- a shared log code keeps it
	local got = A(ps[4]).ImportLogCode(X.ExportLogCode(log))
	T.check("in the code: Ann was checked", got and got.prep[2].checked["Ann Lee"], true)
	T.check("in the code: Bob was not", got and got.prep[2].checked["Bob Ray"], nil)
	-- a check that reads nobody is not kept
	T.combat(ps, true)
	X.BuffCheck()
	T.check("nobody read: not in the log", #log.prep, 2)
	T.combat(ps, false)
	W.join("Cat Fox")
	W.advance(70)
	X.StopLog()
	T.ok("Cat is in the log", log.att["Cat Fox"] ~= nil)
	T.check("Ann: both checks", X.PrepOf(nil, "Ann Lee").checks, 2)
	T.check("Bob was offline for one", X.PrepOf(nil, "Bob Ray").checks, 1)
	T.check("Cat came later: none", X.PrepOf(nil, "Cat Fox").checks, 0)
	-- logs from before 0.3.8 do not know who was checked
	for _, c in ipairs(log.prep) do c.checked = nil end
	T.check("older log: every check counts", X.PrepOf(nil, "Bob Ray").checks, 2)
end)

-- [[ mouseover marking ]]
T.scene("marking: the button and the sentence name the key", function()
	local p = leaderOf(5)
	local X = A(p)
	open(p, "tools")
	X.UI.ToolsPage("marks")
	T.ok("button without a key", W.findButton(p, "Mark while holding: pick a key") ~= nil)
	T.ok("sentence without a key", screen(p):find("No key picked yet: pick one with the button below", 1, true) ~= nil, screen(p))
	W.click(p, "Mark while holding")
	W.click(p, "Alt")
	T.check("Alt saved", X.S().markModifier, "ALT")
	T.check("the button", plain(W.findButton(p, "Mark while holding").text), "Mark while holding: Alt")
	T.ok("the sentence", screen(p):find("Hold Alt and move the mouse over enemies", 1, true) ~= nil, screen(p))
	p.env.GetBindingKey = function(name) return name == "XNRT_MARK" and "F5" or nil end
	X.UI.Refresh(true)
	T.ok("both keys", screen(p):find("Hold Alt or F5 and move", 1, true) ~= nil)
	X.S().markModifier = "NONE"
	X.UI.Refresh(true)
	T.ok("only the key binding", screen(p):find("Hold F5 and move", 1, true) ~= nil)
	T.check("on the button too", plain(W.findButton(p, "Mark while holding").text), "Mark while holding: F5")
end)

-- [[ settings ]]
T.scene("settings page: the settings without a switch", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.resetLoot()
	W.makeGroup(T.names(ps))
	W.advance(15)
	local p, X, Y = ps[1], A(ps[1]), A(ps[2])
	open(p, "tools")
	W.click(p, "Settings")
	local function box(label)
		for _, f in ipairs(p.frames) do if f.kind == "CheckButton" and f:IsVisible() and f.label and plain(f.label.text):find(label, 1, true) then return f end end
	end
	local function tick(label) local f = box(label) f:SetChecked(not f:GetChecked()) f:Click() end
	T.ok("the quality now", W.findButton(p, "Loot to log: ") ~= nil and plain(W.findButton(p, "Loot to log: ").text) == "Loot to log: Epic and better")
	-- loot of the picked rarity goes into the log
	local rare
	for id, it in pairs(W.items) do if it.q == 3 then rare = id break end end
	if not rare then rare = 39991 W.items[rare] = {name = "Blue Test Ring", q = 3} end
	local log = X.StartLog()
	W.fire(p, "CHAT_MSG_LOOT", "You receive loot: " .. W.link(rare) .. ".")
	T.check("a rare item is not logged", #log.loot, 0)
	W.click(p, "Loot to log: ")
	W.click(p, "Rare")
	T.check("saved", X.S().lootQuality, 3)
	W.fire(p, "CHAT_MSG_LOOT", "You receive loot: " .. W.link(rare) .. ".")
	T.check("now it is", #log.loot, 1)
	X.StopLog()
	-- lockouts
	tick("Share my raid lockouts")
	T.check("sharing off", X.S().shareLockouts, false)
	p.saved = {{"Hyjal Summit", 3 * 86400, 2, 5}}
	W.fire(p, "UPDATE_INSTANCE_INFO")
	W.advance(15)
	T.check("nothing reaches Ann", Y.LockFor("Xn Xn", "Hyjal Summit"), nil)
	tick("Share my raid lockouts")
	W.advance(5)
	T.ok("on again: sent at once", Y.LockFor("Xn Xn", "Hyjal Summit") ~= nil)
	-- the reminder to start a log
	T.check("reminder on", box("Remind me to start a log"):GetChecked(), true)
	tick("Remind me to start a log")
	T.check("reminder off", X.S().remindLog, false)
	tick("Remind me to start a log")
	-- the combat log
	tick("With the advanced combat log")
	T.check("advanced off", X.S().advancedLog, false)
	p.cvars = {}
	X.StartLog()
	T.ok("combat log on", p.combatLogging)
	T.check("the advanced option was left alone", p.cvars.advancedCombatLogging, nil)
	X.StopLog()
	tick("Start log also turns the combat log on")
	T.check("combat log off", X.S().combatLog, false)
	T.ok("the advanced one is greyed out", box("With the advanced combat log").disabled)
	X.StartLog()
	T.ok("Start log leaves the combat log alone", not p.combatLogging)
	X.StopLog()
	T.ok("every switch has its sentence", screen(p):find("alts included", 1, true) and screen(p):find("until Stop log", 1, true) and
		screen(p):find("never turns that option off", 1, true) and screen(p):find("Counts for loot from now on", 1, true))
end)

-- [[ loot rules and Test tab ]]
T.scene("loot rules page: one set of words, true sentences", function()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST"})
	W.makeGroup(T.names(ps))
	W.lootMethod, W.masterLooter = 2, "Ann Lee"
	W.advance(5)
	local p, X = ps[1], A(ps[1])
	open(p, "tools")
	X.UI.ToolsPage("loot")
	T.ok("the warning uses the page's words", screen(p):find("Poor and Common as threshold have not been tried", 1, true) ~= nil)
	T.ok("no other words", not screen(p):find("Grey", 1, true) and not screen(p):find("white", 1, true))
	T.ok("tooltip too", hover(p, W.findButton(p, "Poor")):find("^Poor\n.*stops at Uncommon") ~= nil, hover(p, W.findButton(p, "Poor")))
	T.ok("somebody else is master looter", screen(p):find("(someone else) - only \"Give to me\" works, for items below the threshold", 1, true) ~= nil, screen(p))
	W.lootMethod, W.masterLooter = 0, nil
	X.UI.Refresh(true)
	T.ok("free for all: every item", screen(p):find("free for all - only \"Give to me\" works.", 1, true) ~= nil, screen(p))
	X.UI.Select("test")
	T.ok("Test tab: the raid leader", screen(p):find("You must be the raid leader", 1, true) ~= nil)
	T.ok("Test tab: assists only with the tick box", screen(p):find("once the raid leader ticks \"Assists can give out and assign\"", 1, true) ~= nil)
end)

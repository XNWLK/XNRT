-- XNRT test scenes, part 10: where the loot popup sits and the guard against misclicks. A raider clicked "Pass all"
-- when a new item came in and the window changed under his mouse. Now the popup hangs by its top edge (top middle of
-- the screen, or where it was dragged to, saved), so new rows only grow it downward; right-click on its title puts it
-- back. For half a second after it shows and after its rows change, the answer buttons and "Pass all" take no clicks.
-- The stand-in screen is 1280 x 768 (tools/world-frames.lua); like the client, a drag leaves the window anchored by its
-- CENTER, which would make it grow both ways - the popup hangs itself by its top-left corner again.
local A = T.X

-- Xn Xn leads, Ann Lee assists, Bob Ray is a raider
local function group()
	local ps = T.world({"Xn Xn:WARLOCK", "Ann Lee:PRIEST", "Bob Ray:MAGE"})
	local names = {}
	for _, p in ipairs(ps) do names[#names + 1] = p.short end
	W.makeGroup(names)
	W.group.assist["Ann Lee"] = true
	W.advance(15)
	return ps
end
local function popupOf(p) return A(p).UI.lootPopup end
local function rows(p)
	local f = popupOf(p)
	local out = {}
	if f and f:IsShown() then
		for _, r in ipairs(f.rows) do if r:IsShown() then out[#out + 1] = r end end
	end
	return out
end
local function rowFor(p, name)
	for _, r in ipairs(rows(p)) do if tostring(r.name:GetText()):find(name, 1, true) then return r end end
end
local function answerOf(p, u, name)
	local it = A(p).lootSession[u]
	local a = it and it.a and it.a[name]
	return a and a.c or nil
end
local function typeInto(box, text)
	box:SetText(text)
	local s = box:GetScript("OnTextChanged")
	if s then s(box, true) end
end
-- Xn gives out an item (Robe 30000 / Greatsword 30002); returns its id
local function giveOut(xn, id)
	local names = {[30000] = "Robe of Unseen Whispers", [30002] = "Ashen Greatsword"}
	local it = A(xn).GiveOut({item = id, name = names[id], q = 4})
	return it and it.u
end
-- small steps until p's popup shows n rows (the moment the item arrives); returns false if it never does
local function untilRows(p, n)
	for _ = 1, 200 do
		if #rows(p) == n then return true end
		W.advance(0.05)
	end
	return #rows(p) == n
end
-- every answer button of the shown rows and "Pass all" on (true), off (false) or mixed (nil)
local function buttonsOn(p)
	local f = popupOf(p)
	local on, off = 0, 0
	local function count(b) if b:IsEnabled() then on = on + 1 else off = off + 1 end end
	count(f.passAll)
	for _, r in ipairs(rows(p)) do count(r.bis) count(r.upgrade) count(r.offspec) count(r.close) end
	if off == 0 then return true elseif on == 0 then return false end
	return nil
end
-- numbers as text the same way in Lua 5.1 and 5.3 (199, not 199.0)
local function n(v) return v and string.format("%g", v) or "nil" end
local function anchor(f)
	local point, rel, relPoint, x, y = f:GetPoint()
	return point .. " " .. ((rel == nil and "-") or (rel == f.owner.env.UIParent and "UIParent") or "other") .. " " ..
		tostring(relPoint) .. " " .. n(x) .. " " .. n(y)
end

T.scene("popup: hangs by its top edge at the top middle, a drag keeps the top in place, the spot is saved, right-click resets", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	giveOut(xn, 30000)
	W.advance(3)
	local f = popupOf(bob)
	T.ok("Bob has the popup", f ~= nil and #rows(bob) == 1)
	T.ok("the giver has it too", rowFor(xn, "Robe") ~= nil)
	T.check("default: by its top edge, top middle of the screen", f:GetNumPoints() == 1 and anchor(f), "TOP UIParent TOP 0 -30")
	T.check("its top edge is 30 below the top of the screen", f:GetTop(), W.SCREEN_H - 30)
	T.check("nothing saved yet", A(bob).S().lootPopupPos, nil)
	-- a second item: the window grows downward only
	local h1 = f:GetHeight()
	giveOut(xn, 30002)
	W.advance(3)
	T.check("two rows", #rows(bob), 2)
	T.ok("taller", f:GetHeight() > h1)
	T.check("the top did not move", f:GetTop(), W.SCREEN_H - 30)

	-- the stand-in drags like the client: the moved window ends up anchored by its CENTER
	local probe = bob.New("Frame", nil, bob.env.UIParent)
	probe:SetSize(100, 100)
	probe:SetPoint("TOP", bob.env.UIParent, "TOP", 0, -10)
	probe:SetScript("OnDragStart", probe.StartMoving)
	probe:SetScript("OnDragStop", probe.StopMovingOrSizing)
	W.drag(probe, 0, -50)
	T.check("(stand-in) a plain dragged frame is anchored by its CENTER", (probe:GetPoint()), "CENTER")
	probe:SetHeight(300)
	T.ok("(stand-in) and then grows both ways", probe:GetTop() ~= W.SCREEN_H - 60, probe:GetTop())

	-- Bob drags the popup 200 left and 100 down
	local left0, top0 = f:GetLeft(), f:GetTop()
	W.drag(f, -200, -100)
	local left, top = left0 - 200, top0 - 100
	T.check("after the drag: hung by its top-left corner again", f:GetNumPoints() == 1 and anchor(f),
		"TOPLEFT UIParent BOTTOMLEFT " .. n(left) .. " " .. n(top))
	T.check("dropped where it was let go (left)", f:GetLeft(), left)
	T.check("dropped where it was let go (top)", f:GetTop(), top)
	local pos = A(bob).S().lootPopupPos
	T.check("the spot is saved", pos and (n(pos[1]) .. "," .. n(pos[2])), n(left) .. "," .. n(top))
	-- a new item while it is moved: still grows downward only
	local h2 = f:GetHeight()
	giveOut(xn, 30000)
	W.advance(3)
	T.check("three rows", #rows(bob), 3)
	T.ok("taller again", f:GetHeight() > h2)
	T.check("the top stays where Bob put it", f:GetTop(), top)
	T.check("and the left edge", f:GetLeft(), left)
	-- answering one: shorter, the top still stays
	rows(bob)[3].bis:Click()
	T.check("two rows again", #rows(bob), 2)
	T.check("shorter, the top stays", f:GetTop(), top)
	-- dragging by the title bar works the same
	W.drag(f.bar, 50, 20)
	T.check("dragged by the title: moved", n(f:GetLeft()) .. "," .. n(f:GetTop()), n(left + 50) .. "," .. n(top + 20))
	T.check("dragged by the title: saved", n(A(bob).S().lootPopupPos[1]) .. "," .. n(A(bob).S().lootPopupPos[2]), n(left + 50) .. "," .. n(top + 20))
	T.check("dragged by the title: by its top-left corner", (f:GetPoint()), "TOPLEFT")
	left, top = left + 50, top + 20

	-- Bob's /reload: a new popup, at the saved spot
	local bob2 = W.reload(bob)
	W.advance(5)
	local f2 = popupOf(bob2)
	T.ok("after the reload the popup is back", f2 ~= nil and f2 ~= f and #rows(bob2) == 2)
	T.check("at the saved spot", f2 and anchor(f2), "TOPLEFT UIParent BOTTOMLEFT " .. n(left) .. " " .. n(top))
	T.check("its top is where Bob left it", f2 and f2:GetTop(), top)

	-- right-click on the title: back to the top middle (a left click does nothing)
	T.ok("the title explains it", f2.bar:GetScript("OnEnter") ~= nil)
	f2.bar:GetScript("OnMouseUp")(f2.bar, "LeftButton")
	T.check("a left click on the title moves nothing", (f2:GetPoint()), "TOPLEFT")
	f2.bar:GetScript("OnMouseUp")(f2.bar, "RightButton")
	T.check("right-click: top middle again", anchor(f2), "TOP UIParent TOP 0 -30")
	T.check("right-click: the saved spot is gone", A(bob2).S().lootPopupPos, nil)
	local bob3 = W.reload(bob2)
	W.advance(5)
	T.check("after another reload: top middle", popupOf(bob3) and anchor(popupOf(bob3)), "TOP UIParent TOP 0 -30")
end)

T.scene("popup: buttons and Pass all take no clicks for half a second after a new item or changed rows", function()
	local ps = group()
	local xn, bob = ps[1], ps[3]
	local B = A(bob)
	-- a new item: guarded the moment it shows
	local u1 = giveOut(xn, 30000)
	T.ok("the item reaches Bob", untilRows(bob, 1))
	local f = popupOf(bob)
	T.check("all buttons off when it shows", buttonsOn(bob), false)
	rowFor(bob, "Robe").bis:Click()
	T.check("a click right away does nothing", answerOf(bob, u1, "Bob Ray"), nil)
	-- also if the click gets through (the handler checks too)
	local row = rowFor(bob, "Robe")
	row.bis:GetScript("OnClick")(row.bis, "LeftButton")
	T.check("the click handler refuses too", answerOf(bob, u1, "Bob Ray"), nil)
	f.passAll:GetScript("OnClick")(f.passAll, "LeftButton")
	f.passAll:Click()
	T.check("Pass all inside the guard does nothing", answerOf(bob, u1, "Bob Ray"), nil)
	T.ok("and asks nothing", not (bob.env.XNRTConfirm and bob.env.XNRTConfirm:IsShown()))
	T.check("the item is still there", #rows(bob), 1)
	-- Other stays off while guarded, even with text
	typeInto(row.text, "pvp")
	T.ok("Other off while guarded, even with text", not row.other:IsEnabled())
	W.advance(0.4)
	T.check("still off after 0.4 s", buttonsOn(bob), false)
	W.advance(0.15)
	T.check("on after half a second", buttonsOn(bob), true)
	T.ok("Other on now (it has text)", row.other:IsEnabled())
	typeInto(row.text, "")
	T.ok("Other off without text", not row.other:IsEnabled())
	typeInto(row.text, "pvp")

	-- a second item arrives: guarded again (the first row did not change, but the rows did)
	local u2 = giveOut(xn, 30002)
	T.ok("the second item reaches Bob", untilRows(bob, 2))
	T.check("all off when the new item shows", buttonsOn(bob), false)
	T.ok("Other off too", not row.other:IsEnabled())
	f.passAll:Click()
	T.check("Pass all right after the new item: nothing passed (1)", answerOf(bob, u1, "Bob Ray"), nil)
	T.check("Pass all right after the new item: nothing passed (2)", answerOf(bob, u2, "Bob Ray"), nil)
	W.advance(0.55)
	T.check("on again", buttonsOn(bob), true)
	T.ok("Other on again (its text was kept)", row.other:IsEnabled())
	T.check("the typed text is still there", row.text:GetText(), "pvp")

	-- answering the second row changes the rows: guarded; re-opening it 0.3 s later extends the guard
	rowFor(bob, "Ashen").upgrade:Click()
	T.check("the answer went through", answerOf(bob, u2, "Bob Ray"), "upgrade")
	T.check("one row left", #rows(bob), 1)
	T.check("guarded after the rows changed", buttonsOn(bob), false)
	W.advance(0.3)
	T.ok("Bob opens the second item again", B.ShowLootPopup(u2))
	T.check("two rows again", #rows(bob), 2)
	W.advance(0.3)
	T.check("0.6 s after the first change, 0.3 s after the second: still off", buttonsOn(bob), false)
	W.advance(0.25)
	T.check("half a second after the last change: on", buttonsOn(bob), true)

	-- many changes in a row: nothing stays off for good
	for _ = 1, 4 do
		B.PopupRemove(u2)
		W.advance(0.1)
		B.ShowLootPopup(u2)
		W.advance(0.1)
	end
	T.check("off right after the last change", buttonsOn(bob), false)
	W.advance(1)
	T.check("all on again a little later", buttonsOn(bob), true)
	T.ok("Other on again", rowFor(bob, "Robe").other:IsEnabled())

	-- after the guard, Pass all asks first (tests-12-lootrights.lua), then takes every shown item
	f.passAll:Click()
	T.ok("Pass all asks in its place", f.ask:IsShown() and tostring(f.ask:GetText()):find("Pass on all 2 items - are you sure?", 1, true) ~= nil, f.ask:GetText())
	T.ok("no dialog", not (bob.env.XNRTConfirm and bob.env.XNRTConfirm:IsShown()))
	W.advance(0.6)
	f.yes:Click()
	T.check("Pass all: first item", answerOf(bob, u1, "Bob Ray"), "pass")
	T.check("Pass all: second item", answerOf(bob, u2, "Bob Ray"), "pass")
	T.check("the popup is closed", #rows(bob), 0)
	W.advance(3)
	T.check("Xn sees Bob's pass", answerOf(xn, u1, "Bob Ray"), "pass")
	-- the popup coming back is guarded again
	T.ok("Bob opens it again", B.ShowLootPopup(u1))
	T.check("guarded when it shows again", buttonsOn(bob), false)
	W.advance(0.6)
	rowFor(bob, "Robe").bis:Click()
	T.check("and then the click counts", answerOf(bob, u1, "Bob Ray"), "bis")
end)

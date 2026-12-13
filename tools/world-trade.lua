-- Additions to the stand-in world (tools/world.lua) for handing out loot: trade range, the trade window between two
-- players (InitiateTrade, TRADE_SHOW, UnitName("NPC"), picking up a bag item, ClickTradeButton, trade slots), and
-- finishing or cancelling a trade. Test tool only - never part of the addon.
--   W.far[name] = true      that player is out of trade range of everyone
--   W.trade                 the open trade {a = player, b = player, slots = {[name] = {[i] = bag item}}}
--   W.acceptTrade()         both sides accept: the items change bags; TRADE_CLOSED, then "Trade complete."
--   W.cancelTrade()         the trade window closes, nothing changes hands
--   W.takeOut(p, i)         p takes the item in trade slot i out again
--   W.give(p, id)           puts an item into a player's bags
W.ERR_TRADE_COMPLETE = "Trade complete."
W.far = {}
W.trades = 0

function W.give(p, id, count)
	p.bags[#p.bags + 1] = {id = id, count = count or 1}
end
local function partnerOf(p)
	local t = W.trade
	if not t then return nil end
	if t.a == p then return t.b end
	if t.b == p then return t.a end
	return nil
end
local function closeFrames(t)
	for _, q in ipairs({t.a, t.b}) do
		if q.env.TradeFrame then q.env.TradeFrame.shown = false end
		q.cursor = nil
		for _, b in ipairs(q.bags) do b.locked = nil end
	end
end
function W.cancelTrade()
	local t = W.trade
	if not t then return end
	W.trade = nil
	closeFrames(t)
	for _, q in ipairs({t.a, t.b}) do W.fire(q, "TRADE_CLOSED") end
end
function W.acceptTrade()
	local t = W.trade
	if not t then return end
	-- both press Accept (the items are still in the window)
	for _, q in ipairs({t.a, t.b}) do W.fire(q, "TRADE_ACCEPT_UPDATE", 1, 1) end
	W.trade = nil
	-- the items change bags
	for _, pair in ipairs({{t.a, t.b}, {t.b, t.a}}) do
		local from, to = pair[1], pair[2]
		for _, b in pairs(t.slots[from.name]) do
			for i, x in ipairs(from.bags) do if x == b then table.remove(from.bags, i) break end end
			b.locked = nil
			to.bags[#to.bags + 1] = b
		end
	end
	W.traded = W.traded or {}
	W.traded[#W.traded + 1] = t
	closeFrames(t)
	for _, q in ipairs({t.a, t.b}) do W.fire(q, "TRADE_CLOSED") end
	W.after(0.2, function()
		for _, q in ipairs({t.a, t.b}) do W.fire(q, "UI_INFO_MESSAGE", 0, W.ERR_TRADE_COMPLETE) end
	end)
end
-- a player takes the item in trade slot i out again
function W.takeOut(p, i)
	local side = W.trade and W.trade.slots[p.name]
	if side and side[i] then side[i].locked = nil side[i] = nil end
end
-- the items one side has put into the open trade: {itemID...} in slot order
function W.tradeItems(p)
	local out = {}
	local side = W.trade and W.trade.slots[p.name]
	for i = 1, 7 do if side and side[i] then out[#out + 1] = side[i].id end end
	return out
end

local newPlayer = W.newPlayer
function W.newPlayer(name, class, opts)
	local p = newPlayer(name, class, opts)
	local env = p.env
	env.ERR_TRADE_COMPLETE = W.ERR_TRADE_COMPLETE
	env.TradeFrame = p.New("Frame", "TradeFrame")
	env.TradeFrame.shown = false
	-- trade range (distance index 2)
	env.CheckInteractDistance = function(unit, index)
		local n = p.unitName(unit)
		if not n or n == p.name or not W.players[n] then return false end
		return not (W.far[n] or W.far[p.name])
	end
	-- the trade partner is the unit "NPC"
	local unitName = env.UnitName
	env.UnitName = function(u)
		if u == "NPC" or u == "npc" then
			local q = partnerOf(p)
			if not q then return nil end
			if W.regional then
				local first, surname = q.name:match("^(%S+) (.+)$")
				if first then return first, surname end
			end
			return W.short(q.name)
		end
		return unitName(u)
	end
	env.InitiateTrade = function(unit)
		local n = p.unitName(unit)
		local q = n and W.players[n]
		if not q or q == p or W.trade or not env.CheckInteractDistance(unit, 2) then return end
		W.trades = W.trades + 1
		W.trade = {a = p, b = q, slots = {[p.name] = {}, [q.name] = {}}}
		W.after(0.1, function()
			for _, x in ipairs({p, q}) do
				x.env.TradeFrame.shown = true
				W.fire(x, "TRADE_SHOW")
			end
		end)
	end
	env.CloseTrade = function() if partnerOf(p) then W.cancelTrade() end end
	-- the cursor: a bag item picked up
	env.ClearCursor = function() p.cursor = nil end
	env.CursorHasItem = function() return p.cursor ~= nil end
	env.C_Container.PickupContainerItem = function(bag, slot)
		local b = bag == 0 and p.bags[slot]
		if b and not b.locked then p.cursor = b end
	end
	local info = env.C_Container.GetContainerItemInfo
	env.C_Container.GetContainerItemInfo = function(bag, slot)
		local r = info(bag, slot)
		local b = bag == 0 and p.bags[slot]
		if r and b then r.isLocked = b.locked == true end
		return r
	end
	env.ClickTradeButton = function(i)
		local q = partnerOf(p)
		if not q or not p.cursor then return end
		local side = W.trade.slots[p.name]
		if side[i] then return end
		side[i] = p.cursor
		p.cursor.locked = true
		p.cursor = nil
		W.fire(p, "TRADE_PLAYER_ITEM_CHANGED", i)
		W.fire(q, "TRADE_TARGET_ITEM_CHANGED", i)
	end
	env.GetTradePlayerItemLink = function(i)
		local side = partnerOf(p) and W.trade.slots[p.name]
		local b = side and side[i]
		return b and W.link(b.id) or nil
	end
	env.GetTradePlayerItemInfo = function(i)
		local side = partnerOf(p) and W.trade.slots[p.name]
		local b = side and side[i]
		if b then local it = W.items[b.id] return it.name, nil, b.count, it.q, true end
	end
	-- an item the client has not seen yet: no data (the addon must cope)
	env.C_Item.RequestLoadItemDataByID = function() end
	return p
end

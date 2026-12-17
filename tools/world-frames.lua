-- Additions to the stand-in world (tools/world.lua) for where a window sits: anchors are remembered, a frame anchored
-- to UIParent knows its left / top edge on a 1280 x 768 screen (the game's coordinates: y counts up from the bottom),
-- and a window can be dragged like with the mouse. Test tool only - never part of the addon (tools/render.lua, loaded
-- after this in the browser preview, keeps anchors the same way).
--   W.drag(f, dx, dy)   presses on f, moves the mouse dx right / dy up, lets go (OnDragStart, OnDragStop). Like the
--                       client, StopMovingOrSizing anchors the moved window by its CENTER to UIParent.
--   W.reload(p)         p's /reload: a fresh copy of the addon with the same saved data (XNRTDB)
local Frame = W.Frame
W.SCREEN_W, W.SCREEN_H = 1280, 768

function Frame:SetPoint(point, rel, relPoint, x, y)
	if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
	if type(rel) == "string" then rel = self.owner.env[rel] end
	if type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
	self.points = self.points or {}
	for i, p in ipairs(self.points) do if p.point == point then table.remove(self.points, i) break end end
	table.insert(self.points, {point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0})
end
function Frame:ClearAllPoints() self.points = {} end
function Frame:GetNumPoints() return self.points and #self.points or 0 end
function Frame:GetPoint(i)
	local p = self.points and self.points[i or 1]
	if p then return p.point, p.rel, p.relPoint, p.x, p.y end
end

-- left and top edge of a frame with one anchor on UIParent (else 0, 0 like before)
local function edges(f)
	local root = f.owner and f.owner.env.UIParent
	if f == root then return 0, W.SCREEN_H end
	local p = f.points and f.points[1]
	if not p or #f.points ~= 1 then return 0, 0 end
	local rel = p.rel or f.parent
	if rel ~= root then return 0, 0 end
	local rp, pt = p.relPoint, p.point
	local ax = (rp:find("LEFT") and 0) or (rp:find("RIGHT") and W.SCREEN_W) or W.SCREEN_W / 2
	local ay = (rp:find("TOP") and W.SCREEN_H) or (rp:find("BOTTOM") and 0) or W.SCREEN_H / 2
	ax, ay = ax + p.x, ay + p.y
	local w, h = f.w or 0, f.h or 0
	local left = (pt:find("LEFT") and ax) or (pt:find("RIGHT") and ax - w) or ax - w / 2
	local top = (pt:find("TOP") and ay) or (pt:find("BOTTOM") and ay + h) or ay + h / 2
	return left, top
end
function Frame:GetLeft() local l = edges(self) return l end
function Frame:GetTop() local _, t = edges(self) return t end
function Frame:GetRight() local l = edges(self) return l + (self.w or 0) end
function Frame:GetBottom() local _, t = edges(self) return t - (self.h or 0) end

-- moving with the mouse
function Frame:StartMoving()
	local l, t = edges(self)
	self.moving = {l = l, t = t}
end
function Frame:StopMovingOrSizing()
	local m = self.moving
	if not m then return end
	self.moving = nil
	local w, h = self.w or 0, self.h or 0
	self.points = {{point = "CENTER", rel = self.owner.env.UIParent, relPoint = "CENTER",
		x = m.l + w / 2 - W.SCREEN_W / 2, y = m.t - h / 2 - W.SCREEN_H / 2}}
end
function W.drag(f, dx, dy)
	local start = f.scripts.OnDragStart
	if start then start(f, "LeftButton") end
	for _, x in ipairs(f.owner.frames) do
		if x.moving then x.moving.l, x.moving.t = x.moving.l + (dx or 0), x.moving.t + (dy or 0) end
	end
	local stop = f.scripts.OnDragStop
	if stop then stop(f) end
end

function W.reload(p)
	local db = p.env.XNRTDB
	p.online = false -- the old copy's timers stop
	for i, n in ipairs(W.order) do if n == p.name then table.remove(W.order, i) break end end
	return W.newPlayer(p.name, p.class, {db = db, guild = p.guild})
end

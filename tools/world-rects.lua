-- Additions to the stand-in world (tools/world.lua): where a frame sits when it is anchored to another frame (a button
-- inside the window), so windows that place themselves next to a button can be tested and shown in the preview.
-- GetLeft / GetRight / GetTop / GetBottom like in the game (y counts up from the bottom of the screen), and a screen
-- with a size. A frame without anchors answers 0 like before. Test tool only - never part of the addon.
local Frame = W.Frame

local function at(r, point)
	return (point:find("LEFT") and r.l) or (point:find("RIGHT") and r.r) or (r.l + r.r) / 2,
		(point:find("TOP") and r.t) or (point:find("BOTTOM") and r.b) or (r.t + r.b) / 2
end
local function rect(f, depth)
	local root = f.owner and f.owner.env.UIParent
	if f == root then return {l = 0, b = 0, r = W.SCREEN_W, t = W.SCREEN_H} end
	if depth > 40 or not f.points or #f.points == 0 then return nil end
	local l, r, t, b, cx, cy
	for _, p in ipairs(f.points) do
		local rel = p.rel or f.parent
		local a = rel and rect(rel, depth + 1)
		if not a then return nil end
		local x, y = at(a, p.relPoint)
		x, y = x + p.x, y + p.y
		if p.point:find("LEFT") then l = x elseif p.point:find("RIGHT") then r = x else cx = x end
		if p.point:find("TOP") then t = y elseif p.point:find("BOTTOM") then b = y else cy = y end
	end
	local w, h = f.w or 0, f.h or 0
	if not l then l = r and r - w or cx - w / 2 end
	if not t then t = b and b + h or cy + h / 2 end
	return {l = l, t = t, r = r or l + w, b = b or t - h}
end
W.rect = function(f) return rect(f, 0) end
function Frame:SetAllPoints(rel)
	self:ClearAllPoints()
	self:SetPoint("TOPLEFT", rel or self.parent, "TOPLEFT", 0, 0)
	self:SetPoint("BOTTOMRIGHT", rel or self.parent, "BOTTOMRIGHT", 0, 0)
end

function Frame:GetLeft() local r = rect(self, 0) return r and r.l or 0 end
function Frame:GetRight() local r = rect(self, 0) return r and r.r or 0 end
function Frame:GetTop() local r = rect(self, 0) return r and r.t or 0 end
function Frame:GetBottom() local r = rect(self, 0) return r and r.b or 0 end

local newPlayer = W.newPlayer
function W.newPlayer(...)
	local p = newPlayer(...)
	p.env.UIParent.w, p.env.UIParent.h = W.SCREEN_W, W.SCREEN_H
	return p
end

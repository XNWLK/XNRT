-- Drawing for the browser preview (web/): loaded after tools/world.lua, it makes the stand-in frames remember where they
-- are anchored, their colours, fonts and text, works out every visible region's place on the screen and hands a draw
-- list to web/preview.js. Clicks, typing and the mouse wheel come back through W.ui. Test / preview tool only.
local Frame = W.Frame

-- [[ remembering what the addon asks for ]]
local POINTS = {TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true}
function Frame:SetPoint(point, rel, relPoint, x, y)
	if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
	if type(rel) == "string" then rel = self.owner.env[rel] end
	if type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
	if not POINTS[point] then error("SetPoint: unknown point " .. tostring(point), 2) end
	self.points = self.points or {}
	for i, p in ipairs(self.points) do if p.point == point then table.remove(self.points, i) break end end
	table.insert(self.points, {point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0})
end
function Frame:ClearAllPoints() self.points = {} end
function Frame:SetAllPoints(rel)
	rel = rel or self.parent
	self.points = {{point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0}, {point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0}}
end
function Frame:GetNumPoints() return self.points and #self.points or 0 end
function Frame:GetPoint(i)
	local p = self.points and self.points[i or 1]
	if p then return p.point, p.rel, p.relPoint, p.x, p.y end
end
-- sizes set by the addon (the stand-in's defaults of 100 x 20 are not real sizes)
function Frame:SetSize(w, h) self.w, self.h, self.ew, self.eh = w, h, true, true end
function Frame:SetWidth(w) self.w, self.ew = w, true end
function Frame:SetHeight(h) self.h, self.eh = h, true end
function Frame:SetBackdrop(b) self.backdrop = b end
function Frame:SetBackdropColor(r, g, b, a) self.bg = {r, g, b, a or 1} end
function Frame:SetBackdropBorderColor(r, g, b, a) self.border = {r, g, b, a or 1} end
function Frame:SetColorTexture(r, g, b, a) self.color = {r, g, b, a or 1} end
function Frame:SetVertexColor(r, g, b, a) self.vertex = {r, g, b, a or 1} end
function Frame:SetTextColor(r, g, b, a) self.textColor = {r, g, b, a or 1} end
function Frame:SetJustifyH(j) self.justifyH = j end
function Frame:SetJustifyV(j) self.justifyV = j end
function Frame:SetFontObject(f) self.font = f end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetToplevel() end
function Frame:EnableMouse(on) self.mouse = on and true or false end
function Frame:EnableMouseWheel(on) self.wheel = on and true or false end
function Frame:SetScrollChild(c) self.scrollChild = c c.scrollParent = self end
function Frame:SetMultiLine(on) self.multi = on and true or false end
function Frame:SetWordWrap(on) self.wrap = on end
function Frame:SetHighlightTexture(t) self.highlight = t end
function Frame:SetFocus() W.focused = self end
function Frame:ClearFocus() if W.focused == self then W.focused = nil end end
function Frame:HasFocus() return W.focused == self end
function Frame:HighlightText() self.selectAll = true end
function Frame:CreateTexture(n, layer) local t = self.owner.New("Texture", n, self) t.layer = layer or "ARTWORK" return t end
function Frame:CreateFontString(n, layer, font) local t = self.owner.New("FontString", n, self) t.layer = layer or "OVERLAY" t.font = font return t end
function Frame:CreateMaskTexture(n) local t = self.owner.New("MaskTexture", n, self) t.layer = "ARTWORK" t.mask = true return t end
-- the tooltip
function Frame:SetOwner(owner) self.ttOwner = owner self.lines = {} end
function Frame:AddLine(text) self.lines = self.lines or {} self.lines[#self.lines + 1] = tostring(text) end
function Frame:SetHyperlink(link)
	self.lines = self.lines or {}
	local id = tonumber(tostring(link):match("item:(%d+)"))
	local it = id and W.items[id]
	self.lines[#self.lines + 1] = it and ("|cff" .. (({[3] = "0070dd", [4] = "a335ee", [5] = "ff8000"})[it.q] or "ffffff") .. it.name .. "|r") or tostring(link)
	self.lines[#self.lines + 1] = "|cff999999(the real tooltip shows the item's stats)|r"
end

-- [[ text size ]] a fair guess at the game's fonts: (size, width of an average letter)
local FONTS = {GameFontNormal = {12, 6.8, "gold"}, GameFontHighlight = {12, 6.8, "white"}, GameFontHighlightSmall = {10, 5.8, "white"},
	GameFontNormalSmall = {10, 5.8, "gold"}, GameFontNormalLarge = {16, 9.0, "gold"}, GameFontDisableSmall = {10, 5.8, "grey"},
	ChatFontNormal = {13, 7.0, "white"}}
W.FONTS = FONTS
local function plain(s)
	return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "WW"))
end
local function fontOf(f)
	if f.kind == "EditBox" then return FONTS.ChatFontNormal end
	if f.kind == "Button" then return FONTS.GameFontNormal end
	return FONTS[f.font or ""] or FONTS.GameFontHighlightSmall
end
local function textWidth(f)
	local font = fontOf(f)
	local most = 0
	for line in (plain(f.text) .. "\n"):gmatch("(.-)\n") do most = math.max(most, #line * font[2]) end
	return math.ceil(most)
end
local function textHeight(f, width)
	local font = fontOf(f)
	local lines = 0
	for line in (plain(f.text) .. "\n"):gmatch("(.-)\n") do
		local w = #line * font[2]
		if width and width > 0 and f.wrap ~= false then lines = lines + math.max(1, math.ceil(w / width)) else lines = lines + 1 end
	end
	return math.max(1, lines) * (font[1] + 3)
end
function Frame:GetStringWidth() return textWidth(self) end
function Frame:GetStringHeight() return textHeight(self, self.ew and self.w or nil) end

-- [[ where everything is ]]
local SCREEN_W, SCREEN_H = 1280, 760
local function anchorAt(r, point)
	local x = (point:find("LEFT") and r.l) or (point:find("RIGHT") and r.r) or (r.l + r.r) / 2
	local y = (point:find("TOP") and r.t) or (point:find("BOTTOM") and r.b) or (r.t + r.b) / 2
	return x, y
end
local function rectOf(f, memo, root)
	if memo[f] ~= nil then return memo[f] or nil end
	memo[f] = false -- guards against loops
	if f == root then
		local r = {l = 0, t = 0, r = SCREEN_W, b = SCREEN_H}
		memo[f] = r
		return r
	end
	local pts = f.points
	if (not pts or #pts == 0) and f.scrollParent then
		local sp = rectOf(f.scrollParent, memo, root)
		if not sp then return nil end
		local r = {l = sp.l, t = sp.t, r = sp.r, b = sp.b}
		memo[f] = r
		return r
	end
	if not pts or #pts == 0 then return nil end
	local l, r, t, b, cx, cy
	for _, p in ipairs(pts) do
		local rel = p.rel or f.parent or root
		local rr = rectOf(rel, memo, root)
		if rr then
			local ax, ay = anchorAt(rr, p.relPoint)
			ax, ay = ax + p.x, ay - p.y
			local pt = p.point
			if pt:find("LEFT") then l = ax elseif pt:find("RIGHT") then r = ax else cx = ax end
			if pt:find("TOP") then t = ay elseif pt:find("BOTTOM") then b = ay else cy = ay end
		end
	end
	local w, h = f.ew and f.w or nil, f.eh and f.h or nil
	if f.kind == "FontString" then
		if not w and not (l and r) then w = textWidth(f) end
		if not h and not (t and b) then h = textHeight(f, (l and r) and (r - l) or w) end
	elseif f.kind == "Texture" and not w and not (l and r) then
		w, h = 16, 16
	end
	w, h = w or 0, h or 0
	if l and r then elseif l then r = l + w elseif r then l = r - w elseif cx then l = cx - w / 2 r = l + w else return nil end
	if t and b then elseif t then b = t + h elseif b then t = b - h elseif cy then t = cy - h / 2 b = t + h else return nil end
	local rect = {l = l, t = t, r = r, b = b}
	memo[f] = rect
	return rect
end

local STRATA = {BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8}
local LAYER = {BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5}
local function strataOf(f)
	while f do if f.strata then return STRATA[f.strata] or 2 end f = f.parent end
	return 2
end
-- like the game: a frame without its own level sits one above its parent
local function levelOf(f, memo)
	if memo[f] then return memo[f] end
	local l = f.level or (f.parent and levelOf(f.parent, memo) + 1) or 0
	memo[f] = l
	return l
end
local function visible(f)
	while f do if not f.shown then return false end f = f.parent end
	return true
end

-- JSON
local function esc(s) return '"' .. tostring(s):gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end
local function rgba(c) if not c then return "null" end return string.format("[%.3f,%.3f,%.3f,%.3f]", c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1) end

-- the draw list of one player's screen
function W.render(p, sw, sh)
	SCREEN_W, SCREEN_H = sw or SCREEN_W, sh or SCREEN_H
	local root = p.env.UIParent
	local memo = {}
	local levels = {}
	local items = {}
	for _, f in ipairs(p.frames) do
		if f ~= root and f.kind ~= "MaskTexture" and f.layer ~= "HIGHLIGHT" and visible(f) and f.name ~= "Minimap" and f.parent ~= p.env.Minimap and f ~= p.env.Minimap then
			local r = rectOf(f, memo, root)
			if r and r.r - r.l > 0 and r.b - r.t > 0 then
				local isRegion = f.kind == "FontString" or f.kind == "Texture"
				local owner = isRegion and f.parent or f
				local s = strataOf(owner)
				local lvl = levelOf(owner, levels)
				local z = s * 1000000 + lvl * 1000 + (isRegion and (LAYER[f.layer] or 3) * 100 or 0) + (f.id % 100)
				local clickable = (f.kind == "Button" or f.kind == "CheckButton") and (f.scripts.OnClick ~= nil or f.template and f.template:find("Secure"))
				local item = {'"id":' .. f.id, '"k":' .. esc(f.kind), string.format('"x":%d,"y":%d,"w":%d,"h":%d', math.floor(r.l), math.floor(r.t), math.ceil(r.r - r.l), math.ceil(r.b - r.t)), '"z":' .. z}
				if f.text and f.kind ~= "Frame" then item[#item + 1] = '"text":' .. esc(f.text) end
				if f.kind == "FontString" then
					local font = fontOf(f)
					item[#item + 1] = '"fs":' .. font[1] .. ',"fc":' .. esc(font[3]) .. ',"jh":' .. esc(f.justifyH or "CENTER") .. ',"jv":' .. esc(f.justifyV or "MIDDLE")
					if f.textColor then item[#item + 1] = '"tc":' .. rgba(f.textColor) end
					-- one line unless the text has a width to wrap in (like the game)
					if f.wrap == false or not (f.ew or (f.points and #f.points >= 2)) then item[#item + 1] = '"nowrap":true' end
				end
				if f.bg then item[#item + 1] = '"bg":' .. rgba(f.bg) end
				if f.border and f.backdrop then item[#item + 1] = '"bd":' .. rgba(f.border) end
				if f.color then item[#item + 1] = '"color":' .. rgba(f.color) end
				if f.kind == "Texture" and f.texture and not f.color then item[#item + 1] = '"tex":' .. esc(f.texture) end
				if f.template then item[#item + 1] = '"tpl":' .. esc(f.template) end
				if f.kind == "CheckButton" then item[#item + 1] = '"checked":' .. tostring(f.checked == true) end
				if f.disabled then item[#item + 1] = '"off":true' end
				if clickable then item[#item + 1] = '"click":true' end
				if f.kind == "EditBox" then
					item[#item + 1] = '"edit":true,"multi":' .. tostring(f.multi == true) .. ',"value":' .. esc(f.text or "")
					if W.focused == f then item[#item + 1] = '"focus":true' end
				end
				if f.scripts.OnMouseWheel then item[#item + 1] = '"wheel":true' end
				if f.scripts.OnEnter then item[#item + 1] = '"hover":true' end
				if f.mouse or f.scripts.OnMouseDown then item[#item + 1] = '"block":true' end
				items[#items + 1] = "{" .. table.concat(item, ",") .. "}"
			end
		end
	end
	-- the tooltip
	local tt = p.env.GameTooltip
	local tip = "null"
	if tt.shown and tt.lines and #tt.lines > 0 and tt.ttOwner then
		local r = rectOf(tt.ttOwner, memo, root)
		if r then
			local lines = {}
			for _, l in ipairs(tt.lines) do lines[#lines + 1] = esc(l) end
			tip = string.format('{"x":%d,"y":%d,"lines":[%s]}', math.floor(r.r + 8), math.floor(r.t), table.concat(lines, ","))
		end
	end
	return '{"items":[' .. table.concat(items, ",") .. '],"tip":' .. tip .. "}"
end

-- [[ the mouse and keyboard ]]
local function frameById(p, id)
	for _, f in ipairs(p.frames) do if f.id == id then return f end end
end
local function call(f, script, ...)
	local s = f.scripts[script]
	if s then local ok, e = pcall(s, f, ...) if not ok then W.err(f.owner, e) end end
end
function W.ui(p, action, id, a)
	local f = id and frameById(p, id)
	if action == "click" and f then
		if f.disabled then return end
		if f.kind == "CheckButton" then f.checked = not f.checked end
		local ok, e = pcall(f.Click, f, a or "LeftButton")
		if not ok then W.err(p, e) end
	elseif action == "wheel" and f then
		local x = f
		while x and not x.scripts.OnMouseWheel do x = x.parent end
		if x then call(x, "OnMouseWheel", a) end
	elseif action == "enter" and f then call(f, "OnEnter")
	elseif action == "leave" and f then call(f, "OnLeave")
	elseif action == "text" and f then f.text = a call(f, "OnTextChanged", true)
	elseif action == "enterkey" and f then call(f, "OnEnterPressed")
	elseif action == "focus" and f then W.focused = f call(f, "OnEditFocusGained")
	elseif action == "blur" and f then if W.focused == f then W.focused = nil end call(f, "OnEditFocusLost")
	elseif action == "escape" then
		if f and f.kind == "EditBox" then call(f, "OnEscapePressed") return end
		-- Escape closes the newest shown window on the game's Escape list
		local list = p.env.UISpecialFrames
		for i = #list, 1, -1 do
			local w = p.env[list[i]]
			if w and w.shown then w:Hide() return end
		end
	end
end

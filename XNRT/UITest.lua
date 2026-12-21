-- TEMPORARY test tab: a made-up item drop to try the loot popup and assigning (Xn: "we will get rid of that tab once
-- everything works"). Test items are marked as tests and never count in the history.
local ADDON, X = ...
local K, UI = X.K, X.UI
local T = {}

local HELP = {
	"|cffffd100How to test handing out loot|r",
	"1. Be in a group with your second character (both need XNRT). You must be the raid leader (in a party: the party leader).",
	"    A raid assist can give out too once the raid leader ticks \"Assists can give out and assign\" in the Loot tab.",
	"2. Press \"Fake item drop\". A made-up epic item shows in the Loot tab - with or without a running log.",
	"3. In the Loot tab, click the item and press \"Give out\". The popup opens on every character with XNRT.",
	"4. On the second character answer BiS, Upgrade, Offspec, or type a text and press Other. Closing the popup = pass.",
	"    The answers show in the Loot tab for everyone. \"My answer\" in the Loot tab opens the popup again to change it.",
	"5. Press \"Assign\" and pick a player. The popups close and the winner shows in the Raid tab of everyone who logs.",
	"6. A test item is not in your bags, so no trade opens. Test items never count in the history.",
	"    \"Clear test items\" removes them from your logs and lists (each character clears its own).",
}

local function build(p)
	local drop = K.Button(p, "Fake item drop", 140, 24, function()
		local item = X.FakeDrop()
		if item then X.Print("test item added to the Loot tab: " .. X.ItemText({name = item.name or item.n, q = 4})) end
	end)
	drop:SetPoint("TOPLEFT", 10, -10)
	K.Tooltip(drop, "Fake item drop", "Adds a made-up epic item to the Loot tab, to try Give out and Assign.")
	local clear = K.Button(p, "Clear test items", 140, 24, function()
		local n = X.ClearTestLoot()
		X.Print(n .. " test item" .. (n == 1 and "" or "s") .. " removed")
	end)
	clear:SetPoint("LEFT", drop, "RIGHT", 8, 0)
	local open = K.Button(p, "Open the Loot tab", 140, 24, function() UI.Select("loot") end)
	open:SetPoint("LEFT", clear, "RIGHT", 8, 0)
	T.count = K.Label(p, "", "GameFontHighlightSmall")
	T.count:SetPoint("TOPLEFT", 12, -44)
	local y = -74
	for _, line in ipairs(HELP) do
		local l = K.Label(p, line, "GameFontHighlightSmall")
		l:SetPoint("TOPLEFT", 12, y)
		l:SetWidth(850)
		y = y - 18
	end
end

local function refresh()
	local n = 0
	for _, r in ipairs(X.LootRows()) do if X.LootView(r).test then n = n + 1 end end
	T.count:SetText("Test items in the Loot tab now: " .. n .. "     You can give out and assign: " ..
		(X.CanGiveLoot() and "|cff33ff33yes|r" or ("|cffff7777no|r |cff999999(only " .. X.LootGiversText() .. ")|r")))
end

UI.AddTab("test", "Test", build, refresh)

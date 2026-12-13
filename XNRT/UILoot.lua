-- The Loot tab and the loot popup. Being rebuilt for 0.3.
local ADDON, X = ...
local K, UI = X.K, X.UI
UI.AddTab("loot", "Loot", function(p) K.Label(p, "Loot - coming in 0.3"):SetPoint("TOPLEFT", 10, -10) end, function() end)

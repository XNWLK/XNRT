-- TEMPORARY test tab: a made-up item drop to try the loot popup and assigning. Being built for 0.3.
local ADDON, X = ...
local K, UI = X.K, X.UI
UI.AddTab("test", "Test", function(p) K.Label(p, "Test - coming in 0.3"):SetPoint("TOPLEFT", 10, -10) end, function() end)

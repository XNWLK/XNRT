-- The Team tab. Being rebuilt for 0.3.
local ADDON, X = ...
local K, UI = X.K, X.UI
UI.AddTab("team", "Team", function(p) K.Label(p, "Team - coming in 0.3"):SetPoint("TOPLEFT", 10, -10) end, function() end)

-- TEMPORARY during the 0.3 rebuild: stand-ins for functions of the old shared teams, so files not rebuilt yet still
-- load and do nothing harmful. Each part removes its uses; this file goes before the release.
local ADDON, X = ...
local function none() return nil end
local function empty() return {} end
X.Team = none
X.Doc = none
X.EditDoc = function() return false end
X.DocKeys = empty
X.IsLead = function() return false end
X.CanEdit = function() return false end
X.MyRole = function() return "raider" end
X.Role = function() return "raider" end
X.Members = empty
X.MainOf = function(n) return n end
X.AltsOf = empty
X.IsRecorder = function() return false end
X.Recorder = none
X.CurrentLog = none
X.ShareDoc = none
X.Want = none
X.SummonList = empty
X.RaidList = empty
X.ReservedInLoot = empty
X.Signups = empty

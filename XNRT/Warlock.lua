-- Warlock helpers: the summon list. Raiders press "Need a summon" (or type /xnrt summon); players who are not in the
-- raid's zone show up as "maybe" by themselves. Warlocks, leaders and officers see the list; a warlock clicks a name to
-- target that player and start Ritual of Summoning (a secure macro button, set up outside combat).
-- Soulstone and curse assignments are rows on the Assignments page ("Soulstone", "Curse of the Elements" ...).
local ADDON, X = ...

X.summons = {} -- [name] = {t = time asked, asked = true}

function X.AskSummon(need)
	if not X.GroupChannel() then X.Print("you are not in a group") return end
	X.Send({k = "SU", need = need and true or false}, nil, 1)
	if need then X.summons[X.Me()] = {t = GetTime(), asked = true} else X.summons[X.Me()] = nil end
	X.Fire("XNRT_SUMMONS")
	X.Print(need and "you asked for a summon" or "summon request taken back")
end
X.commHandlers.SU = function(msg, sender)
	if not X.InMyGroup(sender) then return end
	if msg.need then X.summons[sender] = {t = GetTime(), asked = true} else X.summons[sender] = nil end
	X.Fire("XNRT_SUMMONS")
	if msg.need and (select(2, UnitClass("player")) == "WARLOCK") then
		X.Print(X.Short(sender) .. " needs a summon")
	end
end
-- the summon list: asked first, then players in another zone
function X.SummonList()
	local myZone = nil
	local raid = X.Raid()
	for _, m in ipairs(raid) do if m.name == X.Me() then myZone = m.zone end end
	local out = {}
	for _, m in ipairs(raid) do
		local s = X.summons[m.name]
		if s and m.zone and myZone and m.zone == myZone and GetTime() - s.t > 30 then
			-- arrived: forget the request
			X.summons[m.name] = nil
			s = nil
		end
		-- the unit token (raid5, party2) targets the player without typing a "First Last" name
		local unit = m.unit or ("raid" .. m.index)
		if s then
			out[#out + 1] = {name = m.name, class = m.class, asked = true, zone = m.zone, t = s.t, unit = unit}
		elseif m.online and myZone and m.zone and m.zone ~= myZone then
			out[#out + 1] = {name = m.name, class = m.class, asked = false, zone = m.zone, unit = unit}
		end
	end
	table.sort(out, function(a, b)
		if a.asked ~= b.asked then return a.asked end
		if a.asked then return a.t < b.t end
		return a.name < b.name
	end)
	return out
end
function X.ClearSummon(name)
	X.summons[name] = nil
	X.Fire("XNRT_SUMMONS")
end
X.On("GROUP_ROSTER_UPDATE", function()
	for name in pairs(X.summons) do if not X.InMyGroup(name) then X.summons[name] = nil end end
end)

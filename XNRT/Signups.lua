-- Sign-ups: read from an in-game calendar event, or pasted (a Discord sign-up list, a spreadsheet column, one name per
-- line). Document "signup" = {title, source, when, list = {{name, class, status, note}}}; status: yes / maybe / bench / no.
-- Invites: the sign-ups or a layout with one click, and "inv" whispers while outside instances.
local ADDON, X = ...

X.STATUS_TEXT = {yes = "|cff33ff33yes|r", maybe = "|cffffd100maybe|r", bench = "|cff66aaffbench|r", no = "|cffff5555no|r", ["?"] = "|cff999999no answer|r"}

-- [[ calendar ]]
-- guild events and invites of the next 14 days: {{title, offset, day, index, hour, minute, month}}
function X.CalendarEvents()
	local out = {}
	if not C_Calendar or not C_Calendar.GetNumDayEvents then return out end
	pcall(C_Calendar.OpenCalendar)
	local now = C_DateAndTime.GetCurrentCalendarTime()
	if not now then return out end
	local offset, day = 0, now.monthDay
	for _ = 1, 15 do
		local info = C_Calendar.GetMonthInfo(offset)
		if not info then break end
		if day > info.numDays then offset, day = offset + 1, 1 info = C_Calendar.GetMonthInfo(offset) end
		local n = X.Try(C_Calendar.GetNumDayEvents, offset, day) or 0
		for i = 1, n do
			local e = X.Try(C_Calendar.GetDayEvent, offset, day, i)
			if e and e.calendarType ~= "HOLIDAY" and e.calendarType ~= "RAID_LOCKOUT" and e.calendarType ~= "RAID_RESET" then
				local st = e.startTime or {}
				out[#out + 1] = {title = e.title or "?", offset = offset, day = day, index = i, hour = st.hour or 0,
					minute = st.minute or 0, month = st.month or info.month}
			end
		end
		day = day + 1
	end
	return out
end

local STATUS_FROM_CALENDAR = {}
local function calendarStatus(s)
	local E = Enum and Enum.CalendarStatus
	if not E then return "?" end
	if s == E.Available or s == E.Confirmed or s == E.Signedup then return "yes" end
	if s == E.Tentative then return "maybe" end
	if s == E.Standby then return "bench" end
	if s == E.Declined or s == E.Out then return "no" end
	return "?"
end

local waitingEvent
-- opens a calendar event and turns its invites into the sign-up list
function X.ImportCalendarEvent(event)
	local team = X.Team()
	if not team or not X.CanEdit(team, "signup") then X.Print("only leaders and officers can change sign-ups") return false end
	waitingEvent = event
	if not C_Calendar.OpenEvent(event.offset, event.day, event.index) then waitingEvent = nil return false end
	return true
end
X.On("CALENDAR_OPEN_EVENT", function()
	local event = waitingEvent
	if not event then return end
	waitingEvent = nil
	local list = {}
	for i = 1, (C_Calendar.GetNumInvites() or 0) do
		local v = X.Try(C_Calendar.EventGetInvite, i)
		if v and v.name then
			list[#list + 1] = {name = X.Full(v.name), class = v.classFilename, status = calendarStatus(v.inviteStatus)}
		end
	end
	local team = X.Team()
	X.EditDoc(team, "signup", function(d)
		d.title = event.title
		d.source = "calendar"
		d.when = string.format("%02d/%02d %02d:%02d", event.month or 0, event.day, event.hour, event.minute)
		d.list = list
	end)
	X.Print("sign-ups read from the calendar: " .. #list .. " players")
end)

-- [[ pasted text ]] every line: a name, maybe a class word, maybe a status word ("bench", "tentative", "late", "absent")
local STATUS_WORDS = {yes = "yes", accepted = "yes", confirmed = "yes", signed = "yes", maybe = "maybe", tentative = "maybe",
	late = "maybe", bench = "bench", standby = "bench", no = "no", absent = "no", declined = "no", out = "no"}
local ROLE_WORDS = {tank = true, tanks = true, heal = true, heals = true, healer = true, dps = true, melee = true, ranged = true,
	caster = true, alt = true, main = true, mt = true, ot = true}
local function capital(w) return w:sub(1, 1):upper() .. w:sub(2) end
-- one line -> name, class, status. A name is one or two words next to each other ("Ann", "John Hank"); class, status
-- and role words around it are understood and left out of the name
function X.ParseSignupLine(line)
	local nameWords, class, status = {}, nil, nil
	local open = true -- still taking words into the name
	for word in line:gmatch("[%a\128-\255][%w\128-\255']*") do
		local lw = word:lower()
		if X.ClassFromWord(lw) and not class then class = X.ClassFromWord(lw) if #nameWords > 0 then open = false end
		elseif STATUS_WORDS[lw] and not status then status = STATUS_WORDS[lw] if #nameWords > 0 then open = false end
		elseif ROLE_WORDS[lw] then if #nameWords > 0 then open = false end
		elseif open and #nameWords < 2 and #word >= 2 then nameWords[#nameWords + 1] = capital(lw)
		elseif #nameWords > 0 then open = false end
	end
	if #nameWords == 0 then return nil end
	return table.concat(nameWords, " "), class, status
end
function X.ParseSignupText(text)
	local list, seen = {}, {}
	for line in (text or ""):gmatch("[^\r\n]+") do
		local name, class, status = X.ParseSignupLine(line:gsub("%-%s", " "))
		if name then
			name = X.Full(name)
			if not seen[name] then
				seen[name] = true
				list[#list + 1] = {name = name, class = class or X.ClassOf(name), status = status or "yes"}
			end
		end
	end
	return list
end
function X.ImportSignupText(text, title)
	local team = X.Team()
	if not team or not X.CanEdit(team, "signup") then X.Print("only leaders and officers can change sign-ups") return false end
	local list = X.ParseSignupText(text)
	X.EditDoc(team, "signup", function(d)
		d.title = title or "Pasted sign-ups"
		d.source = "paste"
		d.when = date("%m/%d %H:%M")
		d.list = list
	end)
	return #list
end
function X.Signups(team)
	return X.Doc(team or X.Team(), "signup")
end
function X.SetSignupStatus(team, name, status)
	return X.EditDoc(team, "signup", function(d)
		for _, s in ipairs(d.list or {}) do if s.name == name then s.status = status return end end
		d.list = d.list or {}
		d.list[#d.list + 1] = {name = name, class = X.ClassOf(name), status = status}
	end)
end
-- names of the sign-ups with these statuses
function X.SignupNames(statuses)
	local out = {}
	local s = X.Signups()
	for _, v in ipairs(s and s.list or {}) do
		if statuses[v.status] then out[#out + 1] = v.name end
	end
	return out
end

-- [[ invites ]] the first four into a party, then the party becomes a raid and the rest follow
local inviting = nil
local function inviteNext()
	if not inviting then return end
	if #inviting == 0 then inviting = nil X.Fire("XNRT_INVITES") return end
	local inGroup = X.GroupNames()
	local size = math.max(1, #inGroup)
	if not IsInRaid() and IsInGroup() and size >= 2 then
		C_PartyInfo.ConvertToRaid()
		X.After(0.6, inviteNext)
		return
	end
	if not IsInRaid() and size + (inviting.sent or 0) >= 5 then X.After(1, inviteNext) inviting.waits = (inviting.waits or 0) + 1 if inviting.waits > 20 then inviting = nil end return end
	local name = table.remove(inviting, 1)
	if not X.InMyGroup(name) and name ~= X.Me() then
		C_PartyInfo.InviteUnit(X.Short(name))
		inviting.sent = (inviting.sent or 0) + 1
	end
	X.After(0.3, inviteNext)
end
function X.InviteNames(names)
	inviting = {}
	for _, n in ipairs(names) do if n ~= X.Me() and not X.InMyGroup(n) then inviting[#inviting + 1] = n end end
	local count = #inviting
	X.Print("inviting " .. count .. " players")
	inviteNext()
	return count
end
X.On("GROUP_ROSTER_UPDATE", function() if inviting then inviting.sent = 0 end end)

-- "inv" whispers (outside instances whispers are readable; inside they are hidden from addons)
X.On("CHAT_MSG_WHISPER", function(text, sender)
	local s = X.S().invite
	if not s.enabled or X.IsSecret(text) or X.IsSecret(sender) then return end
	if X.Trim(text):lower() ~= (s.keyword or "inv"):lower() then return end
	local name = X.Full(sender)
	if not name or X.InMyGroup(name) then return end
	if IsInGroup() and not X.HasRaidPower() then return end
	if s.who == "guild" and not (C_GuildInfo.MemberExistsByName and C_GuildInfo.MemberExistsByName(X.Short(name))) then return end
	if s.who == "signups" then
		local found = false
		local list = X.Signups() and X.Signups().list or {}
		for _, v in ipairs(list) do if v.name == name then found = true end end
		if not found then return end
	end
	if not IsInRaid() and IsInGroup() and #X.GroupNames() >= 5 then C_PartyInfo.ConvertToRaid() end
	C_PartyInfo.InviteUnit(X.Short(name))
end)

-- Forever Rank Planner
-- Copyright (C) 2026 AddonsByFranny
-- Licensed under the GNU General Public License v3. See LICENSE.
--
-- Game-facing layer: reads currencies and the rank track, records matches,
-- tracks session and weekly gains, shares progress with your group and owns
-- the saved variables. Every game API call is feature-detected and wrapped,
-- because WoW: Forever's API is still changing between beta builds.

local ADDON_NAME, ns = ...
local D, P, L = ns.Data, ns.Planner, ns.L

local Core = CreateFrame("Frame")
ns.Core = Core

local floor, max, min, format = math.floor, math.max, math.min, string.format
local time = time

local COMM_PREFIX = "FRP1"
local HISTORY_LIMIT = 200
local PEER_TTL = 3600

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) and true or false
end

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
    return nil
end

local function num(value)
    if value == nil or isSecret(value) then return nil end
    return tonumber(value)
end

function ns.Fmt(value)
    value = floor((tonumber(value) or 0) + 0.5)
    if BreakUpLargeNumbers then
        local ok, text = pcall(BreakUpLargeNumbers, value)
        if ok and text then return text end
    end
    local text = tostring(math.abs(value))
    local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    formatted = formatted:gsub("^,", "")
    return (value < 0 and "-" or "") .. formatted
end

function ns.Duration(seconds)
    seconds = floor(tonumber(seconds) or 0)
    if seconds < 60 then return format(L["%ds"], seconds) end
    local minutes = floor(seconds / 60)
    if minutes < 60 then return format(L["%dm"], minutes) end
    return format(L["%dh %02dm"], floor(minutes / 60), minutes % 60)
end

local PREFIX = "|cffe8b923Forever Rank Planner|r: "

function ns.Print(message)
    local frame = DEFAULT_CHAT_FRAME or ChatFrame1
    if frame then frame:AddMessage(PREFIX .. tostring(message)) end
end

function ns.Alert(message)
    if RaidNotice_AddMessage and RaidWarningFrame then
        local color = (ChatTypeInfo and ChatTypeInfo.RAID_WARNING) or { r = 1, g = 0.82, b = 0 }
        pcall(RaidNotice_AddMessage, RaidWarningFrame, message, color)
    end
    ns.Print(message)
    if Core.db and Core.db.settings.alertSound and PlaySound and SOUNDKIT then
        local sound = SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK
        if sound then pcall(PlaySound, sound) end
    end
end

local function copyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then target[key] = {} end
            copyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
    return target
end

local function playerKey()
    local name = UnitName("player")
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName and GetRealmName() or ""
    return (name or "?") .. "-" .. (realm or "")
end

-- The character name without any realm or server suffix ("Name-Realm", "Name Realm").
-- Character names never contain spaces or hyphens, so the first word is the name.
local function baseName(name)
    if type(name) ~= "string" or isSecret(name) then return nil end
    return name:match("^([^%-%s]+)")
end
ns.BaseName = baseName
ns.PlayerKey = function() return playerKey() end

local function myGUID()
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) ~= "string" or isSecret(guid) then return "" end
    return guid
end

-- True when an addon message came from this character. The game echoes your own
-- party and guild messages back to you, and the sender name it reports can carry a
-- realm or server suffix, so both the GUID and the bare name are checked.
local function isMe(sender, guid)
    if guid and guid ~= "" and guid == myGUID() then return true end
    local me = UnitName("player")
    return me ~= nil and baseName(sender) == me
end

local function isMarkName(name)
    if type(name) ~= "string" or isSecret(name) then return false end
    local lower = name:lower()
    for _, word in ipairs(D.MARK_WORDS) do
        if lower:find(word, 1, true) then return true end
    end
    return false
end

local function markKeyForName(name)
    if type(name) ~= "string" or isSecret(name) then return nil end
    local lower = name:lower()
    for _, mark in ipairs(D.MARKS) do
        for _, keyword in ipairs(mark.keywords) do
            if lower:find(keyword, 1, true) then return mark.key end
        end
    end
    return nil
end

-- Rank titles in the player's language, read from the game's own title list.
-- English clients keep the titles in Data.lua.
function ns.LocalizeTitles()
    if ns.LOCALE == "enUS" or ns.LOCALE == "enGB" or not GetTitleName then return end
    local names = {}
    for rank = 1, D.MAX_RANK do
        for faction, first in pairs(D.TITLE_IDS) do
            local title = safe(GetTitleName, first + rank - 1)
            if type(title) ~= "string" or isSecret(title) then return end
            title = title:gsub("^%s+", ""):gsub("%s+$", "")
            if title == "" then return end
            names[rank] = names[rank] or {}
            names[rank][faction] = title
        end
    end
    for rank, pair in pairs(names) do
        D.RANKS[rank].alliance = pair.Alliance
        D.RANKS[rank].horde = pair.Horde
    end
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------

local DEFAULTS = {
    settings = {
        showMini = true,
        lockFrames = false,
        honorWarn = true,
        honorWarnFraction = 0.85,
        rankUpAlert = true,
        alertSound = true,
        shareWithGroup = true,
        shareWithGuild = true,
        tooltip = true,
        showMinimap = true,
        minimapAngle = 215,
        screenshotOnRankUp = false,
        scale = 1,
        weeklySummary = true,
        seasonStart = D.DEFAULT_SEASON_START,
        rateWindow = 20,
    },
    chars = {},
    positions = {},
    guilds = {},
    markItemIDs = {},
}

local CHAR_DEFAULTS = {
    target = 14,
    history = {},
    gear = { picks = {}, owned = {}, elite = {} },
    best = { rank = 0, total = 0 },
    weekly = { resetAt = 0, honor = 0, matches = 0 },
    lastCap = 0,
}

---------------------------------------------------------------------------
-- Reading the game
---------------------------------------------------------------------------

-- The currency list is indexed once and re-read only when its size changes (a new
-- currency, or a header opened or closed). Each refresh then reads a few known rows
-- instead of walking the whole list, which matters in battlegrounds where currency
-- events fire on every honorable kill.
local listCache = { size = -1, byName = {}, marks = {} }

local function rebuildCurrencyList(size)
    local byName, marks = {}, {}
    for index = 1, size do
        local info = safe(C_CurrencyInfo.GetCurrencyListInfo, index)
        if type(info) == "table" and not info.isHeader and type(info.name) == "string" and not isSecret(info.name) then
            byName[info.name] = index
            if isMarkName(info.name) then
                local key = markKeyForName(info.name)
                if key and not marks[key] then marks[key] = { index = index, name = info.name } end
            end
        end
    end
    listCache = { size = size, byName = byName, marks = marks }
end

local function currencyListReady()
    if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListInfo) then return false end
    local size = safe(C_CurrencyInfo.GetCurrencyListSize) or 0
    if size ~= listCache.size then rebuildCurrencyList(size) end
    return true
end

-- Reads one cached row; if the row moved, the list is rebuilt on the next read.
local function listRow(index, expectedName)
    local info = safe(C_CurrencyInfo.GetCurrencyListInfo, index)
    if type(info) == "table" and info.name == expectedName then return info end
    listCache.size = -1
    return nil
end

local function currencyByName(names)
    if not currencyListReady() then return nil end
    for _, wanted in ipairs(names) do
        local index = listCache.byName[wanted]
        if index then
            local info = listRow(index, wanted)
            if info then return info end
        end
    end
    return nil
end

local function readCurrency(id, names)
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and id then
        local info = safe(C_CurrencyInfo.GetCurrencyInfo, id)
        if type(info) == "table" and type(info.name) == "string" and info.name ~= "" and num(info.quantity) then
            return info, "id"
        end
    end
    if names then
        local info = currencyByName(names)
        if info and num(info.quantity) then return info, "name" end
    end
    return nil, nil
end

local function readRenown()
    if C_MajorFactions and C_MajorFactions.GetMajorFactionData then
        local data = safe(C_MajorFactions.GetMajorFactionData, D.RANK_FACTION)
        if type(data) == "table" and num(data.renownLevel) then
            return num(data.renownLevel), num(data.renownReputationEarned), num(data.renownLevelThreshold)
        end
    end
    return nil
end

local function itemCount(itemID)
    if C_Item and C_Item.GetItemCount then
        return num(safe(C_Item.GetItemCount, itemID, true)) or 0
    end
    if GetItemCount then return num(safe(GetItemCount, itemID, true)) or 0 end
    return 0
end

-- Counts Marks of Honor from cached currency rows, known item ids (including ids
-- learned from earlier bag scans) and the last bag scan.
function Core:ScanMarks()
    local marks = {}
    for _, mark in ipairs(D.MARKS) do marks[mark.key] = 0 end

    if currencyListReady() then
        for key, row in pairs(listCache.marks) do
            local info = listRow(row.index, row.name)
            if info then marks[key] = max(marks[key] or 0, num(info.quantity) or 0) end
        end
    end
    for key, itemID in pairs(D.MARK_ITEMS or {}) do
        marks[key] = max(marks[key] or 0, itemCount(itemID))
    end
    for key, itemID in pairs(self.markItemIDs or {}) do
        marks[key] = max(marks[key] or 0, itemCount(itemID))
    end
    for key, count in pairs(self.bagMarks or {}) do
        -- Once a Mark's item id is known, its live item count (bags and bank) is used
        -- instead: the bag scan stops then, and its old count would hide Marks you spend.
        local known = (D.MARK_ITEMS and D.MARK_ITEMS[key]) or (self.markItemIDs and self.markItemIDs[key])
        if not known then marks[key] = max(marks[key] or 0, count) end
    end

    self.marks = marks
    return marks
end

-- Bag scan for Marks by name, for marks without a known item id (Darkspear Islands,
-- or any mark Forever gives a new id). Runs when bags change, at most every 2 seconds,
-- and stops once every mark has a known source.
function Core:ScanBags(force)
    self.markItemIDs = self.markItemIDs or {}
    local missing = false
    for _, mark in ipairs(D.MARKS) do
        local known = (D.MARK_ITEMS and D.MARK_ITEMS[mark.key]) or self.markItemIDs[mark.key] or listCache.marks[mark.key]
        if not known then missing = true end
    end
    if not missing and not force then return self.bagMarks end

    local now = GetTime and GetTime() or time()
    if not force and self.lastBagScan and now - self.lastBagScan < 2 then
        if not self.bagScanQueued and C_Timer and C_Timer.After then
            self.bagScanQueued = true
            C_Timer.After(2, function()
                self.bagScanQueued = false
                self:ScanBags()
                self:RequestRefresh()
            end)
        end
        return self.bagMarks
    end
    self.lastBagScan = now

    local fromBags = {}
    if C_Container and C_Container.GetContainerNumSlots then
        local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
        for bag = 0, lastBag do
            local slots = safe(C_Container.GetContainerNumSlots, bag) or 0
            for slot = 1, slots do
                local info = safe(C_Container.GetContainerItemInfo, bag, slot)
                if type(info) == "table" then
                    local name = info.itemName
                    if (not name or isSecret(name)) and info.hyperlink and not isSecret(info.hyperlink) then
                        name = info.hyperlink:match("%[(.-)%]")
                    end
                    if isMarkName(name) then
                        local key = markKeyForName(name)
                        if key then
                            fromBags[key] = (fromBags[key] or 0) + (num(info.stackCount) or 1)
                            local itemID = num(info.itemID)
                            if itemID then self.markItemIDs[key] = itemID end
                        end
                    end
                end
            end
        end
    end
    self.bagMarks = fromBags
    return fromBags
end

---------------------------------------------------------------------------
-- Battleground reputations
---------------------------------------------------------------------------

-- One faction's standing by id: { id, name, standing (4 Neutral .. 8 Exalted),
-- value (reputation from the start of Neutral), next (threshold of the next standing) }.
local function repByID(id)
    if not id then return nil end
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        if ok and type(d) == "table" and type(d.name) == "string" and not isSecret(d.name)
            and num(d.reaction) and num(d.currentStanding) then
            return { id = id, name = d.name, standing = num(d.reaction),
                     value = num(d.currentStanding), next = num(d.nextReactionThreshold) }
        end
    end
    if GetFactionInfoByID then
        local ok, name, _, standing, _, barMax, barValue = pcall(GetFactionInfoByID, id)
        if ok and type(name) == "string" and not isSecret(name) and num(standing) and num(barValue) then
            return { id = id, name = name, standing = num(standing), value = num(barValue), next = num(barMax) }
        end
    end
    return nil
end

local function nameMatches(name, info)
    if type(name) ~= "string" or isSecret(name) then return false end
    local lower = name:lower()
    for _, word in ipairs(info.keywords or {}) do
        if lower:find(word:lower(), 1, true) then return true end
    end
    return false
end

-- Faction id by name from the reputation list (only expanded headers are listed).
local function findFactionID(info)
    if C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex then
        local count = num(safe(C_Reputation.GetNumFactions)) or 0
        for i = 1, count do
            local d = safe(C_Reputation.GetFactionDataByIndex, i)
            local id = type(d) == "table" and num(d.factionID)
            if id and not isSecret(d.isHeader) and not d.isHeader and not (info.skip and info.skip[id])
                and nameMatches(d.name, info) then
                return id
            end
        end
    elseif GetNumFactions and GetFactionInfo then
        local count = num(safe(GetNumFactions)) or 0
        for i = 1, count do
            local ok, name, _, _, _, _, _, _, _, isHeader, _, _, _, _, id = pcall(GetFactionInfo, i)
            id = ok and num(id)
            if id and not isSecret(isHeader) and not isHeader and not (info.skip and info.skip[id]) and nameMatches(name, info) then
                return id
            end
        end
    end
    return nil
end

-- Standing with each battleground's faction for the player's side, keyed by Mark key.
function Core:ReadBGReps(faction)
    local out = {}
    if faction ~= "Alliance" and faction ~= "Horde" then return out end
    self.db.factionIDs = self.db.factionIDs or {}
    local now = time()
    for key, sides in pairs(D.BG_FACTIONS) do
        local info = sides[faction]
        local slot = key .. faction
        local rep = repByID(self.db.factionIDs[slot] or info.id)
        if not rep and (not self.repScanAt or now - self.repScanAt > 60) then
            local id = findFactionID(info)
            if id then
                self.db.factionIDs[slot] = id
                rep = repByID(id)
            end
        end
        out[key] = rep
    end
    if not out.DI then self.repScanAt = now end -- the new faction may not be listed yet
    return out
end

---------------------------------------------------------------------------
-- Call to Arms (battleground holiday week)
---------------------------------------------------------------------------

local function calendarTime(t)
    if type(t) ~= "table" then return nil end
    local year, month, day = num(t.year), num(t.month), num(t.monthDay)
    if not (year and month and day) then return nil end
    return time({ year = year, month = month, day = day, hour = num(t.hour) or 0, min = num(t.minute) or 0, sec = 0 })
end

local function bgKeyFromText(title)
    if type(title) ~= "string" or isSecret(title) then return nil end
    local lower = title:lower()
    for _, entry in ipairs(D.BATTLEGROUND_KEYWORDS) do
        if lower:find(entry.keyword:lower(), 1, true) or title:find(entry.keyword, 1, true) then return entry.key end
    end
    return nil
end

-- This week's Call to Arms from today's calendar holidays: { key, title, endsAt } or nil.
-- Inside a battleground the game hides calendar events from addons (secret values,
-- which can't even be compared); then the second value is true and nothing is read.
local function ctaFromCalendar()
    if not (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent and C_DateAndTime
            and C_DateAndTime.GetCurrentCalendarTime) then return nil end
    local today = safe(C_DateAndTime.GetCurrentCalendarTime)
    if type(today) ~= "table" or not today.monthDay then return nil end
    local offset = 0
    local shown = C_Calendar.GetMonthInfo and safe(C_Calendar.GetMonthInfo, 0)
    if type(shown) == "table" and shown.year and shown.month then
        offset = (today.year - shown.year) * 12 + (today.month - shown.month) -- the calendar may show another month
    end
    local count = num(safe(C_Calendar.GetNumDayEvents, offset, today.monthDay)) or 0
    for i = 1, count do
        local e = safe(C_Calendar.GetDayEvent, offset, today.monthDay, i)
        if type(e) == "table" and (isSecret(e.title) or isSecret(e.calendarType)) then
            return nil, true
        end
        if type(e) == "table" and (e.calendarType == nil or e.calendarType == "HOLIDAY") then
            local key = bgKeyFromText(e.title)
            if key and key ~= "AV" then
                return { key = key, title = e.title, endsAt = calendarTime(e.endTime) }
            end
        end
    end
    return nil
end

-- This week's Call to Arms: from the calendar, or else the rotation continued from the
-- last one the calendar showed. { key, title?, endsAt?, source = "calendar"|"rotation" }.
function Core:ReadCallToArms(seasonWeek, nextReset)
    local now = time()
    if self.ctaCache and self.ctaCache.expires > now then return self.ctaCache.value end
    local cta, hidden = ctaFromCalendar()
    if hidden and self.ctaCache then
        -- In a battleground: keep what the calendar showed before, and look again in a minute.
        self.ctaCache.expires = now + 60
        return self.ctaCache.value
    end
    if cta then
        cta.source = "calendar"
        if (seasonWeek or 0) > 0 then self.db.cta = { key = cta.key, week = seasonWeek } end
    elseif self.db.cta and (seasonWeek or 0) > 0 then
        local rotation, start = D.CTA_ROTATION, nil
        for i, key in ipairs(rotation) do if key == self.db.cta.key then start = i end end
        if start then
            local index = (start - 1 + (seasonWeek - self.db.cta.week)) % #rotation + 1
            cta = { key = rotation[index], endsAt = nextReset, source = "rotation" }
        end
    end
    self.ctaCache = { value = cta, expires = now + 300 }
    return cta
end

-- Builds one snapshot of everything the UI shows.
function Core:ReadState()
    local s = {}
    local settings = self.db.settings
    s.faction = UnitFactionGroup and UnitFactionGroup("player") or nil
    s.now = time()

    local rpInfo = readCurrency(D.CURRENCY.RANK_POINTS, D.CURRENCY_NAMES.RANK_POINTS)
    local rankInfo = readCurrency(D.CURRENCY.RANK_RENOWN)
    local renownRank, earned, threshold = readRenown()

    if renownRank then
        s.rank = renownRank
        s.into = earned or 0
        s.total = P.ToTotal(s.rank, s.into)
        s.source = "renown track"
    elseif rankInfo and num(rankInfo.quantity) and rpInfo then
        s.rank = num(rankInfo.quantity)
        local quantity = num(rpInfo.quantity) or 0
        if quantity >= P.Cumulative(s.rank) then
            s.total = quantity
            s.rank, s.into = P.FromTotal(quantity)
        else
            s.into = quantity
            s.total = P.ToTotal(s.rank, s.into)
        end
        s.source = "rank currency"
    elseif rpInfo then
        s.total = num(rpInfo.quantity) or 0
        s.rank, s.into = P.FromTotal(s.total)
        s.source = "Rank Points (estimated)"
    else
        s.total, s.rank, s.into = 0, 0, 0
        s.source = "not available yet"
        s.noData = true
    end
    s.rank = min(max(floor(s.rank or 0), 0), D.MAX_RANK)
    s.nextCost = (s.rank < D.MAX_RANK) and D.RANKS[s.rank + 1].cost or 0
    if threshold and threshold > 0 and renownRank and s.rank < D.MAX_RANK then s.nextCost = threshold end
    s.into = min(s.into or 0, s.nextCost > 0 and s.nextCost or (s.into or 0))
    s.title = P.Title(s.rank, s.faction)
    s.nextTitle = s.rank < D.MAX_RANK and P.Title(s.rank + 1, s.faction) or nil
    if rpInfo then
        s.rpWeekly = num(rpInfo.quantityEarnedThisWeek)
        s.rpWeeklyMax = num(rpInfo.maxWeeklyQuantity)
    end

    -- Weekly rank cap: the game's live value when it reports one, else the season schedule in Data.lua.
    local untilReset = C_DateAndTime and num(safe(C_DateAndTime.GetSecondsUntilWeeklyReset))
    s.seasonWeek = P.SeasonWeek(settings.seasonStart, s.now, untilReset and (s.now + untilReset))
    local liveCap = rankInfo and num(rankInfo.maxQuantity)
    if liveCap and liveCap > 0 then
        s.cap = min(liveCap, D.MAX_RANK)
        s.capSource = "game"
        -- The game's cap tells us the real season week (a late or early season start,
        -- or a wrong start date in Settings); plans and pace then follow the game.
        if P.CapForWeek(s.seasonWeek) ~= s.cap then s.seasonWeek = P.WeekFromCap(s.cap) end
    else
        s.cap = P.CapForWeek(s.seasonWeek)
        s.capSource = "schedule"
    end
    s.atCap = s.cap > 0 and s.rank >= s.cap and s.rank < D.MAX_RANK
    s.capReached = P.Cumulative(s.cap)

    -- Level limit: below 60 Rank Points stop at a lower rank than the weekly cap.
    -- The game shows nothing about it, so it's worked out here (D.LEVEL_RANK_CAPS).
    s.level = UnitLevel and num(safe(UnitLevel, "player")) or nil
    s.levelCap = P.MaxRankForLevel(s.level)
    -- When both limits stop you at the same rank, the level is what actually holds you back.
    s.levelLocked = (s.rank >= s.levelCap and s.rank < D.MAX_RANK
        and (s.cap <= 0 or s.levelCap <= s.cap)) or nil
    s.nextLevel = s.levelCap < D.MAX_RANK and P.LevelForRank(s.levelCap + 1) or nil

    local honorInfo = readCurrency(D.CURRENCY.HONOR, D.CURRENCY_NAMES.HONOR)
    local last = self.state
    if honorInfo then
        s.honor = num(honorInfo.quantity) or 0
        local honorMax = num(honorInfo.maxQuantity)
        s.honorCap = (honorMax and honorMax > 0) and honorMax or D.HONOR_CAP_FALLBACK
    elseif last and not last.honorUnknown then
        -- A brief gap in currency data (loading screens): keep the last values, so the
        -- wallet is not counted as newly earned Honor when the data comes back.
        s.honor, s.honorCap = last.honor, last.honorCap
    else
        s.honor, s.honorCap, s.honorUnknown = 0, D.HONOR_CAP_FALLBACK, true
    end
    s.honorStatus, s.honorRoom = P.HonorStatus(s.honor, s.honorCap, settings.honorWarnFraction)

    s.marks = self:ScanMarks()
    local _, instanceType = IsInInstance()
    s.inBattleground = instanceType == "pvp"
    -- Extras: if one ever fails, keep its last value so the rank data still updates.
    local last = self.state or {}
    local ok, reps = pcall(self.ReadBGReps, self, s.faction)
    s.reps = ok and reps or last.reps or {}
    local okCta, cta = pcall(self.ReadCallToArms, self, s.seasonWeek, untilReset and (s.now + untilReset))
    if okCta then s.cta = cta else s.cta = last.cta end
    return s
end

---------------------------------------------------------------------------
-- Weekly, session and match tracking
---------------------------------------------------------------------------

function Core:CheckWeeklyReset(state)
    local weekly = self.char.weekly
    local now = time()
    if now >= (weekly.resetAt or 0) then
        local endedAt = weekly.resetAt or 0
        if weekly.startAt and endedAt > weekly.startAt then
            self:SnapshotWeek(weekly, endedAt)
        end
        local untilReset = C_DateAndTime and num(safe(C_DateAndTime.GetSecondsUntilWeeklyReset))
        weekly.resetAt = untilReset and (now + untilReset) or (now + D.SECONDS_PER_WEEK)
        -- The week started at the reset just passed, not at this login.
        weekly.startAt = (endedAt > 0 and endedAt <= now and now - endedAt < D.SECONDS_PER_WEEK) and endedAt
            or (weekly.resetAt - D.SECONDS_PER_WEEK)
        weekly.honor, weekly.matches, weekly.honorLost = 0, 0, 0
        weekly.startTotal = (state and not state.noData) and state.total or nil
        weekly.startRank = state and state.rank or 0
        weekly.lastTotal = weekly.startTotal
    else
        -- If the reset time was unknown at login, a week from login was assumed; correct
        -- it once the game reports the real reset, so the week does not end late.
        local untilReset = C_DateAndTime and num(safe(C_DateAndTime.GetSecondsUntilWeeklyReset))
        if untilReset and untilReset > 0 and weekly.resetAt > now + untilReset + 3600 then
            weekly.resetAt = now + untilReset
            weekly.startAt = weekly.resetAt - D.SECONDS_PER_WEEK
        end
    end
end

-- Saves the week that just ended, for the weekly summary.
function Core:SnapshotWeek(weekly, endedAt)
    local period = P.PeriodStats(self.char.history, weekly.startAt, endedAt)
    local endTotal = weekly.lastTotal or weekly.startTotal or 0
    local gained = max(0, endTotal - (weekly.startTotal or endTotal))
    local week = {
        from = weekly.startAt,
        to = endedAt,
        rp = gained,
        honor = weekly.honor or 0,
        honorLost = weekly.honorLost or 0,
        matches = period.matches,
        wins = period.wins,
        winRate = period.winRate,
        topMap = period.topMap,
        startRank = weekly.startRank or 0,
        endRank = (P.FromTotal(endTotal)),
        endTotal = endTotal,
    }
    self.char.lastWeek = week
    if week.matches > 0 or week.rp > 0 then
        self.char.weeklyPending = true
        self:MaybeShowWeekly()
    end
end

-- Shows the weekly summary a few seconds after login (or after a reset mid-session).
function Core:MaybeShowWeekly()
    if not (self.char.weeklyPending and self.db.settings.weeklySummary) then return end
    if self.weeklyScheduled or not (ns.UI and ns.UI.ready and C_Timer and C_Timer.After) then return end
    self.weeklyScheduled = true
    C_Timer.After(8, function()
        self.weeklyScheduled = nil
        -- Never pop up mid-fight: wait until you leave the battleground (the zone
        -- change calls this again).
        local _, instanceType = IsInInstance()
        if instanceType == "pvp" or (InCombatLockdown and InCombatLockdown()) then return end
        if self.char.weeklyPending then
            self.char.weeklyPending = nil
            ns.UI:ShowWeekly()
        end
    end)
end

local function newSession()
    return { start = time(), rp = 0, honor = 0, honorLost = 0, matches = 0, matchSeconds = 0, matchRP = 0 }
end

function Core:StartMatch()
    if self.match or not self.state then return end
    local now = time()
    local name = GetInstanceInfo and GetInstanceInfo()
    if isSecret(name) then name = nil end
    local key
    if type(name) == "string" then
        local lower = name:lower()
        for _, entry in ipairs(D.BATTLEGROUND_KEYWORDS) do
            if lower:find(entry.keyword, 1, true) then key = entry.key break end
        end
    end
    -- Starting Marks: the higher of a fresh scan and the counts from before zoning in,
    -- because the bags can read empty during the loading screen. Refresh keeps raising
    -- them for the first minute (Marks can't change mid-match until it ends).
    local marks0 = {}
    local before = self.state and self.state.marks or {}
    for k, v in pairs(self:ScanMarks()) do marks0[k] = max(v, before[k] or 0) end
    -- Gains are measured from these starting values, and the match is kept in the
    -- saved variables, so a /reload inside a battleground does not split it in two.
    self.match = {
        map = key or name or "Battleground",
        name = name,
        start = now,
        queue = self.queuedAt and max(0, now - self.queuedAt) or 0,
        total0 = (not self.state.noData) and self.state.total or nil,
        atCapStart = (self.state.atCap or self.state.levelLocked) or nil,
        rep0 = key and self.state.reps and self.state.reps[key] and self.state.reps[key].value or nil,
        honor0 = self.state.honor,
        marks0 = marks0,
    }
    self.queuedAt = nil
    self.char.activeMatch = self.match
end

function Core:RecordWinner()
    if not self.match or self.match.result then return end
    local winner = num(safe(GetBattlefieldWinner))
    if not winner then return end
    local faction = UnitFactionGroup("player")
    local mine = (faction == "Horde" and 0) or (faction == "Alliance" and 1) or nil
    if mine == nil then return end
    self.match.result = (winner == mine) and "win" or "loss"
end

function Core:FinishMatch()
    local match = self.match
    if not match then return end
    self:Refresh()
    self.match = nil
    self.char.activeMatch = nil
    local state = self.state or {}
    local rp = (match.total0 and not state.noData) and max(0, state.total - match.total0) or 0
    local honor = max(0, (state.honor or 0) - (match.honor0 or state.honor or 0))
    local marksGained = 0
    local marks = self.marks or {}
    if marks[match.map] then
        marksGained = max(0, marks[match.map] - (match.marks0[match.map] or 0))
    else
        for key, now in pairs(marks) do
            marksGained = max(marksGained, now - (match.marks0[key] or 0))
        end
    end
    -- Near the Mark stack limit a win can add fewer than 3 Marks (or none), so the
    -- count can't tell a win from a loss; leave the result unknown then.
    local before = match.marks0 and match.marks0[match.map]
    local nearStack = D.MARK_STACK and before and before + D.MARKS_PER_WIN > D.MARK_STACK
    if not match.result and not nearStack then
        if marksGained >= D.MARKS_PER_WIN then match.result = "win"
        elseif marksGained == D.MARKS_PER_LOSS then match.result = "loss" end
    end
    local seconds = max(0, (match.leftAt or time()) - match.start)
    if seconds < 90 and rp <= 0 and honor <= 0 then
        self:Notify()
        return
    end

    -- Ended with the wallet full: estimate what the cap cost, from uncapped matches.
    local honorLost
    if state.honorStatus == "capped" then
        honorLost = P.HonorLost(honor, self:Rates().honorPerMatch)
        if honorLost and honorLost <= 0 then honorLost = nil end
    end

    local entry = {
        honorLost = honorLost,
        map = match.map,
        result = match.result or "unknown",
        rp = rp,
        honor = honor,
        marks = P.MarksForMatch(marksGained, match.result),
        seconds = seconds,
        queue = match.queue or 0,
        ended = match.leftAt or time(),
        hour = tonumber(date("%H", match.start)), -- when you chose to play
        -- Flags that keep a match out of averages it cannot measure (see Planner.Rates).
        noRP = (not match.total0 or state.noData) or nil,
        atCap = (match.atCapStart or ((state.atCap or state.levelLocked) and rp == 0)) or nil,
        honorCapped = (state.honorStatus == "capped") or nil,
        -- Played during its Call to Arms: the Rank Points it paid tell for sure (150 / 35);
        -- when they can't, whether the calendar or rotation named this battleground.
        cta = (function()
            local bonus = P.IsBonusGame(rp)
            if bonus ~= nil then return bonus or nil end
            return (state.cta and state.cta.key == match.map) or nil
        end)(),
        -- Reputation with this battleground's faction gained inside the match.
        rep = (match.rep0 and state.reps and state.reps[match.map] and state.reps[match.map].value)
            and max(0, state.reps[match.map].value - match.rep0) or nil,
    }
    table.insert(self.char.history, 1, entry)
    self.historyVersion = (self.historyVersion or 0) + 1
    while #self.char.history > HISTORY_LIMIT do table.remove(self.char.history) end
    self.session.matches = self.session.matches + 1
    -- The session's Rank Points per hour counts only matches that could earn them:
    -- not ones played at the weekly cap or level limit, in Alterac Valley, or left early.
    if P.CountsForRP(entry) then
        self.session.matchSeconds = self.session.matchSeconds + seconds + (match.queue or 0)
        self.session.matchRP = (self.session.matchRP or 0) + rp
    end
    self.char.weekly.matches = (self.char.weekly.matches or 0) + 1
    if honorLost then
        self.session.honorLost = (self.session.honorLost or 0) + honorLost
        self.char.weekly.honorLost = (self.char.weekly.honorLost or 0) + honorLost
    end
    self:Notify()
end

-- loadingScreen is true for PLAYER_ENTERING_WORLD after a real loading screen
-- (not a login or /reload): inside a battleground that always means a new match.
function Core:CheckInstance(loadingScreen)
    local _, instanceType = IsInInstance()
    if instanceType == "pvp" then
        if self.match and time() - self.match.start > 3 * 3600 then
            -- A stale match from a crash or a very old session: drop it.
            self.match, self.char.activeMatch = nil, nil
        end
        if self.match and (self.match.leftAt or loadingScreen) then
            -- Straight into the next battleground: close the previous match first.
            self.match.leftAt = self.match.leftAt or self.match.lastSeen or time()
            self.finishToken = nil
            self:FinishMatch()
        end
        self:StartMatch()
    elseif self.match and self.match.leftAt and not self.finishToken then
        -- Left the battleground before a reload or logout: finish it now.
        self:FinishMatch()
    elseif self.match and self.match.lastSeen and time() - self.match.lastSeen > 120 then
        -- Logged out inside a battleground and came back somewhere else.
        self.match.leftAt = self.match.lastSeen
        self:FinishMatch()
    elseif self.match and not self.match.leftAt then
        -- Rewards can land just after you leave, so finish a few seconds later.
        self.match.leftAt = time()
        local token = {}
        self.finishToken = token
        if C_Timer and C_Timer.After then
            C_Timer.After(6, function()
                if self.finishToken == token then
                    self.finishToken = nil
                    self:FinishMatch()
                end
            end)
        else
            self:FinishMatch()
        end
    end
end

-- Remembers when you joined a battleground queue, so time per match includes the wait.
function Core:CheckQueues()
    if not GetBattlefieldStatus then return end
    local slots = (GetMaxBattlefieldID and num(safe(GetMaxBattlefieldID))) or 3
    local queued, active = false, false
    for index = 1, slots do
        local status = safe(GetBattlefieldStatus, index)
        if status == "queued" or status == "confirm" then queued = true end
        if status == "active" then active = true end
    end
    if queued then
        self.queuedAt = self.queuedAt or time()
    elseif not active and not self.match then
        self.queuedAt = nil -- left the queue without playing
    end
end

function Core:AccountBestRank()
    local best = self.char.best.rank or 0
    for _, c in pairs(self.db.chars) do
        if (c.best or 0) > best then best = c.best end
    end
    return best
end

---------------------------------------------------------------------------
-- Refresh: read, diff, alert, notify
---------------------------------------------------------------------------

function Core:Refresh()
    if not self.db then return end
    if self.demo then self:Notify() return end -- sample data stays as it is
    local state = self:ReadState()
    local last = self.state
    self:CheckWeeklyReset(state)
    if not self.char.weekly.startAt then
        -- Saved data from before 0.4.0: the current week began at the last reset.
        self.char.weekly.startAt = (self.char.weekly.resetAt or time()) - D.SECONDS_PER_WEEK
    end
    -- Rank data can load after the weekly reset is noticed: take the week's starting
    -- point from the first real reading.
    if not state.noData and (self.char.weekly.startTotal == nil
        or state.total < self.char.weekly.startTotal) then -- or a new season reset the track
        self.char.weekly.startTotal = state.total
        self.char.weekly.startRank = state.rank
    end
    if self.match and state.inBattleground then
        self.match.lastSeen = state.now
        if self.match.marks0 and state.now - (self.match.start or state.now) < 60 then
            for k, v in pairs(state.marks or {}) do
                self.match.marks0[k] = max(self.match.marks0[k] or 0, v)
            end
        end
    end
    if not state.noData then self.char.weekly.lastTotal = state.total end

    -- Honor is read separately from the rank track, so it is tracked even before the season opens.
    if last and not last.honorUnknown and not state.honorUnknown then
        local dHonor = state.honor - last.honor
        if dHonor > 0 then
            self.session.honor = self.session.honor + dHonor
            self.char.weekly.honor = (self.char.weekly.honor or 0) + dHonor
        end
    end

    -- Once per login, on the first real Honor reading.
    if not self.honorReminded and not state.honorUnknown then
        self.honorReminded = true
        if self.db.settings.honorWarn and state.honorStatus ~= "ok" then
            ns.Print(format(L["Reminder: your Honor is %s of %s.%s"], ns.Fmt(state.honor), ns.Fmt(state.honorCap),
                state.honorStatus == "capped" and L[" Anything you earn now is lost."] or ""))
        end
    elseif last and not last.honorUnknown and not state.honorUnknown
        and self.db.settings.honorWarn and state.honorStatus ~= last.honorStatus then
        -- Honor is its own wallet, so these alerts work before the PvP season opens too.
        local tip = self:SpendTip(state)
        if state.honorStatus == "capped" then
            ns.Alert(format(L["Honor is capped at %s: anything you earn now is lost.%s"], ns.Fmt(state.honorCap), tip))
        elseif state.honorStatus == "warn" then
            ns.Print(format(L["Honor is close to the cap: %s of %s, room for %s more.%s"],
                ns.Fmt(state.honor), ns.Fmt(state.honorCap), ns.Fmt(state.honorRoom), tip))
        end
    end

    if last and not state.noData and not last.noData then
        local dRP = state.total - last.total
        if dRP > 0 then self.session.rp = self.session.rp + dRP end
        if state.rank > last.rank and self.db.settings.rankUpAlert then
            self:AnnounceRanks(last.rank, state)
        end
        if state.levelLocked and not last.levelLocked then
            ns.Print(format(L["Rank Points stop at Rank %d until level %d: the game limits rank by level, though it doesn't say so."],
                state.levelCap, state.nextLevel or 60))
        elseif state.atCap and not last.atCap then
            ns.Print(format(L["You reached this week's rank cap (Rank %d). The next rank opens after the weekly reset."], state.cap))
        end
    end

    -- A new week raised the cap (checked across sessions, so it fires on the first login of the week).
    if not state.noData and state.cap > (self.char.lastCap or 0) then
        if (self.char.lastCap or 0) > 0 and state.rank < D.MAX_RANK and not state.levelLocked then
            ns.Print(format(L["New week: ranks up to %d are open. %s Rank Points to reach the cap."],
                state.cap, ns.Fmt(max(0, state.capReached - state.total))))
        end
        self.char.lastCap = state.cap
    elseif state.cap < (self.char.lastCap or 0) then
        self.char.lastCap = state.cap -- new season
    end

    if state.rank > (self.char.best.rank or 0) then self.char.best.rank = state.rank end
    if state.total > (self.char.best.total or 0) then self.char.best.total = state.total end

    self.state = state
    self:SaveCharacterSummary(state)
    if not last or last.rank ~= state.rank or last.total ~= state.total or last.cap ~= state.cap then
        self:QueueShare()
    end
    self:Notify()
end

-- One alert for a rank-up, covering every rank passed (a big turn-in can skip ranks).
function Core:AnnounceRanks(fromRank, state)
    local accountBest = self:AccountBestRank()
    local unlocks, legacy = {}, 0
    for rank = fromRank + 1, state.rank do
        unlocks[#unlocks + 1] = L[D.RANKS[rank].unlock]
        if D.RANKS[rank].legacy and rank > accountBest then legacy = legacy + 1 end
    end
    local line = format(L["Rank %d: %s! Unlocked: %s."], state.rank, state.title, table.concat(unlocks, ", "))
    if legacy == 1 then
        line = line .. L[" Legacy Point earned."]
    elseif legacy > 1 then
        line = line .. format(L[" %d Legacy Points earned."], legacy)
    end
    ns.Alert(line)
    if self.db.settings.screenshotOnRankUp and Screenshot and C_Timer and C_Timer.After then
        C_Timer.After(1.5, function() pcall(Screenshot) end)
    end
end

-- Suggests a wanted item you can buy now, so a full wallet turns into gear.
function Core:SpendTip(state)
    local gear = self.char.gear
    local item, cost, elite = P.NextPurchase(gear.picks, gear.owned, state.honor, state.rank, state.marks, gear.elite)
    if not item then return "" end
    if elite then
        return format(L[" You can buy the elite upgrade for your %s now (%s Honor)."], L[item.name], ns.Fmt(cost))
    end
    return format(L[" You can buy your %s now (%s Honor)."], L[item.name], ns.Fmt(cost))
end

-- Rank Points gained since the weekly reset, measured from the season total so it
-- stays right even after playing on another computer.
function Core:WeeklyRankPoints()
    local s = self.state
    if not s or s.noData then return 0 end
    return max(0, s.total - (self.char.weekly.startTotal or s.total))
end

-- Best part of the day to play, from your own history.
function Core:TimeOfDay()
    local cache = self.timeCache
    if not cache or cache.version ~= self.historyVersion then
        local rows, best = P.ByTimeOfDay(self.char.history, function(m)
            return m.hour or tonumber(date("%H", (m.ended or 0) - (m.seconds or 0)))
        end, 100, 3)
        cache = { version = self.historyVersion, rows = rows, best = best }
        self.timeCache = cache
    end
    return cache.rows, cache.best
end

-- A ready-made line to paste into Discord or anywhere else.
function Core:ShareText(kind)
    local name = UnitName("player") or "?"
    local head = "Forever Rank Planner | " .. (self.demo and L["[Demo] "] or "")
    if kind == "week" then
        local w = self.char.lastWeek
        if not w then return nil end
        local parts = { format(L["%s's PvP week: +%s Rank Points"], name, ns.Fmt(w.rp)) }
        if w.endRank > w.startRank and w.startRank > 0 then
            parts[#parts + 1] = format(L["Rank %d to %d"], w.startRank, w.endRank)
        else
            parts[#parts + 1] = format(L["Rank %d"], w.endRank)
        end
        if w.matches > 0 then
            parts[#parts + 1] = format(L["%d battlegrounds, %d%% won"], w.matches, floor((w.winRate or 0) * 100))
        end
        parts[#parts + 1] = format(L["+%s Honor"], ns.Fmt(w.honor))
        return head .. table.concat(parts, ", ")
    end
    local s = self.state
    if not s or s.noData then return head .. format(L["%s is getting ready for the PvP season."], name) end
    local parts = { format("%s: %s", name, format(L["Rank %d %s"], s.rank, s.title)) }
    if s.rank < D.MAX_RANK and s.nextCost > 0 then
        parts[#parts + 1] = format(L["%d%% to Rank %d"], floor(s.into / s.nextCost * 100), s.rank + 1)
    end
    parts[#parts + 1] = format(L["%s / %s Rank Points"], ns.Fmt(s.total), ns.Fmt(P.SEASON_TOTAL))
    if s.seasonWeek > 0 then parts[#parts + 1] = format(L["season week %d"], s.seasonWeek) end
    local weekly = self.char.weekly
    if (weekly.matches or 0) > 0 then
        local period = P.PeriodStats(self.char.history, weekly.startAt or 0, time() + 1)
        parts[#parts + 1] = format(L["%d battlegrounds this week, %d%% won"], period.matches, floor((period.winRate or 0) * 100))
    end
    return head .. table.concat(parts, " | ")
end

-- Updates this character's row in place (no new table on every refresh).
function Core:SaveCharacterSummary(state)
    self.charKey = self.charKey or playerKey()
    local row = self.db.chars[self.charKey]
    if not row then
        row = {}
        self.db.chars[self.charKey] = row
    end
    if not row.class then
        local _, classFile = UnitClass("player")
        row.class = classFile
        row.name = UnitName("player")
    end
    row.faction = state.faction
    -- Keep the last good values through a brief gap in the game's data.
    if not state.noData or not row.total then
        row.rank = state.rank
        row.total = state.total
        row.cap = state.cap
    end
    if not state.honorUnknown or not row.honor then
        row.honor = state.honor
        row.honorCap = state.honorCap
    end
    row.best = self.char.best.rank
    row.level = UnitLevel("player")
    row.seen = state.now
end

function Core:Notify()
    if ns.UI and ns.UI.Update then ns.UI:Update(self.state) end
end

function Core:RequestRefresh()
    if self.refreshQueued then return end
    self.refreshQueued = true
    local function run()
        self.refreshQueued = false
        self:Refresh()
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.5, run) else run() end
end

---------------------------------------------------------------------------
-- Planning helpers used by the UI
---------------------------------------------------------------------------

-- Stats are recomputed only when the history changes, not on every refresh.
function Core:Rates()
    local cache = self.ratesCache
    if not cache or cache.version ~= self.historyVersion or cache.window ~= self.db.settings.rateWindow then
        cache = { version = self.historyVersion, window = self.db.settings.rateWindow,
                  value = P.Rates(self.char.history, self.db.settings.rateWindow) }
        self.ratesCache = cache
    end
    return cache.value
end

-- Per-battleground stats over the whole saved history (up to 200 matches), for the
-- BGs tab: a longer window than Core:Rates so every battleground has enough games.
function Core:BGRates()
    local cache = self.bgRatesCache
    if not cache or cache.version ~= self.historyVersion then
        cache = { version = self.historyVersion, value = P.Rates(self.char.history, HISTORY_LIMIT) }
        self.bgRatesCache = cache
    end
    return cache.value
end

-- Rank Points earned per finished week this season, from the total at this week's start.
function Core:WeeklyPace()
    local s = self.state
    if not s or s.noData or (s.seasonWeek or 0) < 2 then return nil end
    local before = self.char.weekly.startTotal
    if not before or before <= 0 then return nil end
    return before / (s.seasonWeek - 1)
end

function Core:Path(target)
    local state = self.state
    if not state then return nil end
    local rates = self:Rates()
    -- Rank Points per match in a normal week, from every recent match that could earn
    -- them (bonus games at their regular value). Fewer than 5 such matches in the recent
    -- window: look further back through the saved history.
    local rpPerMatch, sample = rates.normalRpPerMatch, rates.normalRpMatches
    if (sample or 0) < 5 then
        local all = self:BGRates()
        if (all.normalRpMatches or 0) > (sample or 0) then
            rpPerMatch, sample = all.normalRpPerMatch, all.normalRpMatches
        end
    end
    local path = P.BuildPath({
        total = state.total,
        week = state.seasonWeek,
        currentCap = state.capSource == "game" and state.cap or nil,
        target = target or self.char.target,
        rpPerMatch = rpPerMatch,
        minutesPerMatch = rates.minutesPerMatch,
    })
    path.sample = sample
    path.rpPerMatch = rpPerMatch
    local pace = self:WeeklyPace()
    if pace and not path.done then
        path.pace = pace
        path.paceWeek = P.ProjectFinish(state.total, state.seasonWeek, target or self.char.target, pace,
            self:WeeklyRankPoints())
    end
    return path
end

function Core:GearPlan()
    local gear = self.char.gear
    local state = self.state or {}
    return P.GearPlan(gear.picks, gear.owned, gear.elite, state.honor, state.marks)
end

function Core:SetTarget(rank)
    rank = min(max(floor(tonumber(rank) or 14), 1), D.MAX_RANK)
    self.char.target = rank
    self:Notify()
    return rank
end

---------------------------------------------------------------------------
-- Group sharing and tooltips
---------------------------------------------------------------------------

Core.peers = {}

local function groupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

-- Returns true when the message went out. Messages are held back in combat
-- (the game may block them) and sent when combat ends.
local function sendAddonMessage(message, channel)
    if not channel then return false end
    if InCombatLockdown and InCombatLockdown() then
        Core.pendingShare = true
        return false
    end
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        local ok, result = pcall(C_ChatInfo.SendAddonMessage, COMM_PREFIX, message, channel)
        if not ok or result == false then return false end
        if type(result) == "number" and result ~= 0 then return false end
        return true
    end
    return false
end

function Core:ShareMessage()
    local s = self.state
    local _, classFile = UnitClass("player")
    return format("S|%d|%d|%d|%d|%s|%s", s.rank, s.total, s.cap or 0, self.char.best.rank or 0, classFile or "", myGUID())
end

local function guildName()
    if not (IsInGuild and IsInGuild()) then return nil end
    local name = GetGuildInfo and GetGuildInfo("player")
    if type(name) ~= "string" or isSecret(name) or name == "" then return nil end
    return name
end

-- Guild ladder: progress is posted to the guild channel at most every 2 minutes.
function Core:ShareWithGuild(force)
    if self.demo then return end -- never send sample data
    if not (self.db and self.db.settings.shareWithGuild and self.state) or self.state.noData then return end
    if not guildName() then return end
    local now = time()
    local wait = self.lastGuildShare and (120 - (now - self.lastGuildShare)) or 0
    if wait > 0 and not force then
        if not self.guildShareQueued and C_Timer and C_Timer.After then
            self.guildShareQueued = true
            C_Timer.After(wait + 1, function()
                self.guildShareQueued = false
                self:ShareWithGuild()
            end)
        end
        return
    end
    if sendAddonMessage(self:ShareMessage(), "GUILD") then self.lastGuildShare = now end
end

function Core:AskGuild()
    if self.askedGuild or not (self.db and self.db.settings.shareWithGuild) or not guildName() then return end
    self.askedGuild = true
    sendAddonMessage("Q|" .. myGUID(), "GUILD")
end

-- Ladder rows for your current guild, including you, freshest data first.
function Core:GuildLadder()
    local name = self.demo and L["Sample Guild"] or guildName()
    if not name then return nil end
    local ladder = self.db.guilds[name] or {}
    self.db.guilds[name] = ladder
    local now, rows, seen = time(), {}, {}
    local me = UnitName("player")
    for member, entry in pairs(ladder) do
        local name = baseName(member)
        if not name or name == me or (entry.guid and entry.guid == myGUID())
            or now - (entry.seen or 0) > 14 * 86400 then
            ladder[member] = nil -- stale, or yourself saved by an older version
        elseif seen[name] then
            -- The same character saved under two name forms: keep the freshest.
            if (entry.seen or 0) > (seen[name].entry.seen or 0) then seen[name].entry = entry end
            ladder[member] = nil
        else
            local row = { name = name, entry = entry }
            seen[name] = row
            rows[#rows + 1] = row
        end
    end
    local s = self.state
    if s and not s.noData and me then
        local _, classFile = UnitClass("player")
        rows[#rows + 1] = { name = me, me = true, entry = { rank = s.rank, total = s.total, best = self.char.best.rank, class = classFile, seen = now } }
    end
    table.sort(rows, function(a, b)
        if (a.entry.total or 0) ~= (b.entry.total or 0) then return (a.entry.total or 0) > (b.entry.total or 0) end
        return a.name < b.name
    end)
    return rows, name
end

function Core:QueueShare()
    if self.demo then return end -- never send sample data
    self:ShareWithGuild()
    if not (self.db and self.db.settings.shareWithGroup and self.state) or self.state.noData then return end
    local now = time()
    if self.lastShare and now - self.lastShare < 15 then
        if not self.shareQueued and C_Timer and C_Timer.After then
            self.shareQueued = true
            C_Timer.After(15, function()
                self.shareQueued = false
                self:QueueShare()
            end)
        end
        return
    end
    local channel = groupChannel()
    if not channel then return end
    if sendAddonMessage(self:ShareMessage(), channel) then self.lastShare = now end
end

function Core:OnAddonMessage(prefix, message, channel, sender)
    if prefix ~= COMM_PREFIX or isSecret(message) or isSecret(sender) then return end
    if type(message) ~= "string" or type(sender) ~= "string" then return end
    local short = baseName(Ambiguate and Ambiguate(sender, "none") or sender)
    if not short then return end
    local kind, rest = message:match("^(%u)|?(.*)$")
    if kind == "Q" then
        if isMe(sender, rest) then return end
        if channel == "GUILD" then
            -- Answer at most once a minute, spread over a few seconds, so a big guild
            -- logging in does not trigger a burst of replies.
            local now = time()
            if self.lastGuildReply and now - self.lastGuildReply < 60 then return end
            self.lastGuildReply = now
            if C_Timer and C_Timer.After then
                C_Timer.After(1 + math.random() * 8, function() self:ShareWithGuild(true) end)
            end
        else
            self:QueueShare()
        end
        return
    end
    local rank, total, cap, best, classFile, guid = message:match("^S|(%d+)|(%d+)|(%d+)|(%d+)|?(%u*)|?([%w%-]*)")
    if rank and not isMe(sender, guid) then
        local now = time()
        for name, peer in pairs(self.peers) do
            if now - peer.seen > PEER_TTL then self.peers[name] = nil end
        end
        local entry = {
            rank = min(tonumber(rank), D.MAX_RANK), total = tonumber(total), cap = tonumber(cap),
            best = tonumber(best), class = classFile ~= "" and classFile or nil,
            guid = guid ~= "" and guid or nil, seen = now,
        }
        self.peers[short] = entry
        if channel == "GUILD" then
            local guild = guildName()
            if guild then
                local db = self.real and self.real.db or self.db -- real ladder, even in demo mode
                db.guilds[guild] = db.guilds[guild] or {}
                db.guilds[guild][short] = entry
                self:Notify()
            end
        end
    end
end

-- The roster changes constantly in a 40-player battleground, so roster changes share
-- at most once a minute (one delayed share catches anyone who joined in between).
-- Joining a new group also asks the group for their progress.
function Core:OnRosterUpdate()
    local channel = groupChannel()
    if channel and channel ~= self.rosterChannel then
        self.rosterChannel = channel
        self.lastRosterShare = time()
        self:AskGroup()
        self:QueueShare()
        return
    end
    self.rosterChannel = channel
    if not channel then return end
    local wait = 60 - (time() - (self.lastRosterShare or 0))
    if wait <= 0 then
        self.lastRosterShare = time()
        self:QueueShare()
    elseif not self.rosterShareQueued and C_Timer and C_Timer.After then
        self.rosterShareQueued = true
        C_Timer.After(wait, function()
            self.rosterShareQueued = false
            self.lastRosterShare = time()
            self:QueueShare()
        end)
    end
end

function Core:AskGroup()
    if not (self.db and self.db.settings.shareWithGroup) then return end
    local now = time()
    if self.lastAsk and now - self.lastAsk < 60 then return end
    local channel = groupChannel()
    if channel then
        self.lastAsk = now
        sendAddonMessage("Q|" .. myGUID(), channel)
    end
end

function Core:PeerLine(entry)
    local rank, total = entry.rank or 0, entry.total or 0
    local _, into, nextCost = P.FromTotal(total)
    if rank >= D.MAX_RANK then return L["Rank 14 · season complete"] end
    local pct = nextCost > 0 and floor(into / nextCost * 100) or 0
    return format(L["Rank %d · %d%% to Rank %d · %s / %s RP"], rank, pct, rank + 1, ns.Fmt(total), ns.Fmt(P.SEASON_TOTAL))
end

local function addTooltipLine(tooltip)
    if not (Core.db and Core.db.settings.tooltip) or not tooltip or not tooltip.GetUnit then return end
    local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok or not unit or isSecret(unit) then return end
    if not (UnitIsPlayer and UnitIsPlayer(unit)) then return end
    local entry
    if UnitIsUnit and UnitIsUnit(unit, "player") then
        local s = Core.state
        if s and not s.noData then entry = { rank = s.rank, total = s.total } end
    else
        local name, realm = UnitName(unit)
        if not name or isSecret(name) or isSecret(realm) then return end
        local peer = Core.peers[name]
        if not peer and realm and realm ~= "" then peer = Core.peers[name .. "-" .. realm] end
        if peer and time() - peer.seen < PEER_TTL then entry = peer end
    end
    if entry then
        tooltip:AddLine("|cffe8b923PvP:|r " .. Core:PeerLine(entry), 1, 1, 1)
        if tooltip.Show then tooltip:Show() end
    end
end

function Core:HookTooltips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
            if tooltip == GameTooltip then addTooltipLine(tooltip) end
        end)
    elseif GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", addTooltipLine)
    end
end

---------------------------------------------------------------------------
-- Chat report and debug
---------------------------------------------------------------------------

function Core:ReportLine()
    local s = self.state
    if not s or s.noData then return L["Forever Rank Planner: no rank data yet."] end
    local parts = { format(L["Rank %d %s"], s.rank, s.title) }
    if s.rank < D.MAX_RANK and s.nextCost > 0 then
        parts[#parts + 1] = format(L["%d%% to Rank %d"], floor(s.into / s.nextCost * 100), s.rank + 1)
    end
    parts[#parts + 1] = format(L["%s/%s season RP"], ns.Fmt(s.total), ns.Fmt(P.SEASON_TOTAL))
    if s.cap > 0 then parts[#parts + 1] = format(L["week cap Rank %d"], s.cap) end
    return table.concat(parts, " - ")
end

function Core:Report(channel)
    local line = self:ReportLine()
    if self.demo then
        ns.Print(L["[Demo] "] .. line) -- sample data is never posted to chat
        return
    end
    if not channel and not groupChannel() then
        ns.Print(line) -- solo with no channel named: show it to yourself only
        return
    end
    channel = (channel or "PARTY"):upper()
    if channel == "PARTY" or channel == "RAID" or channel == "INSTANCE" then channel = groupChannel() or "SAY" end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send then
        local ok = pcall(send, line, channel)
        if ok then return end
    end
    ns.Print(line)
end

local function describe(value)
    if isSecret(value) then return "<secret>" end
    if type(value) == "table" then
        local keys = {}
        for k, v in pairs(value) do
            if type(v) ~= "table" and type(v) ~= "function" then
                keys[#keys + 1] = tostring(k) .. "=" .. (isSecret(v) and "<secret>" or tostring(v))
            end
        end
        table.sort(keys)
        return "{" .. table.concat(keys, ", ") .. "}"
    end
    return tostring(value)
end

-- Prints what every data source returns, and saves it to the SavedVariables
-- file so it can be shared in a bug report.
function Core:Debug()
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    local build, interface
    if GetBuildInfo then
        local info = { GetBuildInfo() }
        build, interface = info[1], info[4]
    end
    add(format("Addon %s, data: %s", D.VERSION, D.DATA_SOURCE))
    add("Client: " .. tostring(build) .. ", interface " .. tostring(interface))
    for label, id in pairs(D.CURRENCY) do
        local info = C_CurrencyInfo and safe(C_CurrencyInfo.GetCurrencyInfo, id)
        add(format("Currency %s (%d): %s", label, id, describe(info)))
    end
    add("Honor by name: " .. describe(currencyByName(D.CURRENCY_NAMES.HONOR)))
    add("Rank Points by name: " .. describe(currencyByName(D.CURRENCY_NAMES.RANK_POINTS)))
    if C_MajorFactions then
        add("Renown faction " .. D.RANK_FACTION .. ": " .. describe(safe(C_MajorFactions.GetMajorFactionData, D.RANK_FACTION)))
    else
        add("C_MajorFactions: not present")
    end
    if C_Reputation and C_Reputation.GetFactionDataByID then
        add("Reputation faction " .. D.RANK_FACTION .. ": " .. describe(safe(C_Reputation.GetFactionDataByID, D.RANK_FACTION)))
    end
    local reps = self:ReadBGReps(UnitFactionGroup and UnitFactionGroup("player"))
    for _, mark in ipairs(D.MARKS) do
        local r = reps[mark.key]
        add(format("BG reputation %s: %s", mark.key, r and format("%s (id %s) standing %s, %s / %s",
            tostring(r.name), tostring(r.id), tostring(r.standing), tostring(r.value), tostring(r.next)) or "not found"))
    end
    add("Weekly reset in: " .. tostring(C_DateAndTime and safe(C_DateAndTime.GetSecondsUntilWeeklyReset)))
    self:ScanBags(true)
    add("Marks: " .. describe(self:ScanMarks()))
    add("Mark item ids learned: " .. describe(self.markItemIDs))
    add("Active match: " .. describe(self.match))
    local s = self:ReadState()
    add(format("Result: rank %d, %s into next, total %s, cap %d (%s), season week %d, source: %s",
        s.rank, ns.Fmt(s.into), ns.Fmt(s.total), s.cap, s.capSource, s.seasonWeek, s.source))
    add(format("Honor %s / %s (%s)", ns.Fmt(s.honor), ns.Fmt(s.honorCap), s.honorStatus))
    add(format("Level %s, highest rank at this level %d%s", tostring(s.level), s.levelCap, s.levelLocked and " (held back by level)" or ""))
    add("Call to Arms: " .. (s.cta and format("%s from the %s, ends %s", s.cta.key, s.cta.source,
        s.cta.endsAt and date("%Y-%m-%d %H:%M", s.cta.endsAt) or "?") or "unknown") ..
        (self.db.cta and format(" (last seen on the calendar: %s in week %d)", self.db.cta.key, self.db.cta.week) or ""))
    for _, line in ipairs(lines) do ns.Print(line) end
    self.db.debug = { at = time(), lines = lines }
    ns.Print("Saved to WTF/Account/<account>/SavedVariables/ForeverRankPlanner.lua after /reload.")
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function parseDate(text)
    local y, m, d, hh, mm = text:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)%s*(%d?%d?):?(%d?%d?)$")
    if not y then return nil end
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d),
        hour = tonumber(hh) or 0, min = tonumber(mm) or 0, sec = 0 })
end

local HELP = {
    L["/frp - open or close the planner"],
    L["/frp mini - show or hide the mini tracker"],
    L["/frp minimap - show or hide the minimap button"],
    L["/frp target <1-14> - set your target rank"],
    L["/frp report [party|guild|say] - post your progress"],
    L["/frp season YYYY-MM-DD [HH:MM] - set the PvP season start (local time)"],
    L["/frp reset session | history - clear session stats or match history"],
    L["/frp week - show last week's summary"],
    L["/frp share - copy your progress for Discord"],
    L["/frp demo - try the planner with sample data (nothing is saved or shared)"],
    L["/frp debug - show what the game reports (for bug reports)"],
}

function Core:Slash(input)
    input = (input or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local command, rest = input:match("^(%S*)%s*(.-)$")
    command = (command or ""):lower()
    if command == "" then
        if ns.UI then ns.UI:Toggle() end
    elseif command == "minimap" then
        self.db.settings.showMinimap = not self.db.settings.showMinimap
        if ns.UI then ns.UI:ApplySettings() end
    elseif command == "mini" then
        self.db.settings.showMini = not self.db.settings.showMini
        if ns.UI then ns.UI:ApplySettings() end
    elseif command == "target" then
        local rank = self:SetTarget(rest)
        ns.Print(format(L["Target rank set to %d."], rank))
    elseif command == "report" then
        self:Report(rest ~= "" and rest or nil)
    elseif command == "season" then
        local when = parseDate(rest)
        if when then
            self.db.settings.seasonStart = when
            ns.Print(format(L["Season start set to %s."], date("%Y-%m-%d %H:%M", when)))
            self:Refresh()
        else
            ns.Print(L["Use: /frp season 2026-11-04 15:00"])
        end
    elseif command == "reset" then
        if rest == "history" then
            wipe(self.char.history)
            self.historyVersion = (self.historyVersion or 0) + 1
            ns.Print(L["Match history cleared."])
        else
            self.session = newSession()
            ns.Print(L["Session stats cleared."])
        end
        self:Notify()
    elseif command == "debug" then
        self:Debug()
    elseif command == "week" then
        if self.char.lastWeek then
            if ns.UI then ns.UI:ShowWeekly() end
        else
            ns.Print(L["No finished week to show yet. Your first summary appears after the next weekly reset."])
        end
    elseif command == "demo" then
        if self.demo then self:StopDemo() else self:StartDemo() end
    elseif command == "share" then
        if ns.UI then ns.UI:ShowCopy(self:ShareText()) end
    else
        for _, line in ipairs(HELP) do ns.Print(line) end
    end
end

function Core:Welcome()
    local db = self.db
    if not db.welcomed then
        ns.Print(L["Thanks for installing! Type /frp or click the minimap button to open the planner. /frp help lists every command."])
    elseif db.lastVersion and db.lastVersion ~= D.VERSION then
        ns.Print(format(L["Updated to %s. See the CurseForge page for what's new."], D.VERSION))
    end
    db.welcomed = true
    db.lastVersion = D.VERSION
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local EVENTS = {
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "CURRENCY_DISPLAY_UPDATE", "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED",
    "UPDATE_BATTLEFIELD_SCORE", "UPDATE_BATTLEFIELD_STATUS", "PVP_MATCH_COMPLETE", "BAG_UPDATE_DELAYED",
    "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_LOGOUT", "PLAYER_REGEN_ENABLED",
    "PLAYER_LEVEL_UP", "CALENDAR_UPDATE_EVENT_LIST",
}

for _, event in ipairs(EVENTS) do
    pcall(Core.RegisterEvent, Core, event)
end

function Core:OnEvent(event, ...)
    if self.demo and (event == "PLAYER_LOGOUT"
        or ((event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA") and select(2, IsInInstance()) == "pvp")) then
        self:StopDemo() -- a real battleground: back to your own data before it is recorded
    end
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then return end
        ForeverRankPlannerDB = copyDefaults(ForeverRankPlannerDB or {}, DEFAULTS)
        ForeverRankPlannerCharDB = copyDefaults(ForeverRankPlannerCharDB or {}, CHAR_DEFAULTS)
        self.db = ForeverRankPlannerDB
        self.char = ForeverRankPlannerCharDB
        self.session = newSession()
        self.markItemIDs = self.db.markItemIDs -- remembered, so later sessions skip the bag scan
        self.historyVersion = 0
        P.MarkBonusGames(self.char.history) -- bonus games from before 1.1.0 or with no calendar
        P.FixMarkCounts(self.char.history) -- Mark counts that miss mailed Marks or were read at the loading screen
        self.match = self.char.activeMatch -- resume a battleground after /reload
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, COMM_PREFIX)
        end
        SLASH_FOREVERRANKPLANNER1 = "/frp"
        SLASH_FOREVERRANKPLANNER2 = "/rankplanner"
        SlashCmdList.FOREVERRANKPLANNER = function(msg) Core:Slash(msg) end
    elseif event == "PLAYER_LOGIN" then
        if C_Calendar and C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end -- loads holidays
        ns.LocalizeTitles()
        self:HookTooltips()
        if ns.UI then ns.UI:Init() end
        self:ScanBags(true)
        self:Refresh()
        self:Welcome()
        self:MaybeShowWeekly()
        if C_Timer and C_Timer.After then
            C_Timer.After(15, function() self:AskGuild() end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        local isLogin, isReload = ...
        self:RequestRefresh()
        self:CheckInstance(not isLogin and not isReload)
        self:AskGroup()
        self:MaybeShowWeekly()
    elseif event == "CALENDAR_UPDATE_EVENT_LIST" then
        self.ctaCache = nil -- holidays loaded or changed: read the Call to Arms again
        self:RequestRefresh()
    elseif event == "PLAYER_LEVEL_UP" then
        self:RequestRefresh() -- the level limit on rank may have lifted
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        self:RequestRefresh()
        self:CheckInstance(false)
        self:MaybeShowWeekly()
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:MaybeShowWeekly()
        if self.pendingShare then
            self.pendingShare = nil
            self.lastShare, self.lastGuildShare = nil, nil
            self:QueueShare()
        end
    elseif event == "UPDATE_BATTLEFIELD_SCORE" or event == "PVP_MATCH_COMPLETE" then
        self:RecordWinner()
    elseif event == "UPDATE_BATTLEFIELD_STATUS" then
        self:CheckQueues()
    elseif event == "BAG_UPDATE_DELAYED" then
        self:ScanBags()
        self:RequestRefresh()
    elseif event == "CHAT_MSG_ADDON" then
        self:OnAddonMessage(...)
    elseif event == "GROUP_ROSTER_UPDATE" then
        self:OnRosterUpdate()
    elseif event == "PLAYER_LOGOUT" then
        -- An unfinished match stays in ForeverRankPlannerCharDB.activeMatch and
        -- resumes or finishes on the next login.
        if self.match and self.match.leftAt then self:FinishMatch() end
    elseif self.db then
        self:RequestRefresh()
    end
end

Core:SetScript("OnEvent", Core.OnEvent)

---------------------------------------------------------------------------
-- Addon compartment (the addon button by the minimap)
---------------------------------------------------------------------------

function ForeverRankPlanner_OnAddonCompartmentClick()
    if ns.UI then ns.UI:Toggle() end
end

function ForeverRankPlanner_OnAddonCompartmentEnter(_, button)
    if not GameTooltip then return end
    GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
    GameTooltip:SetText("Forever Rank Planner")
    GameTooltip:AddLine(Core:ReportLine(), 1, 1, 1, true)
    GameTooltip:AddLine(L["Click to open the planner."], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

function ForeverRankPlanner_OnAddonCompartmentLeave()
    if GameTooltip then GameTooltip:Hide() end
end

ForeverRankPlanner = Core

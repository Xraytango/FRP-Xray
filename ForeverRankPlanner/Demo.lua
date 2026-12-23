-- Forever Rank Planner
-- Copyright (C) 2026 AddonsByFranny
-- Licensed under the GNU General Public License v3. See LICENSE.
--
-- Demo mode (/frp demo): fills every tab with sample data so players can try the
-- planner before the PvP season opens or before they reach battleground level.
-- Your saved data is set aside, not changed: settings, window positions and your
-- real guild ladder keep working, and nothing from the demo is saved, posted in
-- chat or shared with your group or guild. Entering a battleground or logging out
-- leaves demo mode first.

local _, ns = ...
local D, P, L, Core = ns.Data, ns.Planner, ns.L, ns.Core

local floor = math.floor
local WEEK = D.SECONDS_PER_WEEK

-- Sample characters and guildmates. Invented names.
local ALTS = {
    { name = "Brakka",   class = "WARRIOR", level = 60, rank = 11, extra = 900,  honor = 18200 },
    { name = "Lumenvale", class = "PRIEST", level = 60, rank = 6,  extra = 1100, honor = 9400 },
    { name = "Tessrin",  class = "ROGUE",   level = 52, rank = 0,  extra = 0,    honor = 2100 },
}
local GUILDMATES = {
    { name = "Korvash",  class = "HUNTER",  rank = 12, extra = 1800 },
    { name = "Mirelle",  class = "MAGE",    rank = 11, extra = 400 },
    { name = "Drogan",   class = "PALADIN", rank = 10, extra = 1500 },
    { name = "Sefi",     class = "DRUID",   rank = 9,  extra = 200 },
    { name = "Ottar",    class = "SHAMAN",  rank = 8,  extra = 1600 },
    { name = "Velka",    class = "WARLOCK", rank = 6,  extra = 700 },
    { name = "Pim",      class = "ROGUE",   rank = 4,  extra = 300 },
}

-- 48 battlegrounds over the last 12 days, four a day at varied hours.
local function buildHistory(now)
    local today = date("*t", now)
    local midnight = time({ year = today.year, month = today.month, day = today.day, hour = 0, min = 0, sec = 0 })
    local maps = { "AV", "WSG", "AB", "DI", "AB", "WSG", "AV", "AB" }
    local hours = { 20, 21, 19, 22, 13, 18, 23, 9 }
    local length = { AV = 1500, WSG = 900, AB = 1100, DI = 1000 }
    local list = {}
    for i = 1, 48 do
        local map = maps[(i % #maps) + 1]
        local win = (i % 5) ~= 0 and (i % 3) ~= 0 or (i % 7) == 0
        local seconds = length[map] + (i * 37) % 420
        local queue = 60 + (i * 53) % 300
        -- Alterac Valley pays no Rank Points at the moment, so the demo doesn't either.
        local rp = map == "AV" and 0 or (win and D.RP_PER_WIN or D.RP_PER_LOSS)
        local repWin = { AV = 420, WSG = 90, AB = 130, DI = 110 }
        local rep = floor(repWin[map] * (win and 1 or 0.4)) + (i * 11) % 30
        local honor = win and (1400 + (i * 71) % 400) or (700 + (i * 29) % 300)
        local day = floor((i - 1) / 4) + 1
        local hour = hours[(i % #hours) + 1]
        local started = midnight - day * 86400 + hour * 3600 + (i * 7) % 50 * 60
        -- Arathi Basin has this week's Call to Arms in the demo: its games in the last
        -- three days pay the bonus (150 a win, 35 a loss).
        local cta = map == "AB" and day <= 3 or nil
        if cta then rp = win and D.CTA_RP_PER_WIN or D.CTA_RP_PER_LOSS end
        list[i] = {
            map = map, result = win and "win" or "loss", rp = rp, honor = honor, cta = cta,
            marks = win and D.MARKS_PER_WIN or D.MARKS_PER_LOSS, rep = rep,
            seconds = seconds, queue = queue, hour = hour, ended = started + seconds,
        }
    end
    -- Two matches at the end of the list ended with the Honor wallet full.
    list[3].honorCapped, list[3].honor, list[3].honorLost = true, 0, 1300
    list[7].honorCapped, list[7].honor, list[7].honorLost = true, 210, 1100
    table.sort(list, function(a, b) return a.ended > b.ended end)
    return list
end

local function build()
    local now = time()
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Alliance"
    if faction ~= "Horde" and faction ~= "Alliance" then faction = "Alliance" end
    local rank, into = 9, 1240
    local total = P.Cumulative(rank) + into

    local s = {
        now = now, faction = faction, source = "renown track",
        rank = rank, into = into, total = total, nextCost = D.RANKS[rank + 1].cost,
        title = P.Title(rank, faction), nextTitle = P.Title(rank + 1, faction),
        seasonWeek = 7, cap = 11, capSource = "game", atCap = false, capReached = P.Cumulative(11),
        honor = 23400, honorCap = 25000,
        marks = { WSG = 14, AB = 12, AV = 21, DI = 11 },
        level = 60, levelCap = D.MAX_RANK,
        cta = { key = "AB", title = "Call to Arms: Arathi Basin", endsAt = now + 3 * 86400 + 4 * 3600, source = "calendar" },
        reps = {
            WSG = { standing = 6, value = 11850, next = 21000 },
            AB  = { standing = 5, value = 6400,  next = 9000 },
            AV  = { standing = 7, value = 30200, next = 42000 },
            DI  = { standing = 5, value = 4100,  next = 9000 },
        },
        inBattleground = false,
    }
    s.honorStatus, s.honorRoom = P.HonorStatus(s.honor, s.honorCap, 0.85)

    local history = buildHistory(now)
    local startAt = now - 5 * 86400 - 3 * 3600
    local thisWeek = 0
    for _, m in ipairs(history) do if m.ended >= startAt then thisWeek = thisWeek + 1 end end

    local char = {
        target = 14,
        history = history,
        gear = {
            picks = { legs = true, gloves = true, boots = true, chest = true, r14_2h = true },
            owned = { gloves = true },
            elite = { gloves = true, legs = true },
        },
        best = { rank = rank, total = total },
        weekly = {
            resetAt = startAt + WEEK, startAt = startAt, startTotal = total - 2350, startRank = 8,
            lastTotal = total, honor = 9800, matches = thisWeek, honorLost = 1850,
        },
        lastCap = 11,
        lastWeek = {
            from = startAt - WEEK, to = startAt, rp = 3100, honor = 14200, honorLost = 600,
            matches = 19, wins = 11, winRate = 11 / 19, topMap = "AB",
            startRank = 7, endRank = 8, endTotal = total - 2350,
        },
    }

    local _, classFile = UnitClass("player")
    local chars = {
        [ns.PlayerKey()] = {
            name = UnitName("player"), class = classFile, level = 60, faction = faction,
            rank = rank, total = total, cap = 11, honor = s.honor, honorCap = s.honorCap, best = rank, seen = now,
        },
    }
    for i, alt in ipairs(ALTS) do
        chars[alt.name .. "-Demo"] = {
            name = alt.name, class = alt.class, level = alt.level, faction = faction,
            rank = alt.rank, total = P.Cumulative(alt.rank) + alt.extra, cap = 11,
            honor = alt.honor, honorCap = 25000, best = alt.rank, seen = now - i * 86400 * 2,
        }
    end

    local ladder = {}
    for i, mate in ipairs(GUILDMATES) do
        ladder[mate.name] = {
            rank = mate.rank, total = P.Cumulative(mate.rank) + mate.extra, cap = 11, best = mate.rank,
            class = mate.class, seen = now - i * 2400,
        }
    end

    local session = { start = now - 3 * 3600, rp = 1180, honor = 4200, honorLost = 0,
                      matches = 5, matchSeconds = 5 * 1500, matchRP = 1180 }
    return s, char, chars, ladder, session
end

function Core:StartDemo()
    if self.demo or not self.db then return end
    local _, instanceType = IsInInstance()
    if instanceType == "pvp" or self.match then
        ns.Print(L["Demo mode can't start during a battleground. Try again once your match is logged."])
        return
    end
    local state, char, chars, ladder, session = build()
    self.real = { db = self.db, char = self.char, state = self.state, session = self.session }
    -- Settings and window positions still read from (and save to) your real data.
    self.db = setmetatable({ chars = chars, guilds = { [L["Sample Guild"]] = ladder } }, { __index = self.real.db })
    self.char, self.state, self.session = char, state, session
    self.demo = true
    self.historyVersion = (self.historyVersion or 0) + 1
    self.ratesCache, self.timeCache = nil, nil
    if ns.UI then
        ns.UI:SetDemo(true)
        ns.UI:Open(1)
    end
    ns.Print(L["Demo mode: every tab shows sample data so you can try the planner. Nothing is saved or shared. Type /frp demo again to leave."])
end

function Core:StopDemo()
    if not self.demo then return end
    local real = self.real
    self.db, self.char, self.state, self.session = real.db, real.char, real.state, real.session
    self.demo, self.real = nil, nil
    self.historyVersion = (self.historyVersion or 0) + 1
    self.ratesCache, self.timeCache = nil, nil
    if ns.UI then ns.UI:SetDemo(false) end
    ns.Print(L["Demo mode off: showing your own data again."])
    self:Refresh()
end

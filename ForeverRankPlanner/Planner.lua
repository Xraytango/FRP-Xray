-- Forever Rank Planner
-- Copyright (C) 2026 AddonsByFranny
-- Licensed under the GNU General Public License v3. See LICENSE.
--
-- Pure planning math. No game API calls live here, so this file can be tested
-- outside the game and reused by other addons.

local _, ns = ...
ns = ns or {}

local D = ns.Data or ForeverRankPlannerData
local P = {}
ns.Planner = P

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

-- True when a match can measure Rank Points: rank data was loaded, the player was
-- below the weekly cap, the battleground pays Rank Points at all, and the match was
-- played out (no result and no Rank Points means it was left early).
local function countsForRP(m)
    if m.noRP or m.atCap or (D.NO_RANK_POINTS and D.NO_RANK_POINTS[m.map]) then return false end
    if m.result ~= "win" and m.result ~= "loss" and (m.rp or 0) == 0 then return false end
    return true
end

P.CountsForRP = countsForRP

local function clampRank(rank)
    rank = floor(tonumber(rank) or 0)
    if rank < 0 then return 0 end
    if rank > D.MAX_RANK then return D.MAX_RANK end
    return rank
end

-- Rank Points needed to go from nothing to `rank`.
function P.Cumulative(rank)
    rank = clampRank(rank)
    local total = 0
    for i = 1, rank do
        total = total + D.RANKS[i].cost
    end
    return total
end

P.SEASON_TOTAL = P.Cumulative(D.MAX_RANK)

-- Season total -> rank, points into the next rank, cost of the next rank.
function P.FromTotal(total)
    total = max(0, floor(tonumber(total) or 0))
    local rank, spent = 0, 0
    while rank < D.MAX_RANK and spent + D.RANKS[rank + 1].cost <= total do
        spent = spent + D.RANKS[rank + 1].cost
        rank = rank + 1
    end
    local nextCost = (rank < D.MAX_RANK) and D.RANKS[rank + 1].cost or 0
    return rank, total - spent, nextCost
end

-- Rank + progress into the next rank -> season total.
function P.ToTotal(rank, into)
    return P.Cumulative(rank) + max(0, floor(tonumber(into) or 0))
end

function P.CapForWeek(week)
    week = floor(tonumber(week) or 0)
    if week < 1 then return 0 end
    return D.WEEK_CAPS[min(week, #D.WEEK_CAPS)]
end

-- Highest rank a character of `level` can reach (D.LEVEL_RANK_CAPS). Unknown level = no limit.
function P.MaxRankForLevel(level)
    level = tonumber(level)
    if not level or level <= 0 or not D.LEVEL_RANK_CAPS then return D.MAX_RANK end
    for _, step in ipairs(D.LEVEL_RANK_CAPS) do
        if level >= step.level then return min(step.rank, D.MAX_RANK) end
    end
    return D.LEVEL_RANK_CAPS[#D.LEVEL_RANK_CAPS].rank
end

-- Lowest level that allows `rank`.
function P.LevelForRank(rank)
    rank = clampRank(rank)
    local best
    for _, step in ipairs(D.LEVEL_RANK_CAPS or {}) do
        if step.rank >= rank and (not best or step.level < best) then best = step.level end
    end
    return best or 1
end

-- Earliest season week in which `rank` can be reached.
function P.WeekForRank(rank)
    rank = clampRank(rank)
    for week, cap in ipairs(D.WEEK_CAPS) do
        if cap >= rank then return week end
    end
    return #D.WEEK_CAPS
end

-- First week whose cap equals `cap` (used when the game reports the live cap).
function P.WeekFromCap(cap)
    cap = floor(tonumber(cap) or 0)
    if cap <= 0 then return 0 end
    for week, value in ipairs(D.WEEK_CAPS) do
        if value >= cap then return week end
    end
    return #D.WEEK_CAPS
end

-- 1-based season week for a timestamp; 0 before the season starts.
-- With nextReset (the next weekly reset), weeks turn over at the weekly reset like the
-- game's own systems do, instead of exactly 7 days after the season started.
function P.SeasonWeek(seasonStart, now, nextReset)
    seasonStart, now, nextReset = tonumber(seasonStart), tonumber(now), tonumber(nextReset)
    if not seasonStart or not now or now < seasonStart then return 0 end
    if nextReset and nextReset > now then
        local lastReset = nextReset - D.SECONDS_PER_WEEK
        if lastReset <= seasonStart then return 1 end
        return 1 + ceil((lastReset - seasonStart) / D.SECONDS_PER_WEEK)
    end
    return floor((now - seasonStart) / D.SECONDS_PER_WEEK) + 1
end

function P.Title(rank, faction)
    rank = clampRank(rank)
    if rank == 0 then return "Unranked" end
    local info = D.RANKS[rank]
    if faction == "Horde" then return info.horde end
    if faction == "Alliance" then return info.alliance end
    if info.alliance == info.horde then return info.alliance end
    return info.alliance .. " / " .. info.horde
end

-- Week-by-week path to a target rank.
-- opts.total          current season Rank Points
-- opts.week           current season week (0 = season not started)
-- opts.target         target rank
-- opts.rpPerMatch     average Rank Points per battleground (optional)
-- opts.minutesPerMatch average match length incl. queue (optional)
-- Returns { done, needed, finishWeek, matches, minutes, rows = { {week, cap, goal, points, matches, minutes} } }
function P.BuildPath(opts)
    local total = max(0, floor(tonumber(opts.total) or 0))
    local target = clampRank(opts.target)
    local week = max(1, floor(tonumber(opts.week) or 0))
    local liveCap = tonumber(opts.currentCap)
    local rate = tonumber(opts.rpPerMatch) or 0
    local mins = tonumber(opts.minutesPerMatch) or 0

    local goalTotal = P.Cumulative(target)
    local result = {
        target = target,
        needed = max(0, goalTotal - total),
        done = total >= goalTotal,
        finishWeek = max(week, P.WeekForRank(target)),
        matches = 0,
        minutes = 0,
        rows = {},
    }
    if result.done then
        result.finishWeek = week
        return result
    end

    local running = total
    local lastWeek = max(week, P.WeekForRank(target))
    for w = week, lastWeek do
        local cap = P.CapForWeek(w)
        if w == week and liveCap and liveCap > 0 then cap = liveCap end -- the game knows best
        local goal = min(target, cap)
        local goalPoints = P.Cumulative(goal)
        local points = max(0, goalPoints - running)
        local row = { week = w, cap = cap, goal = goal, points = points }
        if rate > 0 then
            row.matches = ceil(points / rate)
            result.matches = result.matches + row.matches
            if mins > 0 then
                row.minutes = row.matches * mins
                result.minutes = result.minutes + row.minutes
            end
        end
        if points > 0 or w == lastWeek then
            result.rows[#result.rows + 1] = row
        end
        if goalPoints > running then running = goalPoints end
    end
    if rate <= 0 then
        result.matches = nil
        result.minutes = nil
    elseif mins <= 0 then
        result.minutes = nil
    end
    return result
end

-- Averages from recorded matches (history is newest-first), overall and per battleground.
-- Each average only uses the matches that can measure it:
--   Rank Points: not matches played while rank data was missing (noRP), while at the
--     weekly rank cap (atCap), or in a battleground that pays none (D.NO_RANK_POINTS),
--     which would drag the rate toward zero.
--     Bonus-week matches (cta: the battleground had its Call to Arms) pay more, so they
--     get their own Rank Point averages (bonusRp...); the plain ones are regular weeks only.
--   Honor: not matches that ended with the Honor wallet full (honorCapped).
--   Win rate: wins / (wins + losses); matches with an unknown result are left out.
-- Time per match includes the queue, so hourly rates are honest.
local function newBucket()
    return { matches = 0, wins = 0, losses = 0, seconds = 0,
             rpMatches = 0, rp = 0, rpSeconds = 0, rpWin = 0, rpWins = 0, rpLoss = 0, rpLosses = 0,
             bonusRpMatches = 0, bonusRp = 0, bonusRpSeconds = 0, normalRpMatches = 0, normalRp = 0,
             honorMatches = 0, honor = 0, honorSeconds = 0, repMatches = 0, rep = 0, repSeconds = 0 }
end

local function addMatch(b, m)
    local spent = (m.seconds or 0) + (m.queue or 0)
    b.matches = b.matches + 1
    b.seconds = b.seconds + spent
    if m.result == "win" then b.wins = b.wins + 1 elseif m.result == "loss" then b.losses = b.losses + 1 end
    -- Regular-week value of every match that could earn Rank Points: a bonus game counts
    -- at what it would pay in a normal week (150 -> 100, 35 -> 25). Plans use this, so
    -- weeks spent on the bonus battleground still tell how a normal week goes.
    if countsForRP(m) then
        local normal = m.rp or 0
        if m.cta then
            normal = (m.result == "win" and D.RP_PER_WIN) or (m.result == "loss" and D.RP_PER_LOSS) or nil
        end
        if normal then
            b.normalRpMatches = b.normalRpMatches + 1
            b.normalRp = b.normalRp + normal
        end
    end
    if countsForRP(m) and m.cta then
        b.bonusRpMatches = b.bonusRpMatches + 1
        b.bonusRp = b.bonusRp + (m.rp or 0)
        b.bonusRpSeconds = b.bonusRpSeconds + spent
    elseif countsForRP(m) then
        local rp = m.rp or 0
        b.rpMatches = b.rpMatches + 1
        b.rp = b.rp + rp
        b.rpSeconds = b.rpSeconds + spent
        if m.result == "win" then b.rpWin, b.rpWins = b.rpWin + rp, b.rpWins + 1
        elseif m.result == "loss" then b.rpLoss, b.rpLosses = b.rpLoss + rp, b.rpLosses + 1 end
    end
    if m.rep then -- reputation gained inside the match (recorded since 1.1.0)
        b.repMatches = b.repMatches + 1
        b.rep = b.rep + m.rep
        b.repSeconds = b.repSeconds + spent -- match plus queue, like Honor per hour
    end
    if not m.honorCapped then
        b.honorMatches = b.honorMatches + 1
        b.honor = b.honor + (m.honor or 0)
        b.honorSeconds = b.honorSeconds + spent
    end
end

local function finishBucket(t)
    if t.matches > 0 then t.minutesPerMatch = t.seconds / t.matches / 60 end
    if t.wins + t.losses > 0 then t.winRate = t.wins / (t.wins + t.losses) end
    if t.rpMatches > 0 then t.rpPerMatch = t.rp / t.rpMatches end
    if t.rpSeconds > 0 then t.rpPerHour = t.rp / t.rpSeconds * 3600 end
    if t.rpWins > 0 then t.rpPerWin = t.rpWin / t.rpWins end
    if t.rpLosses > 0 then t.rpPerLoss = t.rpLoss / t.rpLosses end
    if t.bonusRpMatches > 0 then t.bonusRpPerMatch = t.bonusRp / t.bonusRpMatches end
    if t.normalRpMatches > 0 then t.normalRpPerMatch = t.normalRp / t.normalRpMatches end
    if t.bonusRpSeconds > 0 then t.bonusRpPerHour = t.bonusRp / t.bonusRpSeconds * 3600 end
    if t.honorMatches > 0 then t.honorPerMatch = t.honor / t.honorMatches end
    if t.honorSeconds > 0 then t.honorPerHour = t.honor / t.honorSeconds * 3600 end
    if t.repMatches > 0 then t.repPerMatch = t.rep / t.repMatches end
    if t.repSeconds > 0 then t.repPerHour = t.rep / t.repSeconds * 3600 end
end

function P.Rates(history, limit)
    limit = limit or 20
    local out = newBucket()
    out.byMap = {}
    if type(history) ~= "table" then return out end
    for i = 1, min(#history, limit) do
        local m = history[i]
        addMatch(out, m)
        local key = m.map or "?"
        out.byMap[key] = out.byMap[key] or newBucket()
        addMatch(out.byMap[key], m)
    end
    finishBucket(out)
    for _, b in pairs(out.byMap) do finishBucket(b) end
    return out
end

-- Whether a match's Rank Points show it was a bonus-week game: true for exactly the
-- Call to Arms amounts (150 a win, 35 a loss), false for exactly the normal amounts
-- (100, 25), nil when they can't tell (0 in Alterac Valley, or cut short by the weekly cap).
function P.IsBonusGame(rp)
    rp = tonumber(rp)
    if not rp then return nil end
    if rp == D.CTA_RP_PER_WIN or rp == D.CTA_RP_PER_LOSS then return true end
    if rp == D.RP_PER_WIN or rp == D.RP_PER_LOSS then return false end
    return nil
end

-- Marks bonus-week games in saved history by their Rank Points, so games from before
-- the addon tracked the bonus, or played while the calendar hadn't loaded, are counted
-- right. Amounts that can't tell keep their flag. Returns how many entries changed.
function P.MarkBonusGames(history)
    local changed = 0
    for _, m in ipairs(type(history) == "table" and history or {}) do
        local bonus = P.IsBonusGame(m.rp)
        if bonus ~= nil and (m.cta or false) ~= bonus then
            m.cta = bonus or nil
            changed = changed + 1
        end
    end
    return changed
end

-- The Marks a match earned. A match always pays 3 for a win and 1 for a loss; at the
-- 30-Mark limit they go to the mailbox, so the bags don't show them. With a known
-- result, that amount is used. Without one, the measured gain is used when it is a
-- payable amount (1 or 3); anything else (a bag count read during the loading screen,
-- or 0 at the limit) is unknown: nil.
function P.MarksForMatch(gained, result)
    if result == "win" then return D.MARKS_PER_WIN end
    if result == "loss" then return D.MARKS_PER_LOSS end
    gained = tonumber(gained)
    if gained == D.MARKS_PER_LOSS or gained == D.MARKS_PER_WIN then return gained end
    return nil
end

-- Corrects Mark counts in saved history to what each match earned (see P.MarksForMatch).
-- Returns how many entries changed.
function P.FixMarkCounts(history)
    local changed = 0
    for _, m in ipairs(type(history) == "table" and history or {}) do
        if m.marks ~= nil then
            local fixed = P.MarksForMatch(m.marks, m.result)
            if fixed ~= m.marks then m.marks, changed = fixed, changed + 1 end
        end
    end
    return changed
end

-- Best battleground for Rank Points per hour (needs at least minMatches games there).
function P.BestMap(rates, minMatches)
    minMatches = minMatches or 3
    local bestKey, bestRate
    for key, b in pairs(rates.byMap or {}) do
        if b.rpMatches >= minMatches and b.rpPerHour and b.rp > 0 and (not bestRate or b.rpPerHour > bestRate) then
            bestKey, bestRate = key, b.rpPerHour
        end
    end
    return bestKey, bestRate
end

-- Best battleground for Honor per hour (needs at least minMatches uncapped games there).
function P.BestHonorMap(rates, minMatches)
    minMatches = minMatches or 3
    local bestKey, bestRate
    for key, b in pairs(rates.byMap or {}) do
        if b.honorMatches >= minMatches and b.honorPerHour and b.honor > 0
            and (not bestRate or b.honorPerHour > bestRate) then
            bestKey, bestRate = key, b.honorPerHour
        end
    end
    return bestKey, bestRate
end

-- Rough matches to the next standing and to Exalted with a battleground's faction.
-- rep    = { value = reputation from the start of Neutral, standing = 4..8, next = threshold }
-- bucket = that battleground's stats from P.Rates (may be nil)
-- turnIns: count Mark turn-ins (Marks a match earns, at the win rate, turned in for rep).
-- Returns { perMatch, toNext, toExalted, matchesNext, matchesExalted, measured, sample }.
function P.RepEstimate(rep, bucket, turnIns)
    if not rep or not rep.value then return nil end
    local out = { toExalted = max(0, D.REP_EXALTED - rep.value), sample = 0 }
    if rep.standing and rep.standing < 8 then
        local nextAt = rep.next or D.REP_THRESHOLDS[rep.standing + 1]
        if nextAt then out.toNext = max(0, nextAt - rep.value) end
    end
    local inMatch = 0
    if bucket and bucket.repMatches and bucket.repMatches > 0 then
        inMatch = bucket.repPerMatch or 0
        out.measured, out.sample = true, bucket.repMatches
    end
    local perMatch = inMatch
    if turnIns ~= false then
        local winRate = (bucket and bucket.winRate) or 0.5
        local marks = winRate * D.MARKS_PER_WIN + (1 - winRate) * D.MARKS_PER_LOSS
        perMatch = perMatch + marks * D.REP_PER_TURNIN / D.MARKS_PER_TURNIN
    end
    out.perMatch = perMatch
    if perMatch > 0 then
        if out.toNext then out.matchesNext = ceil(out.toNext / perMatch) end
        out.matchesExalted = ceil(out.toExalted / perMatch)
    end
    return out
end

-- Honor wallet state: "ok", "warn" or "capped", plus room left.
function P.HonorStatus(honor, cap, warnFraction)
    honor = tonumber(honor) or 0
    cap = tonumber(cap) or 0
    if cap <= 0 then return "ok", nil end
    local room = max(0, cap - honor)
    if honor >= cap then return "capped", 0 end
    if honor >= cap * (warnFraction or 0.85) then return "warn", room end
    return "ok", room
end

-- Totals for a gear shopping list.
-- picks[key]  = true when the item is wanted
-- owned[key]  = true when the rare item is already bought
-- elite[key]  = true when its elite upgrade is wanted (and not yet bought)
-- wallet      = Honor held now; marksHave[markKey] = marks held now
function P.GearPlan(picks, owned, elite, wallet, marksHave)
    picks, owned, elite, marksHave = picks or {}, owned or {}, elite or {}, marksHave or {}
    local plan = {
        honor = 0, items = 0, unpricedElite = 0, rank = 0,
        marks = {}, marksShort = {}, wins = {}, totalWins = 0,
    }
    for _, item in ipairs(D.GEAR) do
        if picks[item.key] then
            if not owned[item.key] then
                plan.items = plan.items + 1
                plan.honor = plan.honor + (item.honor or 0)
                for markKey, count in pairs(item.marks or {}) do
                    plan.marks[markKey] = (plan.marks[markKey] or 0) + count
                end
                if item.rank and item.rank > plan.rank then plan.rank = item.rank end
            end
            if elite[item.key] and (item.eliteHonor or item.eliteRank) then
                if item.eliteHonor then
                    plan.honor = plan.honor + item.eliteHonor
                else
                    plan.unpricedElite = plan.unpricedElite + 1
                end
                local gate = item.eliteRank or item.rank or 0
                if gate > plan.rank then plan.rank = gate end
            end
        end
    end
    for markKey, need in pairs(plan.marks) do
        local short = max(0, need - (tonumber(marksHave[markKey]) or 0))
        plan.marksShort[markKey] = short
        plan.wins[markKey] = ceil(short / D.MARKS_PER_WIN)
        plan.totalWins = plan.totalWins + plan.wins[markKey]
    end
    plan.honorShort = max(0, plan.honor - (tonumber(wallet) or 0))
    return plan
end

-- The wanted purchase the player can make right now, most expensive first so a capped
-- wallet drains as much as possible. Either an unbought item (rank met, Honor and Marks
-- held) or, with `elite`, the elite upgrade of an item already bought (its seal rank met).
-- Returns item, Honor cost, isElite.
function P.NextPurchase(picks, owned, honor, rank, marks, elite)
    picks, owned, marks, elite = picks or {}, owned or {}, marks or {}, elite or {}
    honor, rank = tonumber(honor) or 0, tonumber(rank) or 0
    local best, bestCost, bestElite
    for _, item in ipairs(D.GEAR) do
        if picks[item.key] and not owned[item.key] then
            local affordable = (item.rank or 0) <= rank and (item.honor or 0) <= honor
            if affordable then
                for markKey, count in pairs(item.marks or {}) do
                    if (tonumber(marks[markKey]) or 0) < count then affordable = false end
                end
            end
            if affordable and (not bestCost or item.honor > bestCost) then
                best, bestCost, bestElite = item, item.honor, false
            end
        elseif picks[item.key] and owned[item.key] and elite[item.key] and item.eliteHonor then
            local gate = item.eliteRank or item.rank or 0
            if gate <= rank and item.eliteHonor <= honor and (not bestCost or item.eliteHonor > bestCost) then
                best, bestCost, bestElite = item, item.eliteHonor, true
            end
        end
    end
    return best, bestCost, bestElite
end

-- Honor a match probably lost to the wallet cap: what an uncapped match usually earns,
-- minus what this one earned. nil when there is no uncapped average to compare with.
function P.HonorLost(gained, averagePerMatch)
    averagePerMatch = tonumber(averagePerMatch)
    if not averagePerMatch or averagePerMatch <= 0 then return nil end
    return max(0, floor(averagePerMatch - (tonumber(gained) or 0) + 0.5))
end

-- The week you reach `target` if you keep earning `pace` Rank Points a week,
-- with each week's gains limited by that week's rank cap. nil when not reached by
-- maxWeek (or pace is zero).
-- earnedThisWeek is subtracted from this week's pace, since part of the week is played.
function P.ProjectFinish(total, week, target, pace, earnedThisWeek, maxWeek)
    total, week, pace = tonumber(total) or 0, max(1, floor(tonumber(week) or 1)), tonumber(pace) or 0
    earnedThisWeek = max(0, tonumber(earnedThisWeek) or 0)
    target = clampRank(target)
    local goal = P.Cumulative(target)
    if total >= goal then return week end
    if pace <= 0 then return nil end
    maxWeek = maxWeek or 52
    local running = total
    for w = week, maxWeek do
        local room = P.Cumulative(min(target, P.CapForWeek(w))) - running
        local gain = (w == week) and max(0, pace - earnedThisWeek) or pace
        running = running + max(0, min(gain, room))
        if running >= goal then return w end
    end
    return nil
end

-- Parts of the day used for "best time to play". Hours are local, 0-23.
P.TIME_BLOCKS = {
    { key = "Morning",   from = 6,  to = 12 },
    { key = "Afternoon", from = 12, to = 17 },
    { key = "Evening",   from = 17, to = 22 },
    { key = "Night",     from = 22, to = 6 },
}

function P.BlockForHour(hour)
    hour = tonumber(hour) or 0
    for _, block in ipairs(P.TIME_BLOCKS) do
        if block.from < block.to then
            if hour >= block.from and hour < block.to then return block.key end
        elseif hour >= block.from or hour < block.to then
            return block.key
        end
    end
    return P.TIME_BLOCKS[1].key
end

-- Battlegrounds grouped by the part of the day they ended in.
-- hourOf(entry) returns the local hour of a history entry.
-- Returns rows in TIME_BLOCKS order plus the best block (at least minMatches games).
function P.ByTimeOfDay(history, hourOf, limit, minMatches)
    limit, minMatches = limit or 100, minMatches or 3
    local stats = {}
    for _, block in ipairs(P.TIME_BLOCKS) do
        stats[block.key] = { key = block.key, matches = 0, wins = 0, losses = 0, rpMatches = 0, rp = 0, seconds = 0, queue = 0 }
    end
    if type(history) == "table" then
        for i = 1, min(#history, limit) do
            local m = history[i]
            local b = stats[P.BlockForHour(hourOf(m))]
            b.matches = b.matches + 1
            b.queue = b.queue + (m.queue or 0)
            if m.result == "win" then b.wins = b.wins + 1 elseif m.result == "loss" then b.losses = b.losses + 1 end
            -- Bonus games count at what they would pay in a regular week (150 -> 100,
            -- 35 -> 25): the bonus says nothing about the time of day.
            local rp = m.rp
            if m.cta then
                rp = (m.result == "win" and D.RP_PER_WIN) or (m.result == "loss" and D.RP_PER_LOSS) or nil
            end
            if countsForRP(m) and rp then
                b.rpMatches = b.rpMatches + 1
                b.rp = b.rp + rp
                b.seconds = b.seconds + (m.seconds or 0) + (m.queue or 0)
            end
        end
    end
    local rows, best = {}, nil
    for _, block in ipairs(P.TIME_BLOCKS) do
        local b = stats[block.key]
        if b.matches > 0 then
            if b.wins + b.losses > 0 then b.winRate = b.wins / (b.wins + b.losses) end
            b.avgQueue = b.queue / b.matches
            -- A rate from one or two games says little: shown from minMatches games up.
            if b.seconds > 0 and b.rpMatches >= minMatches then b.rpPerHour = b.rp / b.seconds * 3600 end
            if b.rpMatches >= minMatches and b.rpPerHour and b.rp > 0
                and (not best or b.rpPerHour > best.rpPerHour) then
                best = b
            end
        end
        rows[#rows + 1] = b
    end
    return rows, best
end

-- Totals for history entries that ended in [from, to).
function P.PeriodStats(history, from, to)
    local out = { matches = 0, wins = 0, losses = 0, rp = 0, honor = 0, maps = {} }
    if type(history) ~= "table" then return out end
    for _, m in ipairs(history) do
        local ended = m.ended or 0
        if ended >= from and ended < to then
            out.matches = out.matches + 1
            out.rp = out.rp + (m.rp or 0)
            out.honor = out.honor + (m.honor or 0)
            if m.result == "win" then out.wins = out.wins + 1 elseif m.result == "loss" then out.losses = out.losses + 1 end
            local key = m.map or "?"
            out.maps[key] = (out.maps[key] or 0) + 1
        end
    end
    local bestCount
    for key, count in pairs(out.maps) do
        if not bestCount or count > bestCount or (count == bestCount and key < out.topMap) then
            out.topMap, bestCount = key, count
        end
    end
    if out.wins + out.losses > 0 then out.winRate = out.wins / (out.wins + out.losses) end
    return out
end

-- Legacy Points from ranks: { {rank, earned} }
function P.LegacyRanks(bestRank)
    local list = {}
    for rank, info in ipairs(D.RANKS) do
        if info.legacy then
            list[#list + 1] = { rank = rank, earned = (tonumber(bestRank) or 0) >= rank }
        end
    end
    return list
end

ForeverRankPlannerPlanner = P

-- Forever Rank Planner
-- Copyright (C) 2026 AddonsByFranny
-- Licensed under the GNU General Public License v3. See LICENSE.
--
-- Windows: the planner (Overview, Plan, Gear, History, Alts, Settings tabs)
-- and the mini tracker bar. Built from plain frames, no libraries.

local _, ns = ...
local D, P, L = ns.Data, ns.Planner, ns.L
local Core = ns.Core

local UI = {}
ns.UI = UI

local floor, max, min, format = math.floor, math.max, math.min, string.format

local GOLD = { 0.91, 0.73, 0.14 }
local GOLD_HEX = "|cffe8b923"
local GREY_HEX = "|cff9a9a9a"
local GREEN_HEX = "|cff5fd35f"
local RED_HEX = "|cffff5a4a"
local ORANGE_HEX = "|cffffa040"
local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"
local NOT_READY = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14:14|t"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local WIDTH, HEIGHT = 500, 640
local TABS = { L["Overview"], L["Plan"], L["Gear"], L["History"], L["BGs"], L["Alts"], L["Guild"], L["Settings"] }
local ICON = "Interface\\AddOns\\ForeverRankPlanner\\Media\\Icon"

---------------------------------------------------------------------------
-- Small builders
---------------------------------------------------------------------------

local function skin(frame, alpha)
    if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(0.05, 0.05, 0.06, alpha or 0.94)
    frame:SetBackdropBorderColor(0.36, 0.29, 0.12, 1)
end

local function text(parent, font, x, y, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH(justify or "LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    return fs
end

-- Places a region under another one, so text that wraps never overlaps what follows.
local function stack(region, anchor, gap)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or 4))
    return region
end

-- A row of fixed-width, fixed-height columns, so tables line up in a proportional font.
local function columns(parent, widths, font)
    local row = {}
    for index, width in ipairs(widths) do
        local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
        fs:SetSize(width, 16)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if index > 1 then fs:SetPoint("TOPLEFT", row[index - 1], "TOPRIGHT", 0, 0) end
        row[index] = fs
    end
    function row:Set(...)
        for index = 1, #self do
            self[index]:SetText((select(index, ...)) or "")
        end
    end
    function row:Place(anchor, gap)
        stack(self[1], anchor, gap)
    end
    function row:PlaceAt(y)
        self[1]:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    end
    return row
end

local function bar(parent, x, y, width, height)
    local status = CreateFrame("StatusBar", nil, parent)
    status:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    status:SetSize(width, height or 16)
    status:SetStatusBarTexture(BAR_TEXTURE)
    status:SetMinMaxValues(0, 1)
    status:SetValue(0)
    local bg = status:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.08)
    status.label = status:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status.label:SetPoint("CENTER")
    return status
end

local function setBar(status, value, maximum, r, g, b)
    maximum = (maximum and maximum > 0) and maximum or 1
    status:SetMinMaxValues(0, maximum)
    status:SetValue(min(max(value or 0, 0), maximum))
    status:SetStatusBarColor(r or GOLD[1], g or GOLD[2], b or GOLD[3])
end

local function button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 90, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function checkbox(parent, x, y, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    cb:SetSize(22, 22)
    if label then
        cb.labelText = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cb.labelText:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.labelText:SetText(label)
    end
    cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
    return cb
end

-- Picks the singular or plural text for a count; both are translatable.
local function plural(count, one, many)
    return format(count == 1 and L[one] or L[many], count)
end

local function untilText(seconds)
    seconds = floor(seconds or 0)
    if seconds <= 0 then return L["now"] end
    local days = floor(seconds / 86400)
    local hours = floor((seconds % 86400) / 3600)
    if days > 0 then return format(L["%dd %dh"], days, hours) end
    local minutes = floor((seconds % 3600) / 60)
    if hours == 0 then return format(L["%dm"], max(minutes, 1)) end
    return format(L["%dh %dm"], hours, minutes)
end

local function classColor(classFile)
    local color = classFile and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(classFile))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]))
    if color and color.GenerateHexColor then return "|c" .. color:GenerateHexColor() end
    if color and color.colorStr then return "|c" .. color.colorStr end
    return "|cffffffff"
end

local function savePosition(frame, key)
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    Core.db.positions[key] = { point, relativePoint, x, y }
end

local function restorePosition(frame, key, default)
    local saved = Core.db.positions[key]
    frame:ClearAllPoints()
    if saved then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        frame:SetPoint(unpack(default))
    end
end

local function makeMovable(frame, handle, key)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if not Core.db.settings.lockFrames then frame:StartMoving() end
    end)
    handle:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePosition(frame, key)
    end)
end

local function markText(marks)
    local parts = {}
    for _, mark in ipairs(D.MARKS) do
        parts[#parts + 1] = format("%s %d", mark.key, (marks and marks[mark.key]) or 0)
    end
    return table.concat(parts, "  ·  ")
end

-- First `count` characters of a UTF-8 string (string.sub counts bytes and could cut
-- an accented letter in half).
local function shorten(value, count)
    value = tostring(value or "")
    local chars, cut = 0, #value
    for index = 1, #value do
        local byte = value:byte(index)
        if byte < 128 or byte >= 192 then
            chars = chars + 1
            if chars > count then cut = index - 1 break end
        end
    end
    return value:sub(1, cut)
end

local function rankLabel(rank, faction)
    if rank <= 0 then return L["Unranked"] end
    return format(L["Rank %d %s"], rank, P.Title(rank, faction))
end

---------------------------------------------------------------------------
-- Main window and tabs
---------------------------------------------------------------------------

function UI:CreateMain()
    local f = CreateFrame("Frame", "ForeverRankPlannerFrame", UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("HIGH")
    f:Hide()
    skin(f)
    restorePosition(f, "main", { "CENTER", UIParent, "CENTER", 0, 40 })
    tinsert(UISpecialFrames, "ForeverRankPlannerFrame")

    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(30)
    local headerBg = header:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()
    headerBg:SetColorTexture(0.36, 0.29, 0.12, 0.35)
    makeMovable(f, header, "main")

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 10, 0)
    title:SetText("Forever Rank Planner")
    f.titleText = title

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    f.tabs, f.panels = {}, {}
    local tabWidth = floor((WIDTH - 20) / #TABS)
    for index, name in ipairs(TABS) do
        local tab = CreateFrame("Button", nil, f)
        tab:SetSize(tabWidth - 2, 22)
        tab:SetPoint("TOPLEFT", f, "TOPLEFT", 10 + (index - 1) * tabWidth, -36)
        tab.bg = tab:CreateTexture(nil, "BACKGROUND")
        tab.bg:SetAllPoints()
        tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tab.label:SetPoint("CENTER")
        tab.label:SetWidth(tabWidth - 6)
        if tab.label.SetWordWrap then tab.label:SetWordWrap(false) end
        tab.label:SetText(name)
        tab:SetScript("OnClick", function() UI:SelectTab(index) end)
        f.tabs[index] = tab

        local panel = CreateFrame("Frame", nil, f)
        panel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -66)
        panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
        panel:Hide()
        f.panels[index] = panel
    end

    self.main = f
    self:BuildOverview(f.panels[1])
    self:BuildPlan(f.panels[2])
    self:BuildGear(f.panels[3])
    self:BuildHistory(f.panels[4])
    self:BuildBGs(f.panels[5])
    self:BuildAlts(f.panels[6])
    self:BuildGuild(f.panels[7])
    self:BuildSettings(f.panels[8])
    f:SetScript("OnShow", function() UI:Update(Core.state) end)
    self:SelectTab(1)
end

function UI:SelectTab(index)
    local f = self.main
    for i, tab in ipairs(f.tabs) do
        local active = i == index
        f.panels[i]:SetShown(active)
        tab.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], active and 0.35 or 0.08)
        tab.label:SetFontObject(active and "GameFontNormalSmall" or "GameFontHighlightSmall")
    end
    self.activeTab = index
    self:Update(Core.state)
end

---------------------------------------------------------------------------
-- Overview
---------------------------------------------------------------------------

function UI:BuildOverview(p)
    local w = WIDTH - 28
    local o = {}
    o.rank = text(p, "GameFontNormalLarge", 0, -4, w)
    o.rankBar = stack(bar(p, 0, 0, w, 18), o.rank, 8)
    o.next = stack(text(p, "GameFontHighlightSmall", 0, 0, w), o.rankBar, 6)
    o.cap = stack(text(p, "GameFontHighlight", 0, 0, w), o.next, 6)

    o.cta = stack(text(p, "GameFontHighlight", 0, 0, w), o.cap, 4)
    o.seasonLabel = stack(text(p, "GameFontNormalSmall", 0, 0, w), o.cta, 12)
    o.seasonLabel:SetText(L["Season progress to Rank 14"])
    o.seasonBar = stack(bar(p, 0, 0, w, 14), o.seasonLabel, 4)

    o.honorLabel = stack(text(p, "GameFontNormalSmall", 0, 0, w), o.seasonBar, 12)
    o.honorLabel:SetText(L["Honor wallet"])
    o.honorBar = stack(bar(p, 0, 0, w, 14), o.honorLabel, 4)
    o.honorNote = stack(text(p, "GameFontHighlightSmall", 0, 0, w), o.honorBar, 4)

    o.marksLabel = stack(text(p, "GameFontNormalSmall", 0, 0, w), o.honorNote, 12)
    o.marksLabel:SetText(L["Marks of Honor"])
    o.marks = stack(text(p, "GameFontHighlight", 0, 0, w), o.marksLabel, 4)

    o.sessionLabel = stack(text(p, "GameFontNormalSmall", 0, 0, w), o.marks, 12)
    o.sessionLabel:SetText(L["This session and this week"])
    o.session = stack(text(p, "GameFontHighlight", 0, 0, w), o.sessionLabel, 4)
    o.weekly = stack(text(p, "GameFontHighlight", 0, 0, w), o.session, 4)

    o.legacyLabel = stack(text(p, "GameFontNormalSmall", 0, 0, w), o.weekly, 12)
    o.legacyLabel:SetText(L["Legacy Points from PvP (account-wide)"])
    o.legacy = stack(text(p, "GameFontHighlight", 0, 0, w), o.legacyLabel, 4)
    o.foh = stack(text(p, "GameFontHighlightSmall", 0, 0, w), o.legacy, 4)

    o.source = text(p, "GameFontDisableSmall", 0, 0, w - 236)
    o.source:ClearAllPoints()
    o.source:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 2)
    o.report = button(p, L["Post progress"], 110, function() Core:Report() end)
    o.report:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    o.share = button(p, L["Copy for Discord"], 120, function() UI:ShowCopy(Core:ShareText()) end)
    o.share:SetPoint("RIGHT", o.report, "LEFT", -6, 0)
    self.overview = o
end

function UI:UpdateOverview(s)
    local o = self.overview
    if not s or s.noData then
        o.rank:SetText(L["Waiting for PvP rank data"])
        o.next:SetText(L["The rank track appears once WoW: Forever's PvP season is open. Type /frp debug to see what the game reports."]
            .. " " .. L["Type /frp demo to try the planner with sample data."])
        setBar(o.rankBar, 0, 1)
        o.rankBar.label:SetText("")
    else
        o.rank:SetText(rankLabel(s.rank, s.faction))
        if s.rank >= D.MAX_RANK then
            setBar(o.rankBar, 1, 1, 0.37, 0.83, 0.37)
            o.rankBar.label:SetText(L["Season complete"])
            o.next:SetText(L["You hold the top rank for this season."])
        else
            setBar(o.rankBar, s.into, s.nextCost)
            o.rankBar.label:SetText(format("%s / %s  (%d%%)", ns.Fmt(s.into), ns.Fmt(s.nextCost),
                floor(s.into / max(s.nextCost, 1) * 100)))
            local info = D.RANKS[s.rank + 1]
            o.next:SetText(format(L["%s more Rank Points to %s. Unlocks: %s%s."],
                ns.Fmt(s.nextCost - s.into), rankLabel(s.rank + 1, s.faction), L[info.unlock],
                info.legacy and L[" + a Legacy Point"] or ""))
        end
    end

    if s then
        local resetIn = (Core.char.weekly.resetAt or 0) - time()
        if s.seasonWeek < 1 and s.capSource ~= "game" then
            local startsIn = (Core.db.settings.seasonStart or 0) - time()
            o.cap:SetText(format(L["Season starts %s (in %s)."], date(L["%b %d"], Core.db.settings.seasonStart), untilText(startsIn)))
        elseif s.rank >= D.MAX_RANK then
            o.cap:SetText(format(L["Season week %d."], s.seasonWeek))
        elseif s.levelLocked then
            o.cap:SetText(format(L["%sRank %d is the highest a level %d character can reach.|r Rank Points start again at level %d."],
                ORANGE_HEX, s.levelCap, s.level or 0, s.nextLevel or 60))
        elseif s.atCap then
            o.cap:SetText(format(L["%sAt this week's cap (Rank %d).|r The next rank opens at the weekly reset, in %s."],
                ORANGE_HEX, s.cap, untilText(resetIn)))
        else
            local open = max(0, s.cap - s.rank)
            o.cap:SetText(format(L["Week %d cap: Rank %d. %s|r: %s Rank Points to reach the cap."],
                max(s.seasonWeek, 1), s.cap, GREEN_HEX .. plural(open, "%d rank open this week", "%d ranks open this week"),
                ns.Fmt(max(0, s.capReached - s.total))))
        end

        if s.cta then
            -- The calendar's title, without its "Call to Arms:" prefix (in any language).
            local name = s.cta.title and (s.cta.title:match(":%s*(.+)$") or s.cta.title)
            if not name then
                for _, mark in ipairs(D.MARKS) do if mark.key == s.cta.key then name = L[mark.name] end end
            end
            local line = format(L["Bonus week: %s%s|r, %d Rank Points a win and %d a loss (normally %d and %d), plus extra Honor"],
                GREEN_HEX, name or s.cta.key, D.CTA_RP_PER_WIN, D.CTA_RP_PER_LOSS, D.RP_PER_WIN, D.RP_PER_LOSS)
            if s.cta.endsAt and s.cta.endsAt > time() then
                line = line .. format(L[", for %s more."], untilText(s.cta.endsAt - time()))
            else
                line = line .. "."
            end
            if s.cta.source == "rotation" then line = line .. GREY_HEX .. L[" (from the rotation, not the calendar)|r"] end
            o.cta:SetText(line)
        else
            o.cta:SetText(GREY_HEX .. L["Bonus week: not on the calendar yet. Open the calendar once to load it.|r"])
        end

        setBar(o.seasonBar, s.total, P.SEASON_TOTAL, 0.55, 0.45, 0.2)
        o.seasonBar.label:SetText(format(L["%s / %s Rank Points (%d%%)"], ns.Fmt(s.total), ns.Fmt(P.SEASON_TOTAL),
            floor(s.total / P.SEASON_TOTAL * 100)))

        local r, g, b = 0.35, 0.6, 0.95
        if s.honorStatus == "warn" then r, g, b = 1, 0.63, 0.25 elseif s.honorStatus == "capped" then r, g, b = 1, 0.35, 0.29 end
        setBar(o.honorBar, s.honor, s.honorCap, r, g, b)
        o.honorBar.label:SetText(format(L["%s / %s Honor"], ns.Fmt(s.honor), ns.Fmt(s.honorCap)))
        local note
        if s.honorStatus == "capped" then
            note = RED_HEX .. L["Capped: Honor you earn now is lost. Spend some first.|r"] .. Core:SpendTip(s)
        elseif s.honorStatus == "warn" then
            note = ORANGE_HEX .. format(L["Room for %s more Honor before the cap.|r"], ns.Fmt(s.honorRoom)) .. Core:SpendTip(s)
        else
            local plan = Core:GearPlan()
            if plan.items > 0 then
                note = format(L["Gear goal: %s Honor still needed (%s short)."], ns.Fmt(plan.honor), ns.Fmt(plan.honorShort))
            else
                note = GREY_HEX .. L["Pick gear goals on the Gear tab to track what your Honor is for.|r"]
            end
        end
        local lost = Core.char.weekly.honorLost or 0
        if lost > 0 then
            note = note .. RED_HEX .. format(L[" About %s Honor lost to the cap this week."], ns.Fmt(lost)) .. "|r"
        end
        o.honorNote:SetText(note)
        o.marks:SetText(markText(s.marks))
    end

    local sess = Core.session
    local rate = ""
    if sess.matchSeconds > 0 and (sess.matchRP or 0) > 0 then
        rate = format(L["  ·  %s RP/hr in battlegrounds incl. queues"], ns.Fmt(sess.matchRP / sess.matchSeconds * 3600))
    end
    o.session:SetText(format(L["Session: +%s Rank Points  ·  +%s Honor  ·  %s"],
        ns.Fmt(sess.rp), ns.Fmt(sess.honor), plural(sess.matches, "%d match", "%d matches")) .. rate)
    local weekly = Core.char.weekly
    o.weekly:SetText(format(L["This week: +%s Rank Points  ·  +%s Honor  ·  %s"],
        ns.Fmt(Core:WeeklyRankPoints()), ns.Fmt(weekly.honor or 0), plural(weekly.matches or 0, "%d match", "%d matches")))

    local parts = {}
    for _, item in ipairs(P.LegacyRanks(Core:AccountBestRank())) do
        parts[#parts + 1] = (item.earned and READY or NOT_READY) .. " " .. format(L["Rank %d"], item.rank)
    end
    o.legacy:SetText(table.concat(parts, "   "))
    o.foh:SetText(GREY_HEX .. L["Field of Honor Journey: complete weeks 4, 7 and 10 for 3 more Legacy Points.|r"])

    if s then
        o.source:SetText(format(L["Rank data: %s  ·  cap: %s"], L[s.source],
            s.capSource == "game" and L["from the game"] or L["season schedule"]))
    end
end

---------------------------------------------------------------------------
-- Plan
---------------------------------------------------------------------------

local PLAN_ROWS = 10

function UI:BuildPlan(p)
    local w = WIDTH - 28
    local pl = {}
    local label = text(p, "GameFontNormal", 0, -6)
    label:SetText(L["Target rank:"])
    pl.minus = button(p, "-", 26, function() Core:SetTarget(Core.char.target - 1) end)
    pl.minus:SetPoint("TOPLEFT", p, "TOPLEFT", 92, -2)
    pl.plus = button(p, "+", 26, function() Core:SetTarget(Core.char.target + 1) end)
    pl.plus:SetPoint("LEFT", pl.minus, "RIGHT", 4, 0)
    pl.target = text(p, "GameFontHighlight", 160, -6, w - 160)

    pl.summary = text(p, "GameFontHighlight", 0, -36, w)
    local widths = { 80, 80, 90, 110, 80 }
    pl.header = columns(p, widths, "GameFontNormalSmall")
    pl.header:Place(pl.summary, 12)
    pl.header:Set(L["Week"], L["Week cap"], L["Reach"], L["Rank Points"], L["Matches"])
    pl.rows = {}
    local previous = pl.header[1]
    for i = 1, PLAN_ROWS do
        pl.rows[i] = columns(p, widths)
        pl.rows[i]:Place(previous, 2)
        previous = pl.rows[i][1]
    end
    pl.best = stack(text(p, "GameFontHighlightSmall", 0, 0, w), previous, 10)

    pl.timeLabel = stack(text(p, "GameFontNormalSmall", 0, 0, w), pl.best, 12)
    pl.timeLabel:SetText(L["Best time to play (your last 100 battlegrounds)"])
    local timeWidths = { 110, 70, 100, 90, 70 }
    pl.timeHeader = columns(p, timeWidths, "GameFontNormalSmall")
    pl.timeHeader:Place(pl.timeLabel, 4)
    pl.timeHeader:Set(L["Time of day"], L["Games"],L["Rank Points/hr"], L["Avg queue"], L["Won"])
    pl.timeRows = {}
    previous = pl.timeHeader[1]
    for i = 1, #P.TIME_BLOCKS do
        pl.timeRows[i] = columns(p, timeWidths)
        pl.timeRows[i]:Place(previous, 2)
        previous = pl.timeRows[i][1]
    end
    pl.timeBest = stack(text(p, "GameFontHighlightSmall", 0, 0, w), previous, 6)
    pl.note = stack(text(p, "GameFontDisableSmall", 0, 0, w), pl.timeBest, 10)
    pl.note:SetText(L["Ranks open week by week (Rank 14 from season week 10). Rank Points do not decay and reset each season. Estimates use your own battlegrounds."])
    self.plan = pl
end

function UI:UpdatePlan(s)
    local pl = self.plan
    local target = Core.char.target
    local faction = s and s.faction
    pl.target:SetText(format("%d  %s", target, P.Title(target, faction)))
    for _, row in ipairs(pl.rows) do row:Set() end
    self:UpdateTimes()
    if not s then return end

    local path = Core:Path(target)
    local rates = Core:Rates()
    if path.done then
        pl.summary:SetText(GREEN_HEX .. format(L["Done: you have reached Rank %d this season.|r"], target))
        pl.best:SetText("")
        return
    end

    local summary = format(L["%s more Rank Points. Earliest possible: season week %d."], ns.Fmt(path.needed), path.finishWeek)
    if path.paceWeek then
        summary = summary .. format(L[" At your pace of %s a week: week %d."], ns.Fmt(path.pace), path.paceWeek)
    elseif path.pace then
        summary = summary .. format(L[" At your pace of %s a week you would not reach it this season."], ns.Fmt(path.pace))
    end
    if path.matches then
        summary = summary .. format(L[" About %d battlegrounds at your recent %s Rank Points per match"], path.matches, ns.Fmt(path.rpPerMatch or rates.rpPerMatch or 0))
        if path.minutes then
            summary = summary .. format(L[" (~%s including queues)."], ns.Duration(path.minutes * 60))
        else
            summary = summary .. "."
        end
        if (path.sample or 0) < 5 then
            summary = summary .. GREY_HEX .. format(L[" Rough estimate: only %d battlegrounds so far."], path.sample or 0) .. "|r"
        end
    else
        summary = summary .. L[" Play a few battlegrounds and the planner will estimate matches and hours from your own results."]
    end
    if s.level and target > (s.levelCap or D.MAX_RANK) then
        summary = summary .. ORANGE_HEX .. format(L[" Rank %d also needs level %d (you are %d)."],
            target, P.LevelForRank(target), s.level) .. "|r"
    end
    pl.summary:SetText(summary)

    for i, row in ipairs(path.rows) do
        if i > PLAN_ROWS then break end
        local color = (row.week == max(s.seasonWeek, 1)) and GOLD_HEX or "|cffffffff"
        pl.rows[i]:Set(
            color .. format(L["Week %d"], row.week) .. "|r",
            color .. format(L["Rank %d"], row.cap) .. "|r",
            color .. format(L["Rank %d"], row.goal) .. "|r",
            color .. "+" .. ns.Fmt(row.points) .. "|r",
            color .. (row.matches and ("~" .. row.matches) or "-") .. "|r")
    end

    local bestKey, bestRate = P.BestMap(rates, 3)
    if bestKey then
        pl.best:SetText(format(L["Your best battleground for Rank Points: %s%s|r at %s per hour, queues included."], GOLD_HEX, bestKey, ns.Fmt(bestRate)))
    else
        pl.best:SetText(GREY_HEX .. L["Play 3 or more games in a battleground to compare Rank Points per hour by map.|r"])
    end
end

local TIME_LABELS = {
    Morning = L["Morning (6-12)"],
    Afternoon = L["Afternoon (12-17)"],
    Evening = L["Evening (17-22)"],
    Night = L["Night (22-6)"],
}

function UI:UpdateTimes()
    local pl = self.plan
    local rows, best = Core:TimeOfDay()
    local any = false
    for i, b in ipairs(rows) do
        if b.matches > 0 then
            any = true
            local color = (best and best.key == b.key) and GOLD_HEX or "|cffffffff"
            pl.timeRows[i]:Set(color .. TIME_LABELS[b.key] .. "|r", tostring(b.matches),
                b.rpPerHour and ns.Fmt(b.rpPerHour) or "-", ns.Duration(b.avgQueue),
                b.winRate and format("%d%%", floor(b.winRate * 100)) or "-")
        else
            pl.timeRows[i]:Set(GREY_HEX .. TIME_LABELS[b.key] .. "|r", "-", "-", "-", "-")
        end
    end
    if best then
        pl.timeBest:SetText(format(L["Play in the %s%s|r: %s Rank Points per hour with %s queues on average."],
            GOLD_HEX, L[best.key:lower()], ns.Fmt(best.rpPerHour), ns.Duration(best.avgQueue)))
    elseif any then
        pl.timeBest:SetText(GREY_HEX .. L["Play 3 or more battlegrounds in a part of the day to compare."] .. "|r")
    else
        pl.timeBest:SetText(GREY_HEX .. L["Your battlegrounds are grouped here by the time of day you play them."] .. "|r")
    end
end

---------------------------------------------------------------------------
-- Gear
---------------------------------------------------------------------------

-- The game's Honor icon as inline text, so prices fit the cost column in every
-- language (the vendor shows prices the same way). Falls back to the word Honor.
-- Only a found icon is kept: currency data can arrive after the window is built,
-- and UI:UpdateGear redraws the prices once it does.
local honorIconText
local function honorIcon()
    if not honorIconText then
        local ok, info = pcall(function()
            return C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(D.CURRENCY.HONOR)
        end)
        local icon = ok and type(info) == "table" and info.iconFileID
        if icon and (type(icon) == "number" or type(icon) == "string") then
            honorIconText = "|T" .. icon .. ":12:12|t"
        end
    end
    return honorIconText or nil
end

local function costText(item)
    local icon = honorIcon()
    local parts = { icon and (ns.Fmt(item.honor) .. " " .. icon) or format(L["%s Honor"], ns.Fmt(item.honor)) }
    for markKey, count in pairs(item.marks or {}) do
        parts[#parts + 1] = count .. " " .. markKey
    end
    return table.concat(parts, " + ")
end

function UI:BuildGear(p)
    local w = WIDTH - 28
    local g = { rows = {} }
    local head = columns(p, { 30, 152, 148, 42, 70 }, "GameFontNormalSmall")
    head:PlaceAt(-2)
    head:Set(L["Want"], L["Item"], L["Cost (rank needed)"], L["Bought"], L["Elite seal"])
    for index, item in ipairs(D.GEAR) do
        local y = -16 - (index - 1) * 22
        local row = {}
        row.want = checkbox(p, 0, y, nil, function(checked)
            Core.char.gear.picks[item.key] = checked or nil
            UI:Update(Core.state)
        end)
        row.name = text(p, "GameFontHighlightSmall", 30, y - 5, 150)
        row.name:SetText(L[item.name])
        row.cost = text(p, "GameFontHighlightSmall", 182, y - 5, 146)
        if row.cost.SetWordWrap then row.cost:SetWordWrap(false) end
        row.gate = item.rank and (" (R" .. item.rank .. ")") or ""
        row.cost:SetText(costText(item) .. row.gate)
        row.owned = checkbox(p, 330, y, nil, function(checked)
            Core.char.gear.owned[item.key] = checked or nil
            UI:Update(Core.state)
        end)
        if item.eliteRank or item.eliteHonor then
            local label = "R" .. (item.eliteRank or item.rank or "?")
            if item.eliteHonor then label = label .. " " .. ns.Fmt(item.eliteHonor) end
            row.elite = checkbox(p, 372, y, label, function(checked)
                Core.char.gear.elite[item.key] = checked or nil
                UI:Update(Core.state)
            end)
            row.elite.labelText:SetFontObject("GameFontDisableSmall")
        end
        g.rows[index] = row
    end
    local y = -20 - #D.GEAR * 22
    g.total = text(p, "GameFontHighlight", 0, y, w)
    g.marks = stack(text(p, "GameFontHighlight", 0, 0, w), g.total, 8)
    g.note = stack(text(p, "GameFontDisableSmall", 0, 0, w), g.marks, 12)
    g.note:SetText(L["Live vendor prices. Elite seals upgrade a bought rare piece and unlock at the rank shown. The PvP trinket also costs about 1.5 gold. 3 Marks per win, 1 per loss; you can hold 30 of each."])
    self.gear = g
end

function UI:UpdateGear(s)
    local g = self.gear
    local gear = Core.char.gear
    if not g.iconShown and honorIcon() then -- the Honor icon became available: redraw prices
        g.iconShown = true
        for index, item in ipairs(D.GEAR) do
            g.rows[index].cost:SetText(costText(item) .. g.rows[index].gate)
        end
    end
    for index, item in ipairs(D.GEAR) do
        local row = g.rows[index]
        row.want:SetChecked(gear.picks[item.key] and true or false)
        row.owned:SetChecked(gear.owned[item.key] and true or false)
        if row.elite then row.elite:SetChecked(gear.elite[item.key] and true or false) end
        local locked = s and item.rank and s.rank < item.rank
        row.name:SetTextColor(locked and 0.6 or 1, locked and 0.6 or 1, locked and 0.6 or 1)
    end
    local plan = Core:GearPlan()
    if plan.items == 0 and plan.honor == 0 then
        g.total:SetText(GREY_HEX .. L["Tick the items you want to see the Honor and Marks you still need.|r"])
        g.marks:SetText("")
        return
    end
    local short = plan.honorShort > 0 and format(L["%s short of what you hold"], ns.Fmt(plan.honorShort)) or (GREEN_HEX .. L["you can afford it all now|r"])
    local line = format(L["Still to buy: %s, %s Honor (%s)."], plural(plan.items, "%d item", "%d items"), ns.Fmt(plan.honor), short)
    if plan.rank > 0 then line = line .. format(L[" Needs Rank %d."], plan.rank) end
    if plan.unpricedElite > 0 then line = line .. L[" Elite helm price not published yet."] end
    local rates = Core:Rates()
    if plan.honorShort > 0 and rates.honorPerMatch and rates.honorPerMatch > 0 then
        line = line .. format(L[" About %d battlegrounds of Honor at your recent %s per match."],
            math.ceil(plan.honorShort / rates.honorPerMatch), ns.Fmt(rates.honorPerMatch))
    end
    g.total:SetText(line)

    local parts = {}
    for _, mark in ipairs(D.MARKS) do
        local need = plan.marks[mark.key]
        if need then
            local shortBy = plan.marksShort[mark.key] or 0
            if shortBy > 0 then
                parts[#parts + 1] = format(L["%s %d more (%s)"], mark.key, shortBy, plural(plan.wins[mark.key], "%d win", "%d wins"))
            else
                parts[#parts + 1] = format("%s %s", mark.key, READY)
            end
        end
    end
    if #parts > 0 then
        g.marks:SetText(L["Marks: "] .. table.concat(parts, "  ·  ") ..
            (plan.totalWins > 0 and format(L[". At least %d wins in total."], plan.totalWins) or "."))
    else
        g.marks:SetText(L["No Marks needed."])
    end
end

---------------------------------------------------------------------------
-- History
---------------------------------------------------------------------------

local HISTORY_ROWS = 16

function UI:BuildHistory(p)
    local w = WIDTH - 28
    local h = { rows = {} }
    h.summary = text(p, "GameFontHighlight", 0, -2, w)
    h.maps = stack(text(p, "GameFontHighlightSmall", 0, 0, w), h.summary, 6)
    local widths = { 96, 42, 42, 52, 74, 66, 40, 52 }
    local head = columns(p, widths, "GameFontNormalSmall")
    head:Place(h.maps, 10)
    head:Set(L["Ended"], L["Map"], L["Result"], L["Length"], L["Rank Points"], L["Honor"], L["Marks"], L["Rep"])
    local previous = head[1]
    for i = 1, HISTORY_ROWS do
        h.rows[i] = columns(p, widths)
        h.rows[i]:Place(previous, 2)
        previous = h.rows[i][1]
    end
    self.history = h
end

function UI:UpdateHistory()
    local h = self.history
    local history = Core.char.history
    local rates = Core:Rates()
    if rates.matches == 0 then
        h.summary:SetText(GREY_HEX .. L["No battlegrounds recorded yet. Every match you finish is logged here with its Rank Points, Honor and Marks.|r"])
        h.maps:SetText("")
    else
        local text = format(L["Last %d matches: %d%% won  ·  %s RP and %s Honor per match  ·  %s RP/hr  ·  %s per match with queue"],
            -- "-" when no regular-week game can be averaged (all bonus, capped or Alterac Valley)
            rates.matches, floor((rates.winRate or 0) * 100), rates.rpPerMatch and ns.Fmt(rates.rpPerMatch) or "-",
            ns.Fmt(rates.honorPerMatch or 0), rates.rpPerHour and ns.Fmt(rates.rpPerHour) or "-",
            ns.Duration((rates.minutesPerMatch or 0) * 60))
        if rates.rpPerWin and rates.rpPerLoss then
            text = text .. format(L["  ·  a win is worth %s RP, a loss %s RP"], ns.Fmt(rates.rpPerWin), ns.Fmt(rates.rpPerLoss))
        end
        if rates.bonusRpMatches > 0 then
            text = text .. format(L["  ·  bonus weeks (%d games): %s RP per match, %s RP/hr"], rates.bonusRpMatches,
                ns.Fmt(rates.bonusRpPerMatch or 0), ns.Fmt(rates.bonusRpPerHour or 0))
        end
        h.summary:SetText(text)
        local lines = {}
        for key, b in pairs(rates.byMap) do
            local line = format(L["%s: %d games, %d%% won, %s RP/match, %s RP/hr"], key, b.matches,
                floor((b.winRate or 0) * 100), b.rpPerMatch and ns.Fmt(b.rpPerMatch) or "-",
                b.rpPerHour and ns.Fmt(b.rpPerHour) or "-")
            if b.bonusRpPerHour then
                line = line .. format(L["; bonus weeks %s RP/hr"], ns.Fmt(b.bonusRpPerHour))
            end
            lines[#lines + 1] = line
        end
        table.sort(lines)
        h.maps:SetText(table.concat(lines, "\n"))
    end
    for i = 1, HISTORY_ROWS do
        local m = history[i]
        if m then
            local result = (m.result == "win" and (GREEN_HEX .. L["Win|r"])) or (m.result == "loss" and (RED_HEX .. L["Loss|r"])) or (GREY_HEX .. "?|r")
            h.rows[i]:Set(date(L["%b %d %H:%M"], m.ended or 0), shorten(m.map, 6), result,
                ns.Duration(m.seconds),
                -- bonus-week games show their Rank Points in green
                -- capped games say so (they're left out of every Rank Points average)
                m.atCap and (GREY_HEX .. L["capped"] .. "|r")
                    or ((m.cta and GREEN_HEX or "") .. "+" .. ns.Fmt(m.rp) .. (m.cta and "|r" or "")), "+" .. ns.Fmt(m.honor),
                (m.marks and m.marks > 0) and ("+" .. m.marks) or "-",
                -- reputation with that battleground's faction gained in the game (recorded since 1.1.0)
                m.rep and ("+" .. ns.Fmt(m.rep)) or "-")
        else
            h.rows[i]:Set()
        end
    end
end

---------------------------------------------------------------------------
-- Battlegrounds: Honor per hour and reputation
---------------------------------------------------------------------------

local STANDING_FALLBACK = { [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }

local function standingName(id)
    return _G["FACTION_STANDING_LABEL" .. tostring(id)] or L[STANDING_FALLBACK[id] or "?"]
end

function UI:BuildBGs(p)
    local w = WIDTH - 28
    local b = { honorRows = {}, repRows = {} }
    b.honorTitle = text(p, "GameFontNormal", 0, -2, w)
    b.honorTitle:SetText(L["Honor per hour"])
    local hw = { 92, 40, 38, 74, 74, 70, 84 }
    local head = columns(p, hw, "GameFontNormalSmall")
    head:PlaceAt(-22)
    head:Set(L["BG"], L["Games"], L["Win"], L["Honor/game"], L["Honor/hr"], L["RP/hr"], L["Bonus RP/hr"])
    for i, mark in ipairs(D.MARKS) do
        local row = columns(p, hw)
        row:PlaceAt(-22 - i * 18)
        b.honorRows[i] = row
    end
    local y = -22 - (#D.MARKS + 1) * 18 - 4
    b.honorSummary = text(p, "GameFontHighlightSmall", 0, y, w)
    b.honorSummary:SetHeight(64)
    b.honorSummary:SetJustifyV("TOP")
    if b.honorSummary.SetWordWrap then b.honorSummary:SetWordWrap(true) end

    y = y - 76
    b.repTitle = text(p, "GameFontNormal", 0, y, w)
    b.repTitle:SetText(L["Battleground reputation"])
    local rw = { 40, 148, 62, 62, 80, 80 }
    local rhead = columns(p, rw, "GameFontNormalSmall")
    rhead:PlaceAt(y - 20)
    rhead:Set(L["BG"], L["Standing"], L["Rep/game"], L["Rep/hr"], L["Next standing"], L["Exalted"])
    for i, mark in ipairs(D.MARKS) do
        local row = columns(p, rw)
        row:PlaceAt(y - 20 - i * 18)
        b.repRows[i] = row
    end
    y = y - 20 - (#D.MARKS + 1) * 18 - 4
    b.repNote = text(p, "GameFontDisableSmall", 0, y, w)
    b.repNote:SetHeight(80)
    b.repNote:SetJustifyV("TOP")
    if b.repNote.SetWordWrap then b.repNote:SetWordWrap(true) end
    self.bgs = b
end

function UI:UpdateBGs(s)
    local b = self.bgs
    local rates = Core:BGRates()
    local bestKey, bestRate = P.BestHonorMap(rates, 3)

    for i, mark in ipairs(D.MARKS) do
        local m = rates.byMap[mark.key]
        local row = b.honorRows[i]
        local label = mark.key
        if s and s.cta and s.cta.key == mark.key then label = mark.key .. GREEN_HEX .. L[" (bonus)"] .. "|r" end
        if m and m.matches > 0 then
            local color = (mark.key == bestKey) and GOLD_HEX or ""
            local rpHr
            if D.NO_RANK_POINTS and D.NO_RANK_POINTS[mark.key] then
                rpHr = GREY_HEX .. L["none"] .. "|r"
            else
                rpHr = m.rpPerHour and ns.Fmt(m.rpPerHour) or "-"
            end
            local bonusHr = m.bonusRpPerHour and (GREEN_HEX .. ns.Fmt(m.bonusRpPerHour) .. "|r") or "-"
            row:Set(color .. label .. (color ~= "" and "|r" or ""), tostring(m.matches),
                m.winRate and (floor(m.winRate * 100) .. "%") or "-",
                m.honorPerMatch and ns.Fmt(m.honorPerMatch) or "-",
                m.honorPerHour and (color .. ns.Fmt(m.honorPerHour) .. (color ~= "" and "|r" or "")) or "-",
                rpHr, bonusHr)
        else
            row:Set(GREY_HEX .. label .. "|r", "0", "-", "-", "-", "-", "-")
        end
    end

    local lines = {}
    if bestKey then
        local m = rates.byMap[bestKey]
        lines[#lines + 1] = format(L["Best for Honor: %s, %s an hour (%s a game, queues included)."],
            GOLD_HEX .. bestKey .. "|r", ns.Fmt(bestRate), ns.Fmt(m.honorPerMatch or 0))
        if s and not s.honorUnknown then
            if s.honorStatus == "capped" then
                lines[#lines + 1] = RED_HEX .. L["Your Honor is at the cap: spend some first, or the next games earn nothing.|r"]
            elseif (s.honorRoom or 0) > 0 then
                lines[#lines + 1] = format(L["Room for %s more Honor: about %s of %s."],
                    ns.Fmt(s.honorRoom), ns.Duration(s.honorRoom / bestRate * 3600), bestKey)
            end
        end
        local plan = Core:GearPlan()
        if plan.honorShort > 0 and (m.honorPerMatch or 0) > 0 then
            lines[#lines + 1] = format(L["Your gear goal still needs %s Honor: about %d games of %s (%s)."],
                ns.Fmt(plan.honorShort), math.ceil(plan.honorShort / m.honorPerMatch), bestKey,
                ns.Duration(plan.honorShort / bestRate * 3600))
        end
    else
        lines[#lines + 1] = GREY_HEX .. L["Play at least 3 games of a battleground to compare Honor per hour. Games that end with your Honor wallet full aren't counted.|r"]
    end
    b.honorSummary:SetText(table.concat(lines, "\n"))

    local reps = (s and s.reps) or {}
    local anyRough = false
    for i, mark in ipairs(D.MARKS) do
        local row = b.repRows[i]
        local rep = reps[mark.key]
        -- Average reputation earned inside your games there (objectives, kills, win bonus),
        -- per game and per hour including queues. Mark turn-ins are not part of it.
        local m = rates.byMap[mark.key]
        local perGame = (m and m.repPerMatch) and ns.Fmt(m.repPerMatch) or "-"
        local perHour = (m and m.repPerHour) and ns.Fmt(m.repPerHour) or "-"
        if not rep then
            row:Set(GREY_HEX .. mark.key .. "|r", GREY_HEX .. L["not found yet"] .. "|r", perGame, perHour, "", "")
        elseif (rep.standing or 0) >= 8 then
            row:Set(mark.key, GREEN_HEX .. standingName(8) .. "|r", perGame, perHour,
                GREEN_HEX .. L["done"] .. "|r", GREEN_HEX .. L["done"] .. "|r")
        elseif (rep.standing or 0) < 4 then
            row:Set(mark.key, standingName(rep.standing), perGame, perHour, "-", "-")
        else
            local est = P.RepEstimate(rep, rates.byMap[mark.key], true)
            local floorAt = D.REP_THRESHOLDS[rep.standing] or 0
            local nextAt = rep.next or D.REP_THRESHOLDS[rep.standing + 1] or D.REP_EXALTED
            local standing = format("%s %s / %s", standingName(rep.standing),
                ns.Fmt(max(0, rep.value - floorAt)), ns.Fmt(max(1, nextAt - floorAt)))
            local tint = est.measured and "" or GREY_HEX
            if not est.measured then anyRough = true end
            local function games(n)
                if not n then return "-" end
                return tint .. format(L["~%d games"], n) .. (tint ~= "" and "|r" or "")
            end
            row:Set(mark.key, standing, perGame, perHour, games(est.matchesNext), games(est.matchesExalted))
        end
    end
    local note = format(L["Rep/game and Rep/hr average the reputation you earned inside your games there (Rep/hr includes queues), from up to your last 200 games. Games left add turning in its Marks on top (%d reputation per %d Marks); Marks you spend on gear don't count toward this."],
        D.REP_PER_TURNIN, D.MARKS_PER_TURNIN)
    if anyRough then
        note = note .. " " .. L["Grey: no games of that battleground recorded since 1.1.0 yet, so only Marks are counted and the number of games is too high."]
    end
    if not reps.DI then
        note = note .. " " .. L["Darkspear Islands: open your reputation pane once so the addon can find the faction."]
    end
    b.repNote:SetText(note)
end

---------------------------------------------------------------------------
-- Alts
---------------------------------------------------------------------------

local ALT_ROWS = 18

function UI:BuildAlts(p)
    local w = WIDTH - 28
    local a = { rows = {} }
    a.header = text(p, "GameFontHighlight", 0, -2, w)
    for i = 1, ALT_ROWS do
        a.rows[i] = text(p, "GameFontHighlightSmall", 0, -14 - i * 20, w)
        if a.rows[i].SetWordWrap then a.rows[i]:SetWordWrap(false) end
    end
    self.alts = a
end

function UI:UpdateAlts()
    local a = self.alts
    local list = {}
    for key, c in pairs(Core.db.chars) do
        list[#list + 1] = { key = key, c = c }
    end
    table.sort(list, function(x, y)
        if (x.c.total or 0) ~= (y.c.total or 0) then return (x.c.total or 0) > (y.c.total or 0) end
        return x.key < y.key
    end)
    a.header:SetText(plural(#list, "%d character on this account. PvP Legacy Points are account-wide, so any of them can earn them.",
        "%d characters on this account. PvP Legacy Points are account-wide, so any of them can earn them."))
    for i = 1, ALT_ROWS do
        local c = list[i] and list[i].c
        if c then
            local ago = time() - (c.seen or 0)
            a.rows[i]:SetText(format(L["%s%s|r (%s)  ·  %s  ·  %s RP  ·  %s/%s Honor  ·  %s"],
                classColor(c.class), c.name or list[i].key, tostring(c.level or "?"), rankLabel(c.rank or 0, c.faction),
                ns.Fmt(c.total or 0), ns.Fmt(c.honor or 0), ns.Fmt(c.honorCap or 0),
                ago < 120 and L["now"] or format(L["%s ago"], untilText(ago))))
        else
            a.rows[i]:SetText("")
        end
    end
end

---------------------------------------------------------------------------
-- Guild ladder
---------------------------------------------------------------------------

local GUILD_ROWS = 20

function UI:BuildGuild(p)
    local w = WIDTH - 28
    local gl = { rows = {} }
    gl.header = text(p, "GameFontHighlight", 0, -2, w)
    local widths = { 28, 120, 170, 80, 44 }
    local head = columns(p, widths, "GameFontNormalSmall")
    head:Place(gl.header, 8)
    head:Set("#", L["Name"], L["Rank"], L["Rank Points"], L["Seen"])
    local previous = head[1]
    for i = 1, GUILD_ROWS do
        gl.rows[i] = columns(p, widths)
        gl.rows[i]:Place(previous, 2)
        previous = gl.rows[i][1]
    end
    gl.note = stack(text(p, "GameFontDisableSmall", 0, 0, w), previous, 10)
    gl.note:SetText(L["Guildmates appear here when they run Forever Rank Planner with guild sharing on (Settings). Entries older than 14 days drop off."])
    self.guild = gl
end

function UI:UpdateGuild()
    local gl = self.guild
    local rows, name = Core:GuildLadder()
    for _, row in ipairs(gl.rows) do row:Set() end
    if not rows then
        gl.header:SetText(GREY_HEX .. L["Join a guild to see your guild's PvP ladder.|r"])
        return
    end
    if not Core.db.settings.shareWithGuild then
        gl.header:SetText(ORANGE_HEX .. L["Guild sharing is off. Turn it on in Settings to join your guild's ladder.|r"])
    else
        local others, myPlace = 0, nil
        for index, r in ipairs(rows) do
            if r.me then myPlace = index else others = others + 1 end
        end
        if others == 0 then
            gl.header:SetText(format(L["%s%s|r PvP ladder. No guildmates found yet: they appear when they install Forever Rank Planner."], GOLD_HEX, name))
        else
            gl.header:SetText(format(L["%s%s|r PvP ladder: %s running Forever Rank Planner%s."], GOLD_HEX, name,
                plural(others, "%d guildmate", "%d guildmates"), myPlace and format(L[". You are #%d"], myPlace) or ""))
        end
        -- Keep yourself visible at the bottom when you are below the rows shown.
        if myPlace and myPlace > GUILD_ROWS then
            rows[GUILD_ROWS] = rows[myPlace]
            rows[GUILD_ROWS].place = myPlace
        end
    end
    for i = 1, GUILD_ROWS do
        local r = rows[i]
        if r then
            local e = r.entry
            local ago = time() - (e.seen or 0)
            local nameText = classColor(e.class) .. r.name .. "|r"
            if r.me then nameText = nameText .. GREY_HEX .. L[" (you)|r"] end
            gl.rows[i]:Set(tostring(r.place or i), nameText, rankLabel(e.rank or 0, Core.state and Core.state.faction), ns.Fmt(e.total or 0),
                ago < 300 and L["now"] or format(L["%s ago"], untilText(ago)))
        end
    end
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local SETTINGS = {
    { key = "showMini",       label = L["Show the mini tracker bar"] },
    { key = "showMinimap",    label = L["Show the minimap button"] },
    { key = "lockFrames",     label = L["Lock window positions"] },
    { key = "honorWarn",      label = L["Warn when Honor nears the wallet cap"] },
    { key = "rankUpAlert",    label = L["Announce rank-ups and Legacy Points"] },
    { key = "alertSound",     label = L["Play a sound with alerts"] },
    { key = "shareWithGroup", label = L["Share my rank progress with my group"] },
    { key = "shareWithGuild", label = L["Share my rank progress with my guild (guild ladder)"] },
    { key = "tooltip",        label = L["Show rank progress in player tooltips"] },
    { key = "screenshotOnRankUp", label = L["Take a screenshot when I rank up"] },
    { key = "weeklySummary",  label = L["Show a summary of my week after each weekly reset"] },
}

function UI:BuildSettings(p)
    local w = WIDTH - 28
    local st = { boxes = {} }
    for index, entry in ipairs(SETTINGS) do
        st.boxes[entry.key] = checkbox(p, 0, -(index - 1) * 26, entry.label, function(checked)
            Core.db.settings[entry.key] = checked
            UI:ApplySettings()
        end)
    end
    local y = -#SETTINGS * 26 - 8
    local seasonLabel = text(p, "GameFontNormalSmall", 0, y, w)
    seasonLabel:SetText(L["PvP season start (your local time, YYYY-MM-DD HH:MM)"])
    st.season = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    st.season:SetSize(150, 22)
    st.season:SetPoint("TOPLEFT", p, "TOPLEFT", 6, y - 16)
    st.season:SetAutoFocus(false)
    st.season:SetScript("OnEnterPressed", function(box)
        Core:Slash("season " .. box:GetText())
        box:ClearFocus()
        UI:Update(Core.state)
    end)
    st.season:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    local set = button(p, L["Set"], 60, function()
        Core:Slash("season " .. st.season:GetText())
        UI:Update(Core.state)
    end)
    set:SetPoint("LEFT", st.season, "RIGHT", 8, 0)
    local seasonNote = text(p, "GameFontDisableSmall", 0, y - 44, w)
    seasonNote:SetText(L["Defaults to the Nov 4, 2026 launch. Only used when the game does not report the weekly cap itself."])

    local scaleLabel = text(p, "GameFontNormalSmall", 0, y - 74, 110)
    scaleLabel:SetText(L["Window scale"])
    local smaller = button(p, "-", 26, function() UI:SetScale(Core.db.settings.scale - 0.1) end)
    smaller:SetPoint("TOPLEFT", p, "TOPLEFT", 110, y - 68)
    st.scale = text(p, "GameFontHighlight", 142, y - 73, 50, "CENTER")
    local bigger = button(p, "+", 26, function() UI:SetScale(Core.db.settings.scale + 0.1) end)
    bigger:SetPoint("TOPLEFT", p, "TOPLEFT", 196, y - 68)

    y = y - 104
    local resetSession = button(p, L["Reset session"], 120, function() Core:Slash("reset session") end)
    resetSession:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    st.clearHistory = button(p, L["Clear history"], 120, function(self)
        if self.armed then
            self.armed = nil
            self:SetText(L["Clear history"])
            Core:Slash("reset history")
        else
            -- Armed for 4 seconds; the label goes back if you don't confirm.
            local token = {}
            self.armed = token
            self:SetText(L["Click to confirm"])
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if self.armed == token then
                        self.armed = nil
                        self:SetText(L["Clear history"])
                    end
                end)
            end
        end
    end)
    st.clearHistory:SetPoint("LEFT", resetSession, "RIGHT", 8, 0)
    local debug = button(p, L["Debug report"], 120, function() Core:Debug() end)
    debug:SetPoint("LEFT", st.clearHistory, "RIGHT", 8, 0)

    local about = text(p, "GameFontDisableSmall", 0, y - 40, w)
    about:SetText(format(L["Forever Rank Planner %s by AddonsByFranny. Free and open source (GPLv3). Commands: /frp help"], D.VERSION))
    self.settings = st
end

function UI:UpdateSettings()
    local st = self.settings
    for key, box in pairs(st.boxes) do
        box:SetChecked(Core.db.settings[key] and true or false)
    end
    st.scale:SetText(format("%d%%", floor((Core.db.settings.scale or 1) * 100 + 0.5)))
    if not st.season:HasFocus() then
        st.season:SetText(date("%Y-%m-%d %H:%M", Core.db.settings.seasonStart or D.DEFAULT_SEASON_START))
    end
end

---------------------------------------------------------------------------
-- Mini tracker
---------------------------------------------------------------------------

function UI:CreateMini()
    local m = CreateFrame("Button", "ForeverRankPlannerMini", UIParent, "BackdropTemplate")
    m:SetSize(240, 42)
    m:SetFrameStrata("MEDIUM")
    skin(m, 0.8)
    restorePosition(m, "mini", { "TOP", UIParent, "TOP", 0, -140 })
    makeMovable(m, m, "mini")
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    m:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            Core:Report()
        else
            UI:Toggle()
        end
    end)
    m.title = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    m.title:SetPoint("TOPLEFT", 8, -6)
    m.title:SetPoint("RIGHT", -60, 0)
    m.title:SetJustifyH("LEFT")
    m.cap = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    m.cap:SetPoint("TOPRIGHT", -8, -6)
    m.bar = bar(m, 8, -22, 224, 12)
    m:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Forever Rank Planner")
        GameTooltip:AddLine(Core:ReportLine(), 1, 1, 1, true)
        local s = Core.state
        if s then
            GameTooltip:AddLine(format(L["Honor %s / %s"], ns.Fmt(s.honor), ns.Fmt(s.honorCap)), 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine(L["Left-click: open planner. Right-click: post progress. Drag: move."], 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.mini = m
end

function UI:UpdateMini(s)
    local m = self.mini
    if not m or not m:IsShown() then return end
    if not s or s.noData then
        m.title:SetText(L["PvP rank: waiting for data"])
        m.cap:SetText("")
        setBar(m.bar, 0, 1)
        m.bar.label:SetText("")
        return
    end
    m.title:SetText((self.demoTag or "") .. rankLabel(s.rank, s.faction))
    if s.rank >= D.MAX_RANK then
        m.cap:SetText("")
        setBar(m.bar, 1, 1, 0.37, 0.83, 0.37)
        m.bar.label:SetText(L["Season complete"])
        return
    end
    if s.levelLocked then
        m.cap:SetText(ORANGE_HEX .. format(L["cap %d"], s.levelCap) .. "|r")
    else
        m.cap:SetText(s.cap > 0 and ((s.atCap and ORANGE_HEX or "") .. format(L["cap %d"], s.cap) .. "|r") or "")
    end
    local honorFlag = ""
    if s.honorStatus == "capped" then honorFlag = RED_HEX .. L["  Honor capped|r"]
    elseif s.honorStatus == "warn" then honorFlag = ORANGE_HEX .. L["  Honor near cap|r"] end
    if s.levelLocked then
        setBar(m.bar, s.into, s.nextCost, 1, 0.63, 0.25)
        m.bar.label:SetText(format(L["Next rank at level %d"], s.nextLevel or 60) .. honorFlag)
    elseif s.atCap then
        -- Nothing more to earn toward the next rank this week: count down to the reset.
        setBar(m.bar, s.into, s.nextCost, 1, 0.63, 0.25)
        m.bar.label:SetText(format(L["Next rank opens in %s"], untilText((Core.char.weekly.resetAt or 0) - time())) .. honorFlag)
    else
        setBar(m.bar, s.into, s.nextCost)
        m.bar.label:SetText(format("%s / %s%s", ns.Fmt(s.into), ns.Fmt(s.nextCost), honorFlag))
    end
end

---------------------------------------------------------------------------
-- Copy box: WoW cannot write to the clipboard, so the line is shown selected
-- and the player presses Ctrl+C.
---------------------------------------------------------------------------

function UI:CreateCopy()
    local f = CreateFrame("Frame", "ForeverRankPlannerCopy", UIParent, "BackdropTemplate")
    f:SetSize(520, 110)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 120)
    f:Hide()
    skin(f)
    f:EnableMouse(true)
    tinsert(UISpecialFrames, "ForeverRankPlannerCopy")
    local title = text(f, "GameFontNormal", 14, -12, 480)
    title:SetText(L["Copy for Discord"])
    local hint = text(f, "GameFontHighlightSmall", 14, -32, 480)
    hint:SetText(L["Press Ctrl+C to copy, then paste it into Discord or anywhere else."])
    local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    box:SetSize(488, 24)
    box:SetPoint("TOPLEFT", 20, -52)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    box:SetScript("OnEnterPressed", function() f:Hide() end)
    -- Keep the text intact and selected if the player types into it.
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(f.value or "")
            self:HighlightText()
        end
    end)
    box:SetScript("OnKeyUp", function(_, key)
        local modifier = (IsControlKeyDown and IsControlKeyDown()) or (IsMetaKeyDown and IsMetaKeyDown())
        if key == "C" and modifier then
            f:Hide()
            ns.Print(L["Copied. Paste it into Discord with Ctrl+V."])
        end
    end)
    local close = button(f, L["Close"], 80, function() f:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -12, 10)
    f.box = box
    self.copy = f
end

function UI:ShowCopy(value)
    if not value then return end
    if not self.copy then self:CreateCopy() end
    local f = self.copy
    f.value = value
    f:Show()
    f.box:SetText(value)
    f.box:SetFocus()
    f.box:HighlightText()
    f.box:SetCursorPosition(0)
    f.box:HighlightText()
end

---------------------------------------------------------------------------
-- Weekly summary
---------------------------------------------------------------------------

function UI:CreateWeekly()
    local f = CreateFrame("Frame", "ForeverRankPlannerWeekly", UIParent, "BackdropTemplate")
    f:SetSize(360, 280)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    skin(f)
    f:EnableMouse(true)
    restorePosition(f, "weekly", { "CENTER", UIParent, "CENTER", 0, 80 })
    makeMovable(f, f, "weekly")
    tinsert(UISpecialFrames, "ForeverRankPlannerWeekly")
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("TOPLEFT", 14, -14)
    icon:SetTexture(ICON)
    f.title = text(f, "GameFontNormalLarge", 58, -16, 290)
    f.title:SetText(L["Your PvP week"])
    f.dates = text(f, "GameFontDisableSmall", 58, -38, 290)
    f.lines = {}
    local previous = icon
    for i = 1, 6 do
        local line = text(f, i == 1 and "GameFontHighlightLarge" or "GameFontHighlight", 0, 0, 330)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", i == 1 and 0 or 0, i == 1 and -14 or -6)
        f.lines[i] = line
        previous = line
    end
    local copy = button(f, L["Copy for Discord"], 130, function() UI:ShowCopy(Core:ShareText("week")) end)
    copy:SetPoint("BOTTOMLEFT", 14, 12)
    local open = button(f, L["Open planner"], 110, function()
        f:Hide()
        UI:Open(1)
    end)
    open:SetPoint("LEFT", copy, "RIGHT", 6, 0)
    local close = button(f, L["Close"], 70, function() f:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -14, 12)
    self.weekly = f
end

function UI:ShowWeekly()
    local w = Core.char.lastWeek
    if not w or not self.ready then return end
    if not self.weekly then self:CreateWeekly() end
    local f = self.weekly
    local faction = Core.state and Core.state.faction
    f.dates:SetText(format("%s - %s", date(L["%b %d"], w.from), date(L["%b %d"], w.to - 60)))
    local lines = {}
    lines[#lines + 1] = format(L["+%s Rank Points"], ns.Fmt(w.rp))
    if w.endRank > w.startRank then
        lines[#lines + 1] = format(L["Ranked up: %s to %s"], rankLabel(w.startRank, faction), rankLabel(w.endRank, faction))
    else
        lines[#lines + 1] = format(L["Held %s"], rankLabel(w.endRank, faction))
    end
    if w.matches > 0 then
        lines[#lines + 1] = format(L["%d battlegrounds, %d won (%d%%)"], w.matches, w.wins, floor((w.winRate or 0) * 100))
        if w.topMap then lines[#lines + 1] = format(L["Most played: %s"], w.topMap) end
    else
        lines[#lines + 1] = L["No battlegrounds recorded"]
    end
    local honorLine = format(L["+%s Honor earned"], ns.Fmt(w.honor))
    if (w.honorLost or 0) > 0 then
        honorLine = honorLine .. RED_HEX .. format(L[" (about %s lost to the cap)"], ns.Fmt(w.honorLost)) .. "|r"
    end
    lines[#lines + 1] = honorLine
    local s = Core.state
    if s and not s.noData and not s.levelLocked and s.rank < D.MAX_RANK and s.cap > s.rank then
        lines[#lines + 1] = format(L["This week: ranks up to %d are open, %s Rank Points away."],
            s.cap, ns.Fmt(max(0, s.capReached - s.total)))
    end
    for i, line in ipairs(f.lines) do
        line:SetText(lines[i] or "")
        if i > 1 then line:SetTextColor(1, 1, 1) end
    end
    f.lines[1]:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    f:Show()
end

---------------------------------------------------------------------------
-- Minimap button (no libraries; works with round and square minimaps)
---------------------------------------------------------------------------

-- Which minimap quadrants are rounded, per GetMinimapShape() (same table LibDBIcon uses).
local MINIMAP_SHAPES = {
    ["ROUND"] = { true, true, true, true },
    ["SQUARE"] = { false, false, false, false },
    ["CORNER-TOPLEFT"] = { false, false, false, true },
    ["CORNER-TOPRIGHT"] = { false, false, true, false },
    ["CORNER-BOTTOMLEFT"] = { false, true, false, false },
    ["CORNER-BOTTOMRIGHT"] = { true, false, false, false },
    ["SIDE-LEFT"] = { false, true, false, true },
    ["SIDE-RIGHT"] = { true, false, true, false },
    ["SIDE-TOP"] = { false, false, true, true },
    ["SIDE-BOTTOM"] = { true, true, false, false },
    ["TRICORNER-TOPLEFT"] = { false, true, true, true },
    ["TRICORNER-TOPRIGHT"] = { true, false, true, true },
    ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}

local function placeMinimapButton(button, angle)
    local radians = math.rad(angle or 215)
    local x, y = math.cos(radians), math.sin(radians)
    local quadrant = 1
    if x < 0 then quadrant = quadrant + 1 end
    if y > 0 then quadrant = quadrant + 2 end
    local shape = (GetMinimapShape and GetMinimapShape()) or "ROUND"
    local rounded = (MINIMAP_SHAPES[shape] or MINIMAP_SHAPES.ROUND)[quadrant]
    local w = Minimap:GetWidth() / 2 + 5
    local h = Minimap:GetHeight() / 2 + 5
    if rounded then
        x, y = x * w, y * h
    else
        local diagW = math.sqrt(2 * w * w) - 10
        local diagH = math.sqrt(2 * h * h) - 10
        x = max(-w, min(x * diagW, w))
        y = max(-h, min(y * diagH, h))
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function showTooltip(owner, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    GameTooltip:SetText("Forever Rank Planner")
    GameTooltip:AddLine(Core:ReportLine(), 1, 1, 1, true)
    local s = Core.state
    if s then
        GameTooltip:AddLine(format(L["Honor %s / %s"], ns.Fmt(s.honor), ns.Fmt(s.honorCap)), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(markText(s.marks), 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine(L["Left-click: planner  ·  Right-click: settings  ·  Shift-click: post progress"], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function onIconClick(mouse)
    if IsShiftKeyDown and IsShiftKeyDown() then
        Core:Report()
    elseif mouse == "RightButton" then
        UI:Open(#TABS)
    else
        UI:Toggle()
    end
end

function UI:CreateMinimapButton()
    if not Minimap then return end
    local b = CreateFrame("Button", "ForeverRankPlannerMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local overlay = b:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(50, 50)
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetPoint("TOPLEFT")
    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetSize(24, 24)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    icon:SetPoint("TOPLEFT", 7, -6)

    b:SetScript("OnClick", function(_, mouse) onIconClick(mouse) end)
    b:SetScript("OnEnter", function(self) showTooltip(self, "ANCHOR_LEFT") end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            local angle = math.deg(math.atan2(py / scale - my, px / scale - mx)) % 360
            Core.db.settings.minimapAngle = angle
            placeMinimapButton(self, angle)
        end)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)
    placeMinimapButton(b, Core.db.settings.minimapAngle)
    self.minimapButton = b
end

-- LibDataBroker launcher, for Titan Panel, ElvUI data texts, Bazooka and the like.
-- Only used when another addon has already loaded the library.
function UI:CreateDataBroker()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if not ldb then return end
    local ok, object = pcall(ldb.NewDataObject, ldb, "ForeverRankPlanner", {
        type = "data source",
        label = L["PvP Rank"],
        text = "Forever Rank Planner",
        icon = ICON,
        OnClick = function(_, mouse) onIconClick(mouse) end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("Forever Rank Planner")
            tooltip:AddLine(Core:ReportLine(), 1, 1, 1, true)
            tooltip:AddLine(L["Left-click: planner  ·  Right-click: settings"], 0.6, 0.6, 0.6, true)
        end,
    })
    if not ok then return end
    self.broker = object
    -- With LibDBIcon loaded (most minimap and button-bag addons ship it), use it for the
    -- minimap button so button collectors and minimap skins handle it like any other.
    local icon = LibStub("LibDBIcon-1.0", true)
    if icon then
        local settings = Core.db.settings
        settings.ldbIcon = settings.ldbIcon or {}
        settings.ldbIcon.hide = not settings.showMinimap
        if pcall(icon.Register, icon, "ForeverRankPlanner", object, settings.ldbIcon) then
            self.ldbIcon = icon
        end
    end
end

-- An entry under Esc > Options > AddOns, so the addon is easy to find.
function UI:CreateOptionsCategory()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    local title = text(panel, "GameFontNormalLarge", 16, -16, 400)
    title:SetText("Forever Rank Planner")
    local about = text(panel, "GameFontHighlight", 16, -44, 560)
    about:SetText(L["Plan and track your WoW: Forever PvP season. All settings live in the planner's Settings tab."])
    local open = button(panel, L["Open planner"], 140, function()
        if HideUIPanel and SettingsPanel then HideUIPanel(SettingsPanel) end
        UI:Open(1)
    end)
    open:SetPoint("TOPLEFT", 16, -80)
    local settings = button(panel, L["Open settings"], 140, function()
        if HideUIPanel and SettingsPanel then HideUIPanel(SettingsPanel) end
        UI:Open(#TABS)
    end)
    settings:SetPoint("LEFT", open, "RIGHT", 8, 0)
    pcall(function()
        local category = Settings.RegisterCanvasLayoutCategory(panel, "Forever Rank Planner")
        Settings.RegisterAddOnCategory(category)
    end)
end

-- Marks the window and the mini tracker while demo mode shows sample data.
function UI:SetDemo(on)
    if not self.ready then return end
    local tag = on and ("  " .. RED_HEX .. L["DEMO: sample data"] .. "|r") or ""
    self.main.titleText:SetText("Forever Rank Planner" .. tag)
    self.demoTag = on and (RED_HEX .. L["DEMO"] .. "|r ") or nil
    self:Update(Core.state)
end

function UI:SetScale(scale)
    scale = floor(min(max(tonumber(scale) or 1, 0.7), 1.5) * 10 + 0.5) / 10
    Core.db.settings.scale = scale
    self:ApplySettings()
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

function UI:Init()
    if self.ready then return end
    self:CreateMain()
    self:CreateMini()
    self:CreateDataBroker()
    if not self.ldbIcon then self:CreateMinimapButton() end
    self:CreateOptionsCategory()
    self.ready = true
    self:ApplySettings()
    -- Keeps the reset countdown on the mini tracker current while you sit at the cap.
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(60, function()
            local s = Core.state
            if s and s.atCap then self:UpdateMini(s) end
        end)
    end
end

function UI:ApplySettings()
    if not self.ready then return end
    local settings = Core.db.settings
    self.mini:SetShown(settings.showMini and true or false)
    if self.minimapButton then self.minimapButton:SetShown(settings.showMinimap and true or false) end
    if self.ldbIcon then
        settings.ldbIcon.hide = not settings.showMinimap
        pcall(settings.showMinimap and self.ldbIcon.Show or self.ldbIcon.Hide, self.ldbIcon, "ForeverRankPlanner")
    end
    self.main:SetScale(settings.scale or 1)
    self.mini:SetScale(settings.scale or 1)
    if Core.QueueShare then Core:QueueShare() end
    self:Update(Core.state)
end

function UI:Toggle()
    if not self.ready then return end
    self.main:SetShown(not self.main:IsShown())
end

function UI:Open(tab)
    if not self.ready then return end
    self.main:Show()
    self:SelectTab(tab or self.activeTab or 1)
end

function UI:Update(s)
    if not self.ready then return end
    self:UpdateMini(s)
    if self.broker and s then
        self.broker.text = s.noData and L["PvP: no data"] or format("R%d  %d%%", s.rank,
            s.rank >= D.MAX_RANK and 100 or floor(s.into / max(s.nextCost, 1) * 100))
    end
    if not self.main:IsShown() then return end
    local tab = self.activeTab or 1
    if tab == 1 then self:UpdateOverview(s)
    elseif tab == 2 then self:UpdatePlan(s)
    elseif tab == 3 then self:UpdateGear(s)
    elseif tab == 4 then self:UpdateHistory()
    elseif tab == 5 then self:UpdateBGs(s)
    elseif tab == 6 then self:UpdateAlts()
    elseif tab == 7 then self:UpdateGuild()
    elseif tab == 8 then self:UpdateSettings()
    end
end

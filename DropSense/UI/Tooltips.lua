local _, ns = ...
local unitType = Enum.TooltipDataType.Unit
local drawn
local missingNames
local nextNameRequest = {}
local nameRetrySeconds = 30

local function primary(tip, data)
    if tip ~= GameTooltip or tip:IsForbidden() or not ns.readableTable(data) then return false end
    local info, main = tip:GetProcessingTooltipInfo(), tip:GetPrimaryTooltipInfo()
    return ns.readableTable(info) and ns.readableTable(main) and info == main
        and canaccessvalue(info.tooltipData) and info.tooltipData == data
end

local function rate(hits, windows)
    local value = ("%.1f"):format(100 * hits / windows):gsub("[.,]0$", "")
    if value == "0" and hits > 0 then value = "<0.1" end
    if value == "100" and hits < windows then value = ">99.9" end
    return ("%d/%d (%s%s)"):format(hits, windows, value:gsub("[.,]", ns.decimal), ns.percentSign)
end

local function addQuestLoot(tip, row, samples, needed, finishes)
    if not next(needed) and not finishes then return false end
    local matches, community = {}, {}
    if row then
        for i = 2, #row, 2 do
            local item = row[i]
            if needed[item] or (finishes and finishes[item]) then
                community[item] = row[i + 1]
                matches[#matches + 1] = item
            end
        end
    end
    if samples then
        for item in pairs(needed) do
            if not community[item] and samples[item] and samples[item][1] > 0 then
                matches[#matches + 1] = item
            end
        end
    end
    if finishes then
        for item in pairs(finishes) do
            if not needed[item] and not community[item] then matches[#matches + 1] = item end
        end
    end
    if #matches == 0 then return false end
    table.sort(matches)
    tip:AddLine(ns.header, 1, 0.82, 0)
    for _, item in ipairs(matches) do
        local finish = not needed[item] and finishes and finishes[item]
        local sample = finish or (samples and samples[item])
        tip:AddLine(needed[item] or finish.name, 1, 1, 1)
        tip:AddDoubleLine(ns.communityLabel, community[item] and rate(community[item], row[1]) or ns.noCommunity,
            0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine(ns.personalLabel, sample and rate(sample[1], sample[2]) or ns.noPersonal,
            0.8, 0.8, 0.8, 1, 1, 1)
    end
    return next(community) ~= nil
end

local function itemName(id)
    local cached = C_Item.IsItemDataCachedByID(id)
    if canaccessvalue(cached) and cached then
        local name = C_Item.GetItemNameByID(id)
        if canaccessvalue(name) and type(name) == "string" and name ~= "" and name ~= "?" then
            nextNameRequest[id] = nil
            return name
        end
    end
    missingNames = missingNames or {}
    missingNames[id] = true
    -- Tooltip rebuilds can precede the reply. A failed or lost reply can be retried on a later hover.
    local now = GetTime()
    if not nextNameRequest[id] or now >= nextNameRequest[id] then
        nextNameRequest[id] = now + nameRetrySeconds
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return ns.itemByID:format(id)
end

local function addOtherLoot(tip, row, needed, finishes)
    local indices = {}
    for i = 2, #row, 2 do
        local id = row[i]
        if not needed[id] and not (finishes and finishes[id]) then
            indices[#indices + 1] = i
        end
    end
    if #indices == 0 then return false end
    table.sort(indices, function(a, b)
        if row[a + 1] == row[b + 1] then return row[a] < row[b] end
        return row[a + 1] > row[b + 1]
    end)
    tip:AddLine(ns.otherHeader, 1, 0.82, 0)
    for _, i in ipairs(indices) do
        tip:AddDoubleLine(itemName(row[i]), rate(row[i + 1], row[1]), 1, 1, 1, 1, 1, 1)
    end
    return true
end

local function render(tip, data)
    if not primary(tip, data) or drawn == data then return end
    drawn, missingNames = data, nil
    local guid = data.guid
    local id = ns.creatureID(guid)
    if not id then return end
    local row, samples = ns.drops[id], ns.personal and ns.personal[id]
    if not row and not samples then return end

    local unit = UnitTokenFromGUID(guid)
    if not canaccessvalue(unit) then return end
    unit = unit or "mouseover"
    local current, dead, controlled = UnitGUID(unit), UnitIsDeadOrGhost(unit), UnitPlayerControlled(unit)
    if not canaccessallvalues(current, dead, controlled) or current ~= guid or type(dead) ~= "boolean" or controlled then return end

    ns.flushObjectives()
    local needed = dead and ns.openCorpseNeeds(guid) or ns.needed
    local finishes = dead and ns.corpseFinishes and ns.corpseFinishes[guid]
    local showCredit = addQuestLoot(tip, row, samples, needed, finishes)
    if row and IsShiftKeyDown() and addOtherLoot(tip, row, needed, finishes) then showCredit = true end
    if showCredit then tip:AddLine(ns.credit, 0.65, 0.65, 0.65) end
end

function ns.visibleItemLoaded(id, success)
    return canaccessallvalues(id, success) and success and missingNames and missingNames[id]
end

function ns.installTooltip()
    TooltipDataProcessor.AddTooltipPreCall(unitType, function(tip, data)
        if primary(tip, data) then drawn = nil end
    end)
    TooltipDataProcessor.AddTooltipPostCall(unitType, render)
    GameTooltip:HookScript("OnHide", function()
        missingNames = nil
    end)
end

local function shownUnitData()
    local tip = GameTooltip
    if tip:IsForbidden() or not tip:IsShown() then return end
    local data = tip:GetPrimaryTooltipData()
    if ns.readableTable(data) and canaccessvalue(data.type) and data.type == unitType then return data end
end

function ns.refreshTooltip()
    if shownUnitData() then GameTooltip:RebuildFromTooltipInfo() end
end

function ns.modifierChanged(key)
    if not canaccessvalue(key) or (key ~= "LSHIFT" and key ~= "RSHIFT") then return end
    local data = shownUnitData()
    local npc = data and ns.creatureID(data.guid)
    if not npc or not ns.drops[npc] then return end
    GameTooltip:RebuildFromTooltipInfo()
end

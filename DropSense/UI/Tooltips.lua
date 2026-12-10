local _, ns = ...
local unitType = Enum.TooltipDataType.Unit
local drawn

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

local function render(tip, data)
    if not primary(tip, data) or drawn == data then return end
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
    if not next(needed) and not finishes then return end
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
    if #matches == 0 then return end
    drawn = data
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
    if next(community) then tip:AddLine(ns.credit, 0.65, 0.65, 0.65) end
end

function ns.installTooltip()
    TooltipDataProcessor.AddTooltipPreCall(unitType, function(tip, data)
        if primary(tip, data) then drawn = nil end
    end)
    TooltipDataProcessor.AddTooltipPostCall(unitType, render)
end

function ns.refreshTooltip()
    local tip = GameTooltip
    if tip:IsForbidden() or not tip:IsShown() then return end
    local data = tip:GetPrimaryTooltipData()
    if ns.readableTable(data) and canaccessvalue(data.type) and data.type == unitType then
        tip:RebuildFromTooltipInfo()
    end
end

local _, ns = ...
local unitType = Enum.TooltipDataType.Unit
local drawn

local function primary(tip, data)
    if tip ~= GameTooltip or tip:IsForbidden() or not ns.readableTable(data) then return false end
    local info, main = tip:GetProcessingTooltipInfo(), tip:GetPrimaryTooltipInfo()
    return ns.readableTable(info) and ns.readableTable(main) and info == main
        and canaccessvalue(info.tooltipData) and info.tooltipData == data
end

local function render(tip, data)
    if not primary(tip, data) or drawn == data then return end
    local guid = data.guid
    if not canaccessvalue(guid) or type(guid) ~= "string" then return end
    local id = guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    local row = ns.drops[tonumber(id)]
    if not row then return end

    local unit = UnitTokenFromGUID(guid)
    if not canaccessvalue(unit) then return end
    unit = unit or "mouseover"
    local current, dead, controlled = UnitGUID(unit), UnitIsDeadOrGhost(unit), UnitPlayerControlled(unit)
    if not canaccessallvalues(current, dead, controlled) or current ~= guid or dead ~= false or controlled then return end

    ns.flushObjectives()
    local headerAdded = false
    for index = 2, #row, 2 do
        local name = ns.needed[row[index]]
        if name then
            if not headerAdded then
                tip:AddLine(ns.header, 1, 0.82, 0)
                headerAdded = true
            end
            local hits, windows = row[index + 1], row[1]
            local rate = ("%.1f"):format(100 * hits / windows):gsub("[.,]0$", "")
            if rate == "0" then rate = "<0.1" end
            if rate == "100" and hits < windows then rate = ">99.9" end
            rate = rate:gsub("[.,]", ns.decimal)
            tip:AddLine(ns.rateLine:format(name, rate, hits, windows), 1, 1, 1)
        end
    end
    if headerAdded then
        drawn = data
        tip:AddLine(ns.credit, 0.65, 0.65, 0.65)
    end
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

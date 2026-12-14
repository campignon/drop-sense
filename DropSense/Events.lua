local _, ns = ...
if not ns.header then return end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_DATA_LOAD_RESULT",
    "ADDON_LOADED", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED",
    "MODIFIER_STATE_CHANGED", "ITEM_DATA_LOAD_RESULT",
}) do
    events:RegisterEvent(event)
end
events:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

local dirty, scheduled, tooltipDirty = true, false, false
function ns.flushObjectives()
    if not dirty then return end
    dirty = false
    if ns.refreshObjectives() then tooltipDirty = true end
end

local function refresh()
    scheduled = false
    ns.flushObjectives()
    if tooltipDirty then
        tooltipDirty = false
        ns.refreshTooltip()
    end
end

ns.installTooltip()
events:SetScript("OnEvent", function(_, event, first, second, third)
    if event == "ADDON_LOADED" then
        if first == "DropSense" then ns.loadHistory() end
        return
    elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
        ns.onLoot(event)
        return
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" or event == "LOOT_CLOSED" then
        if ns.onLoot(event, first, second) then ns.refreshTooltip() end
        return
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        ns.lootSpell(first, third)
        return
    elseif event == "MODIFIER_STATE_CHANGED" then
        ns.modifierChanged(first)
        return
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if not ns.visibleItemLoaded(first, second) then return end
        tooltipDirty = true
    else
        if event == "QUEST_ACCEPTED" then ns.rememberQuest(second or first) end
        dirty = true
    end
    if scheduled then return end
    scheduled = true
    C_Timer.After(0, refresh)
end)

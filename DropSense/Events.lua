local _, ns = ...
if not ns.header then return end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_DATA_LOAD_RESULT",
}) do
    events:RegisterEvent(event)
end

local dirty, scheduled = true, false
function ns.flushObjectives()
    if not dirty then return end
    dirty = false
    return ns.refreshObjectives()
end

local function refresh()
    scheduled = false
    if ns.flushObjectives() then ns.refreshTooltip() end
end

ns.installTooltip()
events:SetScript("OnEvent", function(_, event, first, second)
    if event == "QUEST_ACCEPTED" then ns.rememberQuest(second or first) end
    dirty = true
    if scheduled then return end
    scheduled = true
    C_Timer.After(0, refresh)
end)

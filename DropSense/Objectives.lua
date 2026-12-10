local _, ns = ...
ns.needed = {}

local knownQuests = {}
local priorNeeds = {}
local checkedCollapsed = false

local function cleanName(text)
    if not canaccessvalue(text) or type(text) ~= "string" then return end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        :gsub(" ", " "):gsub(" ", " "):gsub("’", "'")
    text = text:match("^%s*(.-)%s*$")
    if text ~= "" and not text:find("[?|]") then return text end
end

local function splitLink(text)
    if not canaccessvalue(text) or type(text) ~= "string" then return end
    local _, links = text:gsub("|H", "")
    if links ~= 1 then return end
    local id, name = text:match("|Hitem:(%d+)[^|]*|h%[([^%]]+)%]|h")
    return tonumber(id), cleanName(name)
end

local function objectiveName(text)
    local name = cleanName(text)
    if not name then return end
    -- Both "Name: 0/10" and "0/10 Name" occur in localized objective text.
    return cleanName(name:match("^(.-)%s*:?%s*%d+%s*/%s*%d+$")
        or name:match("^%d+%s*/%s*%d+%s+(.+)$") or name)
end

local function matchTemplate(questID, objectives)
    local row = ns.questItems[questID]
    if not row or #objectives * 2 ~= #row then return end
    -- Match the entire set of item objectives by distinct required quantity.
    -- The API may present them in a different order from the template.
    local byQuantity = {}
    for i = 1, #row, 2 do byQuantity[row[i]] = row[i + 1] end
    local result = {}
    for i, obj in ipairs(objectives) do
        if not ns.readableTable(obj) or not canaccessallvalues(obj.type, obj.numRequired)
            or obj.type ~= "item" or not byQuantity[obj.numRequired] then return end
        result[i] = byQuantity[obj.numRequired]
        byQuantity[obj.numRequired] = nil
    end
    return result
end

local function resolve(questID, itemIndex, objective, templateItem)
    local id, label = splitLink(objective.text)
    if id and label then return id, label end

    local name = objectiveName(objective.text)
    if not name then return end
    if templateItem then return templateItem, name end

    -- The "required" list, where implemented, is indexed among items only.
    -- Match its label as well: mixed objectives and missing links occur.
    if GetQuestLogItemLink then
        local ok, link = pcall(GetQuestLogItemLink, "required", itemIndex, questID)
        if ok then
            id, label = splitLink(link)
            if id and label == name then return id, name end
        end
    end
end

local function readQuest(questID, needed, previous, completed)
    local complete, failed = C_QuestLog.IsComplete(questID), C_QuestLog.IsFailed(questID)
    if not canaccessallvalues(complete, failed) or failed then return end
    if complete then
        if previous then
            for item in pairs(previous) do completed[item] = true end
        end
        return
    end
    local objectives = C_QuestLog.GetQuestObjectives(questID)
    if not ns.readableTable(objectives) then return end
    local template = matchTemplate(questID, objectives)
    local itemIndex = 0
    local questNeeds = {}
    for i, objective in ipairs(objectives) do
        if not ns.readableTable(objective) or not canaccessvalue(objective.type) then return end
        if objective.type == "item" then
            itemIndex = itemIndex + 1
            local have, want, done = objective.numFulfilled, objective.numRequired, objective.finished
            if canaccessallvalues(have, want, done) and type(have) == "number"
                and type(want) == "number" and have >= 0 and want > 0 then
                local id, name = resolve(questID, itemIndex, objective, template and template[i])
                if id and name and done == false and have < want then
                    needed[id], questNeeds[id] = name, true
                elseif id and previous and previous[id] and (done == true or have >= want) then
                    completed[id] = true
                end
            end
        end
    end
    return questNeeds
end

function ns.rememberQuest(questID)
    if canaccessvalue(questID) and type(questID) == "number" and questID > 0 then
        knownQuests[questID] = true
    end
end

function ns.refreshObjectives()
    local entries, total = C_QuestLog.GetNumQuestLogEntries()
    local visible = 0
    for index = 1, entries do
        local id = C_QuestLog.GetQuestIDForLogIndex(index)
        if canaccessvalue(id) and type(id) == "number" and id > 0 then
            ns.rememberQuest(id)
            visible = visible + 1
        end
    end
    if total and visible < total and not checkedCollapsed then
        checkedCollapsed = true
        for id in pairs(ns.questItems) do
            local active = C_QuestLog.IsOnQuest(id)
            if canaccessvalue(active) and active then ns.rememberQuest(id) end
        end
    end
    local needed, completed = {}, {}
    for questID in pairs(knownQuests) do
        local active = C_QuestLog.IsOnQuest(questID)
        if canaccessvalue(active) and active then
            priorNeeds[questID] = readQuest(questID, needed, priorNeeds[questID], completed)
        else
            knownQuests[questID], priorNeeds[questID] = nil, nil
        end
    end
    -- Another active quest may still need the same item.
    for item in pairs(completed) do
        if not needed[item] then ns.noteLootCompletion(item) end
    end
    for id, name in pairs(needed) do
        if ns.needed[id] ~= name then
            ns.needed = needed
            return true
        end
    end
    for id in pairs(ns.needed) do
        if not needed[id] then
            ns.needed = needed
            return true
        end
    end
end

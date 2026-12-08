-- Run from the repository root with Lua 5.1. No test data enters the ZIP.
local locale = arg[1] or "frFR"
local french = locale == "frFR"
local skull = french and "Crâne d'humain d'Hillsbrad" or "Hillsbrad Human Skull"
function GetLocale() return locale end
local secret = {}
function canaccessvalue(value) return value ~= secret end
function canaccesstable(value) return value ~= secret end
function canaccessallvalues(...)
    for i = 1, select("#", ...) do
        if not canaccessvalue(select(i, ...)) then return false end
    end
    return true
end

local objectives, logIDs = {}, {false, 546}
local reads = 0
C_QuestLog = {
    GetNumQuestLogEntries = function() return #logIDs end,
    GetQuestIDForLogIndex = function(i) return logIDs[i] or nil end,
    IsOnQuest = function(id) return objectives[id] ~= nil end,
    IsComplete = function() return false end,
    IsFailed = function() return false end,
    GetQuestObjectives = function(id) reads = reads + 1; return objectives[id] end,
}
local links = {}
function GetQuestLogItemLink(kind, index, questID)
    assert(kind == "required")
    return links[questID] and links[questID][index]
end

local function objective(kind, name, have, want)
    return {type = kind, text = name .. " : " .. have .. "/" .. want,
            numFulfilled = have, numRequired = want, finished = have >= want}
end
local function guid(id) return "Creature-0-1-2-3-" .. id .. "-0001" end
local data = {type = 2, guid = guid(2267)}
local unitGUID, dead, controlled = data.guid, false, false
function UnitTokenFromGUID() return "mouseover" end
function UnitGUID() return unitGUID end
function UnitIsDeadOrGhost() return dead end
function UnitPlayerControlled() return controlled end

local pre, post, handler, timer
local registered, lines, info = {}, {}, {tooltipData = data}
Enum = {TooltipDataType = {Unit = 2}}
TooltipDataProcessor = {
    AddTooltipPreCall = function(_, callback) pre = callback end,
    AddTooltipPostCall = function(_, callback) post = callback end,
}
GameTooltip = {
    IsForbidden = function() return false end,
    IsShown = function() return true end,
    GetProcessingTooltipInfo = function() return info end,
    GetPrimaryTooltipInfo = function() return info end,
    GetPrimaryTooltipData = function() return data end,
    AddLine = function(_, text) lines[#lines+1] = text end,
}
local function hover()
    lines = {"Native"}
    pre(GameTooltip, data)
    post(GameTooltip, data)
end
GameTooltip.RebuildFromTooltipInfo = hover
C_Timer = {After = function(_, callback) assert(not timer); timer = callback end}
function CreateFrame()
    return {RegisterEvent = function(_, e) registered[e] = true end,
            SetScript = function(_, _, callback) handler = callback end}
end
local function event(e, ...)
    assert(registered[e])
    handler(nil, e, ...)
end
local function flush()
    if timer then
        local callback = timer
        timer = nil
        callback()
    end
end
local ns = {}
for line in io.lines("DropSense/DropSense.toc") do
    if line:match("%.lua%s*$") then
        local path = line:gsub("%s+$", ""):gsub("\\", "/")
        assert(loadfile("DropSense/" .. path))("DropSense", ns)
    end
end

-- Compute the expected line from the shipped sample. Counts can change on import.
local function observedLine(npcID, itemID, name)
    local row = ns.drops[npcID] or {}
    for i = 2, #row, 2 do
        if row[i] == itemID then
            local hits, windows = row[i + 1], row[1]
            local rate = ("%.1f"):format(100 * hits / windows):gsub("%.0$", "")
            if french then rate = rate:gsub("%.", ",") end
            local suffix = french and " %% (%d/%d)" or "%% (%d/%d)"
            return name .. " — " .. rate .. suffix:format(hits, windows)
        end
    end
end

-- A real covered quest and NPC. The item APIs and inventory have no data.
local skullLine = assert(observedLine(2267, 3692, skull))
objectives[546] = {objective("item", skull, 0, 30)}
event("PLAYER_ENTERING_WORLD")
hover()
assert(#lines == 4 and lines[3] == skullLine and lines[4] == ns.credit)
flush()
local before = reads
for _ = 1, 5 do
    post(GameTooltip, data)
    assert(#lines == 4)
    hover()
    assert(#lines == 4)
end
assert(reads == before, "the mouseover must not rescan the quest log")

-- A genuine multi-item template with reversed log order and no cached items.
logIDs[3] = 496
objectives[496] = {objective("item", "Ichor", 0, 1), objective("item", "Tongue", 0, 10)}
event("QUEST_LOG_UPDATE")
flush()
assert(ns.needed[3476] == "Tongue" and ns.needed[3477] == "Ichor")
for _, example in ipairs({{2351, 3476, "Tongue"}, {2354, 3476, "Tongue"}, {2350, 3477, "Ichor"},
                          {2356, 3476, "Tongue"}, {4415, 3477, "Ichor"}}) do
    local npcID, itemID, name = unpack(example)
    data.guid, unitGUID = guid(npcID), guid(npcID)
    hover()
    local expected = observedLine(npcID, itemID, name)
    if expected then
        assert(#lines == 4 and lines[3] == expected)
    else
        assert(#lines == 1, "an unobserved quest item must leave the native tooltip alone")
    end
end
data.guid, unitGUID = guid(2267), guid(2267)
objectives[496][2].numRequired = 1
event("QUEST_LOG_UPDATE")
flush()
assert(not ns.needed[3476] and not ns.needed[3477], "ambiguous counts must not match")
objectives[496] = nil

-- The required-item index skips kill objectives. A second quest needs the
-- same item, and its own completion must not hide the first quest's need.
local link = "|cffffffff|Hitem:3692:0:0|h[" .. skull .. "]|h|r"
logIDs[3] = 900001
objectives[900001] = {objective("monster", skull, 0, 30), objective("item", skull, 0, 12)}
links[900001] = {link}
event("QUEST_ACCEPTED", 3, 900001)
event("QUEST_LOG_UPDATE")
flush()
hover()
assert(#lines == 4 and lines[3] == skullLine)
objectives[546][1] = objective("item", skull, 30, 30)
event("QUEST_WATCH_UPDATE", 546)
flush()
hover()
assert(#lines == 4)
objectives[900001][2] = objective("item", skull, 12, 12)
event("QUEST_LOG_UPDATE")
flush()
assert(#lines == 1, "completing the last objective must refresh the visible tooltip")
hover()
assert(#lines == 1)

-- A stale finished flag, an unrelated required link and a missing name.
objectives[900001][2].finished = false
links[900001] = {"|Hitem:2589|h[Linen Cloth]|h"}
objectives[900001][3] = objective("item", "?", 0, 2)
event("QUEST_LOG_UPDATE")
flush()
hover()
assert(#lines == 1)
objectives[900001][2] = objective("item", skull, 0, 12)
event("QUEST_LOG_UPDATE")
flush()
hover()
assert(#lines == 1, "a different required link cannot identify this objective")
objectives[900001][2].text = link .. ": 0/12"
event("QUEST_LOG_UPDATE")
flush()
hover()
assert(#lines == 4)

dead = true
hover()
assert(#lines == 1)
dead, controlled = false, true
hover()
assert(#lines == 1)
controlled = false
for _, bad in ipairs({guid(999999), "Player-1-ABC", secret}) do
    data.guid, unitGUID = bad, bad
    hover()
    assert(#lines == 1)
end
data.guid, unitGUID = guid(2267), guid(687)
hover()
assert(#lines == 1)
unitGUID = data.guid
objectives[900001] = nil
event("QUEST_REMOVED", 900001)
flush()
hover()
assert(#lines == 1)

-- A collapsed header with a zero ID hides a real starter quest on login.
local tail = french and "Queue de scorpide ouvrier" or "Scorpid Worker Tail"
objectives[789] = {objective("item", tail, 0, 10)}
logIDs = {0}
C_QuestLog.GetNumQuestLogEntries = function() return 1, 1 end
data.guid, unitGUID = guid(3124), guid(3124)
event("PLAYER_ENTERING_WORLD")
hover()
assert(#lines == 4 and lines[3] == assert(observedLine(3124, 4862, tail)))
flush()
objectives[789][1] = objective("item", tail, 10, 10)
event("QUEST_LOG_UPDATE")
flush()
assert(#lines == 1)
print("OK - " .. locale .. " - objectives, cold cache, tooltip lifecycle and counts")

-- Run from the repository root with Lua 5.1. No test data enters the ZIP.
local locale = arg[1] or "frFR"
local french = locale == "frFR"
local skull = french and "Crâne d'humain d'Hillsbrad" or "Hillsbrad Human Skull"
function GetLocale() return locale end
local shifted = false
function IsShiftKeyDown() return shifted end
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
Enum = {TooltipDataType = {Unit = 2}, LootSlotType = {None=0, Item=1, Money=2, Currency=3}}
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
    HookScript = function(tip, script, callback) assert(script == "OnHide"); tip.onHide = callback end,
    AddLine = function(_, text) lines[#lines+1] = text end,
    AddDoubleLine = function(_, label, value) lines[#lines+1] = label .. " | " .. value end,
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
            RegisterUnitEvent = function(_, e, unit) assert(unit == "player"); registered[e] = true end,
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
local function loadAddon()
    local ns = {}
    for line in io.lines("DropSense/DropSense.toc") do
        if line:match("%.lua%s*$") then
            local path = line:gsub("%s+$", ""):gsub("\\", "/")
            assert(loadfile("DropSense/" .. path))("DropSense", ns)
        end
    end
    return ns
end
local ns = loadAddon()

local now = 1000000
function GetServerTime() return now end
function GetTime() return now end
event("ADDON_LOADED", "DropSense")

-- Compute the community line from the shipped sample. Counts can change on import.
local function observedLine(npcID, itemID)
    local row = ns.drops[npcID] or {}
    for i = 2, #row, 2 do
        if row[i] == itemID then
            local hits, windows = row[i + 1], row[1]
            local rate = ("%.1f"):format(100 * hits / windows):gsub("%.0$", "")
            if french then rate = rate:gsub("%.", ",") end
            return ns.communityLabel .. " | " .. hits .. "/" .. windows .. " (" .. rate .. ns.percentSign .. ")"
        end
    end
end

-- A real covered quest and NPC. The item APIs and inventory have no data.
local skullLine = assert(observedLine(2267, 3692))
objectives[546] = {objective("item", skull, 0, 30)}
event("PLAYER_ENTERING_WORLD")
hover()
assert(#lines == 6 and lines[3] == skull and lines[4] == skullLine and lines[6] == ns.credit)
assert(lines[5] == ns.personalLabel .. " | " .. ns.noPersonal)
flush()
local before = reads
for _ = 1, 5 do
    post(GameTooltip, data)
    assert(#lines == 6)
    hover()
    assert(#lines == 6)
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
    local expected = observedLine(npcID, itemID)
    if expected then
        assert(#lines == 6 and lines[3] == name and lines[4] == expected)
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
assert(#lines == 6 and lines[4] == skullLine)
objectives[546][1] = objective("item", skull, 30, 30)
event("QUEST_WATCH_UPDATE", 546)
flush()
hover()
assert(#lines == 6)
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
assert(#lines == 6)

dead = true
hover()
assert(#lines == 6 and lines[4] == skullLine and lines[5] == ns.personalLabel .. " | " .. ns.noPersonal)
post(GameTooltip, data)
assert(#lines == 6 and not next(ns.personal), "hovering an unlooted corpse must not count it")
controlled = true
hover()
assert(#lines == 1)
dead, controlled = secret, false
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
assert(#lines == 6 and lines[3] == tail and lines[4] == assert(observedLine(3124, 4862)))
flush()
objectives[789][1] = objective("item", tail, 10, 10)
event("QUEST_LOG_UPDATE")
flush()
assert(#lines == 1)

local slots, units, fishing = {}, {}, false
function IsFishingLoot() return fishing end
function GetNumLootItems() return #slots end
function GetLootSlotType(i) return slots[i].kind end
function GetLootSlotLink(i) return slots[i].link end
function GetLootSourceInfo(i) return unpack(slots[i].sources) end
function UnitGUID(token) return units[token] and units[token].guid end
function UnitIsDeadOrGhost(token) return units[token] and units[token].dead end
function UnitPlayerControlled() return false end
function CanLootUnit() return #slots > 0, #slots > 0 end
function UnitIsTapDenied(token) return units[token].denied or false end
function UnitTokenFromGUID(g)
    for token, state in pairs(units) do
        if state.guid == g then return token end
    end
end
C_Spell = {GetSpellName = function(id) return ({[8613]="Skinning", [8618]="Skinning"})[id] end}
local function corpse(id, serial) return guid(id) .. serial end
local function itemSlot(id, ...)
    return {kind=1, link="|Hitem:" .. id .. ":0|h[Test]|h", sources={...}}
end
local function loot(source, contents)
    units = {mouseover = {guid=source, dead=true}}
    slots = contents
    event("LOOT_READY", false)
    event("LOOT_OPENED", false, false)
    event("LOOT_CLOSED")
end
local function point(id)
    data.guid = guid(id)
    units = {mouseover = {guid=data.guid, dead=false}}
    hover()
end
local function pointCorpse(g)
    data.guid = g
    units = {mouseover = {guid=g, dead=true}}
    hover()
end
local function sample(npc, item, hits, attempts)
    local v = assert(ns.personal[npc] and ns.personal[npc][item])
    assert(v[1] == hits and v[2] == attempts, ("%d:%d expected %d/%d got %d/%d")
        :format(npc, item, hits, attempts, v[1], v[2]))
end
local function personalLine(value) return ns.personalLabel .. " | " .. value end
logIDs, objectives = {496}, {[496] = {objective("item", "Tongue", 0, 10), objective("item", "Ichor", 0, 1)}}
event("QUEST_LOG_UPDATE")
flush()
local scanCount = reads
-- Five hits, four other drops and one empty corpse. The client can clear both
-- loot flags before the empty window opens, even for an eligible corpse.
for serial = 1, 9 do
    local g = corpse(2354, serial)
    loot(g, {itemSlot(serial <= 5 and 3476 or 3730, g, 1)})
end
sample(2354, 3476, 5, 9)
local empty = corpse(2354, 10)
pointCorpse(empty)
units.target = units.mouseover
slots = {}
event("LOOT_READY", true)
event("LOOT_OPENED", true, false)
event("LOOT_CLOSED")
sample(2354, 3476, 5, 10)
assert(lines[5] == personalLine("5/10 (50" .. ns.percentSign .. ")"))
loot(empty, {})
sample(2354, 3476, 5, 10)
for _, denied in ipairs({true, secret}) do
    units = {mouseover = {guid=corpse(2354, 11), dead=true, denied=denied}}
    event("LOOT_OPENED", false, false)
    event("LOOT_CLOSED")
end
sample(2354, 3476, 5, 10)

for serial = 1, 4 do
    local g = corpse(2356, serial)
    -- One corpse offered only money, one had an empty window.
    local contents = serial == 1 and {} or {itemSlot(3730, g, 1)}
    if serial == 2 then contents = {{kind=2, sources={g, 25}}} end
    loot(g, contents)
end
sample(2356, 3476, 0, 4)
point(2356)
assert(#lines == 1, "misses alone cannot establish a source")
local fifth = corpse(2356, 5)
local contents = {itemSlot(3476, fifth, 2), itemSlot(3476, fifth, 1)}
pointCorpse(fifth)
assert(#lines == 1)
loot(fifth, contents)
assert(#lines == 5 and lines[5] == personalLine("1/5 (20" .. ns.percentSign .. ")"),
    "first personal discovery refreshes the tooltip on that corpse")
loot(fifth, contents)
point(2356)
assert(#lines == 5 and lines[3] == "Tongue" and lines[4] == ns.communityLabel .. " | " .. ns.noCommunity)
assert(lines[5] == personalLine("1/5 (20" .. ns.percentSign .. ")"))
sample(2356, 3477, 0, 5)
assert(reads == scanCount)

-- A known pair can show a measured zero. Area loot attributes each slot to its corpses.
local a, b = corpse(2351, 1), corpse(2356, 6)
pointCorpse(a)
assert(lines[5] == personalLine(ns.noPersonal))
loot(a, {itemSlot(3730, a, 1, b, 2), itemSlot(3476, b, 3)})
assert(lines[5] == personalLine("0/1 (0" .. ns.percentSign .. ")"))
point(2351)
assert(lines[4] == observedLine(2351, 3476) and lines[5] == personalLine("0/1 (0" .. ns.percentSign .. ")"))
sample(2356, 3476, 2, 6)

-- A fresh Lua namespace with the same per-character SavedVariables keeps counts
-- and remembers an already opened corpse across a reload.
ns = loadAddon()
event("ADDON_LOADED", "DropSense")
event("PLAYER_ENTERING_WORLD")
flush()
loot(fifth, contents)
sample(2356, 3476, 2, 6)
point(2356)
assert(lines[5] == personalLine("2/6 (" .. (french and "33,3" or "33.3") .. ns.percentSign .. ")"))

local unlisted = 999998
local c = corpse(unlisted, 1)
pointCorpse(c)
slots = {itemSlot(3477, c, 1)}
event("LOOT_READY", true)
objectives[496][2] = objective("item", "Ichor", 1, 1)
event("QUEST_LOG_UPDATE")
flush()
slots = {}
event("LOOT_READY", true)
event("LOOT_OPENED", true, false)
event("LOOT_CLOSED")
sample(unlisted, 3477, 1, 1)
assert(lines[3] == "Ichor" and lines[4] == ns.communityLabel .. " | " .. ns.noCommunity
    and lines[5] == personalLine("1/1 (100" .. ns.percentSign .. ")"))
pointCorpse(corpse(unlisted, 2))
assert(#lines == 1, "another corpse of the same species did not complete the objective")
point(unlisted)
assert(#lines == 1, "a living creature must not inherit a completed objective")
pointCorpse(c)
assert(#lines == 5 and lines[3] == "Ichor")
objectives[496][2] = objective("item", "Ichor", 0, 1)
event("QUEST_LOG_UPDATE")
flush()
point(unlisted)
assert(lines[3] == "Ichor" and lines[4] == ns.communityLabel .. " | " .. ns.noCommunity)

-- Unattributable windows leave the counters untouched.
local ambiguous = corpse(2356, 7)
units = {target={guid=ambiguous, dead=true}, mouseover={guid=c, dead=true}}
slots = {}
event("LOOT_OPENED", false, false)
event("LOOT_CLOSED")
slots = {itemSlot(3476, ambiguous, 1)}
event("LOOT_READY", true)
event("LOOT_OPENED", true, true) -- container
event("LOOT_CLOSED")
loot(ambiguous, {itemSlot(3476, secret, 1)})
loot(ambiguous, {itemSlot(3476, "GameObject-0-1-2-3-99-01", 1)})
slots = {{kind=1, sources={ambiguous, 1}}} -- uncached item link before auto-loot
event("LOOT_READY", true)
slots = {}
event("LOOT_OPENED", true, false)
event("LOOT_CLOSED")
event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8618)
loot(ambiguous, {itemSlot(3476, ambiguous, 1)})
fishing = true
loot(ambiguous, {itemSlot(3476, ambiguous, 1)})
fishing = false
sample(2356, 3476, 2, 6)

-- Auto-loot can close without OPENED. Shared objectives count a single attempt.
local linkTongue = "|Hitem:3476:0|h[Tongue]|h"
logIDs[2] = 900002
objectives[900002] = {objective("item", linkTongue, 0, 2)}
event("QUEST_LOG_UPDATE")
flush()
slots = {itemSlot(3476, ambiguous, 1)}
event("LOOT_READY", true)
event("LOOT_CLOSED")
sample(2356, 3476, 3, 7)
point(2356)
assert(#lines == 5)

-- A cleared slot can retain its index. Later populated slots can reveal a hit.
local partial = corpse(2356, 8)
units = {target = {guid=partial, dead=true}}
slots = {itemSlot(3730, partial, 1)}
event("LOOT_READY", true)
slots = {{kind=0}, itemSlot(3476, partial, 1)}
event("LOOT_READY", true)
slots = {{kind=0}, {kind=0}}
event("LOOT_OPENED", true, false)
event("LOOT_CLOSED")
sample(2356, 3476, 4, 8)

-- Conflicting candidates across empty snapshots, bag loot, and stale auto-loot.
units = {target={guid=corpse(2356, 9), dead=true}}
slots = {}
event("LOOT_READY", true)
units.target.guid = corpse(2356, 10)
event("LOOT_OPENED", true, false)
event("LOOT_CLOSED")
event("LOOT_OPENED", false, true)
event("LOOT_CLOSED")
slots = {itemSlot(3476, units.target.guid, 1)}
event("LOOT_READY", true)
now = now + 5
event("LOOT_CLOSED")
sample(2356, 3476, 4, 8)

-- A cold slot link becomes available without losing slots. Logging out with the
-- confirmed window still open saves the sample once, in either teardown order.
local last = corpse(2356, 11)
units = {mouseover = {guid=last, dead=true}}
slots = {{kind=1, sources={last, 1}}}
event("LOOT_READY", false)
slots = {itemSlot(3476, last, 1)}
event("LOOT_OPENED", false, false)
event("PLAYER_LEAVING_WORLD")
event("PLAYER_LOGOUT")
sample(2356, 3476, 5, 9)

-- Fresh character with the same quests has no personal discoveries or measurements.
DropSenseHistory = nil
ns = loadAddon()
event("ADDON_LOADED", "DropSense")
event("PLAYER_ENTERING_WORLD")
flush()
point(2356)
assert(#lines == 1)
point(2351)
assert(lines[5] == personalLine(ns.noPersonal))

-- A full quest can be marked complete after the loot window closes. Only the
-- corpse that supplied the final item retains it, including after a UI reload.
local earlier, final, other = corpse(3124, 201), corpse(3124, 202), corpse(3124, 203)
logIDs, objectives = {789}, {[789]={objective("item", tail, 8, 10)}}
event("QUEST_LOG_UPDATE")
flush()
loot(earlier, {itemSlot(4862, earlier, 1)})
pointCorpse(final)
assert(lines[3] == tail and lines[5] == personalLine("1/1 (100" .. ns.percentSign .. ")"))
loot(final, {itemSlot(4862, final, 1), itemSlot(3730, other, 1)})
C_QuestLog.IsComplete = function(id) return id == 789 end
event("QUEST_LOG_UPDATE")
flush()
local finalLine = personalLine("2/3 (" .. (french and "66,7" or "66.7") .. ns.percentSign .. ")")
assert(#lines == 6 and lines[3] == tail and lines[4] == observedLine(3124, 4862) and lines[5] == finalLine)
for _, g in ipairs({earlier, other}) do
    pointCorpse(g)
    assert(#lines == 1)
end
point(3124)
assert(#lines == 1)
ns = loadAddon()
event("ADDON_LOADED", "DropSense")
event("PLAYER_ENTERING_WORLD")
flush()
pointCorpse(final)
assert(#lines == 6 and lines[5] == finalLine)
loot(final, {itemSlot(4862, final, 1)})
sample(3124, 4862, 2, 3)

-- A known item stays visible while auto-loot completes the quest. Closing the
-- window replaces the pre-loot figure even if the pointer never moves.
C_QuestLog.IsComplete = function() return false end
objectives[789] = {objective("item", tail, 9, 10)}
event("QUEST_LOG_UPDATE")
flush()
local nextFinal = corpse(3124, 204)
pointCorpse(nextFinal)
slots = {itemSlot(4862, nextFinal, 1)}
event("LOOT_READY", true)
event("LOOT_OPENED", true, false)
objectives[789] = {objective("item", tail, 10, 10)}
event("QUEST_LOG_UPDATE")
flush()
assert(lines[5] == finalLine)
event("LOOT_CLOSED")
assert(lines[5] == personalLine("3/4 (75" .. ns.percentSign .. ")"))
pointCorpse(final)
assert(lines[5] == finalLine, "the older final result keeps its original counts")

-- Abandoning a quest after seeing an item must not pin it. Multiple sources
-- offering the final item in one area-loot window must not be guessed apart.
local d, e = corpse(3124, 205), corpse(3124, 206)
objectives[789] = {objective("item", tail, 9, 10)}
event("QUEST_LOG_UPDATE")
flush()
loot(d, {itemSlot(4862, d, 1)})
objectives[789] = nil
event("QUEST_REMOVED", 789)
flush()
pointCorpse(d)
assert(#lines == 1)
objectives[789] = {objective("item", tail, 9, 10)}
event("QUEST_LOG_UPDATE")
flush()
loot(d, {itemSlot(4862, d, 1, e, 1)})
objectives[789] = {objective("item", tail, 10, 10)}
event("QUEST_LOG_UPDATE")
flush()
for _, g in ipairs({d, e}) do
    pointCorpse(g)
    assert(#lines == 1)
end
-- Show all 32 other items at once, including a cold name and tied rates.
-- These mock observations only live in this test process.
local fixture, small = 900112, 900113
local row = {100, 4862, 60}
for id = 101, 132 do
    row[#row + 1] = id
    row[#row + 1] = id == 132 and 40 or 1
end
ns.drops[fixture], ns.drops[small] = row, {3, 132, 2}
local names = {}
for id = 101, 131 do names[id] = "Name " .. id end
local nameReads, nameRequests = 0, {}
C_Item = {
    IsItemDataCachedByID = function(id) nameReads = nameReads + 1; return names[id] ~= nil end,
    GetItemNameByID = function(id) return assert(names[id]) end,
    RequestLoadItemDataByID = function(id)
        nameRequests[id] = (nameRequests[id] or 0) + 1
    end,
}
local function key(keyName, pressed)
    if keyName == "LSHIFT" or keyName == "RSHIFT" then shifted = pressed end
    event("MODIFIER_STATE_CHANGED", keyName, pressed and 1 or 0)
end
local function otherLine(label, hits, total)
    return label .. " | " .. hits .. "/" .. total .. " (" .. math.floor(hits * 100 / total) .. ns.percentSign .. ")"
end
objectives[789] = {objective("item", tail, 0, 10)}
event("QUEST_LOG_UPDATE")
flush()
point(fixture)
local questLines = table.concat(lines, "\n")
local questReads = reads
assert(#lines == 6 and nameReads == 0 and not next(nameRequests))
key("LSHIFT", true)
assert(#lines == 39 and lines[3] == tail and lines[6] == ns.otherHeader)
assert(lines[7] == otherLine(ns.itemByID:format(132), 40, 100))
for id = 101, 131 do assert(lines[8 + id - 101] == otherLine(names[id], 1, 100)) end
assert(nameReads == 32 and lines[39] == ns.credit)
for id, count in pairs(nameRequests) do assert(id == 132 and count == 1) end
assert(nameRequests[132] == 1, "Shift must request the missing name from WoW")
for i = 1, 25 do hover() end
assert(nameRequests[132] == 1, "repeated hovers must share a pending load")
local beforeNames = nameReads
event("ITEM_DATA_LOAD_RESULT", 999, true)
event("ITEM_DATA_LOAD_RESULT", 132, false)
flush()
assert(nameReads == beforeNames)
hover()
assert(nameRequests[132] == 1, "a failed response must not start an immediate retry")
now = now + 31
hover()
assert(nameRequests[132] == 2, "a later hover must be able to recover from a failed load")
names[132] = "Resolved name"
event("ITEM_DATA_LOAD_RESULT", 132, true)
flush()
assert(lines[7] == otherLine(names[132], 40, 100))
local expandedLines = table.concat(lines, "\n")
beforeNames = nameReads
key("LCTRL", true)
key("LCTRL", false)
key("RCTRL", true)
key("RCTRL", false)
assert(nameReads == beforeNames and table.concat(lines, "\n") == expandedLines)
hover()
post(GameTooltip, data)
assert(table.concat(lines, "\n") == expandedLines)
key("LSHIFT", false)
assert(table.concat(lines, "\n") == questLines and reads == questReads)

key("RSHIFT", true)
pointCorpse(corpse(fixture, 999))
assert(table.concat(lines, "\n") == expandedLines)
GameTooltip.onHide()
hover()
assert(table.concat(lines, "\n") == expandedLines)
point(small)
assert(#lines == 4 and lines[2] == ns.otherHeader and lines[4] == ns.credit)
-- A name can arrive after moving away or releasing Shift.
names[132] = nil
hover()
assert(nameRequests[132] == 3)
point(999999)
assert(#lines == 1)
beforeNames = nameReads
names[132] = "Resolved name"
event("ITEM_DATA_LOAD_RESULT", 132, true)
assert(not timer and nameReads == beforeNames and #lines == 1)
point(small)
assert(lines[3]:find("Resolved name", 1, true))
names[132] = nil
hover()
key("RSHIFT", false)
names[132] = "Resolved name"
event("ITEM_DATA_LOAD_RESULT", 132, true)
assert(not timer and #lines == 1)
objectives[789] = nil
event("QUEST_REMOVED", 789)
flush()
pointCorpse(final)
key("LSHIFT", true)
assert(lines[3] == tail and lines[5] == finalLine)
for _, line in ipairs(lines) do assert(not line:find(ns.itemByID:format(4862) .. " |", 1, true)) end
key("LSHIFT", false)
assert(#lines == 6)
print("OK - " .. locale .. " - quest cache, live and corpse tooltips, personal loot and full Shift list")

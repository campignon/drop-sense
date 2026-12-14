local _, ns = ...
local history, window, lastLoot, nextPrune, nonCorpseCastUntil
local corpseLifetime = 24 * 60 * 60

local function prune(now)
    if nextPrune and now < nextPrune then return end
    for guid, stamp in pairs(history.recent) do
        if stamp < now - corpseLifetime then
            history.recent[guid], history.finishes[guid] = nil, nil
        end
    end
    nextPrune = now + 3600
end

function ns.loadHistory()
    if type(DropSenseHistory) ~= "table" then DropSenseHistory = {} end
    history = DropSenseHistory
    history.samples = history.samples or {}
    history.recent = history.recent or {}
    -- Finished-item names come from the localized quest log.
    if history.finishLocale ~= GetLocale() then history.finishes = nil end
    history.finishLocale = GetLocale()
    history.finishes = history.finishes or {}
    ns.corpseFinishes = history.finishes
    ns.personal = history.samples
    prune(GetServerTime())
end

-- Empty windows have no slot GUID, and CanLootUnit can already report no loot.
-- Require one dead creature with a readable, eligible tap instead.
local emptyTokens = {"npc", "softinteract", "mouseover", "target"}
local function emptySource()
    local candidate
    for _, token in ipairs(emptyTokens) do
        local guid = UnitGUID(token)
        if not canaccessvalue(guid) then return nil, true end
        if guid then
            if ns.creatureID(guid) then
                local dead, controlled = UnitIsDeadOrGhost(token), UnitPlayerControlled(token)
                if not canaccessallvalues(dead, controlled) then return nil, true end
                if dead == true and controlled == false then
                    local denied = UnitIsTapDenied(token)
                    if not canaccessvalue(denied) or type(denied) ~= "boolean" then return nil, true end
                    if not denied then
                        if candidate and candidate ~= guid then return nil, true end
                        candidate = guid
                    end
                elseif token ~= "target" then return nil, true end
            elseif token ~= "target" then
                return nil, true
            end
        end
    end
    return candidate
end

local function addSources(corpses, item, ...)
    local count = select("#", ...)
    if count == 0 or count % 2 ~= 0 then return false end
    for i = 1, count, 2 do
        local guid, quantity = select(i, ...)
        if not ns.creatureID(guid) or not canaccessvalue(quantity)
            or type(quantity) ~= "number" or quantity <= 0 then return false end
        if not corpses[guid] then
            local unit = UnitTokenFromGUID(guid)
            if not canaccessvalue(unit) then return false end
            if unit then
                local dead, controlled = UnitIsDeadOrGhost(unit), UnitPlayerControlled(unit)
                if not canaccessallvalues(dead, controlled) or dead ~= true or controlled then return false end
            end
            corpses[guid] = {}
        end
        if item then corpses[guid][item] = true end
    end
    return true
end

local function snapshot(needed, count, previouslyRead)
    local corpses = {}
    for slot = 1, count do
        local kind = GetLootSlotType(slot)
        if not canaccessvalue(kind) then return end
        local item
        if kind == Enum.LootSlotType.Item then
            local link = GetLootSlotLink(slot)
            if not canaccessvalue(link) or type(link) ~= "string" then return end
            local id = tonumber(link:match("|Hitem:(%d+)"))
            if not id then return end
            if needed[id] then item = id end
        elseif kind ~= Enum.LootSlotType.Money and kind ~= Enum.LootSlotType.Currency
            and not (kind == Enum.LootSlotType.None and previouslyRead) then
            return
        end
        if kind ~= Enum.LootSlotType.None and not addSources(corpses, item, GetLootSourceInfo(slot)) then return end
    end
    return corpses
end

-- These casts can open their own loot window on a creature or beside a corpse.
-- Match localized spell names as well so other ranks use the same exclusion.
local nonCorpseSpells = {[921]=true, [8613]=true, [2575]=true, [2366]=true,
                         [13262]=true, [7620]=true, [1804]=true, [3365]=true}
local spellNames
function ns.lootSpell(unit, spellID)
    if not canaccessallvalues(unit, spellID) or unit ~= "player" or type(spellID) ~= "number" then return end
    if not spellNames then
        spellNames = {}
        for id in pairs(nonCorpseSpells) do
            local name = C_Spell.GetSpellName(id)
            if canaccessvalue(name) and name then spellNames[name] = true end
        end
    end
    local name = C_Spell.GetSpellName(spellID)
    if nonCorpseSpells[spellID] or (canaccessvalue(name) and name and spellNames[name]) then
        nonCorpseCastUntil = GetTime() + 2
        if window then window.excluded = true end
    end
end

local function record()
    local now = GetServerTime()
    prune(now)
    local changed = false
    for guid, items in pairs(window.corpses) do
        if not history.recent[guid] then
            history.recent[guid] = now
            local npc = ns.creatureID(guid)
            local samples = history.samples[npc] or {}
            history.samples[npc] = samples
            for item in pairs(window.needed) do
                -- Keep earlier misses even when nobody has established this pair yet.
                local sample = samples[item] or {0, 0}
                samples[item] = sample
                if items[item] then sample[1] = sample[1] + 1 end
                sample[2] = sample[2] + 1
            end
            changed = true
        end
    end
    return changed
end

local function capture()
    local count = GetNumLootItems()
    if not canaccessvalue(count) or type(count) ~= "number" then
        window.excluded = true
    elseif window.unreadableSlots and count ~= window.unreadableSlots then
        -- An incomplete first view cannot be reconstructed once any slots disappear.
        window.excluded = true
    elseif count == 0 then
        -- Slots cleared by auto-loot cannot override the earlier explicit sources.
        if window.corpses and not window.empty then return end
        local guid, ambiguous = emptySource()
        window.empty = true
        if ambiguous or (guid and window.corpses and not window.corpses[guid]) then
            window.ambiguousEmpty = true
            window.corpses = nil
        elseif guid and not window.ambiguousEmpty then
            window.corpses = {[guid] = {}}
        end
    else
        local corpses = snapshot(window.needed, count, window.corpses and not window.empty)
        if not corpses then
            -- A link or source missing at READY can become readable at OPENED.
            if window.corpses and not window.empty then window.excluded = true end
            window.unreadableSlots = count
            window.corpses = nil
        elseif window.empty or not window.corpses then
            window.corpses, window.empty, window.unreadableSlots = corpses, false, nil
        elseif next(corpses) then
            -- READY can repeat. Union visible items, including stacks partly looted since READY.
            local overlaps = false
            for guid in pairs(corpses) do
                if window.corpses[guid] then overlaps = true; break end
            end
            if not overlaps then
                window.excluded = true
                return
            end
            for guid, items in pairs(corpses) do
                local seen = window.corpses[guid] or {}
                for item in pairs(items) do seen[item] = true end
                window.corpses[guid] = seen
            end
        end
    end
end

local function confirmed()
    if not window or window.excluded or not window.corpses then return false end
    if window.opened then return not window.empty or window.fromNonItem end
    -- Some auto-loot cycles omit OPENED. Only explicit slot sources qualify then.
    return window.auto and not window.empty and GetTime() - window.started <= 3
end

local function saveFinish(loot, item)
    local source
    for guid, items in pairs(loot.corpses) do
        if items[item] then
            if source then return end -- Area loot does not say which corpse supplied the last copy.
            source = guid
        end
    end
    if not source then return end
    local samples = history.samples[ns.creatureID(source)]
    local sample = samples and samples[item]
    if not sample or sample[1] == 0 then return end
    local finishes = history.finishes[source] or {}
    history.finishes[source] = finishes
    finishes[item] = {sample[1], sample[2], name = loot.needed[item]}
    return true
end

function ns.noteLootCompletion(item)
    -- Quest progress may arrive on either side of LOOT_CLOSED, especially with auto-loot.
    if window and window.needed[item] then
        window.completed = window.completed or {}
        window.completed[item] = true
    elseif lastLoot and lastLoot.needed[item] and GetTime() - lastLoot.closed <= 3 then
        saveFinish(lastLoot, item)
    end
end

function ns.openCorpseNeeds(guid)
    if window and not window.excluded and window.corpses and window.corpses[guid] then
        return window.needed
    end
end

function ns.onLoot(event, autoLoot, fromItem)
    if not history then return end
    if event == "LOOT_CLOSED" or event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
        -- On teardown only finish an opened loot window, never a pending READY.
        local closing = event == "LOOT_CLOSED" or (window and window.opened)
        local changed
        lastLoot = nil
        if closing and confirmed() then
            changed = record()
            if window.completed then
                for item in pairs(window.completed) do
                    if saveFinish(window, item) then changed = true end
                end
            end
            if event == "LOOT_CLOSED" then
                window.closed = GetTime()
                lastLoot = window
            end
        end
        window, nonCorpseCastUntil = nil, nil
        return changed
    end
    if not window or (not window.opened and GetTime() - window.started > 3) then
        ns.flushObjectives()
        lastLoot = nil
        -- The quest cache replaces this table on changes. Keep the pre-loot version.
        window = {needed = ns.needed, started = GetTime()}
    end
    if event == "LOOT_OPENED" then
        window.opened = true
        if not canaccessvalue(fromItem) or fromItem == true then window.excluded = true end
        window.fromNonItem = canaccessvalue(fromItem) and fromItem == false
    end
    if canaccessvalue(autoLoot) and autoLoot == true then window.auto = true end
    if window.excluded or not next(window.needed) then return end
    local fishing = IsFishingLoot()
    if not canaccessvalue(fishing) or fishing or (nonCorpseCastUntil and GetTime() <= nonCorpseCastUntil) then
        window.excluded = true
        return
    end
    -- Restricted loot API calls can raise before returning a value we can inspect.
    if not pcall(capture) then window.excluded = true end
end

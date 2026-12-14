local _, ns = ...
local locale = GetLocale()
if locale == "frFR" then
    ns.header = "Butin de quête"
    ns.communityLabel = "Everloot · Toutes fouilles"
    ns.personalLabel = "Vous · Objet encore requis"
    ns.noCommunity = "Aucune donnée"
    ns.noPersonal = "Aucune fouille personnelle"
    ns.otherHeader = "Autres butins · Everloot"
    ns.itemByID = "Objet n°%d"
    ns.decimal, ns.percentSign = ",", " %"
elseif locale == "enUS" or locale == "enGB" then
    ns.header = "Quest loot"
    ns.communityLabel = "Everloot · All loot windows"
    ns.personalLabel = "You · While needed"
    ns.noCommunity = "No data"
    ns.noPersonal = "No personal loot windows"
    ns.otherHeader = "Other loot · Everloot"
    ns.itemByID = "Item #%d"
    ns.decimal, ns.percentSign = ".", "%"
end

ns.credit = "Data from Everloot (https://everloot.app), CC BY-SA 4.0."

function ns.readableTable(value)
    return canaccessvalue(value) and type(value) == "table" and canaccesstable(value)
end

function ns.creatureID(guid)
    if canaccessvalue(guid) and type(guid) == "string" then
        local id = guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
        return tonumber(id)
    end
end

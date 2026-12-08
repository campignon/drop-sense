local _, ns = ...
local locale = GetLocale()
if locale == "frFR" then
    ns.header = "Butin de quête · Toutes fouilles confondues"
    ns.decimal = ","
    ns.rateLine = "%s — %s %% (%d/%d)"
elseif locale == "enUS" or locale == "enGB" then
    ns.header = "Quest loot · All loot windows"
    ns.decimal = "."
    ns.rateLine = "%s — %s%% (%d/%d)"
end

ns.credit = "Data from Everloot (https://everloot.app), CC BY-SA 4.0."

function ns.readableTable(value)
    return canaccessvalue(value) and type(value) == "table" and canaccesstable(value)
end

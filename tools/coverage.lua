-- Inventory of registered effects without an explicit handler. A table
-- match alone does not establish that the effect has correct DPS.
local ns=dofile("tests/load.lua")
local function implemented(kind,id,n)
    if kind=="set" then return ns.Sets[id] and ns.Sets[id][2][n] end
    if kind=="enchant" then
        return id==1900 or id==8217 or ns.WeaponEnchants[id] or ns.EnchantDamage[id]
            or ns.ShieldSpikes[id] or ns.Retricutioner[id] or ns.Enchants[id]
    end
    assert(kind=="item")
    return ns.EquipmentEffects[id] or ns.Relics[id] or ns.UseBonuses[id] or ns.Custom[id] or ns.Procs[id] or ns.OnUse[id] or ns.SpecialEffects[id]
        or ns.Guardians[id] or ns.CasterEffects[id] or ns.BlockDamage[id]
        or ns.SiphonHealth[id] or ns.Gloves[id]
end
local seen,missing={},{}
local lines=io.lines("tests/registry.tsv")
assert(lines()==ns.Meta.sha,"Refresh Go registrations with tools/coverage.py for this revision")
for line in lines do
    local kind,id,n=line:match("^(%a+)\t(%d+)\t?(%d*)$")
    assert(kind and not seen[line],line)
    seen[line]=true
    if not implemented(kind,tonumber(id),tonumber(n)) then
        missing[#missing+1]=line
    end
end
local report=table.concat(missing,"\n").."\n"
if arg[1]=="--list" then io.write(report) return end
local file=assert(io.open("tests/unmapped.tsv"))
assert(report==file:read("*a"),"Effect coverage changed. Review lua5.1 tools/coverage.lua --list against tests/unmapped.tsv")
file:close()
print(#missing.." upstream registrations without table handlers, unchanged from reviewed inventory")

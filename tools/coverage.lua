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

-- Review only the registered effect, never the base item stats. Keep these
-- rows in --list so classification cannot hide a change to the inventory.
local pending={}
for _,line in ipairs(missing) do pending[line]=true end
local review=io.lines("tests/non_damage.tsv")
assert(review()==ns.Meta.sha,"Recheck non-damage effects against the pinned Go revision")
local count=0
for line in review do
    local key,path,reason=line:match("^(.-)\t(sim/[%w_/]+%.go:[1-9]%d*)\t([^\t]+)$")
    assert(path and reason:match("%S") and pending[key],"Invalid, stale or duplicate non-damage review: "..line)
    pending[key]=nil
    count=count+1
end
if arg[1]=="--pending" then
    for _,line in ipairs(missing) do
        if pending[line] then print(line) end
    end
else
    print(#missing.." upstream registrations without table handlers, unchanged from reviewed inventory")
    print(count.." defensive or utility effects in the stationary DPS model, "..(#missing-count).." registrations remaining for review")
end

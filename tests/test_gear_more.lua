local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function actions(model,id)
    local c=ns.Builds[model]
    c.preset,c.consumables,c.areas="self",false,{}
    c.gear={}
    local s=ns.Build(c,16,ns.Parse("item:"..id))
    local result={}
    for i,d in ipairs(s.actions) do result[s.sources[i]]=d end
    assert(ns.Fight(s,123456)>0)
    return result
end
local function compare(model,id)
    -- Same weapon and stats, without its spell modifier.
    ns.Items[999998]=assert(ns.Items[id])
    return actions(model,id),actions(model,999998)
end
local a,b=compare("Enhancement",280604)
assert(math.abs(a.Stormstrike.amount/b.Stormstrike.amount-1.10)<1e-10)
assert(a.White.amount==b.White.amount)
for _,model in ipairs({"Enhancement","Elemental"}) do
    a,b=compare(model,280607)
    assert(math.abs(a["Lightning Bolt"].crit-b["Lightning Bolt"].crit-.01)<1e-10)
    if model=="Elemental" then assert(a["Chain Lightning"].crit==b["Chain Lightning"].crit) end
end
print("Shaman quest weapon modifiers passed")

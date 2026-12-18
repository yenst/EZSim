-- WoWSims Forever TestRogue Human Combat SS FullBuffs, long single target.
local ns=dofile("tests/load.lua")
local items,stats=ns.ConsumablesFor("Rogue")
assert(#items==6 and stats[1]==20 and stats[2]==30 and not stats[0] and not stats[18])
assert(stats[14]==80/6 and stats[15]==80/6)
local keys={[7676]="thistleTea",[8928]="instantPoison",[8985]="deadlyPoison"}
local rows={}
for _,item in ipairs(items) do
    rows[item.id]=item
    local s={}
    ns.ResourceItems(s,"Rogue",item.stats)
    for id,key in pairs(keys) do assert(s[key]==(item.id~=id),key) end
end
assert(rows[274274] and rows[250072] and rows[250943])
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Rogue
c.preset,c.consumables,c.areas="raid",true,{}
for slot,g in pairs(c.gear) do
    c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local s=ns.Build(c)
for _,key in pairs(keys) do assert(s[key]) end
local result=ns.RunPlan(c,{consumes=true},{},100,function() end)
assert(#result.consumes.entries==#items)
for _,entry in ipairs(result.consumes.entries) do
    assert(rows[entry.item].name==entry.name)
    rows[entry.item]=nil
end
assert(not next(rows))
c.consumables=false
s=ns.Build(c)
for _,key in pairs(keys) do assert(not s[key]) end
print("Rogue consumables, omission flags and report rows passed")

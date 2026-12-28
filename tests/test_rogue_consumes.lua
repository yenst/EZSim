-- WoWSims Forever TestRogue Human Combat SS FullBuffs, long single target.
local ns=dofile("tests/load.lua")
local reference={[274274]=true,[250072]=true,[250943]=true,[7676]=true,[8928]=true,[8985]=true}
local model=ns.ConsumeModel({model="Rogue",consumables=reference})
local items,stats=ns.ConsumablesFor(model,reference)
assert(#items==6 and stats[1]==20 and stats[2]==30 and not stats[0] and not stats[18])
assert(stats[14]==80/6 and stats[15]==80/6)
local keys={[7676]="thistleTea",[8928]="instantPoison",[8985]="deadlyPoison"}
local rows={}
for _,item in ipairs(items) do
    rows[item.id]=item
    local s={}
    ns.ResourceItems(s,model,item.stats,reference)
    for id,key in pairs(keys) do assert(s[key]==(item.id~=id),key) end
end
assert(rows[274274] and rows[250072] and rows[250943])
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Rogue
c.preset,c.consumables,c.areas,c.deadlyMain="raid",reference,{},false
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
-- Live Sinister Strike and Backstab builds use Deadly main hand.
-- Each elemental stone contributes two points to both weapons.
c.consumables,c.deadlyMain=true,nil
local live=ns.Build(c)
local defaults,bonus=ns.ConsumablesFor(ns.ConsumeModel(c))
assert(#defaults==14 and bonus[1]==70 and bonus[0]==30 and bonus[37]==1)
assert(live.poisons.deadlyMain and live.chiliProc and live.shank.chiliChance==.05)
local stones
for _,v in ipairs(defaults) do if v.id==18262 then stones=v.stats end end
assert(stones)
local bare=ns.Build(c,nil,nil,stones)
assert(math.abs(live.sheetCrit-bare.sheetCrit-.04)<1e-8)
local p=live.poisons
ns.ResetPoisons(p,42)
p.instantChance,p.deadlyChance=2147483647,2147483647
assert(ns.PoisonHit(p,live.shank,live.shank,0,nil,180)==p.instant and p.stacks==0)
assert(ns.PoisonHit(p,live.white,live.shank,1,nil,180)>0 and p.stacks==1)
-- Only the Slice build has access to a second Blade Flurry and Rush.
local function action(s,label)
    for i,name in ipairs(s.sources) do if name==label then return s.actions[i] end end
end
assert(not action(live,"Adrenaline Rush") and not action(live,"Blade Flurry"))
c.rotation="configurable"
local combat=ns.Build(c)
local rush,flurry=action(combat,"Adrenaline Rush"),action(combat,"Blade Flurry")
assert(rush.rush==15 and flurry.start==117 and flurry.cost==25)
local first=ns.Fight(combat,42)
assert(rush.ready>=300 and flurry.ready>=237 and first==ns.Fight(combat,42))
c.gear[3],c.gear[5],c.gear[10]=ns.Parse("item:15058"),ns.Parse("item:15056"),ns.Parse("item:21278")
c.talents={Mutilate=1}
local storm=ns.Build(c)
assert(storm.white.revitalize==1 and action(storm,"Mutilate").revitalize==2)
assert(not storm.poisons.deadlyMain and not action(storm,"Garrote").slice)
local seeded=ns.Fight(storm,104729)
ns.Fight(storm,19412)
assert(seeded==ns.Fight(storm,104729))
local consumed=ns.RunPlan(c,{consumes=true},{},5,function() end)
assert(#consumed.consumes.entries==#defaults)
print("Rogue preset consumables, poison hands, omission flags and report rows passed")

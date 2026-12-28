-- Upstream's full level-60, 180-second single-target Settings matrix.
local ns=dofile("tests/load.lua")
local data=dofile("tests/long_profiles.lua")
assert(data.sha==ns.Meta.sha and data.fights==500 and #data.cases==392,"Regenerate the matched profile matrix")
local expected={Balance=6,["DPS Priest"]=12,["DPS Warrior"]=120,Elemental=8,Enhancement=32,
    ["Feral Bear"]=16,["Feral Cat"]=12,Hunter=24,Mage=28,["Prot Warrior"]=80,Protection=4,
    Retribution=12,Rogue=24,Warlock=14}
local counts,worst,seen={},{},{}
local failures,different=0,0
local guards={"readyOverride","readyWindow","costEffect","castResource","cooldownEffect","castTiming",
    "damageScaling","critEffect","strikeEffect","hitDamage","hitResource","hitTrigger"}

local function verifyGuards(c,s,name)
    if not s.actions then return end
    -- Forcing the slow path must leave all seeded source totals unchanged.
    local other=ns.Build(c)
    for _,action in ipairs(other.actions) do
        for _,field in ipairs(guards) do action[field]=true end
    end
    local a,b={},{}
    for i=1,3 do
        local seed=104729*i+7919
        assert(ns.Fight(s,seed,a)==ns.Fight(other,seed,b),name.." skipped an active effect")
    end
    for k,v in pairs(a) do assert(v==b[k],name.." changed source "..k) end
    for k,v in pairs(b) do assert(v==a[k],name.." dropped source "..k) end
end

for _,row in ipairs(data.cases) do
    local name,reference,gear,talents,options,difference=unpack(row)
    assert(not seen[name] and reference>0,name)
    seen[name]=true
    local c={gear={},talents=data.talents[talents]}
    for k,v in pairs(data.options[options]) do c[k]=v end
    for slot,link in pairs(data.gear[gear]) do
        c.gear[slot]=ns.Parse(link)
        assert(ns.Items[c.gear[slot].id],link)
    end
    local model=c.model
    if c.consumables then
        local supported={}
        for _,item in ipairs(ns.ConsumablesFor(ns.ConsumeModel(c),c.consumables)) do
            supported[item.id]=true
        end
        for id in pairs(c.consumables) do
            assert(supported[id],name.." unknown consumable "..id)
        end
    end
    local s=ns.Build(c)
    verifyGuards(c,s,name)
    local sum=0
    for i=1,data.fights do sum=sum+ns.Fight(s,104729*i+7919) end
    local dps=sum/data.fights
    local errorPct=100*(dps/reference-1)
    assert(dps>0 and dps<math.huge,name)
    counts[model]=(counts[model] or 0)+1
    worst[model]=math.max(worst[model] or 0,math.abs(errorPct))
    if difference~="" then different=different+1 end
    if math.abs(errorPct)>5 then failures=failures+1 end
    if arg[1]=="--all" or math.abs(errorPct)>5 then
        print(("%s  %.2f vs %.2f (%+.2f%%) %s"):format(name,dps,reference,errorPct,difference))
    end
end
local names={}
for model,count in pairs(expected) do
    assert(counts[model]==count,"Unexpected case count for "..model)
    names[#names+1]=model
end
table.sort(names)
for _,model in ipairs(names) do
    print(("%-14s %3d profiles, worst %.2f%%"):format(model,counts[model],worst[model]))
end
print(("%d/%d outside 5%%. %d profiles include differing options."):format(failures,#data.cases,different))
assert(failures==0,"Single-target DPS outside 5%")

-- Unbuffed, fixed gear, 1,000 fights in each engine. Default is no target type.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0)) end
end
ns.Builds.Retribution=ns.Profile(false,"self","Human")
ns.Builds["Holy Shock"]=ns.Profile(true,"self","Human")
local rows=io.lines("tests/item_reference.tsv")
assert(rows()==ns.Meta.sha,"Refresh the item references for the pinned revision")
local seen,count,misses,worst={},0,0,0
for row in rows do
    local model,slot,id,mob,go=row:match("^(.-)\t(%w+)\t(%d+)\t(%d+)\t(%S+)$")
    local c=assert(ns.Builds[model],row)
    local name=("%s slot %s item %s target %s"):format(model,slot,id,mob)
    assert(not seen[name] and tonumber(go)>0,row)
    seen[name],count=true,count+1
    c.mob=tonumber(mob)
    local item=ns.Parse("item:"..id)
    local main=c.gear[16]
    if slot=="both" then c.gear[16],slot=item,"17" end
    local s=ns.Build(c,assert(tonumber(slot)),item)
    c.gear[16]=main
    local sum=0
    for i=1,1000 do sum=sum+ns.Fight(s,104729*i+7919) end
    local error=100*(sum/1000/go-1)
    worst=math.max(worst,math.abs(error))
    if math.abs(error)>5 then misses=misses+1 end
    if math.abs(error)>5 or arg[1]=="--all" then
        print(("%s  %.1f vs %.1f (%+.2f%%)"):format(name,sum/1000,go,error))
    end
end
assert(count==93,"Incomplete item reference matrix")
print(("%d/%d item cases outside 5%%. Worst %.2f%%"):format(misses,count,worst))
assert(misses==0,"Item total DPS outside the 5% tolerance")

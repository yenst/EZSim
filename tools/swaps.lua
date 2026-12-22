-- Emit deterministic, evenly spaced single-slot comparisons for Go, or check its TSV.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local slots={1,2,3,15,5,9,10,6,7,8,11,12,13,14,16,17,18}
local positions={}
for i,v in ipairs(slots) do positions[v]=i end
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0)) end
end
ns.Builds.Retribution=ns.Profile(false,"self","Human")
if arg[1]=="--inputs" then
    -- Replay the frozen sample even when the eligible catalog grows.
    for line in io.lines("tests/swaps.tsv") do
        local name,pos,id=line:match("^(.-)\t(%d+)\t(%d+)\t")
        local main=ns.Builds[name].gear[16]
        assert(pos~="16" or ns.Items[main.id][5]~=4,name.." off hand conflicts with two-handed weapon")
        print(name,pos,id,ns.Items[tonumber(id)][5])
    end
    return
end
if not arg[1] then
    for model,c in pairs(ns.Builds) do
        local options={}
        for id in pairs(ns.Packed) do
            local ok,rows=pcall(ns.Candidates,c,"item:"..id)
            if ok then
                local slot=rows[1].index
                if c.gear[slot] and c.gear[slot].id~=id and id~=12846 then
                    options[#options+1]={id,slot}
                end
            end
        end
        table.sort(options,function(a,b) return a[1]<b[1] end)
        for i=1,160 do
            local pair=options[math.ceil(i*#options/160)]
            print(model,positions[pair[2]],pair[1],ns.Items[pair[1]][5])
        end
    end
    return
end
local all,significant,correct,within=0,0,0,0
local loaded,seen={},{}
local counts,matches={0,0,0,0},{0,0,0,0}
-- Keep the quick sample visible even when the longer check converges.
local fights=arg[2]=="--strict" and 500 or 100
local quickWithin,quickDirections=0,0
local function average(s)
    local sum=0
    for i=1,100 do sum=sum+ns.Fight(s,i*104729+7919) end
    local quick=sum/100
    for i=101,fights do sum=sum+ns.Fight(s,i*104729+7919) end
    return sum/fights,quick
end
local worst,example=0,""
local upgrades,hits=0,0
for line in io.lines(arg[1]) do
    local name,pos,id,base,swap=line:match("^(.-)\t(%d+)\t(%d+)\t(%S+)\t(%S+)$")
    local key=name.."\t"..pos.."\t"..id
    assert(not seen[key] and tonumber(base)>0 and tonumber(swap)>0,line)
    seen[key]=true
    local c=assert(ns.Builds[name])
    local slot=slots[tonumber(pos)]
    local old=loaded[name]
    if not old then
        old={count=0,matched=0}
        old.dps,old.quick=average(ns.Build(c))
        loaded[name]=old
    end
    local nextDps,quick=average(ns.Build(c,slot,ns.Parse("item:"..id)))
    local ref=(swap-base)/base
    local predicted=nextDps/old.dps-1
    if math.abs(quick/swap-1)<=.05 then quickWithin=quickWithin+1
    else print("100-fight DPS mismatch",name,id,quick,swap) end
    if math.abs(ref)>=.02 then
        if (quick/old.quick-1)*ref>0 then quickDirections=quickDirections+1
        else print("100-fight direction mismatch",name,id,ref,quick/old.quick-1) end
        if predicted*ref<=0 then print("Direction mismatch",name,id,ref,predicted) end
    end
    for i=1,4 do
        if math.abs(ref)>=i/100 then
            counts[i]=counts[i]+1
            if predicted*ref>0 then matches[i]=matches[i]+1 end
        end
    end
    if arg[2]=="--all" then print(name,id,ref,predicted) end
    all=all+1
    local error=math.abs(nextDps/swap-1)
    if error>.05 then print("DPS mismatch",name,id,nextDps,swap) end
    if error>worst then worst,example=error,name.." item "..id end
    old.count=old.count+1
    if error<=.05 then within=within+1 old.matched=old.matched+1 end
    if ref>=.05 then
        upgrades=upgrades+1
        if predicted>0 then hits=hits+1 end
    end
    if math.abs(ref)>=.05 then
        significant=significant+1
        if predicted*ref>0 then correct=correct+1 end
    end

end
for name in pairs(ns.Builds) do
    local old=assert(loaded[name],name)
    assert(old.count==176 or (arg[2]~="--strict" and old.count==160),name.." incomplete swap fixture")
    print(name,old.matched,old.count)
end
print(("100 fights within 5%% %d/%d. Direction at >=2%% %d/%d"):format(quickWithin,all,quickDirections,counts[2]))
print(("Worst absolute error %.2f%% (%s). Upgrades found %d/%d"):format(worst*100,example,hits,upgrades))
print(("Within 5%% absolute DPS %d/%d. Direction correct for >=5%% changes %d/%d"):format(within,all,correct,significant))
for i=1,4 do print(("Direction correct for >=%d%% changes %d/%d"):format(i,matches[i],counts[i])) end
if arg[2]=="--strict" then
    assert(quickDirections==counts[2],"Quick comparison direction mismatch at 2%")
    assert(all==2464 and within==all,"Absolute DPS outside the 5% swap tolerance")
    assert(counts[2]>0 and matches[2]==counts[2],"Incorrect direction for a change of at least 2%")
    assert(significant>0 and correct==significant,"Incorrect direction for a change of at least 5%")
end

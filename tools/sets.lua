-- Compare progressive swaps and the isolated effect at each Go breakpoint.
-- Rebuild the fixture with tools/reference.py, then from the EZSim root:
-- python3 tools/sets.py "$root" "$out" > "$out/sets.in"
-- runner="$PWD/tools/sets.go"
-- (cd "$root" && go run -tags=with_db "$runner" < "$out/sets.in") > tests/sets.tsv
-- lua5.1 tools/sets.lua [tests/sets.tsv] [--all]
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do
        c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
    end
end
ns.Builds.Retribution=ns.Profile(false,"self","Human")
local function average(s)
    local sum=0
    for i=1,100 do sum=sum+ns.Fight(s,104729*i+7919) end
    return sum/100
end
local slots={1,3,5,10,7,8,9,6}
local sets,total,passed,defined,close={},0,0,0,0
local worst,example=0,""
local largest,case,withinOne=0,"",0
for line in io.lines(arg[1] or "tests/sets.tsv") do
    local fields={}
    for v in line:gmatch("[^\t]+") do fields[#fields+1]=v end
    assert(#fields==14,line)
    local model,group,n=fields[1],tonumber(fields[2]),tonumber(fields[3])
    local registered,go,without=fields[12]=="true",tonumber(fields[13]),tonumber(fields[14])
    local c=assert(ns.Builds[model],model)
    local count=0
    for i,slot in ipairs(slots) do
        local id=tonumber(fields[3+i])
        c.gear[slot]=ns.Parse("item:"..id)
        if ns.Items[id][2]==group then count=count+1 end
    end
    assert(count==n,line)
    local on=average(ns.Build(c))
    local error=100*(on/go-1)
    local off=on
    if ns.Sets[group][2][n] then
        assert(registered,line)
        -- Hide only the nth piece's set membership. Retain all item stats
        -- and all earlier bonuses, matching the isolated Go run.
        local item=ns.Items[c.gear[slots[n]].id]
        assert(item[2]==group)
        item[2]=0
        local s=ns.Build(c)
        item[2]=group
        off=average(s)
        defined=defined+1
        local gainError=100*math.abs((on-off)-(go-without))/without
        if gainError<=5 then close=close+1 end
        if gainError<=1 then withinOne=withinOne+1 end
        if gainError>largest then
            largest,case=gainError,model.." "..group.." "..n.."pc"
        end
    end
    if math.abs(error)>worst then
        worst,example=math.abs(error),model.." "..group.." "..n.."pc"
    end
    if math.abs(error)<=5 then passed=passed+1 end
    if arg[2]=="--all" or math.abs(error)>5 or math.abs((on-off)-(go-without))>.01*without then
        print(("%s %d %dpc  %.1f vs %.1f (%+.1f%%)  isolated gain %+.1f vs %+.1f DPS"):format(
            model,group,n,on,go,error,on-off,go-without))
    end
    sets[group],total=true,total+1
end
local groups=0
for _ in pairs(sets) do groups=groups+1 end
assert(groups==36 and total==258,"Incomplete set comparison fixture")
print(("%d sets. Total DPS within 5%% %d/%d. Worst %.1f%% (%s)"):format(groups,passed,total,worst,example))
print(("Isolated bonus differences within 5%% of pre-bonus Go DPS %d/%d"):format(close,defined))
print(("Isolated differences within 1%% of pre-bonus Go DPS %d/%d. Worst %.2f%% (%s)"):format(withinOne,defined,largest,case))
assert(defined==122 and close==defined,"Missing or inaccurate modeled tier breakpoint")
assert(passed==total,"Total DPS outside the 5% tier tolerance")

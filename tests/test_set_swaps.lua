-- Exercise the scanner and comparison path with real tier pieces in both
-- directions. Progressions replace a piece of a different dungeon set, so a
-- single comparison can gain and lose a bonus at the same time.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
ns.Builds.Retribution=ns.Profile(false,"self","Human")
local slots={1,3,5,10,7,8,9,6}
local function noop() end
local function check(c,slot,item,sign,bonus)
    local candidates=ns.Candidates(c,item.link)
    assert(#candidates==1 and candidates[1].index==slot,item.link)
    local row=ns.Run(c,"quick",candidates,100,noop).rows[1]
    assert(row.sets:find(sign..bonus,1,true),row.sets.." expected "..sign..bonus)
    return row.delta
end
local seen,count,tests={},0,0
for line in io.lines("tests/sets.tsv") do
    local f={}
    for part in line:gmatch("[^\t]+") do f[#f+1]=part end
    local model,id,n=f[1],tonumber(f[2]),tonumber(f[3])
    local c=ns.Builds[model]
    local slot=slots[n]
    local old=c.gear[slot]
    for i,k in ipairs(slots) do c.gear[k]=ns.Parse("item:"..f[i+3]) end
    assert(ns.Build(c).setCounts[id]==n)
    local set=ns.Sets[id]
    if set[2][n] then
        assert(f[12]=="true",set[1].." has no Go registration at "..n)
        if not seen[id] then seen[id]={} count=count+1 end
        local bonus=set[1].." "..n.."pc"
        local replacement=c.gear[slot]
        local loss=check(c,slot,old,"-",bonus)
        c.gear[slot]=old
        local gain=check(c,slot,replacement,"+",bonus)
        c.gear[slot]=replacement
        assert(math.abs(loss+gain)<1e-8,bonus)
        seen[id][n]=true
        tests=tests+1
    end
end
assert(count==36)
for id,checks in pairs(seen) do
    for n in pairs(ns.Sets[id][2]) do assert(checks[n],ns.Sets[id][1]) end
end
print(("%d real tier swaps across %d sets passed in both directions"):format(tests,count))

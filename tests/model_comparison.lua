-- Diagnostic only. The Lua rotations and the upstream test settings differ.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local outside=0
for name,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
    local result=ns.Run(c,"equipped",{},500,function() end)
    local diff=100*(result.dps/c.reference-1)
    if math.abs(diff)>2 then outside=outside+1 end
    print(("%-14s %.1f vs %.1f (%+.1f%%)"):format(name,result.dps,c.reference,diff))
end
print(outside.." experimental models outside 2% of upstream NoBuffs examples")

print("Standalone raid timings per 100 fights, 500 fights per sample")
local misses=0
for name,c in pairs(ns.Builds) do
    c.preset,c.consumables="raid",true
    local s=ns.Build(c)
    local fight=ns.Fight
    fight(s,42)
    collectgarbage("collect")
    collectgarbage("stop")
    local function run(n) for i=1,n do fight(s,i*104729) end end
    run(20)
    local heap=collectgarbage("count")
    local start=os.clock()
    run(500)
    local ms=(os.clock()-start)*200
    local growth=collectgarbage("count")-heap
    collectgarbage("restart")
    print(("%-14s %.2f ms, %.2f KiB growth"):format(name,ms,growth))
    assert(growth<1,name.." hot loop allocations")
    if ms>15 then misses=misses+1 end
end
print(misses.." experimental models above 15 ms")

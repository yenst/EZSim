-- Test NoBuffs separately from the additional FullBuffs diagnostic. The Lua rotations and the upstream test settings differ.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local outside=0
local limit=arg[1]=="--strict" and 2 or 5
for name,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0)) end
    local result=ns.Run(c,"equipped",{},500,function() end)
    local diff=100*(result.dps/c.reference-1)
    if math.abs(diff)>limit then outside=outside+1 end
    print(("%-14s %.1f vs %.1f (%+.1f%%)"):format(name,result.dps,c.reference,diff))
end
print(outside.." experimental models outside "..limit.."% of upstream NoBuffs examples")

print("Standalone raid timings per 100 fights, 500 fights per sample")
local misses=0
for name,c in pairs(ns.Builds) do
    -- Protection FullBuffs requests only a Dark Rune. Keep the broader
    -- addon consumable preset available for live comparisons.
    c.preset,c.consumables="raid",name=="Protection" and {[12662]=true} or true
    -- The pinned Cat FullBuffs request has an empty consumables object.
    if name=="Feral Cat" then c.consumables=false end
    if name=="Rogue" then
        c.consumables={[274274]=true,[250072]=true,[250943]=true,[7676]=true,[8928]=true,[8985]=true}
        c.deadlyMain=false
    end
    local s=ns.Build(c)
    local fight=ns.Fight
    fight(s,42)
    collectgarbage("collect")
    collectgarbage("stop")
    local function run(n) for i=1,n do fight(s,i*104729) end end
    local heap,start
    run(20)
    heap=collectgarbage("count")
    start=os.clock()
    run(500)
    local ms=(os.clock()-start)*200
    local growth=collectgarbage("count")-heap
    collectgarbage("restart")
    print(("%-14s %.2f ms, %.2f KiB growth"):format(name,ms,growth))
    assert(growth<1,name.." hot loop allocations")
    if ms>20 then misses=misses+1 end
end
print(misses.." experimental models above 20 ms")

print("Additional FullBuffs diagnostic, preset differences included")
local raidMisses=0
for name,c in pairs(ns.Builds) do
    local result=ns.Run(c,"equipped",{},500,function() end)
    local diff=100*(result.dps/c.raid-1)
    if math.abs(diff)>limit then raidMisses=raidMisses+1 end
    print(("%-14s %.1f vs %.1f (%+.1f%%)"):format(name,result.dps,c.raid,diff))
end
print(raidMisses.." additional raid cases outside "..limit.."%")
assert(outside==0,"NoBuffs comparison failed")
assert(raidMisses==0,"FullBuffs comparison failed")

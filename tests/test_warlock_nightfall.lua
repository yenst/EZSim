local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
assert(loadfile("tests/legacy_builds.lua"))("EZSim",ns)
local c=ns.Builds.Warlock
c.preset,c.consumables,c.areas="self",false,{}
for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
local s=ns.Build(c)
local dot,bolt=s.corruption
for i,d in ipairs(s.actions) do
    if s.sources[i]=="Shadow Bolt" then bolt=d end
end
assert(s.nightfall==.04 and dot and bolt.tranceLock==1.5 and bolt.lock==2.5)
-- Isolate the two spells and force all ticks to proc.
s.priority,s.clocks,s.nightfall={dot,bolt},{},1
dot.cast,dot.lock,dot.miss=0,1.5,0
bolt.amount,bolt.miss,bolt.critRoll=1,0,1
local function bolts(duration,start)
    s.duration=duration
    bolt.start,bolt.lastCast=start or 0,duration-bolt.cast
    local totals={}
    ns.DamageFight(s,12345,totals)
    return math.floor((totals[bolt.index] or 0)*duration+.5)
end
-- First Bolt hard casts from 1.5 to 4. The tick at 3 makes the next
-- Bolt instant at 4. At 5.5 the charge has been consumed.
assert(bolts(3.9)==0 and bolts(4.1)==2 and bolts(5.6)==2)
-- Multiple ticks refresh one charge. The final tick at 18 expires at 28.
dot.cd=180
assert(bolts(21,19)==1 and bolts(30,29)==0)
dot.miss=1
assert(bolts(4.1)==1)
print("Warlock Nightfall timing, consumption, expiry and misses passed")

local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Warlock
for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function check(mode,reference)
    c.preset,c.consumables,c.areas=mode,mode=="raid",{}
    local s=ns.Build(c)
    assert(s.wrack and #s.wrack.dots==3 and #s.clocks==0)
    local totals,sum={},0
    for i=1,500 do sum=sum+ns.Fight(s,104729*i+7919,totals) end
    local sources=0
    for i in ipairs(s.sources) do sources=sources+(totals[i] or 0) end
    assert(math.abs(sum-sources)<1e-6)
    local diff=sum/500/reference-1
    print(("Wrack %s %.2f vs Go %.2f (%+.2f%%)"):format(mode,sum/500,reference,100*diff))
    assert(math.abs(diff)<.05)
    return s
end
local s=check("self",c.reference)
local raid=check("raid",c.raid)
local oil=ns.Build(c,nil,nil,(select(2,ns.ConsumablesFor("Warlock",{[13603]=true}))))
assert(raid.wrack.amount>oil.wrack.amount and raid.wrack.lock<oil.wrack.lock)

-- Corruption at 0, Agony at 1.5, Siphon Life at 3. Wrack channels
-- from 4.5 to 10.5, then again until 16.5. Remove crits and misses.
local w=s.wrack
local corr,agony,life=unpack(w.dots)
s.nightfall=0
for _,d in ipairs(s.actions) do
    d.miss,d.tickCrit,d.amount,d.cost=0,0,1,0
end
w.coil.start=181
agony.amplify,agony.ramp=false,1
local function damage(time,d)
    s.duration=time
    local totals={}
    local first=ns.Fight(s,42,totals)
    assert(first==ns.Fight(s,42))
    return (totals[d.index] or 0)*time
end
local function equal(a,b) assert(math.abs(a-b)<1e-8,a.." vs "..b) end
-- The channel ends at 10.5, before the next cast can collect that midpoint.
equal(damage(10.51,corr),5)
equal(damage(11.59,w),6*1.36)
equal(damage(11.76,w),7*1.36)
-- Isolate exact grid boundaries with no clip delay.
w.clipMin,w.clipRange=0,0
equal(damage(5.49,w),0)
equal(damage(5.5,w),1.36)
equal(damage(10.49,corr),5) -- 3, 4.5, 6, 7.5, 9
equal(damage(10.51,corr),6) -- recast counts the midpoint exactly once
equal(damage(10.51,life),5)
equal(damage(10.49,agony),7*.5)
equal(damage(10.51,agony),7*.5+1)
w.miss=1
equal(damage(10.51,corr),3)
equal(damage(10.51,w),0)
w.miss=0
c.talents["Siphon Life"],c.talents["Demonic Sacrifice"]=nil,nil
local pet=ns.Build(c)
assert(#pet.wrack.dots==2 and #pet.clocks>=2 and ns.Fight(pet,42)>0)
print("Wrack channel boundaries, Soul Siphon, Agony ramp and replay passed")

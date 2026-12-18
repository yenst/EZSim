local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local r=ns.NewRavager(3.5)
assert(r.chance==3.5*2147483647/60 and r.bonus==5)
r.chance=2147483647
r.auto,r.ranged,r.tick={ready=4},{ready=3},{}
ns.ResetRavager(r,7)
assert(ns.StartRavager(r,1)==10)
assert(r.auto.ready==13 and r.ranged.ready==10)
for _,at in ipairs({4,7,10}) do
    assert(r.nextTick==at and r.tick.ready==at)
    assert(not ns.StartRavager(r,at))
    ns.AdvanceRavager(r)
end
assert(r.tick.ready>180)
assert(ns.StartRavager(r,13)==22)

for _,model in ipairs({"Hunter","DPS Warrior","Prot Warrior","Protection","Enhancement","Retribution"}) do
    local c=ns.Builds[model]
    if c then
        c.preset,c.consumables,c.areas="self",false,{}
        for k,g in pairs(c.gear) do c.gear[k]=ns.Parse("item:"..g[1]..":"..g[2]) end
    else c=ns.Profile(false,"self") end
    local s=ns.Build(c,16,ns.Parse("item:7717"))
    local channel=s.ravager
    channel.chance=2147483647
    local totals={}
    local dps=ns.Fight(s,42,totals)
    local sum=0
    for i in ipairs(s.sources or ns.Sources) do sum=sum+(totals[i] or 0) end
    assert(math.abs(sum-dps)<1e-8)
    assert(channel.finish>0 and totals[channel.tick and channel.tick.index or 11]>0)
    ns.Fight(s,9)
    assert(ns.Fight(s,42)==dps)
    channel.chance=0
    ns.Fight(s,42)
    assert(channel.finish==-1)
end
print("Ravager channel timing, attack locks and replay passed")

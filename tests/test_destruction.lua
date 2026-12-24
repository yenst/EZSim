local ns=dofile("tests/load.lua")
assert(loadfile("tests/destruction_build.lua"))("EZSim",ns)
local c=ns.DestructionBuild
for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function close(a,b) assert(math.abs(a-b)<1e-7,a.." vs "..b) end
local function check(mode,reference)
    c.preset,c.consumables,c.areas=mode,mode=="raid",{}
    local s=ns.Build(c)
    local totals,sum={},0
    for i=1,500 do sum=sum+ns.Fight(s,104729*i+7919,totals) end
    local parts=0
    for i in ipairs(s.sources) do parts=parts+(totals[i] or 0) end
    close(sum,parts)
    local diff=sum/500/reference-1
    print(("Destruction %s %.2f vs Go %.2f (%+.2f%%)"):format(mode,sum/500,reference,100*diff))
    assert(math.abs(diff)<.05)
    return s
end
local s=check("self",c.reference)
local raid=check("raid",c.raid)
local firestone
for _,item in ipairs(ns.ConsumablesFor(ns.ConsumeModel(c))) do
    assert(item.id~=13603)
    if item.id==13701 then firestone=item.stats end
end
local off=ns.Build(c,nil,nil,assert(firestone)).destro
close(raid.destro.filler.crit-off.filler.crit,.02)
assert(raid.destro.filler.amount>off.filler.amount)
local f=s.destro
close(f.burn.cost,365*.9)
close(f.open.cost,335*.9)
close(f.conflag.crit-f.filler.crit,.25)
assert(f.imm.cast==1.5 and f.filler.cast==2)
-- Isolate the initial burn. Immolate lands at 1.5 and Conflagrate
-- follows immediately. The first periodic tick is due at 4.5.
for _,d in ipairs(s.actions) do
    d.miss,d.tickCrit,d.critRoll,d.cost=0,0,1,0
end
s.clocks,s.priority={},{f.imm,f.conflag,f.filler}
local function run(duration)
    s.duration=duration
    local totals={}
    close(ns.Fight(s,42,totals),ns.Fight(s,42))
    return (totals[f.imm.index] or 0)*duration,(totals[f.filler.index] or 0)*duration
end
close(run(4.49),f.imm.amount)
local imm,hit=run(6.1)
close(imm,f.imm.amount+f.imm.tick)
close(hit,f.filler.amount*1.25)
f.keep=0
run(3)
close(f.imm.expires,1.5)
f.conflag.miss=1
run(3)
close(f.imm.expires,16.5)
-- A missed application cannot enable Conflagrate.
f.imm.miss=1
run(4)
close(f.conflag.ready,0)
print("Destruction cast costs, Firestone, burn timing, consumption and replay passed")

-- WoWSims 415a7577, Gnome Destruction request, 1,000 Go iterations.
-- 25-0055000001-0050355103101351, sacrificedDemon=Succubus.
local t=c.talents
t["Improved Corruption"],t["Improved Bane of Agony"],t["Amplify Curse"],t.Pandemic=nil,nil,nil,nil
t["Demonic Embrace"],t["Unholy Power"],t["Demonic Sacrifice"]=5,5,1
local reference=dofile("tests/extra_reference.lua")
for _,mode in ipairs({"self","raid"}) do
    c.preset,c.consumables=mode,mode=="raid"
    local go=reference["Sacrifice_"..mode]
    local result=ns.Run(c,"equipped",{},1000,function() end)
    local diff=result.dps/go-1
    print(("Succubus sacrifice %s %.2f vs Go %.2f (%+.2f%%)"):format(mode,result.dps,go,100*diff))
    assert(math.abs(diff)<.02)
end

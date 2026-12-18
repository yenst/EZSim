local ns=dofile("tests/load.lua")
local c=ns.Profile(false,"self","Human")
local function proc(id,slot)
    local s=ns.Build(c,slot or 13,ns.Parse("item:"..id))
    for _,p in ipairs(s.procs) do
        if p.id==id then return p end
    end
    error("No special effect for "..id)
end
local spear=proc(12802,16)
assert(spear.weapon and spear.crit==.04 and spear.chance==.05 and spear.icd==60 and spear.duration==20)
local jom=proc(23570)
assert(jom.ap==357.5 and jom.stats[15]==jom.ap and jom.duration==20 and jom.cd==120)
for _,start in ipairs({0,20/7,120+20/7}) do
    for stack=1,10 do
        local time=start+2*(stack-1)
        local bonus,nextTick=ns.RampAP(jom,start+20,time)
        assert(bonus==65*stack and math.abs(nextTick-time-2)<1e-8)
        assert(ns.RampAP(jom,start+20,time+1.99)==bonus)
    end
end
local withJom=ns.Build(c,13,ns.Parse("item:23570"))
local dps=ns.Fight(withJom,12345)
assert(dps==ns.Fight(withJom,12345),"Jom Gabbar stacks must reset each fight")
for _,p in ipairs(withJom.procs) do p.ramp=nil end
assert(dps~=ns.Fight(withJom,12345),"Jom Gabbar must ramp rather than grant constant AP")
local dragon=proc(10847,16)
assert(dragon.damage>0 and dragon.icd==45 and dragon.ppm==4.5)
assert(proc(16022).damage>0)
assert(proc(13382).damage==672)
c.mob=8
assert(proc(13382).damage==1344)
c.mob=0
local poison=proc(10455).damage
c.family=9
assert(proc(10455).damage==poison*2)
assert(proc(13393,16).stats[0]==53)
assert(proc(18203,16).haste==.1)
c.gear[16]=ns.Parse("item:10847")
assert(proc(17067,17).damage==proc(13353,17).damage)
local shock=proc(280032).damage
c.family=17
assert(math.abs(proc(280032).damage-3*shock)<1e-8)
assert(proc(22458,16).ppm==1.6)
local axe=ns.Build(c,16,ns.Parse("item:13952"))
local count=0
for _,p in ipairs(axe.procs) do if p.id==13952 then count=count+1 end end
assert(count==2,"Iceblade Hacker should roll frost on hit and a separate slow proc")
print("Special weapon procs, trinkets and guardians passed")
local function trinket(id) return ns.Build(c,13,ns.Parse("item:"..id)) end
local plain=trinket(12846)
assert(trinket(19950).sp>plain.sp)
assert(trinket(23027).regen>plain.regen)
assert(trinket(22954).haste>plain.haste)
assert(trinket(19949).min>plain.min)

assert(math.abs(trinket(20525).regen-plain.regen-400/180)<1e-8)
assert(math.abs(trinket(19952).spellcrit-plain.spellcrit-.10*15/180)<1e-8)
assert(not trinket(13164).reflect and not trinket(21488).reflect)
assert(loadfile("tests/builds.lua"))("EZSim",ns)
c=ns.Builds["Prot Warrior"]
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local control=trinket(12846)
assert(trinket(13164).reflect==(control.reflect or 0)+20)
assert(trinket(21488).reflect==(control.reflect or 0)+25*30/180)
assert(ns.Fight(trinket(20130),12345)==ns.Fight(control,12345),"Forever Diamond Flask is healing-only in Go")
print("Trinket spell crit, mana, tank damage shields and Diamond Flask passed")
c=ns.Builds.Hunter
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local withSpear=ns.Build(c,16,ns.Parse("item:12802"))
local effect=ns.Custom[12802]
ns.Custom[12802]=nil
local withoutProc=ns.Build(c,16,ns.Parse("item:12802"))
ns.Custom[12802]=effect
assert(withSpear.actions[1].crit==withoutProc.actions[1].crit,"Auto Shot cannot proc Darkspear")
c.gear[8]=ns.Parse("item:226881")
c.talents["Lone Wolf"]=nil
local function petAmount(s)
    for i,name in ipairs(s.sources) do if name=="Pet" then return s.actions[i].amount end end
    error("Expected hunter pet")
end
local collar=trinket(18355)
assert(math.abs(collar.petDamage-(1.03*1.02-1))<1e-8)
assert(math.abs(petAmount(collar)/petAmount(trinket(12846))-1.02)<1e-8)
print("Ferra's Collar stacks with Beastmaster's Treads on the pet")

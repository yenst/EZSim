-- Isolate gear changes on the same level 63 zero-resistance target as
-- WoWSims spell_hit_school_test.go and resist_coefficient_test.go.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function kit(name)
    local c=ns.Builds[name]
    c.preset,c.consumables,c.areas="self",false,{}
    ns.Items[999998]={13,0,{},2,1,2,10,20,0}
    c.gear={[16]=ns.Parse("item:999998")}
    return c
end
local function spells(c,piercing,hit)
    ns.Items[999999]={11,0,{[12]=piercing,[17]=hit or 0},0,0,0,0,0,0}
    local s=ns.Build(c,11,ns.Parse("item:999999"))
    local result={}
    for i,name in ipairs(s.sources) do result[name]=s.actions[i] end
    return result
end
local function equal(x,y) assert(math.abs(x-y)<1e-10, x.." vs "..y) end
local mage=kit("Mage")
mage.talents={}
local frost=spells(mage,0).Frostbolt
equal(frost.miss,.17)
equal(spells(mage,0,160).Frostbolt.miss,.01)
equal(spells(mage,0,170).Frostbolt.miss,0)
equal(spells(mage,0,180).Frostbolt.miss,0)
equal(spells(mage,5).Frostbolt.amount,frost.amount)
equal(spells(mage,5).Frostbolt.miss,.17-5/600)
local bonus=1+15/514
equal(spells(mage,15).Frostbolt.amount,frost.amount*bonus)
local priest=kit("DPS Priest")
local base,pierced=spells(priest,0),spells(priest,15)
equal(pierced["Shadow Word: Pain"].amount,base["Shadow Word: Pain"].amount)
equal(pierced["Mind Blast"].amount,base["Mind Blast"].amount*bonus)
equal(pierced["Mind Blast"].miss,base["Mind Blast"].miss)
equal(pierced["Mind Flay"].amount,base["Mind Flay"].amount*bonus)
equal(pierced["Mind Flay"].miss,math.max(0,base["Mind Flay"].miss-15/600))
local balance=kit("Balance")
base,pierced=spells(balance,0),spells(balance,15)
equal(pierced["Insect Swarm"].amount,base["Insect Swarm"].amount*bonus)
assert(pierced.Moonfire.amount>base.Moonfire.amount and pierced.Moonfire.amount<base.Moonfire.amount*bonus)
local ele=kit("Elemental")
base,pierced=spells(ele,0),spells(ele,15)
equal(pierced["Searing Totem"].amount,base["Searing Totem"].amount)
assert(pierced["Flame Shock"].amount>base["Flame Shock"].amount)
print("Caster hit cap, binary hit, piercing and periodic damage passed")
local gnome=ns.Build(mage)
local intel=ns.RaceStats.GNOME.Intellect
mage.race="Neutral"
local neutral=ns.Build(mage)
equal(gnome.pool,(neutral.pool+15*intel)*1.05)
assert(gnome.priority[1].cost<neutral.priority[1].cost)
print("Expansive Mind and Eureka passed")
mage.gear[16].enchant=8217
local enchanted=ns.Build(mage).priority[1]
local d=neutral.priority[1]
local chance=.08*(1-d.crit)*(1-d.miss)
equal(enchanted.crit,d.crit+(1-d.crit)*chance/(1+chance))
print("Mage Revelation proc eligibility passed")
mage.gear[16].enchant=0
mage.talents={["Arcane Blast"]=1,["Missile Barrage"]=2}
local arcane=spells(mage,0)
mage.gear[14]=ns.Parse("item:19959")
local active=spells(mage,0)
local am,boost=arcane["Arcane Missiles"],active["Arcane Missiles"]
equal(boost.crit,am.crit+.05/9)
equal(boost.crit*boost.bonus,am.crit*am.bonus*8/9+(am.crit+.05)*(am.bonus+.50)/9)
equal(active["Arcane Blast"].crit,arcane["Arcane Blast"].crit)
mage.gear[14]=nil
ns.Items[22589]=ns.Items[999998] -- isolate the party aura from gear stats
mage.gear[16]=ns.Parse("item:22589")
equal(spells(mage,0)["Arcane Blast"].crit,arcane["Arcane Blast"].crit+.02)
print("Mage Atiesh and Hazza'rah spell mask passed")

-- Omen grants a charge on a landed spell. A new fight resets it.
local moonkin=ns.Build(balance)
assert(moonkin.omenICD==5)
equal(spells(balance,0).Moonfire.omen,4*1.5/60)
local first=ns.Fight(moonkin,7919)
ns.Fight(moonkin,104729)
equal(first,ns.Fight(moonkin,7919))
ns.Items[999999]={11,0,{[31]=5},0,0,0,0,0,0}
equal(ns.Build(balance,11,ns.Parse("item:999999")).restore-moonkin.restore,80)
print("Omen of Clarity, Innervate and paired replay passed")

mage.talents={Ignite=5,Pyroblast=1,["Heating Up"]=1}
local fire=spells(mage,0)
equal(fire["Fire Blast"].ignite,.4)
equal(fire["Fire Blast"].bonus,.5)
for _,name in ipairs({"Pyroblast","Fireball"}) do
    assert(fire[name].ignite>0 and fire[name].ignite<.4,"Periodic damage must not trigger Ignite")
end
mage.talents.Ignite=nil
assert(not ns.Build(mage).ignite)
local function igniteAt(duration)
    local s={pool=100,start=100,regen=0,sources={"One","Two","Ignite"},ignite=3,actions={}}
    for i=1,2 do
        s.actions[i]={amount=100,crit=1,bonus=.5,ignite=.4,lock=3,cast=0,cd=181,cost=0,miss=0}
    end
    ns.PrepareActions(s,duration)
    local totals={}
    local damage=ns.Fight(s,42,totals)
    equal(damage,(totals[1] or 0)+(totals[2] or 0)+totals[3])
    equal(damage,ns.Fight(s,42))
    return totals[3]*duration
end
-- First hit pays 30 at 2s. At 3s the next crit rolls the remaining 30
-- into 60 new damage, restarting the two-second clock.
equal(igniteAt(1),0)
equal(igniteAt(4),30)
equal(igniteAt(5),75)
equal(igniteAt(7),120)
print("Fire Mage Ignite rollover, final ticks and paired replay passed")

-- Moon and Stars modifies both halves of Moonfire, not Wrath.
local stars=spells(balance,0)
balance.talents["Moon and Stars"]=nil
local plain=spells(balance,0)
equal(stars.Wrath.amount,plain.Wrath.amount)
assert(stars.Moonfire.amount>plain.Moonfire.amount)
assert(stars.Moonfire.direct>0 and stars.Moonfire.direct<1 and stars.Moonfire.period==3)
local swarm=stars["Insect Swarm"]
equal(swarm.cost,120)
assert(swarm.direct==0 and swarm.period==2 and swarm.crit>0)
equal(moonkin.innervateCost,62)

-- Six two-second ticks. The final partial tick contributes nothing.
local function periodicAt(duration,miss)
    local d={amount=600,lock=1.5,cast=0,cd=12,dot=12,period=2,direct=0,
        crit=.25,bonus=1,cost=0,miss=miss}
    local s={actions={d},sources={"Insect Swarm"},pool=100,start=100,regen=0}
    ns.PrepareActions(s,duration)
    local totals={}
    local damage=ns.Fight(s,42,totals)
    equal(damage,totals[1] or 0)
    return damage*duration
end
equal(periodicAt(9,0),500)
equal(periodicAt(12,0),750)
-- First roll misses, the retry at 1.5s lands and ticks five times.
equal(periodicAt(12,.01),625)
print("Balance periodic crits, retries, talent masks and Innervate cost passed")

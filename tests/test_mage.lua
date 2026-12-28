local ns=dofile("tests/load.lua")
local ranks=ns.Ranks
local function equal(x,y) assert(math.abs(x-y)<1e-8, x.." vs "..y) end
-- No item stats or damage racials, so rank values are directly comparable.
ns.Items[999998]={13,0,{},2,1,2,10,20,0}
local c={class="MAGE",model="Mage",race="Neutral",preset="self",areas={},
    gear={[16]=ns.Parse("item:999998")},talents={}}
local function build(rotation,talents)
    c.rotation,c.talents=rotation,talents or {}
    local s=ns.Build(c)
    for _,d in ipairs(s.actions) do d.ready=d.start end
    if s.mage or s.frostfire then ns.MageReset(s,42) end
    return s
end
local function cast(m,d,at)
    d.ready=at+d.cd
    return ns.MageCast(m,d,at)
end
local function replay(s)
    local totals={}
    local dps=ns.Fight(s,42,totals)
    ns.Fight(s,43)
    equal(ns.Fight(s,42),dps)
    local sum=0
    for i=1,#s.sources do sum=sum+(totals[i] or 0) end
    equal(sum,dps)
end

local s=build("fire")
equal(s.ball.amount,ranks[10151][5][1])
equal(s.ball.critRoll,1-s.ball.crit*(1-s.ball.miss))
-- 25% miss and 30% crit on a landed Fire Blast. The first Combustion
-- stack raises conditional crit to 40%, covering 30% of the whole roll.
local fire=s.blast
fire.miss,fire.crit,fire.cost=.25,.30,0
local one={actions={fire},sources={"Fire Blast"},pool=100,start=100,regen=0,combustion=1,scorchChance=0}
ns.PrepareActions(one,1)
equal(fire.critRoll,.775)
local function roll(p) return math.floor(p*2147483647/16807) end
equal(ns.Fight(one,roll(.24)),0)
equal(ns.Fight(one,roll(.69)),fire.amount)
equal(ns.Fight(one,roll(.71)),fire.amount*1.5)
local trainedFrost=build("frost")
equal(trainedFrost.mage.bolt.amount,ranks[10181][6][1])
equal(trainedFrost.pool-trainedFrost.start,425) -- Blink uses 35% base mana, rounded.
equal(build("arcane").actions[1].cost,ranks[10212][2])
c.bookFireball,c.bookFrostbolt,c.bookMissiles=true,true,true
s=build("fire",{["Arcane Blast"]=1,["Missile Barrage"]=2})
equal(s.ball.amount,ranks[25306][5][1])
equal(s.ball.burn,ranks[25306][6][1])
equal(s.barrage.amount,5*ranks[25346][5][1])
assert(s.priority[1]==s.blast and s.priority[2]==s.scorch and s.priority[3]==s.fireCharge)
equal(build("frost").mage.bolt.amount,ranks[25304][6][1])
equal(build("arcane").actions[1].cost,ranks[25345][2])
replay(s)

local plain=build("ffb")
assert(not plain.frostfire and plain.blast.cd==8)
s=build("ffb",{["Improved Fire Blast"]=2,["Fingers of Frost"]=2,Shatter=3,
    Pyroblast=1,["Heating Up"]=1})
equal(s.blast.amount,plain.blast.amount)
equal(s.blast.cd,6)
equal(s.pyro.cast,ranks[18809][3]*.25)
assert(s.blast.queueWindow==.4 and build("fire").blast.queueWindow==.2)
local fingers,bolt,blast=s.frostfire,s.ball,s.blast
equal(fingers.proc,.15)
fingers.proc=1
ns.FrostfireRoll(fingers,bolt,1,0) -- a miss cannot grant charges
assert(fingers.frozen==0)
ns.FrostfireRoll(fingers,bolt,3,.5)
equal(bolt.critRoll,1-bolt.crit*(1-bolt.miss))
assert(fingers.frozen==2 and not ns.FrostfireBlocksBlast(fingers,3))
-- A queued Fire Blast lands before the new grant and leaves both charges.
ns.FrostfireRoll(fingers,blast,3,.5)
equal(blast.critRoll,1-blast.crit*(1-blast.miss))
assert(fingers.frozen==2 and ns.FrostfireBlocksBlast(fingers,3.25))
fingers.proc=0
ns.FrostfireRoll(fingers,bolt,6,0)
assert(fingers.frozen==1 and ns.FrostfireBlocksBlast(fingers,6))
assert(not ns.FrostfireBlocksBlast(fingers,6.1))
ns.FrostfireRoll(fingers,bolt,9,.5)
ns.FrostfireRoll(fingers,blast,9,.5)
equal(bolt.critRoll,1-(bolt.crit+.5)*(1-bolt.miss))
equal(blast.critRoll,1-(blast.crit+.5)*(1-blast.miss))
assert(fingers.frozen==0)
fingers.proc=1
ns.FrostfireRoll(fingers,bolt,12,.5)
ns.FrostfireRoll(fingers,s.scorch,27,.5)
equal(s.scorch.critRoll,1-s.scorch.crit*(1-s.scorch.miss))
fingers.proc=.15
replay(s)

-- A crit on every Scorch fills Heating Up after three casts. Finish stacking
-- Improved Scorch first, then land the next Pyroblast after its 1.5s cast.
s=build("ffb",{Pyroblast=1,["Heating Up"]=1,["Improved Scorch"]=3})
s.scorch.miss,s.scorch.crit,s.pyro.miss=0,1,0
s.scorch.cost,s.pyro.cost=0,0
ns.PrepareActions(s,8.99)
ns.Fight(s,42)
equal(s.pyro.burnStart,0)
equal(s.pyro.heatAt,4.51)
ns.PrepareActions(s,9)
ns.Fight(s,42)
equal(s.pyro.burnStart,9)

local talents={["Arcane Blast"]=1,["Arcane Wrath"]=1,["Missile Barrage"]=2}
-- Count only completed missiles from the last channel of the fight.
local function checkChannel(d,period)
    d.opener,d.cost,d.miss,d.crit=0,0,0,0
    local channel={actions={d},sources={"Arcane Missiles"},pool=100,start=100,regen=0}
    for i=1,5 do
        local length=period*i
        for _,offset in ipairs({-.01,0}) do
            ns.PrepareActions(channel,length+offset)
            local ticks=i-(offset<0 and 1 or 0)
            equal(ns.Fight(channel,42)*(length+offset),d.amount*ticks/5)
        end
    end
end
checkChannel(build("arcane").actions[1],1)
checkChannel(build("arcane",talents).barrage,.5)
local base=build("arcane",talents)
-- A ready Missile Barrage takes priority over both queued spells. Otherwise
-- a Wrath within 400 ms can hold the cast even if Fire Blast is ready sooner.
local queue=base.mage
cast(queue,queue.wrath,0)
base.blast.ready=5.8
ns.MageReady(base,5.6,base.pool,180)
assert(queue.queuedCast==queue.wrath and queue.wrath.ready==6 and base.blast.ready==5.8)
ns.MageReady(base,5.599,base.pool,180)
assert(queue.queuedCast==base.blast)
ns.MageReady(base,5.6,queue.wrath.cost-.01,180)
assert(queue.queuedCast==base.blast)
ns.MageReady(base,5.6,queue.wrath.cost-.01,180,5.5)
assert(queue.queuedCast==queue.wrath)
ns.MageReady(base,5.6,0,180)
assert(not queue.queuedCast)
queue.free=true
ns.MageReady(base,5.6,0,180)
assert(queue.queuedCast==queue.wrath)
base.barrage.ready=5.6
ns.MageReady(base,5.6,base.pool,180)
assert(not queue.queuedCast)

-- After the opener and Fire Blast, an instant Wrath can land before the
-- fight ends only if the priority loop holds the next cast for its cooldown.
local function queuedWraths(wait)
    local mage=build("arcane",{["Arcane Blast"]=1,["Arcane Wrath"]=1,["Presence of Mind"]=1})
    local wrath=mage.mage.wrath
    wrath.cd=wrath.cast+mage.blast.lock+wait
    wrath.miss,wrath.crit=0,0
    ns.PrepareActions(mage,2)
    local totals={}
    ns.Fight(mage,42,totals)
    replay(mage)
    return totals[wrath.index]*2/wrath.amount
end
equal(queuedWraths(.3),2)
equal(queuedWraths(.41),1)
local power=build("arcane",{["Arcane Power"]=1,["Arcane Blast"]=1,["Arcane Wrath"]=1})
cast(power.mage,power.mage.wrath,0)
ns.MageReady(power,5.599,power.pool,180)
assert(power.mage.powerEnd==0)
ns.MageReady(power,5.6,power.pool,180)
equal(power.mage.powerEnd,5.6+ranks[12042][4])
equal(power.mage.wrath.need,power.mage.wrath.cost*1.3)

talents["Arcane Mind"],talents["Arcane Instability"],talents["Arcane Impact"]=5,3,3
talents["Arcane Subtlety"],talents.Incineration=2,5
s=build("arcane",talents)
local m=s.mage
assert(s.pool>base.pool)
equal(m.wrath.miss,.17-15/600)
equal(m.ab.miss,.17)
equal(m.ab.crit-m.wrath.crit,.1)
equal(s.barrage.bonus,1)
equal(m.ab.amount,base.mage.ab.amount*1.03*(1+15/514))
local castTime,gcd=cast(m,m.wrath,0)
assert(castTime==0 and gcd==0 and m.wrath.ready==6)
-- The charge belongs to cast completion, even if the hit misses. The
-- second to fifth casts do not refresh its first 18 second expiry.
for i=0,4 do
    ns.MageReady(s,i*2,s.pool,180)
    equal(m.ab.need,m.ab.cost*(1+i))
    cast(m,m.ab,i*2)
    equal(m.ab.mageScale,1+math.min(i+1,4)*m.ab.chargeScale)
    equal(m.expires,m.ab.cast+18)
end
ns.MageReady(s,m.expires,s.pool,180)
assert(m.stacks==0)
equal(m.ab.need,m.ab.cost)
m.free=true
cast(m,s.barrage,25)
assert(m.free)
cast(m,m.ab,28)
assert(not m.free)
replay(s)

talents["Arcane Power"],talents["Presence of Mind"]=1,1
talents.Pyroblast,talents["Heating Up"]=1,1
s=build("arcaneFire",talents)
m=s.mage
assert(s.pyro.start>0 and s.priority[1]==s.pyro and s.priority[2]==s.blast)
cast(m,m.wrath,0)
ns.MageReady(s,6,s.pool,180)
assert(m.powerEnd==21 and m.nextPower==186)
equal(m.wrath.need,m.wrath.cost*1.3)
castTime,gcd=cast(m,m.wrath,6)
assert(castTime==0 and gcd==6+m.gcd and not m.instant)
equal(m.wrath.mageScale,1.3)
m.stacks,m.expires=4,100
ns.MageReady(s,50,s.pool,180)
assert(m.ab.ready==181 and not m.deferWrath)
ns.MageReady(s,50,s.pool,60)
assert(m.ab.ready==50)
replay(s)

s=build("frost",{["Ice Lance"]=1,["Ice Shards"]=5,["Cold Snap"]=1,["Fingers of Frost"]=2,
    ["Winter's Chill"]=5,Shatter=3,["Improved Cone of Cold"]=3,["Ice Barrier"]=1})
m=s.mage
assert(m.cone.ready==181 and m.lance.ready==181 and m.barrier.ready==57)
equal(m.cone.amount,ranks[10161][6][1]*2*1.35)
cast(m,m.bolt,0)
equal(m.bolt.mageScale,1.05*1.15)
m.proc=0
for i=1,5 do
    ns.MageHit(m,m.bolt,i*2)
    ns.MageReady(s,i*2,s.pool,180)
    assert((m.cone.ready<=i*2)==(i==5))
end
cast(m,m.cone,10)
assert(m.cone.cooldown==10 and m.stacks==5) -- Cold Snap, before the hit
ns.MageHit(m,m.cone,10)
assert(m.stacks==0)
m.frozen,m.thaw=2,35
cast(m,m.bolt,12)
assert(m.frozen==1 and m.lance.ready==181)
cast(m,m.bolt,15)
assert(m.frozen==0 and m.lance.ready==15+m.bolt.cast)
equal(m.bolt.critRoll,1-m.bolt.crit-.5)
cast(m,m.lance,18)
equal(m.lance.critRoll,1-m.lance.crit-.5)
cast(m,m.bolt,24)
equal(m.bolt.critRoll,1-m.bolt.crit)
ns.MageReady(s,60,s.pool,180)
assert(m.stacks==0)
m.proc=.15
replay(s)
print("Mage ranks, Arcane Charges, Frostfire batches, cooldowns, queues and replay passed")

local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local w=ns.Builds["DPS Warrior"]
w.preset,w.consumables,w.areas="raid",true,{}
for i,g in pairs(w.gear) do w.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function warrior(rotation,weapon)
    w.rotation=rotation
    local s=ns.Build(w,weapon and 16,weapon and ns.Parse("item:"..weapon))
    local actions,totals={},{}
    for i,name in ipairs(s.sources) do actions[name]=s.actions[i] end
    assert(ns.Fight(s,777,totals)>0)
    if actions.Slam then assert(totals[actions.Slam.index]>0) end
    return actions,s
end
assert(warrior("auto",10626).White.threshold==35)
local fury,furyState=warrior("fury",10626)
assert(fury.White.threshold==35 and furyState.refreshRend==fury.Rend)
assert(ns.RotationLabel(w,ns.Items[10626],"auto")=="Auto · Fury")
assert(ns.WarriorRotation("auto",{},true)=="arms")
assert(ns.WarriorRotation("auto",{},false)=="fury")
assert(ns.WarriorRotation("auto",{["Mortal Strike"]=1},false)=="arms")
local two,state=warrior("fury2h")
assert(two.White.threshold==70 and state.executeQueue==70 and two.Bloodthirst)
assert(not state.refreshRend)
local arms,st=warrior("arms")
assert(arms.White.threshold==80 and st.executeQueue==math.huge)
assert(arms.Rend.cd==19.5 and not st.refreshRend)
assert(arms["Reckless Swings"].belowRage==30 and not arms["Reckless Swings"].untilTime)
assert(st.potionAt==15 and st.bloodrageCD==60 and st.start==13)
assert(not arms.Bloodthirst and not arms["Mortal Strike"] and arms.Slam.afterSwing)
assert(arms.Slam.restarts==arms["Off hand"])
assert(warrior("arms",10626).Slam.restarts==false)
-- The stance cooldown ends one second after the second strike. A return
-- at 6s leaves 15s on Rend. Two old ticks and all seven new ticks land.
local function bleed(stanceAt)
    local rend={amount=70,crit=0,miss=0,bonus=1,cd=21,dot=21,cost=10,cast=0,lock=1.5,untilTime=14,stanceCap=25}
    local s={fury=true,executeQueue=60,pool=100,start=25,regen=0,rend=rend,refreshRend=rend,
        sources={"White","Rend","Strike"},actions={
            {amount=1,passive=true,crit=0,miss=0,bonus=1,cd=2,cost=0,cast=0,opener=181,threshold=35},
            rend,
            {amount=1,crit=0,miss=0,bonus=1,cd=60,cost=0,cast=0,lock=1.5,opener=stanceAt,stanceCap=25},
        }}
    ns.PrepareActions(s,45)
    local totals={}
    local damage=ns.Fight(s,42,totals)
    assert(damage==ns.Fight(s,42) and math.abs(damage-totals[2]-totals[3])<1e-8)
    return math.floor(totals[2]*45+.5)
end
assert(bleed(4.99)==70 and bleed(5)==90)
-- A 1s Slam at 0.5s pushes the 2s main hand to 3.5s and the 2s off hand to 2.5s.
local function swings(slam)
    local function hand(start) return {amount=1,passive=true,crit=0,miss=0,bonus=1,cd=2,cost=0,cast=0,opener=start} end
    local s={fury=true,executeQueue=math.huge,pool=100,start=100,regen=0,sources={"White","Off hand","Slam"},actions={hand(2),hand(2)}}
    s.actions[1].threshold=math.huge
    if slam then
        s.actions[3]={amount=0,crit=0,miss=0,bonus=1,cd=181,cost=0,cast=1,lock=1.5,opener=.5,restarts=s.actions[2]}
    end
    ns.PrepareActions(s,3)
    local totals={}
    ns.Fight(s,42,totals)
    return (totals[1] or 0)*3,(totals[2] or 0)*3
end
local main,off=swings(false)
assert(main==1 and off==1)
main,off=swings(true)
assert(main==0 and off==1)
w.talents["Mortal Strike"],w.talents["Improved Slam"],w.talents.Bloodthirst=1,2,nil
arms=warrior("arms",10626)
assert(not arms.Slam.untilTime and not arms.Slam.afterSwing and arms.Slam.restarts==nil) -- Improved Slam stays available during Execute.
assert(arms.Slam.cd==10 and arms.Slam.index<arms["Mortal Strike"].index)
assert(arms["Mortal Strike"].index<arms.Execute.index)
assert(arms.Slam.executeRage==30 and arms.Hamstring.waitFor==arms["Mortal Strike"])
-- Exercise the 30-rage boundary on a single affordable global. Both
-- Improved Slam and Execute are available from the start of Execute.
local function executeSlam(rage)
    local s={fury=true,executeQueue=math.huge,pool=100,start=rage,regen=0,sources={"White","Slam","Execute"}}
    s.actions={
        {amount=1,passive=true,crit=0,miss=0,bonus=1,cd=2,cost=0,cast=0,opener=181,threshold=80},
        {amount=1,crit=0,miss=0,bonus=1,cd=10,cost=15,cast=0,lock=1.5,opener=144,executeRage=arms.Slam.executeRage},
        {amount=1,crit=0,miss=0,bonus=1,cd=0,cost=15,cast=0,lock=1.5,execute=1},
    }
    ns.PrepareActions(s,145)
    local totals={}
    ns.Fight(s,42,totals)
    return (totals[2] or 0)>0,(totals[3] or 0)>0
end
local slam,execute=executeSlam(29)
assert(not slam and execute)
slam,execute=executeSlam(30)
assert(slam and not execute)

local function ret(shock,rotation)
    local c=ns.Profile(shock,"raid")
    c.rotation=rotation
    local s=ns.Build(c)
    local totals={}
    assert(ns.Fight(s,777,totals)>0)
    return totals
end
local twist=ret(false,"sorSof")
assert(twist[2]>0 and twist[3]==0 and twist[4]>0 and twist[5]>0)
assert(ret(false,"default")[3]>0)
assert(ret(true,"default")[10]==0 and ret(true,"shock")[10]>0)
assert(ret(true,"sorSof")[10]==ret(true,"auto")[10])
assert(ret(false,"shock")[3]==ret(false,"auto")[3])

-- Arms stays in Battle Stance: no Whirlwind, Berserker crit or rage loss.
w.preset,w.consumables="self",false
local talents={["Mortal Strike"]=1,["Spearing Strike"]=1,["Improved Overpower"]=2}
local reaper,destiny=12784,647
local function arm(id,extra)
    w.talents={}
    for name,points in pairs(talents) do w.talents[name]=points end
    for name,points in pairs(extra or {}) do w.talents[name]=points end
    return warrior("arms",id)
end
local plain=arm(reaper)
assert(arm(reaper,{["Improved Slam"]=2}).Slam.cooldownAfterCast)
local _,opening=arm(reaper,{["Improved Bloodrage"]=1})
assert(opening.start==6.25 and opening.bloodrage==1.25)
assert(not plain.Whirlwind and not plain.Overpower.stanceCap and not plain.Rend.stanceCap)
assert(not plain.Overpower.maxRage and not plain["Spearing Strike"].untilTime)
-- Mortal Strike and Overpower add 160 and 35 to the same normalized swing.
-- Spearing Strike is .75 of that swing, so it recovers the armor factor.
local swing=plain["Spearing Strike"].amount/.75
local armor=(plain.Overpower.amount-swing)/35
assert(math.abs(plain["Mortal Strike"].amount-1.5*(swing+160*armor))<1e-6)
-- Bloodthrill opens Overpower from swings, and only with Rend in the list.
assert(plain.White.thrill==0 and arm(reaper,{Bloodthrill=2}).White.thrill==.2)
-- Two-Handed Weapon Specialization scales strikes and Rend alike.
local special=arm(reaper,{["Two-Handed Weapon Specialization"]=3})
assert(math.abs(special.Slam.amount/plain.Slam.amount-1.06)<1e-8)
assert(math.abs(special.Rend.amount/plain.Rend.amount-1.06)<1e-8)
-- Weaponmaster: axe crit, sword extra swings and armor ignored by maces.
local master={Weaponmaster=5}
assert(math.abs(arm(reaper,master).Slam.crit-plain.Slam.crit-.05)<1e-8)
local sword=arm(destiny,master)
assert(sword.Slam.extraChance==.05 and sword.Weaponmaster.amount==sword.White.amount and not sword.Weaponmaster.extraChance)
assert(not arm(destiny).Weaponmaster)
local maceID=12796 -- Hammer of the Titans
assert(arm(maceID,master).Slam.amount>arm(maceID).Slam.amount)
print("Arms stance, Bloodthrill, Weaponmaster and weapon specialization passed")

-- EV-0334. Infernal Lasso restarts the opening swings, Eidolon Talisman only for tanks.
local lasso=ns.Build(w,13,ns.Parse("item:219345"))
assert(lasso.actions[1].start==lasso.actions[1].cd)
assert(ns.Build(w,2,ns.Parse("item:18340")).actions[1].start==0)
print("Opening swing restarts passed")

print("DPS Warrior and Retribution rotation overrides passed")

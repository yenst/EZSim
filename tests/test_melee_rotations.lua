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
assert(warrior("auto",10626).White.threshold==70)
assert(warrior("fury",10626).White.threshold==40)
local two,state=warrior("fury2h")
assert(two.White.threshold==70 and state.executeQueue==70 and two.Bloodthirst)
local arms,st=warrior("arms")
assert(arms.White.threshold==80 and st.executeQueue==math.huge)
assert(not arms.Bloodthirst and not arms["Mortal Strike"] and arms.Slam.afterSwing)
assert(arms.Slam.restarts==arms["Off hand"])
assert(warrior("arms",10626).Slam.restarts==false)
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

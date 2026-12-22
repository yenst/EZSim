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
w.talents["Mortal Strike"],w.talents["Improved Slam"],w.talents.Bloodthirst=1,2,nil
arms=warrior("arms",10626)
assert(not arms.Slam.untilTime and not arms.Slam.afterSwing) -- Improved Slam stays available during Execute.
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
print("DPS Warrior and Retribution rotation overrides passed")

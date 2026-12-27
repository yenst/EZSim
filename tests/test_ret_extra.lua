local ns=dofile("tests/load.lua")
-- Mana per cast in the Forever Holy Shock resource report (20216, 24239).
local shock=ns.Profile(true,"self")
local costs=ns.Build(shock)
assert(math.abs(costs.move-8.05)<1e-8 and math.abs(costs.judgeCost-81.9)<1e-8)
-- The Holy Shock trace with Matron's Call rolls for six seals and two
-- Divine Favors. Once mana runs out the next seal waits well past expiry.
local calls,roll={},ns.MatronCast
ns.MatronCast=function(p,time)
    calls[#calls+1]=time
    roll(p,time)
end
local mace=ns.Build(shock,16,ns.Parse("item:278551"))
ns.Fight(mace,112648)
ns.MatronCast=roll
assert(#calls==8 and calls[1]>2 and calls[1]<2.3)
assert(math.abs(calls[3]-calls[1]-20)<1e-8 and calls[5]-calls[4]>40)
assert(math.abs(calls[6]-calls[2]-120)<1e-8)
-- With no regeneration the model must still finish after its last cast.
mace.regen,mace.restRegen=0,0
assert(ns.Fight(mace,112648)>0)
shock.talents["Divine Precision"]=0
local noPrecision=ns.Build(shock)
assert(noPrecision.procResist==costs.procResist and noPrecision.resist>costs.resist)
shock.talents["Divine Precision"]=2
assert(costs.favorCost==60 and costs.hammerCost==255)
shock.talents.Benediction=0
shock.talents["Champion of the Light"]=5
local instant=ns.Build(shock)
assert(instant.favorCost==60 and instant.hammerCost==255)
shock.talents["Holy Conduit"]=0
assert(ns.Build(shock).hammerCost==425)
local c=ns.Profile(false,"raid")
local t=c.talents
t.Conviction=0
local base=ns.Build(c)
t.Conviction=3
local ret=ns.Build(c)
assert(math.abs(ret.spellcrit-base.spellcrit-.06)<1e-8)
assert(math.abs(ret.crit-ret.rangedPenalty-(base.crit-base.rangedPenalty))<1e-8)
for rank=0,3 do
    t["Sanctified Judgement"]=rank
    local s=ns.Build(c)
    assert(s.judgeCost==base.judgeCost)
    assert(s.refundChance==({0,33,66,100})[rank+1]*2147483647/100)
    assert(s.refundFraction==rank*20/100)
end
c.mob=8
local previous=0
for rank=0,2 do
    t["Purifying Power"]=rank
    local s=ns.Build(c)
    assert(math.abs(s.exoCD-({15,12.45,10.05})[rank+1])<1e-8)
    local result=ns.Run(c,"equipped",{},100,function() end)
    assert(result.breakdown.Exorcism>previous)
    previous=result.breakdown.Exorcism
end
c.mob=0
assert(not ns.Run(c,"equipped",{},100,function() end).breakdown.Exorcism)
-- The sharpening stone reaches weapon attacks only. Judgement of
-- Righteousness and Hammer of Wrath subtract its crit again.
local plain=ns.Build(c,nil,nil,ns.SharpeningStone.stats)
local stoned=ns.Build(c)
assert(math.abs(stoned.crit-plain.crit-.02)<1e-8 and stoned.spellcrit==plain.spellcrit)
assert(math.abs(stoned.rangedPenalty-plain.rangedPenalty-.02)<1e-8)
local totals={}
ns.Fight(stoned,42,totals)
assert(totals[16]>0 and not ns.Build(c,nil,nil,ns.HolyGrenade.stats).grenade)
print("Retribution talent, refund and Exorcism checks passed")

local ns=dofile("tests/load.lua")
local c=ns.Profile()
local s=ns.Build(c)
assert(s.two and s.twist and s.command and s.skill==5 and s.judgeCD==8)
assert(s.sorCoef==.12 and s.rangedPenalty==.06 and s.vengeance==.03)
assert(ns.Build(c,16,ns.Parse("item:11684")).sorCoef==.10)
assert(ns.Build(c,18,ns.Parse("item:272435")).judgeMult==1.04)
assert(ns.Fight(s,42)==ns.Fight(s,42))
local sum=0
local r=ns.Run(c,"equipped",{},500,function() end)
for _,v in pairs(r.breakdown) do sum=sum+v end
assert(math.abs(sum-r.dps)<1e-8 and r.ci>0)
assert(r.breakdown.Command and r.breakdown.Righteousness and r.breakdown.Windfury)
local rings=ns.Candidates(c,"|cff00ff00|Hitem:13098:0:0|h[Ring]|h|r")
assert(#rings==2 and #ns.Candidates(c,"item:11815")==2)
local equal=ns.Run(c,"compare",ns.Candidates(c,"item:647:1900"),500,function() end).rows[1]
assert(equal.delta==0 and equal.ci==0 and equal.iterations==100)
-- A noisy 2% gain at 100 samples still needs another paired block.
do
    local build,fight=ns.Build,ns.Fight
    local count=0
    ns.Build=function(_,slot) return {swap=slot,bonuses={}} end
    ns.Fight=function(model)
        if not model.swap then return 100 end
        count=count+1
        return count%2==0 and 152 or 52
    end
    local row=ns.Run(c,"compare",{{index=16}},200,function() end).rows[1]
    ns.Build,ns.Fight=build,fight
    assert(row.iterations==200 and row.ci>row.delta)
end
local n=0
for id=280925,280930 do
    local item=ns.Items[id]
    if item[2]==2106 and n<5 then
        local slot=({1,2,3,15,5,9,10,6,7,8})[item[1]]
        c.gear[slot]=ns.Parse("item:"..id)
        n=n+1
    end
end
assert(ns.Build(c).judgeCD==7.5)

-- A suffix belongs to the item link and must also distinguish cached swaps.
local bracer=ns.Parse("|Hitem:13409:7665:0:0:0:0:-13062:0|h[Bracers]|h")
local plain=ns.Parse("item:13409:7665")
assert(bracer.suffix==13062 and plain.key~=bracer.key)
-- Forever uses a counted bonus list after the difficulty field.
local modern=ns.Parse("|Hitem:13409:7665:::::::60:1486::1:2:999:13062:1:28:5248:::::|h[Bracers]|h")
assert(modern.key==bracer.key)
assert(ns.Parse("item:13409:7665:::::::60:1486::1:1:999:1:28:13062").key==plain.key)
local monkey=ns.Parse("item:10267::::::::60:1486::1:1:12721:1:28:5251:::::")
assert(monkey.suffix==12721 and monkey.key~=ns.Parse("item:10267::::::::60:1486::1:1:12722").key)
local profile=ns.Profile(false,"self")
local bonus=ns.Build(profile,9,bracer).shadowOffset-ns.Build(profile,9,plain).shadowOffset
assert(bonus==22)
assert(ns.Build(profile,9,modern).shadowOffset-ns.Build(profile,9,plain).shadowOffset==22)
assert(ns.Build(profile,15,monkey).crit>ns.Build(profile,15,ns.Parse("item:10267")).crit)
print("Engine, gear, suffixes and paired comparisons passed")

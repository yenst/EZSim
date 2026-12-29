local ns=dofile("tests/load.lua")
local function noop() end
local source={
    class="PALADIN",race="Human",model="Retribution",name="Test",owner="Tester",character="Tester-Realm",
    links={[11]="item:19384",[12]="item:13098",[13]="item:278990",[14]="item:12846",
           [16]="item:11684:1900",[17]="item:7726"},
    talents={["Divine Strength"]=5},
}
ns.profiles[1],ns.db.activeProfile=source,1
local function edit(...)
    local draft,reason=ns.MakeDraft(ns.Snapshot(),...)
    assert(not reason,reason)
    ns.draft=draft
    return ns.Snapshot()
end
local function reject(...)
    local draft,reason=ns.MakeDraft(ns.Snapshot(),...)
    assert(not draft and reason,reason)
end
local c=ns.Snapshot()
local bags={"item:13098","item:18879","item:18879","item:11815","item:280573","item:20068"}
local old=C_Container
C_Container={GetContainerNumSlots=function(i) return i==0 and #bags or 0 end,
    GetContainerItemLink=function(_,i) return bags[i] end}
local list=ns.Candidates(c,nil,12)
assert(#list==1 and list[1].index==12 and list[1].gear.id==18879)
assert(#ns.Candidates(c,nil,11)==2 and #ns.Candidates(c,nil,14)==1)
assert(#ns.Candidates(c,"item:11815")==2 and #ns.Candidates(c,"item:11815",14)==1)
assert(#ns.Candidates(c,nil,15)==0)
C_Container=old
reject("item",12,"item:11815")
reject("item",12,"item:19384")
reject("item",14,"item:280573")
reject("item",15,"item:20068")
reject("item",16,"item:12590")
reject("item",17,"item:12939")
reject("item",5,"item:14152")
reject("item",4,"item:13098")
reject("item",19,"item:13098")
reject("item",16,"item:99999999")
reject("empty",16)
local moved=edit("item",11,"item:18879")
assert(moved.gear[11].id==18879 and moved.gear[12].id==13098)
edit("item",12,"item:19384")
reject("resetSlot",11)
assert(edit("resetSlot",12).changedSlots[11])
assert(not edit("resetSlot",11).original)
assert(not ns.draft)
local two=edit("item",16,"item:647:1900")
assert(ns.TwoHanded(two) and not two.gear[17] and two.changedSlots[17])
assert(select(2,ns.RotationPreview())==ns.Items[647])
reject("item",17,"item:7726")
reject("resetSlot",17)
assert(edit("resetSlot",16).gear[17].id==7726 and not ns.draft)
edit("item",16,"item:647:1900")
local one=edit("item",16,"item:11684:1900")
assert(not one.gear[17] and one.changedSlots[17],"a one-hand result silently restored the shield")
assert(not edit("resetSlot",17).original)
assert(not edit("empty",17).gear[17])
assert(not edit("resetGear").original)
local link="|cff00ff00|Hitem:13409:7665:0:0:0:0:-13062:0|h[Bracers]|h|r"
local g=edit("item",9,link).gear[9]
assert(g.enchant==7665 and g.suffix==13062 and g.link==link)
local edited=edit("talent",145961,-1)
assert(edited.talents["Divine Strength"]==4 and edited.changedTalents and edited.changedSlots[9])
assert(edited.original.talents["Divine Strength"]==5 and not edited.original.gear[9])
assert(ns.RotationPreview().talents["Divine Strength"]==4)
assert(not next(edit("clearTalents").talents))
assert(edit("resetTalents").talents["Divine Strength"]==5 and ns.draft)
assert(not edit("resetGear").original)
assert(source.talents["Divine Strength"]==5 and not source.links[9])
assert(edited.gear[9]==g and edited.talents["Divine Strength"]==4)

-- Verify paired delta, percentage and 95% interval with an independent loop.
local sum,squares=0,0
local base,swap=ns.Build(edited.original),ns.Build(edited)
for i=1,200 do
    local seed=7919+i*104729
    local diff=ns.Fight(swap,seed)-ns.Fight(base,seed)
    sum,squares=sum+diff,squares+diff*diff
end
local progress=0
local rows=ns.Candidates(edited,"item:18879",12)
local r=ns.RunPlan(edited,{damage=true,bags=true},rows,200,function(i,n)
    assert(i>progress and i<=n and n==600)
    progress=i
end)
local function close(x,y) assert(math.abs(x-y)<1e-7,x.." vs "..y) end
assert(progress==600 and r.change and #r.rows==1)
close(r.change.delta,sum/200)
close(r.change.ci,1.96*math.sqrt((squares-sum*sum/200)/(200*199)))
close(r.change.percent,100*r.change.delta/r.change.dps)
close(r.change.dps,ns.Run(edited.original,"equipped",{},200,noop).dps)
close(r.dps,r.change.dps+r.change.delta)

-- Changes to General apply to both sides, including reports with omissions.
edit("talent",145961,-1)
ns.db.preset,ns.db.consumables="party",false
local party=ns.Snapshot()
assert(party.preset=="party" and party.original.preset=="party" and not party.original.consumables)
assert(edited.preset=="raid" and edited.original.preset=="raid")
local last=0
local gains=ns.RunPlan(party,{buffs=true},{},100,function(i,n)
    assert(i>last and i<=n and n==600)
    last=i
end)
assert(last==600 and #gains.buffs.entries==3 and gains.change)
assert(not ns.Run(party,"compare",ns.Candidates(party,"item:18879"),100,noop).change)
ns.draft=nil
-- A simulated weapon can enable a run even when the real character cannot
-- be used as a DPS baseline. Do not invent a delta or reserve extra work.
source.links[16]=nil
local armed=edit("item",16,"item:11684")
local only=ns.RunPlan(armed,{damage=true},{},100,function(i,n) assert(i==100 and n==100) end)
assert(only.dps>0 and not only.change)
ns.draft=nil
source.links[16]="item:11684"
source.links[17]="item:99999999"
reject("item",17,"item:7726")
reject("item",16,"item:647")
source.class,source.model,source.links[17],source.links[18]="HUNTER","Hunter",nil,"item:280020"
reject("empty",18)
source.links[16],source.links[18]="item:12784",nil
local bow=edit("item",18,"item:280020")
assert(ns.MissingWeapon(bow.original) and not ns.MissingWeapon(bow))
local ranged=ns.RunPlan(bow,{damage=true},{},100,noop)
assert(ranged.dps>0 and not ranged.change)
ns.draft=nil
source.class,source.model,source.links[16]="ROGUE","Rogue","item:12590"
local dual=edit("item",17,"item:278461")
assert(dual.gear[16].id==12590 and dual.gear[17].id==278461)
reject("item",17,"item:12590")
print("Exact slot eligibility, immutable drafts, weapon rules and paired loadout DPS passed")

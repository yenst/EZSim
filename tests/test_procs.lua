local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Rogue
c.preset,c.consumables,c.areas="raid",true,{}
for slot,g in pairs(c.gear) do
    c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local function run()
    local s=ns.Build(c)
    local first=ns.Fight(s,42)
    ns.Fight(s,43)
    assert(first==ns.Fight(s,42),"proc state leaked between fights")
    return ns.Run(c,"equipped",{},100,function() end).breakdown
end
local base=run()
for _,name in ipairs({"Instant Poison","Deadly Poison","Garrote","Weapon effects"}) do
    assert(base[name]>0,name)
end
c.bookEvis=true
assert(run().Eviscerate>base.Eviscerate)
c.consumables=false
c.gear[14]=ns.Parse("item:11815")
c.gear[16]=ns.Parse("item:11684")
local procs=run()
assert(not procs["Instant Poison"] and not procs["Deadly Poison"])
assert(procs.Ironfoe>0 and procs["Hand of Justice"]>0)
ns.Items[999998]={13,0,{},9,1,2.4,100,150,0}
c.gear[16]=ns.Parse("item:999998")
assert(run()["Hack and Slash"]>0)
local p={expires=-1,tick=1}
assert(ns.DeadlyTrigger(p,0)==4)
assert(ns.DeadlyTrigger(p,3)==5)
assert(ns.DeadlyTrigger(p,177)==1)
assert(ns.DeadlyTrigger(p,179)==1)
print("Poison ticks, extra attacks, replay and finisher ranks passed")

local function build(model,slot,id,mob)
    local c=ns.Builds[model]
    if not c then c=ns.Profile(false,"self","Human") end
    c.preset,c.consumables,c.areas,c.mob="self",false,{},mob
    for i,g in pairs(c.gear) do
        if not g.id then c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
    end
    return ns.Build(c,slot,ns.Parse("item:"..id))
end
for _,model in ipairs({"Retribution","DPS Warrior","Hunter"}) do
    local s=build(model,16,12469)
    local p=s.lacerations
    assert(math.abs(p.threshold/2147483647-.2)<1e-8)
    local first=ns.Fight(s,42)
    assert(p.stacks>0)
    ns.Fight(s,11)
    assert(first==ns.Fight(s,42))
    if model=="Hunter" then assert(s.actions[1].lacerationHits==0) end
    ns.ResetLacerations(p,42)
    p.threshold=2147483647
    assert(ns.Lacerations(p,0,1)==0)
    assert(ns.Lacerations(p,1,7)==1)
    assert(ns.Lacerations(p,60,0)==5)
    assert(ns.Lacerations(p,61,0)==0)
end
for _,model in ipairs({"Protection","Prot Warrior"}) do
    local normal=build(model,17,13243,0)
    local undead=build(model,17,13243,8)
    assert(undead.blockRate>normal.blockRate)
end
print("Mutilator stacks, physical hits, expiry and Argent Defender block rate passed")

local paladin=ns.Profile(false,"raid","Human")
local instant=ns.Build(paladin,16,ns.Parse("item:2243"))
assert(instant.talents["Champion of the Light"]==5)
local result=ns.Fight(instant,1234)
instant.edward=nil
assert(result==ns.Fight(instant,1234),"Instant Hammer does not depend on Focus")
paladin.talents["Champion of the Light"]=4
local s=ns.Build(paladin,16,ns.Parse("item:2243"))
local focus=s.edward
assert(focus.ppm==1 and focus.duration==4)
local changed=false
for seed=1,20 do
    local actual=ns.Fight(s,seed)
    s.edward=nil
    if actual~=ns.Fight(s,seed) then changed=true end
    s.edward={ppm=1,duration=0}
    local expired=ns.Fight(s,seed)
    s.edward=nil
    assert(expired==ns.Fight(s,seed))
    s.edward=focus
    assert(actual==ns.Fight(s,seed))
end
assert(changed,"A live Focus should allow Hammer outside the post-swing window")
print("Hand of Edward the Odd Focus eligibility, expiry and replay passed")

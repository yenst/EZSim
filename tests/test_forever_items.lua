local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0)) end
end
local function close(x,y) assert(math.abs(x-y)<1e-8,x.." vs "..y) end
local function item(id) return ns.Parse("item:"..id) end
local function action(s,name)
    for i,d in ipairs(s.actions) do if s.sources[i]==name then return d end end
    error("Missing "..name)
end
local function proc(s,id)
    for _,p in ipairs(s.procs) do if p.id==id then return p end end
    error("Missing proc "..id)
end
local function checkDamage(s,index)
    local totals={}
    local dps=ns.Fight(s,112648,totals)
    ns.Fight(s,217377)
    close(ns.Fight(s,112648),dps)
    local sum=0
    for i=1,#(s.sources or ns.Sources) do sum=sum+(totals[i] or 0) end
    close(sum,dps)
    assert((totals[index] or 0)>0)
end

local ret=ns.Profile(false,"self")
local mace=item(284072)
local plain=ns.Build(ret,16,mace)
ret.mob=8
close(ns.Build(ret,16,mace).sp-plain.sp,15)
ret.mob=2
close(ns.Build(ret,16,mace).sp,plain.sp)

-- A swap may replace the other Tusk, but cannot leave both equipped.
for _,slot in ipairs({13,14}) do
    local c=ns.Profile(false,"self")
    local left,right=278990,280573
    if slot==14 then left,right=right,left end
    assert(#ns.Candidates(c,"item:"..right)==2)
    c.gear[slot]=item(left)
    local rows=ns.Candidates(c,"item:"..right)
    assert(#rows==1 and rows[1].index==slot)
end

local w=ns.Builds["DPS Warrior"]
local sword=item(276786)
local base=proc(ns.Build(w,16,sword),sword.id)
assert(base.hand==16 and base.ap==60 and base.stats[15]==60 and base.ppm==2)
w.mob=2
for _,slot in ipairs({16,17}) do
    local p=proc(ns.Build(w,slot,sword),sword.id)
    assert(p.hand==slot and p.ap==120 and p.stats[14]==120 and p.stats[15]==60)
end
assert(base.stats[14]==60 and ns.Procs[sword.id][1][6][14]==60)
-- The same weapon without a proc isolates each hand's contribution.
local blank=item(999999)
ns.Items[blank.id]=ns.Items[sword.id]
local function swings(mh,oh)
    local old=w.gear[16]
    w.gear[16]=mh
    local build=ns.Build(w,17,oh)
    w.gear[16]=old
    return action(build,"White").amount
end
local none,main,off,both=swings(blank,blank),swings(sword,blank),swings(blank,sword),swings(sword,sword)
assert(both>main and both>off and both-none<(main-none)+(off-none))
ns.Items[blank.id]=nil
local fire=ns.Build(w,16,item(1728))
close(fire.mainEnchant,140*1.95*fire.speed/60)
assert(action(fire,"White").ppmDamage>0 and action(fire,"Off hand").ppmDamage==0)
local hunter=ns.Builds.Hunter
hunter.rotation="turret"
local turret=ns.Build(hunter,16,sword)
local effect=ns.Procs[276786]
ns.Procs[276786]=nil
close(action(ns.Build(hunter,16,sword),"Auto Shot").amount,action(turret,"Auto Shot").amount)
ns.Procs[276786]=effect

local tusk=item(280573)
assert(not ns.Build(hunter,13,tusk).tusk)
local s=ns.Build(w,13,tusk)
local p=s.tusk
close(action(s,"Sunder Armor").tuskChance,1.75*s.speed/60)
close(action(s,"Off hand").tuskChance,1.75*ns.Items[w.gear[17].id][6]/60)
ns.ResetCombatProcs(s,1,180)
ns.RollHitProc(p,0,1)
ns.RollHitProc(p,.099,1)
close(p.total,p.hit)
ns.RollHitProc(p,.1,1)
close(p.total,2*p.hit)
checkDamage(s,p.index)
checkDamage(ns.Build(ret,13,tusk),17)
local mage=ns.Builds.Mage
mage.mob=2
local caster=ns.Build(mage,13,tusk)
ns.Fight(caster,112648)
assert(caster.tusk.total==0)
hunter.mob,hunter.talents["Lone Wolf"]=2,0
local ranged=ns.Build(hunter,13,tusk)
close(action(ranged,"Auto Shot").tuskChance,1.75*ns.Items[hunter.gear[18].id][6]/60)
assert(not action(ranged,"Pet").tuskChance)

-- Matron's Call rolls on in-combat helpful casts, including seals.
local matron=item(278551)
local guardian=ns.Build(ret,16,matron)
local g=guardian.matron
ns.ResetCombatProcs(guardian,1,180)
close(g.chance/2147483647,4.65*1.5/60)
g.chance=2147483647
ns.MatronCast(g,-1)
assert(g.total==0)
ns.MatronCast(g,0)
assert(g.ready==45 and g.total>=g.hit*3 and g.total<=g.hit*4)
local first=g.total
ns.MatronCast(g,44.999)
assert(g.total==first)
ns.MatronCast(g,45)
assert(g.total>first)
checkDamage(guardian,18)
ns.ResetCombatProcs(guardian,1,180)
ns.MatronCast(g,178)
assert(g.total==0,"A Fireball finishing after combat must be excluded")
for _,model in ipairs({"Balance","DPS Priest","Elemental","Enhancement","Feral Bear","Protection","DPS Warrior"}) do
    local build=ns.Build(ns.Builds[model],16,matron)
    build.matron.chance=2147483647
    ns.Fight(build,112648)
    assert((build.matron.total>0)==(model~="DPS Warrior"),model)
end
print("Forever weapon hands, conditional stats, unique pairs, Tusk landings and helpful casts passed")

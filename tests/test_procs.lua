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

local function weaponTest(model,slot,id,source)
    local c=ns.Builds[model]
    c.gear[14]=nil -- Isolate the weapon from Prism of Duality.
    c.preset,c.consumables,c.areas="self",false,{}
    for i,g in pairs(c.gear) do
        if not g.id then c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
    end
    local s=ns.Build(c,slot,ns.Parse("item:"..id))
    local totals,actions={},{}
    local first=ns.Fight(s,42,totals)
    assert(first==ns.Fight(s,42))
    local index
    for i,name in ipairs(s.sources) do
        if name==source then index=i end
        actions[name]=s.actions[i]
    end
    assert((totals[index] or 0)>0,source)
    for _,d in ipairs(s.actions) do
        if d.weaponDamage then d.miss=1 end
    end
    totals={}
    ns.Fight(s,42,totals)
    assert(not totals[index],"miss triggered "..source)
    return actions
end
assert(ns.Procs[278957][1][2]==3)
local shots=weaponTest("Hunter",18,278957,"Buriza-Do Spike")
assert(shots["Auto Shot"].weaponDamage==shots["Serpent Sting"].weaponDamage)
assert(shots["Multi-Shot"].weaponDamage>0 and not shots.Melee.weaponDamage)
local spells=weaponTest("DPS Priest",16,273003,"Sear")
assert(spells["Shadow Word: Pain"].weaponDamage>0 and not spells["Mind Flay"].weaponDamage)
weaponTest("Mage",17,5028,"Holy Smite")
weaponTest("Mage",16,17780,"Engulfing Shadows")
weaponTest("DPS Priest",16,9419,"Firebolt")
weaponTest("DPS Priest",16,10844,"Spire of Hakkar")
weaponTest("DPS Priest",16,274647,"Farraki Kris")
weaponTest("DPS Priest",16,278229,"Soulrip")
weaponTest("Elemental",14,278304,"Prism of Duality")
local missiles=weaponTest("Mage",16,273003,"Sear")
assert(math.abs(missiles["Arcane Missiles"].weaponDamage-5*missiles.Fireball.weaponDamage)<1e-8)
print("Ranged spike, landed harmful spell procs and channel exclusions passed")

local ret=ns.Profile(false,"self","Human")
ret.mob=8
ret.gear={[16]=ns.Parse("item:11684")}
local prism=ns.Build(ret,14,ns.Parse("item:278304"))
assert(prism.gearFlat==0 and math.abs(prism.spellGear-154*2.6*1.5/60)<1e-8)
local totals={}
ns.Fight(prism,42,totals)
assert(totals[12]>0)

local function build(model,slot,id,mob)
    local c=ns.Builds[model]
    if not c then c=ns.Profile(false,"self","Human") end
    c.preset,c.consumables,c.areas,c.mob="self",false,{},mob
    for i,g in pairs(c.gear) do
        if not g.id then c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
    end
    return ns.Build(c,slot,ns.Parse("item:"..id))
end
local function action(s,name)
    for i,n in ipairs(s.sources) do if n==name then return s.actions[i] end end
    error(name)
end
local poker=build("Rogue",16,7682)
local off=build("Rogue",17,7682)
assert(action(poker,"Shank").poker and not action(off,"Shank").poker)
assert(action(off,"Off hand").poker and not action(off,"White").poker)
local dps=ns.Fight(poker,42,totals)
assert(totals[poker.hitIndex]>0 and dps==ns.Fight(poker,42))
local p=poker.poker
p.hit,p.stacks,p.expires=2147483647,0,0
for i=1,12 do assert(ns.Torture(p,i)==math.min(i,11)) end
assert(ns.Torture(p,22)==1)
local grips=build("Hunter",10,274159)
assert(action(grips,"Melee").hitEffects and not action(grips,"Auto Shot").hitEffects)
local eye=build("Hunter",14,273840)
assert(action(eye,"Auto Shot").hitEffects and not action(eye,"Serpent Sting").hitEffects)
ns.Builds.Hunter.family=14
assert(build("Hunter",14,273840).eye==4*eye.eye)
ns.Builds.Hunter.family=nil
local bands=build("Protection",9,273293)
assert(bands.blockProc==6 and action(bands,"Shield Spike").amount>0)
local shield=build("Protection",17,286982)
ns.Builds.Protection.areas[5]=true
local swamp=ns.Build(ns.Builds.Protection,17,ns.Parse("item:286982"))
assert(action(swamp,"Unearthed Barrier").amount==2*action(shield,"Unearthed Barrier").amount)
print("Torture hands, stacks and expiry, on-hit effects, block damage and swamp bonus passed")

-- A block casts the season's damage spell, in addition to any shield
-- spike enchant. Isolate a single successful, non-critical block to check
-- the rounded ranges from spelldata.Effect.MinAt and MaxAt.
for _,model in ipairs({"Protection","Prot Warrior"}) do
    local normal=build(model,17,278216)
    local tank=ns.Builds[model]
    local stance=model=="Prot Warrior" and .9 or 1
    assert(action(normal,"Bulwark of Lost Seasons · Frost").amount==57*stance and not normal.blockProc)
    for area,values in pairs({
        [14]={"Nature",1306677,37,77},[15]={"Fire",1306675,1,113},
        [16]={"Shadow",1306678,50,64},[17]={"Frost",1306679,57,57},
    }) do
        tank.areas={[area]=true}
        local state=ns.Build(tank,17,ns.Parse("item:278216"))
        local name="Bulwark of Lost Seasons · "..values[1]
        local proc=action(state,name)
        assert(ns.DamageIcons[name]==values[2] and proc.magic and proc.miss>0 and proc.crit>0)
        assert(ns.Fight(state,42)==ns.Fight(state,42))
        if area==17 then assert(ns.Fight(normal,42)==ns.Fight(state,42)) end
        proc.miss,proc.crit=0,0
        if state.protection then
            -- One guaranteed block in this one-second range test.
            local p=state.protection
            p.swing,p.block,p.land=1,1,1
        end
        ns.PrepareActions(state,1)
        local low,high,damage=math.huge,0,{}
        for i=1,1000 do
            damage[proc.index]=nil
            ns.Fight(state,i*104729+7919,damage)
            local raw=damage[proc.index]/stance
            local amount=math.floor(raw+.5)
            assert(math.abs(raw-amount)<1e-8)
            low,high=math.min(low,amount),math.max(high,amount)
        end
        assert(low==values[3] and high==values[4],name)
    end
    tank.areas={}
    local spiked=ns.Build(tank,17,ns.Parse("item:278216:1704"))
    assert(action(spiked,"Shield Spike").amount>0 and action(spiked,"Bulwark of Lost Seasons · Frost").amount==57*stance)
end
print("Bulwark block spells, seasonal damage ranges and winter fallback passed")

-- Royal Seal of Eldre'Thalas adds 16 spirit underground. Isolate that
-- share from Dark Inspiration's multiplier on spirit.
do
    local priest=ns.Builds["DPS Priest"]
    local previous=priest.talents["Dark Inspiration"]
    priest.talents["Dark Inspiration"]=nil
    local outside=build("DPS Priest",13,18469)
    priest.areas={[8]=true}
    local inside=ns.Build(priest,13,ns.Parse("item:18469"))
    assert(math.abs(inside.regen+inside.rest-outside.regen-outside.rest-16/8)<1e-8)
    priest.talents["Dark Inspiration"],priest.areas=previous,{}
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
    if model=="Prot Warrior" then
        assert(undead.blockBonus>normal.blockBonus)
        assert(undead.blockRate>=normal.blockRate)
        assert(undead.blockRate*undead.clapSwing<=undead.bossHit+1e-9)
    else
        assert(undead.blockRate>normal.blockRate)
    end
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

-- Rotcleaver and Maelstrom roll on Windfury and Stormstrike as well as white hits.
local shaman=ns.Builds.Enhancement
shaman.preset,shaman.consumables,shaman.areas="self",false,{}
for slot,g in pairs(shaman.gear) do
    shaman.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local function stormstrikeProc()
    local s=ns.Build(shaman)
    for i,d in ipairs(s.actions) do
        if s.sources[i]=="Stormstrike" then return d.ppmDamage end
    end
end
local equipped=stormstrikeProc()
shaman.gear[14]=nil
local withoutMaelstrom=stormstrikeProc()
assert(equipped>withoutMaelstrom)
local rotcleaver=ns.Items[278217]
assert(math.abs(ns.Build(shaman).mainEnchant-126*2*rotcleaver[6]/60)<.001,"Rotcleaver should roll per landed hit")
print("Enhancement proc damage on special attacks passed")

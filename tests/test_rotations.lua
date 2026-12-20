local ns=dofile("tests/load.lua")
assert(ns.RotationChoice("Rogue",{roguePreset="direct"})=="direct")
assert(ns.RotationChoice("Rogue",{roguePreset="direct",rotations={Rogue="auto"}})=="auto")
assert(ns.RoguePreset({rotation="auto",roguePreset="direct"})=="configurable")
assert(ns.RotationChoice("Rogue",{rotations={Rogue="unknown"}})=="auto")
-- Isolate the action definitions from hit/crit RNG and raid presets.
local function actions(speed)
    local s={actions={},sources={},speed=speed}
    local map={}
    local function attack(name,value,cd,cost)
        local d={amount=value,miss=.1,bonus=1,cost=cost}
        s.actions[#s.actions+1],s.sources[#s.sources+1]=d,name
        map[name]=d
        return d
    end
    return s,map,attack
end

local function rogue(speed,dagger,pair,preset)
    local s,map,attack=actions(speed)
    local c={roguePreset=preset,talents={Ruthlessness=3,["Relentless Strikes"]=5,
        ["Cold Blood"]=1,Composure=2,["Flawless Execution"]=1,Mutilate=pair and 1 or 0}}
    -- Fixed 100 MH and 50 OH base damage, 1400 AP, 1.4s off hand.
    ns.RogueRotation(s,c,attack,100+100*speed,50+50*1.4,1400,dagger,pair,1.4,1)
    assert(s.coldBlood==(pair and 4 or 5))
    return map
end
local sword=rogue(2.8,false,false)
assert(sword.Garrote.opener==1 and sword.Garrote.dot==18 and sword.Garrote.combo==1)
assert(sword.Garrote.amount==(109+.0291*1.185*1400)*6)
assert(sword.Shank.miss==0 and sword.Shank.amount==60)
assert(sword["Sinister Strike"].amount==100+240+68)
assert(rogue(1.6,false,false)["Sinister Strike"].amount==sword["Sinister Strike"].amount)
assert(rogue(1.5,true,false,"backstab").Backstab.amount==(100+170+150)*1.5)
assert(rogue(1.5,true,false)["Sinister Strike"])
assert(rogue(2.8,false,false,"backstab")["Sinister Strike"])
assert(rogue(2.8,false,false,"unknown")["Slice and Dice"])
assert(not rogue(2.8,false,false,"direct")["Slice and Dice"])
assert(rogue(1.5,true,true).Mutilate.amount==100+170+50+85+176)
assert(sword.Eviscerate.cost==20)
for _,d in ipairs({sword.Eviscerate,sword["Slice and Dice"]}) do
    assert(d.ruthless==.6 and d.relentless==.2)
end
local s,cat,attack=actions(1)
ns.CatRotation(s,{talents={}},attack,100,1400,1,function() return 0 end)
for _,name in ipairs({"Rip","Rake","Ferocious Bite","Shred"}) do
    assert(cat[name].missRefund==.8*cat[name].cost)
end
print("Rogue weapon normalization, finisher costs and Feral refunds passed")

-- A label such as Auto · Fury must describe the actions actually run.
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for model,choices in pairs(ns.Rotations) do
    local c=ns.Builds[model]
    if model=="Retribution" then
        c=ns.Profile(false,"raid")
        c.class,c.model="PALADIN",model
    else
        c.preset,c.consumables,c.areas="raid",true,{}
        for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
    end
    local main=ns.Items[c.gear[16].id]
    c.rotation="auto"
    local label=ns.RotationLabel(c,main)
    local auto=ns.Fight(ns.Build(c),3571)
    local found=false
    for _,option in ipairs(choices) do
        c.rotation=option[1]
        local damage=ns.Fight(ns.Build(c),3571)
        if label=="Auto · "..option[2] then
            found=true
            assert(damage==auto,model)
        end
        if ns.RotationRequirement(option,c.talents,main) then
            assert(damage==auto,model.." "..option[1])
        end
    end
    assert(found,model)
end

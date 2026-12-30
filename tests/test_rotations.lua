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
        local d={amount=value,miss=.1,crit=.1,bonus=1,cost=cost}
        s.actions[#s.actions+1],s.sources[#s.sources+1]=d,name
        map[name]=d
        return d
    end
    return s,map,attack
end

local function rogue(speed,dagger,pair,preset,sliceRank,book,wounds)
    local s,map,attack=actions(speed)
    local c={roguePreset=preset,bookBackstab=book,talents={Ruthlessness=3,["Relentless Strikes"]=5,
        ["Cold Blood"]=1,Composure=2,["Flawless Execution"]=1,Mutilate=pair and 1 or 0,
        ["Improved Slice and Dice"]=sliceRank or 3,["Puncturing Wounds"]=wounds}}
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
assert(rogue(1.5,true,false,"backstab").Backstab.amount==(100+170+140)*1.5)
local book=rogue(1.5,true,false,"backstab",3,true,3).Backstab
assert(book.amount==(100+170+150)*1.5 and book.crit==.4 and book.bonusPoint==.45)
local muti=rogue(1.5,true,true,"configurable",3,false,3).Mutilate
assert(muti.crit==.25 and not muti.bonusPoint)
assert(rogue(1.5,true,false)["Sinister Strike"])
assert(rogue(2.8,false,false,"backstab")["Sinister Strike"])
assert(rogue(2.8,false,false,"unknown")["Slice and Dice"])
assert(not rogue(2.8,false,false,"direct")["Slice and Dice"])
assert(not rogue(2.8,false,false,"configurable",2)["Slice and Dice"])
assert(rogue(1.5,true,false,"backstab",2)["Slice and Dice"])
assert(not rogue(2.8,false,false,"backstab",2)["Slice and Dice"])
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
    local label,_,autoHelp=ns.RotationLabel(c,main)
    assert(autoHelp and #autoHelp>0,model)
    local auto=ns.Fight(ns.Build(c),3571)
    local found=false
    for _,option in ipairs(choices) do
        local _,_,help=ns.RotationLabel(c,main,option[1])
        assert(help and #help>0,option[1])
        c.rotation=option[1]
        local damage=ns.Fight(ns.Build(c),3571)
        if label=="Auto · "..option[2] then
            found=true
            assert(damage==auto,model)
        end
        if ns.RotationRequirement(option,c.talents,main,c.gear[17] and ns.Items[c.gear[17].id]) then
            assert(damage==auto,model.." "..option[1])
        end
    end
    assert(found,model)
end

local ret=ns.Profile(false,"raid")
ret.model,ret.rotation="Retribution","sorSof"
local function seals(choice,expected)
    local main=ns.Items[ret.gear[16].id]
    local _,_,help,pair=ns.RotationLabel(ret,main,choice)
    assert(pair==expected and help:find("Seal of "),choice)
    assert(ret.rotation=="sorSof","menu preview changed the selected rotation")
end
seals("auto","Command + Righteousness")
seals("default","Command + Righteousness")
seals("sorSof","Righteousness + Fury")
ret.gear[16]=ns.Parse("item:9449")
seals("default","Command + Righteousness")
ret.talents["Holy Shock"]=1
seals("auto","Righteousness then Command")
ret.talents["Holy Shock"]=nil
ret.talents["Unsealed Wrath"]=nil
seals("sorSof","Command")
ret.gear[16]=ns.Parse("item:280206")
seals("auto","Command")
ret.talents["Holy Shock"],ret.talents["Unsealed Wrath"]=1,1
seals("auto","Command")
seals("default","Command + Righteousness")
ret.talents["Holy Shock"]=nil
ret.talents["Seal of Command"]=nil
seals("auto","Righteousness")
seals("default","Righteousness")
seals("sorSof","Righteousness + Fury")
print("Rotation descriptions, seal choices and fallback previews passed")

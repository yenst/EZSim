local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local models={
    [2098]="Mage",[2099]="Rogue",[2100]="Warlock",[2101]="Hunter",
    [2102]="DPS Warrior",[2103]="Prot Warrior",[2104]="DPS Priest",[2105]="DPS Priest",
    [2106]="Protection",[2107]="Protection",[2108]="Protection",
    [2109]="Elemental",[2110]="Enhancement",[2111]="Elemental",
    [2112]="Balance",[2113]="Feral Bear",[2114]="Balance",[2115]="Feral Cat",
}
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
local targets={[2098]=4,[2099]=6,[2100]=2,[2101]=1,[2102]=6,[2105]=8,[2106]=8,[2110]=4,[2111]=4,[2114]=2,[2115]=2}
local function action(s,name)
    for i,k in ipairs(s.sources) do if k==name then return s.actions[i] end end
    error(name)
end
local function equal(x,y) assert(math.abs(x-y)<1e-8,tostring(x).." vs "..tostring(y)) end
-- Identical synthetic item stats isolate the set contribution on each swap.
local slots={1,3,5,10,7,8}
ns.Items[999998]={1,0,{},0,0,0,0,0,0}
local plain=ns.Parse("item:999998")
for id=2098,2115 do
    local c=ns.Builds[models[id]]
    if id==2101 then
        -- NoBuffs Hunter trace lands 136 auto crits across 927 shots.
        local hunter=ns.Build(c)
        assert(math.abs(action(hunter,"Auto Shot").crit-136/927)<.01)
        equal(action(hunter,"Auto Shot").crit,action(hunter,"Melee").crit)
    end
    ns.Items[999999]={1,id,{},0,0,0,0,0,0}
    local piece=ns.Parse("item:999999")
    for _,slot in ipairs(slots) do c.gear[slot]=plain end
    local buffs=ns.Sets[id]
    for i,slot in ipairs(slots) do
        c.gear[slot]=piece
        local active=ns.Build(c)
        local before=ns.Build(c,slot,plain)
        assert(active.setCounts[id]==i and (before.setCounts[id] or 0)==i-1)
        for threshold in pairs(buffs[2]) do
            local name=buffs[1].." "..threshold.."pc"
            assert((active.bonuses[name] or false)==(i>=threshold),name)
            assert((before.bonuses[name] or false)==(i>threshold),name)
        end
        if i==3 and id==2101 then
            c.rotation="melee"
            equal(action(ns.Build(c,slot,plain),"Immolation Trap").cd,30)
            equal(action(ns.Build(c),"Immolation Trap").cd,27)
            c.rotation=nil
        end
        if i==4 and targets[id] then
            local target=targets[id]
            local a={[5]=0,[14]=0,[15]=0}
            for mob=0,8 do
                local test={mob=mob,setCounts={[id]=4}}
                ns.TierOneStats(test,c,a)
            end
            local spell=id==2098 or id==2100 or id==2105 or id==2111 or id==2114
            assert(a[5]==(spell and 21 or 0) and a[14]==(spell and 0 or 36) and a[15]==a[14])
            a={[5]=0,[14]=0,[15]=0}
            ns.TierOneStats({mob=target,setCounts={[id]=4}},c,a)
            assert(a[5]+a[14]>0,id)
        end
        if i==5 then
            if id==2098 then assert(active.combustion==4 and before.combustion==3)
            elseif id==2099 then equal(action(before,"Eviscerate").cost-action(active,"Eviscerate").cost,5)
            elseif id==2100 then assert(active.tap>before.tap)
            elseif id==2101 then equal(action(before,"Aimed Shot").cd-action(active,"Aimed Shot").cd,1)
            elseif id==2102 then equal(active.regen-before.regen,20/60)
            elseif id==2105 then equal(action(active,"Shadow Word: Death").cd,15)
            elseif id==2106 then equal(action(before,"Judgement of Fury").cd-action(active,"Judgement of Fury").cd,.5)
            elseif id==2107 then equal(active.shockCD,9)
            elseif id==2110 then
                equal(action(before,"Stormstrike").cd-action(active,"Stormstrike").cd,.5)
                -- At 7.5s, two independent 50% rolls fit the 15s buff.
                -- The 8s cooldown leaves 1/8 of each cycle with one roll.
                local improved=c.talents["Improved Stormstrike"]
                c.talents["Improved Stormstrike"]=nil
                local baseline=ns.Build(c)
                equal(active.regen-baseline.regen,.5*.75*baseline.rest)
                equal(before.regen-baseline.regen,.5*(.5+.25*7/8)*baseline.rest)
                c.talents["Improved Stormstrike"]=improved
                -- More frequent Stormstrikes give more opportunities to refresh Flurry.
                assert(action(active,"White").cd<action(before,"White").cd)
                local rank=c.talents.Flurry
                c.talents.Flurry=nil
                equal(action(ns.Build(c),"White").cd,action(ns.Build(c,slot,plain),"White").cd)
                c.talents.Flurry=rank
            elseif id==2111 then equal(active.masteryCD,90)
            elseif id==2113 then
                equal(before.bear.bark.cd,60)
                equal(active.bear.bark.cd,40)
                assert(active.actions[1].cd>before.actions[1].cd)
            elseif id==2114 then equal(action(active,"Insect Swarm").dot-action(before,"Insect Swarm").dot,4)
            elseif id==2115 then equal(active.shiftCD,7) end
        end
        assert(ns.Fight(active,123456)>0 and ns.Fight(before,123456)>0)
    end
end
-- Ret has its own cooldown engine. Isolate both damage-related sets.
local ret=ns.Profile(true,"self")
for _,id in ipairs({2106,2107}) do
    ns.Items[999999]={1,id,{},0,0,0,0,0,0}
    for _,slot in ipairs(slots) do ret.gear[slot]=ns.Parse("item:999999") end
    local active=ns.Build(ret)
    if id==2106 then
        ret.gear[slots[2]]=plain
        local four=ns.Build(ret,slots[1],plain)
        equal(four.judgeCD-active.judgeCD,.5)
    else equal(active.shockCD,9) end
end
-- Manaflare's extra charge, cooldown and proc effects target different trees.
local arcane={amount=100,cost=100,magic=true}
ns.TierOneActions({setCounts={[2098]=5},actions={arcane},sources={"Arcane Missiles"}},{talents={["Arcane Power"]=1}})
equal(arcane.amount,102.5)
equal(arcane.cost,102.5)
local frost={amount=100,cost=100,magic=true,miss=0,crit=0}
ns.TierOneActions({setCounts={[2098]=5},actions={frost},sources={"Frostbolt"}},{talents={["Fingers of Frost"]=2,Shatter=3}})
equal(frost.crit,(.85^2-.8^2)*.5)
print("Tier 1 set breakpoints, creature type masks and cooldowns passed for 18 sets")

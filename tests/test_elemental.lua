local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Elemental
c.preset,c.consumables,c.areas="self",false,{}
for slot,g in pairs(c.gear) do
    c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local function check(s)
    local recast,chain,shock=s.priority[1],s.priority[2],s.priority[3]
    assert(recast.summon.summoned==recast and recast.summon.firstPulse==2.2)
    assert(recast.start==54 and recast.cd==55 and recast.lock==1 and not recast.focus)
    assert(chain.queueWindow==.4)
    assert(s.sources[chain.index]=="Chain Lightning" and s.sources[shock.index]=="Flame Shock")
    assert(math.abs(chain.cd-chain.cast-6)<1e-8)
    return chain.cast
end
local cast=check(ns.Build(c))
-- One totem placed at -1s gives 22 pulses before the 54s expiry. With
-- mana to keep it up, three further placements give 22, 22 and 6.
local function pulses(mana)
    local s=ns.Build(c)
    local refresh=s.priority[1]
    local fire=refresh.summon
    fire.miss,fire.critRoll,fire.amount=0,1,1
    s.priority,s.clocks={refresh},{fire}
    s.regen,s.rest,s.restore,s.start=0,0,nil,mana
    local totals={}
    ns.Fight(s,42,totals)
    return math.floor(totals[fire.index]*180+.5)
end
assert(pulses(0)==22 and pulses(3000)==72)
ns.Items[999998]={11,0,{[19]=100},0,0,0,0,0,0}
assert(check(ns.Build(c,11,ns.Parse("item:999998")))<cast)
print("Elemental priority and cast-completion cooldown passed")
local pool=ns.Build(c).pool
c.talents["Ancestral Knowledge"]=5
assert(ns.Build(c).pool>pool)
c.talents["Mental Quickness"]=1
local bolt=ns.Build(c).masteryChain.amount
c.talents["Mental Dexterity"]=3
assert(ns.Build(c).masteryChain.amount==bolt)
c.talents["Mental Quickness"]=2
assert(ns.Build(c).masteryChain.amount>bolt)

c=ns.Builds.Enhancement
c.preset,c.consumables,c.areas="self",false,{}
for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
local base=ns.Build(c).maelstrom
c.talents["Call of Thunder"],c.talents["Lightning Overload"],c.talents["Elemental Fury"]=1,2,3
local hybrid=ns.Build(c)
assert(math.abs(hybrid.maelstrom.crit-base.crit-.05)<1e-8)
assert(math.abs(hybrid.maelstrom.amount/base.amount-1.10)<1e-8)
local checked=0
for i,name in ipairs(hybrid.sources) do
    if name=="Earth Shock" or name=="Lightning Bolt" or name=="Fire Nova" or name=="Flame Shock" then
        assert(hybrid.actions[i].bonus==.8,name)
        checked=checked+1
    end
end
assert(checked==4)
print("Shared Shaman stat, lightning and crit talents passed")

local function action(s,want)
    for i,name in ipairs(s.sources) do if name==want then return s.actions[i] end end
end
for _,spec in ipairs({"Enhancement","Elemental"}) do
    c=ns.Builds[spec]
    c.preset="self"
    local trained=ns.Build(c)
    c.bookEarth,c.bookFlameShock=true,true
    local book=ns.Build(c)
    local f=book.flameShock
    assert(f.dot==21 and f.period==3 and f.amount>trained.flameShock.amount)
    assert(math.abs(f.cost/trained.flameShock.cost-410/345)<1e-8)
    assert(book.start<trained.start)
    if spec=="Enhancement" then
        assert(book.actions[1].amount>trained.actions[1].amount)
        assert(action(book,"Magma Totem").cd==38)
        assert(action(book,"Fire Nova").fireTotem==action(book,"Magma Totem"))
        assert(not action(book,"Magma Totem").focus)
        assert(math.abs(book.maelstrom.miss-.011)<1e-8)
    else
        assert(math.abs(action(book,"Searing Totem").cd-2.425)<1e-8)
    end
    c.bookEarth,c.bookFlameShock=nil,nil
end
c=ns.Builds.Enhancement
for _,preset in ipairs({"self","raid"}) do
    c.preset,c.imbue=preset,"None"
    local plain=ns.Build(c)
    assert(not plain.actions[1].wind and plain.actions[1].totem)
    c.imbue="Rockbiter"
    local rock=ns.Build(c)
    assert(rock.actions[1].amount>plain.actions[1].amount)
    assert(rock.maelstrom.amount==plain.maelstrom.amount)
    for _,imbue in ipairs({"Windfury","Flametongue","Frostbrand"}) do
        c.imbue=imbue
        local s=ns.Build(c)
        local totals={}
        local dps=ns.Fight(s,42,totals)
        ns.Fight(s,77)
        assert(dps==ns.Fight(s,42))
        local sum=0
        for i=1,#s.sources do sum=sum+(totals[i] or 0) end
        assert(math.abs(dps-sum)<1e-8)
        if imbue=="Windfury" then
            assert(s.actions[1].wind and not s.imbueIndex)
        else
            assert(not s.actions[1].wind and s.actions[1].totem.imbue)
            assert(s.stormstrike.imbue and not s.maelstrom.imbue)
            assert(s.sources[s.imbueIndex]==imbue.." Attack" and totals[s.imbueIndex]>0)
        end
    end
end
print("Shaman shock ranks, totem timers and five main-hand choices passed")

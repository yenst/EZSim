-- Isolate each threshold from the stats on the individual pieces.
local ns=dofile("tests/load.lua")
local function close(x,y) assert(math.abs(x-y)<1e-8,("%f vs %f"):format(x,y)) end
for i,half in ipairs({1671,1675,1681,1676,1667,1669,1679,1673,1778}) do
    local low,high=ns.Sets[180+i][2],ns.Sets[half][2]
    local ap=i==4 or i==5 or i==6
    local mana=i~=4 and i~=9
    local sp=mana and i~=6
    assert(low[3][5]==(sp and 18 or nil) and high[6][5]==(sp and 23 or nil))
    for k=14,15 do assert(low[3][k]==(ap and 30 or nil) and high[6][k]==(ap and 40 or nil)) end
    assert(low[3][0]==(i==9 and 15 or nil) and high[6][0]==(i==9 and 20 or nil))
    if mana then assert(low[6][31]==8 and high[3][31]==8)
    else assert(not low[6] and not high[3]) end
    if i~=3 then assert(low[5] and high[4]) end
end

local function trial(group,count,class,model)
    local s={setCounts={[group]=count},speed=2,regen=0,sources={"White","Off hand","Spell"},
        actions={{cd=2,miss=.1,passive=true},{cd=1.5,miss=.2,passive=true},{magic=true,cost=120,cast=0}}}
    s.sources[4],s.actions[4]="Arcane Missiles",{magic=true,cost=0,cast=5}
    local c={class=class,model=model}
    local a={[5]=0}
    ns.DungeonStats(s,c,a)
    ns.DungeonActions(s,c)
    return s.regen,s.actions[3].cost,a[5],s.actions[3].manaOnCast,s.actions[4],s.actions
end
for _,id in ipairs({181,1671,182,1675}) do
    local n=id<200 and 5 or 4
    local _,before=trial(id,n-1,"MAGE","Mage")
    local _,after,_,mana,channel=trial(id,n,"MAGE","Mage")
    assert(before==120 and after==120 and mana==10)
    assert(channel.cost==0 and channel.manaOnCast==60)
    local _,cost=trial(id,n,"PRIEST","DPS Priest")
    assert(cost==110)
end
for _,id in ipairs({187,1679}) do
    local _,_,storm=trial(id,id==187 and 5 or 4,"SHAMAN","Elemental")
    close(storm,65*10/60)
end
for _,id in ipairs({185,1667}) do
    local n=id==185 and 5 or 4
    local _,cost=trial(id,n,"DRUID","Balance")
    close(cost,115)
    close(trial(id,n,"DRUID","Feral Cat"),4*5*.5*(.9+.8)/60)
    close(trial(id,n,"DRUID","Feral Bear"),10/60)
end
for _,id in ipairs({184,1676}) do
    local n=id==184 and 5 or 4
    close(trial(id,n-1,"ROGUE","Rogue"),0)
    close(trial(id,n,"ROGUE","Rogue"),20*.8*(.9+.8)/60)
end
close(trial(189,5,"WARRIOR","DPS Warrior"),10*(.9+.8)/60)
close(trial(1778,4,"WARRIOR","DPS Warrior"),10*(.9+.8)/60)
for _,id in ipairs({186,1669}) do
    local n=id==186 and 5 or 4
    local _,_,_,_,_,before=trial(id,n-1,"HUNTER","Hunter")
    local regen,_,_,_,_,after=trial(id,n,"HUNTER","Hunter")
    assert(regen==0 and not before[1].autoMana and not before[2].autoMana)
    assert(after[1].autoMana and after[2].autoMana and not after[3].autoMana)
end

local c=ns.Profile(false,"self")
local function wrath(s)
    for _,p in ipairs(s.procs) do
        if p.sp==65 and p.ppm==1 and p.duration==10 then return true end
    end
end
for _,pieces in ipairs({{16727,16729,16726,16722,16724},{226969,226970,226971,226972}}) do
    c.gear={[16]=c.gear[16]}
    for i,id in ipairs(pieces) do
        local slot=(#pieces==5 and {1,3,5,9,10} or {3,9,6,7})[i]
        c.gear[slot]=ns.Parse("item:"..id)
        assert((wrath(ns.Build(c)) or false)==(i==#pieces))
    end
end
print("Dungeon set stats, resource returns and spell power triggers passed")

-- Enhancement needs actual rank effects, including with hybrid dungeon gear.
assert(loadfile("tests/builds.lua"))("EZSim",ns)
assert(loadfile("tests/legacy_builds.lua"))("EZSim",ns)
local shaman=ns.Builds.Enhancement
shaman.preset,shaman.consumables="self",false
for i,g in pairs(shaman.gear) do shaman.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function enhance()
    local s=ns.Build(shaman)
    assert(s.windICD==1.5)
    local result={}
    for i,d in ipairs(s.actions) do result[s.sources[i]]=d end
    return result
end
local high=enhance()
assert(high.Stormstrike.cd==8 and high.Stormstrike.cost==122)
close(high["Earth Shock"].cd,5.4)
assert(high["Earth Shock"].otherShock==high["Flame Shock"])
assert(high["Flame Shock"].otherShock==high["Earth Shock"])
close(high["Flame Shock"].shockCD,5.4)
shaman.talents["Maelstrom Weapon"]=1
local low=enhance()
assert(low.White.stackChance<high.White.stackChance)
assert(high.Stormstrike.totem==high["Windfury Totem"] and not high["Windfury Totem"].stackChance)
assert(high.Windfury.doubleStack and not high.Stormstrike.focus)
shaman.gear[18]=ns.Parse("item:272432")
local instant=enhance()["Lightning Bolt"]
assert(instant.cast==0)
close(instant.stackChance,6*.5*1.5/60)
local slower=ns.Build(shaman,16,ns.Parse("item:12784"))
assert(slower.actions[1].stackChance~=low.White.stackChance)
close(slower.maelstrom.stackChance,instant.stackChance)
shaman.talents["Maelstrom Weapon"]=5
close(enhance()["Lightning Bolt"].stackChance,10*.5*1.5/60)
shaman.talents["Maelstrom Weapon"]=1
close(high["Lightning Bolt"].amount/low["Lightning Bolt"].amount,1.75/1.15)
print("Enhancement shocks, Stormstrike and Maelstrom ranks passed")

-- A missed strike grants nothing. A missed shock leaves one charge for
-- Lightning Bolt. Replaying a fight cannot carry that charge over.
local state=ns.Build(shaman)
local strike,bolt,earth=state.stormstrike,state.maelstrom
for i,name in ipairs(state.sources) do if name=="Earth Shock" then earth=state.actions[i] end end
assert(earth.stormCharge==strike and bolt.stormCharge==strike)
state.duration,state.clocks,state.priority=6,{},{strike,earth,bolt}
for i,d in ipairs(state.priority) do
    d.start,d.cd,d.cost,d.critRoll,d.miss=(i-1)*2,181,0,1,0
end
local function totals()
    local damage={}
    ns.Fight(state,123,damage)
    return (damage[earth.index] or 0)*6,damage[bolt.index]*6
end
local shock,lightning=totals()
close(shock,earth.amount*1.2)
close(lightning,bolt.amount)
earth.miss=1
local _,boosted=totals()
close(boosted,bolt.amount*1.2)
strike.miss,earth.miss=1,0
strike.expires=100
close(totals(),earth.amount)
print("Stormstrike single charge, misses and replay passed")

-- Blade of Eternal Darkness restores mana on eligible landed casts.
local blade=ns.Build(shaman,16,ns.Parse("item:17780"))
local eligible=0
for i,name in ipairs(blade.sources) do
    local action=blade.actions[i]
    if name=="Lightning Bolt" or name=="Flame Shock" or name=="Earth Shock" then
        close(action.returnPower,104*1.8*1.5/60)
        eligible=eligible+1
    elseif name=="Magma Totem" or name=="Fire Nova" then
        assert(not action.returnPower and action.weaponDamage==0)
    end
end
assert(eligible==3)
close(blade.regen,state.regen)
print("Enhancement Engulfing Shadows mana and triggered spell exclusions passed")

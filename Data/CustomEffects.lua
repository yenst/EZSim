local _, ns = ...

-- Hunter ranks from sim/core/spelldata/spells_auto_gen.go and the guardian
-- weapon fit in sim/hunter/summon_hawk.go.
ns.HunterRanks={
    sniper={cost=365,base=590,cast=4,cd=15}, -- 1310786
    hawk={cost=.11,base=81,share=.04,cd=6,duration=18,speed=2.5,baseDps=72.54349517822266}, -- 1293527, 1293248
    kick={cost=.0581,cd=8}, -- 1317257
    bite={cost=65,base=57,cd=5}, -- 14271
    clip={cost=80,base=50}, -- 14268
    trap={cost=245,tick=138,cd=30,duration=15,wildstalker=3}, -- 14305, 14301, 1301012
}

-- WoWSims sim/core/spelldata/spells_auto_gen.go, Slam rank 5 and its talent override.
ns.SlamRank={id=11605,bonus=87,cost=15,cast=1.5,cd=15}

-- WoWSims sim/core/spelldata/spells_auto_gen.go, not in RotationRanks yet.
ns.RogueRanks={
    Hemorrhage={cost=35,weapon=1.45,dagger=2.10}, -- 16511
    Rupture={cost=25,base=41,extra=5.58,period=2,ticks=3}, -- 11275
    DeathMark={cost=25,cd=10,duration=6}, -- 1325758
}

-- Argent Dawn Commission is a unique quest trinket in WoWSims leftover_db.
-- Prefer an upstream combat record if one is added in a later patch.
if not ns.Items[12846] then
    ns.Items[12846] = {12,0,{},0,0,0,0,0,1}
end

-- Guardian 8836 lives 90s. Chicken Fury adds 100 damage and doubles
-- swing speed for 10s every 15-30s. Squawk gives the group 5% melee haste.
ns.Guardians={[10725]={name="Battle Chicken",meleeHaste=.05*(180-7.5)/180,
    damage=(90-40)/2+40*101}}

-- chance, PPM, ICD, duration, cooldown, stat map, damage, extra swings
-- Siphon Health (18652), five 49-damage ticks at 1.9 PPM.
ns.SiphonHealth = {[14541]={ppm=1.9,damage=49*5}}
ns.BlockDamage = {[18168]=30,[7726]=14} -- Force Reactive Disk and Aegis of the Scarlet Commander
-- Bulwark of Lost Seasons. Forever's bulwarkSeasonSpell uses Frost
-- when the encounter has no season. All four spells average 57 damage.
ns.BlockDamage[278216]=57
ns.BlockVariance={[7726]=.20} -- Scarlet Retribution, 1293539
ns.BulwarkSeasons={
    [14]={school="Nature",spell=1306677,variance=.70},
    [15]={school="Fire",spell=1306675,variance=1.95},
    [16]={school="Shadow",spell=1306678,variance=.25},
    [17]={school="Frost",spell=1306679},
}
-- Fatal Wound effect 2, active below 25% health (effect 3).
ns.FatalWound={[9425]=.5,[9475]=.5,[2164]=1,[12583]=.5,[10628]=.75,[17075]=.75}
ns.Custom = {
    -- Darkspear, 1314143 triggers 16939. Four points of physical and spell crit.
    [12802] = {{.05,0,60,20,0,{[18]=56},0}},
    -- Blackhand's Breadth marks the target for +5% crit (spell 1318944).
    [13965] = {{0,0,0,20,300,{[18]=70},0}},
    [11815] = {{.01,0,2,0,0,{},0,1}}, -- Hand of Justice
    -- The stated 6% chance already includes the Orc multiplier.
    [11684] = {{.03,0,.1,0,0,{},0,2}}, -- Ironfoe
    [9449] = {{0,0,0,30,180,{[19]=500},0}},
    -- Shahram damage, Will and Fist approximated as independent weighted rolls.
    [12592] = {{0,.35,0,0,0,{},125},{0,.25,0,20,0,{[0]=50,[1]=50,[3]=50},0},
        {0,.1,0,8,0,{[19]=300},0}},
    [19289] = {{0,1,0,0,0,{},250}},
}
-- Ragehammer's item row lists the AP, while Enrage (12686) also
-- grants 6% melee attack speed for the same 15 seconds.
ns.Procs[10626][1][6][60]=6
ns.Conditions[10626]={proc={{ownHand=true}}}
-- Argent Avenger (17352) and Quel'Serrar (22850) have a second,
-- target-specific melee AP effect in addition to the generic proc.
ns.Conditions[13246].proc={{ownHand=true,mobs={[8]=1},meleeAP=100}}
ns.Conditions[18348]={proc={{ownHand=true,mobs={[3]=1},meleeAP=36}}}
-- These debuffs reduce the target’s attack power, not the character’s.
for _,id in ipairs({9372,14531,275630}) do ns.Procs[id][1][6][14]=nil end
-- Forever T1. The Go class modules register these separately from the
-- generated set list. Only include thresholds with effects on damage.
local hit={[52]=1,[53]=1}
local haste={[19]=10}
local power={[14]=24,[15]=24}
local healing={[2]={[13]=10},[4]={[5]=9}}
local tank={[2]={[22]=7},[4]={[21]=12}}
local function tier(id,two,four,five)
    ns.Sets[id][2]={[2]=two,[4]=four,[5]=five and {} or nil}
end
for _,id in ipairs({2098,2100,2105,2111,2114}) do tier(id,hit,{[5]=14},true) end
for _,id in ipairs({2101,2102,2106,2110,2115}) do tier(id,haste,power,true) end
ns.Sets[2101][2][3]={} -- Wildstalker Armor, Immolation Trap in the melee rotation
tier(2099,hit,power,true)
-- Battleplate of Glory and Grovekeeper Rage grant +7 Defense (1300970,
-- 1300942) and +12 expertise. Only Grovekeeper Rage shortens Barkskin.
ns.Sets[2103][2]=tank
tier(2113,tank[2],tank[4],true)
ns.GrovekeeperBarkskinReduction=20 -- 1301249
-- Justice Battleplate's Defense affects block-triggered damage and mana.
ns.Sets[2108][2]={[2]={},[4]=tank[4]}
ns.JusticeDefense=7
for _,id in ipairs({2104,2109,2112}) do ns.Sets[id][2]=healing end
tier(2107,healing[2],healing[4],true)
-- Creature types use the Go proto values. The conditional share is on
-- top of the 4pc flat bonus and applies only against matching enemies.
ns.TierOneTargets={
    [2098]={mob=4,sp=21},[2100]={mob=2,sp=21},[2105]={mob=8,sp=21},
    [2111]={mob=4,sp=21},[2114]={mob=2,sp=21},
    [2099]={mob=6},[2101]={mob=1},[2102]={mob=6},[2106]={mob=8},
    [2110]={mob=4},[2115]={mob=2},
}
ns.Crusader = {{0,1,0,15,0,{[0]=100},0}}
ns.Gloves = {[16410]=true,[16471]=true,[23274]=true}
ns.Soulforge = {{0,1,0,10,0,{[5]=65},0}}
ns.Sets[506][2] = {[3]={}}

-- Individual effects and their aggregate share one source of truth.
ns.ChiliStats={}
ns.RetSpellblasting={}
ns.RuneStats,ns.ManaPotionStats,ns.SapperStats={},{},{}
ns.SapperSkill=205 -- 10646, reqProfRank in the Forever database
function ns.CanUseSapper(c)
    -- The synthetic Go fixtures supply Engineering without a numeric rank.
    local p=c.professions
    return not p or p.Engineering and p.sapperReady~=false
end
ns.HolyGrenade={id=284868,name="Holy Hand Grenade of Alterac",stats={}}
ns.SharpeningStone={id=18262,name="Elemental Sharpening Stone",stats={[54]=2}}
ns.Consumes = {
    {id=13512,name="Flask of Supreme Power",stats={[5]=150}},
    {id=13452,name="Elixir of the Mongoose",stats={[1]=25,[54]=2}},
    {id=12451,name="Juju Power",stats={[0]=30}},
    {id=12460,name="Juju Might",stats={[14]=40}},
    {id=8410,name="R.O.I.D.S.",stats={[0]=25}},
    {id=18269,name="Gordok Green Grog",stats={[2]=10}},
    {id=250329,name="Elixir of the Phalanx",stats={[29]=400}},
    {id=250341,name="Greater Mageblood Elixir",stats={[31]=20}},
    {id=13454,name="Greater Arcane Elixir",stats={[5]=35}},
    {id=13933,name="Lobster Stew",stats={[5]=28}},
    ns.SharpeningStone,
    ns.HolyGrenade,
    {id=10646,name="Goblin Sapper Charge",stats=ns.SapperStats},
    {id=12662,name="Demonic Rune",stats=ns.RuneStats},
    {id=13444,name="Major Mana Potion",stats=ns.ManaPotionStats},
    {id=12217,name="Dragonbreath Chili",stats=ns.ChiliStats},
    {id=21546,name="Elixir of Holy Power",stats={[9]=40}},
    {id=250937,name="Major Spellblasting Potion",stats=ns.RetSpellblasting},
}
-- Static bonuses from the Forever consumables table. Use the same records
-- for the baseline and for leave-one-out comparisons.
local pool={}
for _,item in ipairs(ns.Consumes) do pool[item.id]=item end
for _,item in ipairs({
    -- Average one opening 30s potion across a 180s encounter.
    {id=250943,name="Major Frenzy Potion",stats={[14]=80/6,[15]=80/6}},
    {id=250937,name="Major Spellblasting Potion",stats={[5]=47/6}},
    -- Mighty Rage (17528), two 20s Strength buffs in the 180s fight.
    {id=13442,name="Mighty Rage Potion",stats={[0]=60*40/180}},
    {id=260814,name="SAF-T Clever Dynamite",stats={}},
    {id=12643,name="Dense Weightstone",stats={}},
    {id=12404,name="Dense Sharpening Stone",stats={}},
    {id=8423,name="Cerebral Cortex Compound",stats={[3]=25}},
    {id=9264,name="Elixir of Shadow Power",stats={[11]=40}},
    {id=6373,name="Elixir of Fire Power",stats={[7]=10}},
    {id=250343,name="Elixir of Nature Power",stats={[10]=40}},
    {id=250337,name="Elixir of the Owl",stats={[3]=25}},
    {id=250338,name="Elixir of Sages",stats={[13]=25}},
    {id=277493,name="Scroll of Cat Familiar",stats={[3]=12}}, -- EV-0329, stacks with Arcane Intellect
    {id=277502,name="Scroll of Imbue Precision",stats={}},
    {id=10309,name="Scroll of Agility IV",stats={[1]=17}},
    {id=250348,name="Elixir of the Whale",stats={[13]=25}},
    {id=13935,name="Baked Salmon",stats={[5]=28}},
    {id=20750,name="Wizard Oil",stats={[5]=24}},
    {id=13603,name="Major Spellstone",stats={[11]=21,[59]=2}},
    {id=13701,name="Major Firestone",stats={[7]=21,[55]=2}},
    -- The reference target has no zone. Natural Aggression's 28 crit
    -- rating only applies in its listed zones.
    {id=274274,name="Flask of Natural Aggression",stats={[2]=30}},
    {id=274275,name="Flask of Natural Precision",stats={[2]=30}},
    {id=8412,name="Ground Scorpok Assay",stats={[1]=25}},
    {id=247755,name="Elixir of Minor Force",stats={[37]=1}},
    {id=7676,name="Thistle Tea",stats={}},
    {id=8928,name="Instant Poison VI",stats={}},
    {id=8985,name="Deadly Poison IV",stats={}},
    {id=250072,name="Swiftstrike Steak",stats={[1]=20}},
    {id=250067,name="Bat Hachee",stats={[3]=20}},
    {id=20452,name="Smoked Desert Dumplings",stats={[0]=20}},
    {id=5206,name="Bogling Root",stats={[37]=1}},
    {id=10310,name="Scroll of Strength IV",stats={[0]=17}},
    -- TestFeralBear's tank consumables. Armor and healing do not contribute
    -- damage directly. The boss grants rage before armor and absorbs.
    {id=10305,name="Scroll of Protection IV",stats={[38]=240}},
    {id=21023,name="Dirge's Kickin' Chimaerok Chops",stats={[2]=25}},
    {id=13455,name="Greater Stoneshield Potion",stats={[38]=2000}},
    {id=9088,name="Gift of Arthas",stats={[36]=10}},
    {id=9421,name="Major Healthstone",stats={}},
    {id=18588,name="Ez-Thro Dynamite II",stats={}},
    {id=17048,name="Rumsey Rum",stats={[2]=10}},
    {id=21151,name="Rumsey Rum Black Label",stats={[2]=15}},
    {id=250335,name="Elixir of Greater Fortitude",stats={[29]=400}},
    {id=13445,name="Elixir of Greater Defense",stats={[38]=450}},
}) do pool[item.id]=item end
-- Hunter and Protection Warrior drink twice. The Rogue APL drinks once.
pool.twoFrenzy={id=250943,name="Major Frenzy Potion",stats={[14]=80/3,[15]=80/3}}
-- In raids the Shadow APL drinks at the pull and again after two minutes.
pool.twoSpellblasting={id=250937,name="Major Spellblasting Potion",stats={[5]=2*47/6}}
-- Drunk before the pull. It lasts the fight and displaces Spellblasting.
pool.purging={id=250954,name="Potion of Elemental Purging",stats={[5]=105}}
-- Both Rogue weapon slots get the same stone. Each copy grants melee
-- crit to both hands (EV-0310). The report omits them as a pair.
pool.rogueStones={id=18262,name="Elemental Sharpening Stone",stats={}}
local feral={250072,12451,12460,8410,13452}
local menus={
    ["DPS Warrior"]={20452,12451,12460,8410,13452,5206,12643,12404,13442,10646,260814},
    ["Prot Warrior"]={20452,12451,12460,8410,13452,5206,12643,9421,10646,260814,17048,9088,250335,13445,"twoFrenzy"},
    ["Feral Cat"]=feral,
    ["Feral Bear"]={21023,13452,9088,13455,9421,10646,10310,10305},
    Rogue={274275,250072,7676,8928,8985,250943,13452,250335,247755,12460,12451,8412,12217,"rogueStones"},
    RogueAggression={274274,250072,7676,8928,8985,250943},
    Hunter={12662,250072,10310,13452,250341,"twoFrenzy",10646,18588},
    Enhancement={18262,13444,12662,13512,250067,12451,12460,8410,13452,250341,250343,13454,9264,6373,10646,260814,21151,9088,250329,12217},
    Elemental={250937,13444,12662,13512,13935,20750,8423,250343,6373,13454,250338,250341,250335},
    Balance={250937,13444,12662,13512,13933,20750,8423,13454,250343,250337,250341,260814},
    Mage={13444,13512,13935,20750,13454,250348,250341,277502,277493},
    ["DPS Priest"]={250937,13444,12662,13512,13935,20750,8423,9264,13454,250341,250337,250335},
    Warlock={250937,13444,12662,13512,13935,20750,13603,250341,13454,250337,9264,6373,250335,18269,10309},
    Protection={12662,13512,13933,12451,13454,21546,250341,13452},
}
local lists={Retribution=ns.Consumes}
menus.Destruction,menus.RaidPriest,menus.ElementalPriest={},{},{}
for i,id in ipairs(menus["DPS Priest"]) do
    menus.RaidPriest[i]=id==250937 and "twoSpellblasting" or id
    menus.ElementalPriest[i]=id==250937 and "purging" or id
end
for i,id in ipairs(menus.Warlock) do menus.Destruction[i]=id==13603 and 13701 or id end
function ns.ConsumeModel(c)
    -- The Go suite requests a smaller list than the live Rogue builds.
    if c.model=="Rogue" and type(c.consumables)=="table" and c.consumables[274274] then
        return "RogueAggression"
    end
    if c.model=="DPS Priest" and c.preset=="raid" then
        return ns.TargetMob(c)==4 and "ElementalPriest" or "RaidPriest"
    end
    if c.model=="Warlock" then
        local rotation=ns.CasterRotation(c)
        if rotation=="destro" or rotation=="demoFire" then return "Destruction" end
    end
    return c.model
end
local totals={}
local resources={}
for model,ids in pairs(menus) do
    local items={}
    for i,id in ipairs(ids) do items[i]=assert(pool[id]) end
    lists[model]=items
end
for model,items in pairs(lists) do
    local sum={}
    local uses={}
    resources[model]=uses
    for _,item in ipairs(items) do
        uses[item.id]=item.stats
        for stat,value in pairs(item.stats) do sum[stat]=(sum[stat] or 0)+value end
    end
    totals[model]=sum
end
ns.RaidConsumes=totals.Retribution
function ns.ConsumablesFor(model,selection)
    model=model or "Retribution"
    if type(selection)=="table" then
        local items,stats={},{}
        for _,item in ipairs(lists[model]) do
            if selection[item.id] then
                items[#items+1]=item
                for stat,value in pairs(item.stats) do stats[stat]=(stats[stat] or 0)+value end
            end
        end
        return items,stats
    end
    return lists[model],totals[model]
end

function ns.ResourceItems(s,model,omit,selection,main,off,a)
    local uses=resources[model]
    if type(selection)=="table" then
        local subset={}
        for id,stats in pairs(uses) do if selection[id] then subset[id]=stats end end
        uses=subset
    end
    if model=="Rogue" or model=="RogueAggression" then
        if uses[18262] and omit~=uses[18262] and main then
            a[54]=a[54]+(off and off[6]>0 and 4 or 2)
        end
        s.instantPoison=uses[8928] and omit~=uses[8928]
        s.deadlyPoison=uses[8985] and omit~=uses[8985]
        s.thistleTea=uses[7676] and omit~=uses[7676]
    elseif model=="Hunter" then
        s.ezThro=uses[18588] and omit~=uses[18588]
    elseif model=="Feral Bear" then
        s.arthas=uses[9088] and omit~=uses[9088]
    end
    -- The regular simulator checks the named stone against each hand.
    -- Only its separate bulk comparison swaps stones automatically.
    if uses[12643] and omit~=uses[12643] and main and (main[4]==3 or main[4]==4 or main[4]==8) then
        a[37]=a[37]+8
    end
    if uses[12404] and omit~=uses[12404] and off and (off[4]==1 or off[4]==2 or off[4]==6 or off[4]==9) then
        a[79]=a[79]+8
    end
    if uses[277502] and omit~=uses[277502] and main and main[4]==8 then a[18]=a[18]+14 end
    s.chili=uses[12217] and omit~=uses[12217]
    s.sapper=uses[10646] and omit~=uses[10646]
    s.dynamite=uses[260814] and omit~=uses[260814]
    s.rune=uses[12662] and omit~=uses[12662]
    if model=="DPS Warrior" then
        if uses[13442] and omit~=uses[13442] then s.ragePotion,s.potion=true,0 end
    end
    if uses[13444] and omit~=uses[13444] then
        s.potion=uses[250937] and omit~=uses[250937] and 120 or 0
    end
end

-- Some effects are modeled as a group in the preset.
ns.BuffEffects = {
    raid={
        {id="wind",name="Windfury",spell=10610},
        {id="armor",name="Armor debuffs",spell=11597},
        {id="magic",name="Magic vulnerability",spell=11722},
        {id="mana",name="Mana regeneration",spell=25918},
        {id="kings",name="Blessing of Kings",spell=20217},
        {id="mark",name="Mark of the Wild",spell=9885},
        {id="earth",name="Strength of Earth",spell=10442},
        {id="air",name="Grace of Air",spell=25359},
        {id="int",name="Arcane Intellect",spell=10157},
        {id="sta",name="Fortitude",spell=10938},
        {id="shout",name="Battle Shout",spell=11551},
        {id="might",name="Blessing of Might",spell=25782},
        {id="crit",name="Raid crit",spell=17007},
    },
    party={
        {id="ap",name="Attack power",spell=11551},
        {id="armor",name="Armor debuffs",spell=11597},
        {id="mana",name="Mana regeneration",spell=25918},
    },
}

-- Damage schools for hand-checked item procs. Other descriptors may be physical.
-- Tooltip overrides not represented in scalingOptions or the proc's spell.
ns.Conditions[13965]={proc={{crit=2,families={[10]=1,[11]=1}}}}
ns.Conditions[11684]={proc={{chance=2,families={[10]=1}}}}
ns.OnUse[280071][1][6][1]=33
ns.Conditions[280071]={use={{crit=2,mobs={[4]=1}}}}
-- Forever sim/core/versus.go. An explicit type overrides the family default.
-- Aquatic, Swine, Serpentine and Winged each span multiple mob types.
ns.FamilyMob={6,2,0,4,4,5,0,4,6,6,6,1,6,6,6,6,1,0,6,0}
ns.Conditions[11815]={proc={{chance=3,families={[16]=1}}}}
ns.Conditions[278224]={proc={{areas={[3]=1},amount=2,duration=1}}}
ns.MagicProc = {[10758]=true,[278224]=true,[280206]=true,[22321]=true,[19289]=true}

-- Group the three Atiesh caster auras into one gain row.
local spirit={id="spirit",name="Prayer of Spirit",spell=27681}
local atiesh={id="atiesh",name="Atiesh auras",spell=28143}
local physicalRaid={{id="arthas",name="Gift of Arthas",spell=11374}}
local casterRaid={spirit}
local casterParty={spirit,atiesh}
for _,effect in ipairs(ns.BuffEffects.raid) do
    if effect.id~="wind" and effect.id~="earth" and effect.id~="shout" and effect.id~="might" then
        casterRaid[#casterRaid+1]=effect
        casterParty[#casterParty+1]=effect
    end
    if effect.id~="int" and effect.id~="sta" then physicalRaid[#physicalRaid+1]=effect end
end
local clap={id="clap",name="Thunder Clap",spell=11581}
local sting={id="scorpid",name="Scorpid Sting",spell=3043}
local bearRaid={{id="thorns",name="Thorns",spell=9910},{id="retAura",name="Retribution Aura",spell=10301},clap,sting}
for _,effect in ipairs(physicalRaid) do bearRaid[#bearRaid+1]=effect end
local protectionRaid={{id="thorns",name="Thorns",spell=9910},atiesh,physicalRaid[1],clap,sting}
for _,effect in ipairs(ns.BuffEffects.raid) do protectionRaid[#protectionRaid+1]=effect end
local catRaid={spirit,physicalRaid[1],atiesh}
for _,effect in ipairs(ns.BuffEffects.raid) do
    if effect.id~="magic" and effect.id~="sta" then catRaid[#catRaid+1]=effect end
end
local hybridRaid={atiesh,physicalRaid[1],spirit}
for _,effect in ipairs(ns.BuffEffects.raid) do hybridRaid[#hybridRaid+1]=effect end
local hunterRaid={{id="trueshot",name="Trueshot Aura",spell=20906},physicalRaid[1]}
for _,effect in ipairs(ns.BuffEffects.raid) do hunterRaid[#hunterRaid+1]=effect end
local profiles={Hunter=hunterRaid,Enhancement=hybridRaid,Retribution=hybridRaid,["Feral Cat"]=catRaid,Protection=protectionRaid,["Feral Bear"]=bearRaid,Mage=casterParty,Warlock=casterParty,Balance=casterRaid,Elemental=casterParty,
    ["DPS Priest"]=casterRaid,["DPS Warrior"]=physicalRaid,["Prot Warrior"]=bearRaid,Rogue=physicalRaid}
function ns.BuffsFor(c)
    if c.preset=="raid" then return profiles[c.model or "Retribution"] or ns.BuffEffects.raid end
    return ns.BuffEffects[c.preset]
end
function ns.CasterBuffs(c,a,omit)
    local buffs=profiles[c.model or "Retribution"]
    if c.preset~="raid" then return end
    if omit~="spirit" and (buffs==casterRaid or buffs==casterParty or buffs==hybridRaid) then a[13]=a[13]+40 end
    if omit~="atiesh" and (buffs==casterParty or buffs==hybridRaid or buffs==protectionRaid or buffs==catRaid) then
        a[5],a[55],a[31]=a[5]+33,a[55]+2,a[31]+11
    end
end

-- Forever dungeon sets, sim/common/forever/items_sets.go. Only damage
-- and resource thresholds are shown. Each reissue shares one ID across roles.
-- {} marks a proc applied in Specs/Dungeon.lua or Core/Stats.lua.
local function dungeon(first,reissue,low,high,mana,proc)
    local one,two={[3]=low},{[6]=high}
    if mana then one[6],two[3]={[31]=8},{[31]=8} end
    if proc then one[5],two[4]={},{} end
    ns.Sets[first][2],ns.Sets[reissue][2]=one,two
end
dungeon(181,1671,{[5]=18},{[5]=23},true,true) -- Mage
dungeon(182,1675,{[5]=18},{[5]=23},true,true) -- Priest
dungeon(183,1681,{[5]=18},{[5]=23},true,false) -- Warlock heal excluded
dungeon(184,1676,{[14]=30,[15]=30},{[14]=40,[15]=40},false,true) -- Rogue
dungeon(185,1667,{[5]=18,[14]=30,[15]=30},{[5]=23,[14]=40,[15]=40},true,true) -- Druid
dungeon(186,1669,{[14]=30,[15]=30},{[14]=40,[15]=40},true,true) -- Hunter
dungeon(187,1679,{[5]=18},{[5]=23},true,true) -- Shaman
dungeon(188,1673,{[5]=18},{[5]=23},true,true) -- Paladin
dungeon(189,1778,{[0]=15},{[0]=20},false,true) -- Warrior

ns.CasterEffects={
    [22589]={spellCrit=.02}, -- Atiesh (mage), party aura includes wearer
    [19959]={arcaneCrit=.05,arcaneBonus=.50,duration=20,cooldown=180}, -- Hazza'rah's Charm of Magic
    [17780]={manaPerProc=104,ppm=1.8}, -- Engulfing Shadows, spell 27860
    [14152]={mana=500}, -- Robe of the Archmage
    [13937]={intellect=20}, -- Headmaster's Charge
    [272430]={swarmSeconds=2}, -- Increased Insect Swarm Duration
    [23199]={lightning=33}, -- Totem of the Storm
    [8217]={revelation=.08}, -- weapon enchant
    [13968]={hit=.07, duration=20}, -- Eye of the Beast
    [272438]={crit=.05,duration=15}, -- Weakness Analyzer
    -- Draconic Infused Emblem (1318931) rolls on landed harmful spell hits.
    [22268]={sp=35,duration=10,chance=.08,doubleMob=3},
}

-- Hand-written registrations in sim/common/forever/items_sets.go. Empty
-- entries activate the encounter, resource or attack effects in OtherSets.
do
    local function register(id,bonuses)
        if ns.Sets[id] then ns.Sets[id][2]=bonuses end
    end
    local crit={[54]=1,[55]=1}
    local hit2={[52]=2,[53]=2}
    local attack={[14]=10,[15]=10}
    for _,id in ipairs({471,486}) do register(id,{[2]={[2]=5},[3]={[54]=1}}) end
    register(321,{[2]={},[3]={[52]=1,[53]=1},[5]={[0]=20},[6]=crit})
    register(1968,{[3]={[0]=20},[5]=hit2,[6]={[9]=29}})
    register(121,{[3]=attack,[5]=hit2})
    register(122,{[2]={[17]=5},[3]={},[5]={[5]=23}})
    register(123,{[2]=attack,[3]={},[5]={[18]=21}})
    register(124,{[2]={},[3]={},[5]={[21]=20}})
    register(2135,{[3]={}})
    register(2136,{[3]={[2]=15},[4]={[85]=1},[5]={}}) -- +1 one-handed Swords
    register(65,{[2]={}})
    register(2071,{[2]={}})
    register(2131,{[2]={[0]=22}}) -- Angry has no measured rate in Go
    register(1,{[3]={[14]=20,[15]=20},[4]={},[5]=crit})
    register(161,{[3]={},[4]={},[5]={[89]=1}}) -- +1 Daggers
    register(163,{[3]={},[4]={},[5]={[52]=1,[53]=1}})
    register(2133,{[3]={[3]=10},[4]={}})
    register(2134,{[3]={[13]=10},[4]={},[5]={}})
end
ns.OtherSetProcs={
    [1]={{.072,0,0,10,0,{[19]=50},0}},
    [2071]={{.10,0,0,15,0,{[14]=40,[15]=40},0}},
    [2136]={{0,1,10,20,0,{[18]=28},0}},
}

-- SpellProc rates from Forever db.json and enchants_auto_gen.go.
-- Weapon effects are evaluated on hits from the enchanted hand only.
ns.WeaponEnchants={
    [1894]={ppm=1,duration=5,slow=.25}, -- Icy Chill
    [36]={chance=.15,damage=11}, -- Fiery Blaze, single target
    [803]={ppm=6,damage=40}, -- Fiery Weapon
    [1898]={ppm=4,damage=30}, -- Lifestealing
    [912]={ppm=1.2,damage=100,mob=2}, -- Demonslaying
    [249]={flat=2,mob=1},[853]={flat=6,mob=1},[854]={flat=6,mob=4},
    [7941]={power=140,mana=400,chance=.07,duration=20},
    [7942]={power=70,mana=400,chance=.07,duration=20},
    [8216]={spirit=1,chance=.35,duration=10}, -- Insight
    [7210]={cast=75,chance=.30,mob=7}, -- Dismantle
}
ns.ShieldSpikes={[43]=10,[463]=18,[1704]=25}
ns.Retricutioner={[7223]=9}

-- Hand-written Forever weapon and trinket scripts. Jom Gabbar starts at
-- one stack and ticks through ten equal 2s windows. Average within the use.
ns.Custom[23570]={{0,0,0,20,120,{[14]=65*5.5,[15]=65*5.5},0}}
ns.Custom[13393]={{0,2,0,20,0,{[0]=53},0}} -- Malown's Slam, 17499
ns.Custom[18203]={{0,1.5,0,6,0,{[19]=100},0}} -- Eskhandar's Rage
-- Guardian attacks are integrated at build time. Keep these records out
-- of ns.Guardians so a second summon does not overwrite Battle Chicken.
ns.SpecialEffects={
    [13353]={swings=30,hit=72.543495*2,cd=900}, -- Summoned Skeleton
    [17067]={swings=30,hit=72.543495*2,cd=900},
    [16022]={swings=25,hit=115,cd=3600,buffets=3,breaths=1}, -- Arcanite Dragonling
    [10847]={ppm=4.5,icd=45,spits=3,hit=68.327675*4.3852307}, -- Emerald Dragon Whelp
    [13382]={cd=300,duration=10,damage=6*112,mob=8,mult=2,always=true}, -- Scarlet Cannon
    [10455]={cd=600,duration=20,damage=9*140,family=9,mult=2}, -- Chained Essence
    [280032]={chance=.15,icd=3,damage=.75*60,family=17,mult=3}, -- Bolt's Charged Eyeball
    [22458]={ppm=1.6,icd=.01,damage=91,cast=true}, -- Moonshadow
    [13952]={chill=40.7}, -- Iceblade Hacker's extra every-hit effect
}

-- Generated set stats are unconditional. Register the scripted thresholds
-- separately so drop comparisons include the affected abilities and procs.
ns.ShockSets={[301]=4,[386]=3,[538]=4}
for id=2088,2097 do ns.ShockSets[id]=id%2==0 and 4 or 3 end
for id,n in pairs(ns.ShockSets) do ns.Sets[id][2][n]={} end
for id,n in pairs({[141]=3,[142]=2,[241]=2,[261]=2,[474]=5,[477]=5,
    [478]=5,[490]=3,[497]=5,[498]=3,[520]=3,[533]=3,[534]=3,[535]=3,[536]=3,[2130]=3}) do
    ns.Sets[id][2][n]={}
end
ns.Sets[142][2][3]={}
ns.Sets[520][2][3]={[12]=5}
ns.SetDamageProcs={
    [141]={{.05,0,0,0,0,{},40}},
    [142]={{.10,0,0,0,0,{},20}},
    [2130]={{.15,0,45,0,0,{},140}},
}

-- Caster PvP, Zul'Gurub, AQ and Naxxramas effects which affect the
-- single-target DPS rotations. Utility, healing and threat omitted.
do
    local power,hybrid={[5]=23},{[5]=15}
    for _,id in ipairs({345,346,541,547}) do ns.Sets[id][2]={[2]=power,[4]={}} end
    for _,id in ipairs({391,392}) do ns.Sets[id][2]={[3]={},[6]=power} end
    for _,id in ipairs({344,549}) do ns.Sets[id][2]={[2]=power} end
    for _,id in ipairs({389,390}) do ns.Sets[id][2]={[6]=power} end
    for _,id in ipairs({2072,2075}) do ns.Sets[id][2]={[2]=hybrid} end
    for _,id in ipairs({2073,2074}) do ns.Sets[id][2]={[6]=hybrid} end
    ns.Sets[481][2]={[2]={[5]=12},[3]={},[5]={}}
    ns.Sets[482][2]={[2]={[5]=12}}
    ns.Sets[499][2]={[3]={},[5]={}}
    ns.Sets[500][2]={[3]={}}
    ns.Sets[501][2]={[3]={}}
    ns.Sets[503][2]={[5]={}}
    ns.Sets[508][2]={[3]={}}
    ns.Sets[525][2]={[8]={}}
    ns.Sets[526][2]={[6]={}}
    ns.Sets[527][2]={[2]={},[4]={}}
    ns.Sets[529][2]={[4]={}}
end

-- Class registrations from druid, hunter, rogue and warrior. Omit threat,
-- healing and utility bonuses. The stamina entries preserve PvP thresholds.
do
    local stamina={[2]=20}
    local function pvp(id,sp,epic)
        ns.Sets[id][2]={[epic and 6 or 2]={[5]=sp},[epic and 2 or 6]=stamina}
    end
    for _,id in ipairs({539,551,2076,2077}) do pvp(id,15,id>=2076) end
    for _,id in ipairs({2080,2081,2079,2078}) do pvp(id,23,id<=2079) end
    ns.Sets[479][2]={[2]={[31]=4},[5]={}}
    ns.Sets[494][2]={[3]={}}
    ns.Sets[509][2]={[3]={},[5]={}}
    ns.Sets[510][2]={[3]={}}
    ns.Sets[530][2]={[2]={},[4]={},[6]={},[8]={}}
    ns.Sets[524][2]={[4]={},[8]={}}
    ns.Sets[496][2]={[3]={},[5]={}}
    ns.Sets[523][2]={[2]={},[6]={}}
end
-- Felstriker, 0.5 ppm for 3s. Approximate the guaranteed crit window
-- by averaging its remaining non-critical hit share during the buff.
ns.Custom[12590]={{0,.5,0,3,0,{[54]=75},0}}

-- Single-target averages over the fixed 180s encounter. Countdown items
-- lose one charge per eligible hit. Use the midpoint of the charge range.
ns.UseBonuses={
    [11819]={mana=630},[18637]={mana=304},[20512]={mana=340},[23027]={mana=500},
    [19339]={castHaste=.33*20/180},[19343]={meleeHaste=.25*20/180,castHaste=.33*20/180},
    [22954]={meleeHaste=.20*30/180,rangedHaste=.20*30/180},
    [19949]={physical=2*10.5*40/180},[19950]={sp=17*6.5*40/180},
    [19951]={resource=30},[19954]={resource=60},
    [19342]={poison=.30*20/180},[19344]={nature=.20*20/180},
    [19337]={pet=30/180},[19336]={detonation=200},[19957]={destruction=.10*20/180},
    [19169]={vulnerability=.15*(1-math.exp(-2*5/60))},
}

-- Class equipment, keyed by item ID. Existing direct hooks for Ret,
-- Swarming Idol and Maelstrom are left in the original rotation builders.
ns.Relics={
    [220606]={rip=2}, [22397]={rake=2}, [23198]={rage=2},
    [272427]={shift=.5}, [272428]={enrage=10}, [272430]={swarm=true},
    [278460]={wrathExtend=true}, [278969]={shredExtend=true},
    [279251]={reset=.10}, [23197]={moonfire=33}, [249441]={wrathMana=.5*35},
    [249396]={spirit=.05}, [8345]={shiftEnergy=5}, [19613]={balanceCrit=.02},
    [22194]={manaHit=8}, [263412]={chargedFlames=5},
    [16463]={multi=.04}, [16571]={multi=.04}, [22862]={multi=.04}, [23279]={multi=.04},
    [16403]={arcane=15}, [16530]={arcane=15},
    [272495]={multi=.04}, [272536]={multi=.04}, [272715]={multi=.04}, [272772]={multi=.04},
    [19609]={totemCost=20}, [228176]={bolt=.01}, [22395]={shock=.02},
    [249398]={meditation=.08}, [272432]={maelstrom=true},
    [272433]={flame=3}, [278440]={storm=.5}, [278963]={nova=true},
    [23203]={crusader=33}, [249442]={seal=.05}, [249397]={undead=.01},
    [272434]={swift=10}, [272435]={judge=.04}, [279248]={holyCrit=.06}, [278278]={wild=true},
}

-- Additional Forever effects. Expected values assume a stationary 180s
-- pull and, for damage shields, one incoming swing every two seconds.
ns.EquipmentEffects={
    [278970]={stationarySP=15}, [278501]={executeCrit=6,portion=.25},
    [278238]={cost=.99}, [278264]={offHit=.02},
    [226881]={petDamage=.03}, [226883]={petCrit=.02},
    [18326]={reflect=7}, [3475]={reflect=7}, [11669]={reflect=3}, [20517]={reflect=3},
    [275649]={reflect=3}, [275833]={reflect=3}, [278506]={reflect=6},
    [282080]={reflect=2}, [18815]={reflect=13},
    [276742]={block=25},
    [274651]={onHitMana=88,icd=15,chance=.05},
    [17943]={meleeMana=32,ppm=3.2}, [18321]={spellMana=48,ppm=2},
    [18371]={mana=1250,intPenalty=60,duration=10},
    [278218]={retry=.5,icd=6}, [19953]={resetShots=true},
    [2801]={stacks=30,damage=490,allStats=20,duration=20},
}
-- Wax and Wane share 1.35 PPM and are equally likely.
ns.Custom[280080]={{0,.675,0,10,0,{[0]=40},0},{0,.675,0,0,0,{},189}}
ns.MagicProc[280080]=true
ns.SpecialEffects[14134]={cd=180,damage=3*25}
ns.SpecialEffects[274760]={cd=300,damage=467}

-- Forever on-use trinkets, one activation over 180 seconds. Damage shields
-- only contribute to profiles that receive melee hits.
ns.EquipmentEffects[13164]={reflect=20}        -- Heart of the Scale, 300s
ns.EquipmentEffects[21488]={reflect=25*30/180} -- Fetish of Chitinous Spikes
ns.UseBonuses[19952]={spellCrit=10*15/180}     -- Brilliant Light, percentage points
ns.UseBonuses[20525]={mana=40*10}              -- Earthen Sigil, ten one-second ticks
-- Diamond Flask (20130) only registers healing spell 363881 in Go. Its
-- separate dummy aura 1318073 does not trigger Strength spell 1318070.
ns.EquipmentEffects[18355]={petDamage=.02} -- Ferra's Collar, Tamed Pet Passive (22854)

-- Lightning Shield rolls on incoming attacks, not weapon hits.
ns.LightningShieldProc={[18825]=true,[18826]=true,[272591]=true,[272838]=true}

-- Retribution resolves individual Jom Gabbar ticks. Other rotations use
-- the mean AP in the descriptor above over the same active window.
ns.APRamps={[23570]={period=2,ap=65}}

-- Vindicator's Battlegear, spell 13675. Five block rating per percent.
ns.Sets[474][2][2]={[23]=10}
-- Cloth PvP spell 14467 also contributes to health-based damage.
for _,id in ipairs({344,345,346,541,547,549,2072,2075}) do
    ns.Sets[id][2][6]={[2]=20}
end
for _,id in ipairs({389,390,391,392,2073,2074}) do
    ns.Sets[id][2][2]={[2]=20}
end

-- Mutilator (10370) and Argent Defender (17350 -> 17351).
ns.EquipmentEffects[12469]={laceration=1,ppm=4.8,duration=60,cap=5}
ns.EquipmentEffects[13243]={blockChance=.18,ppm=.5,duration=10,icd=20,undead=2}
-- Temporary avoidance changes incoming rage and reactive damage.
ns.EquipmentEffects[18370]={dodgeUse=.20,duration=20,charges=3} -- Vigilant
ns.EquipmentEffects[274386]={dodgeUse=.03,duration=20,area=10} -- Toy Soldier
ns.EquipmentEffects[280060]={dodgeUse=.05,duration=15} -- Lucky Shovelnose Tuft
ns.EquipmentEffects[9379]={parryProc=.02,ppm=2.05,duration=9} -- Deflecting
ns.EquipmentEffects[19948]={defenseStack=3,armorStack=200,stacksOnUse=10,duration=20,cd=120}
-- Stabilized 1291105, doubled in strongholds and cities.
ns.EquipmentEffects[272440]={blockChance=.08,duration=15,area=10}
ns.Relics[263411]={shiftDiscount=40} -- Idol of Shifting Tides, before percent modifiers
-- Hand of Edward the Odd, Focus 18803 on the next nonzero cast.
ns.EquipmentEffects[2243]={edward=true,ppm=1,duration=4}

-- Warrior Hamstring cost modifiers from sim/warrior/item_armor.go.
for _,id in ipairs({16406,16484,16510,16548,22868,23286,272478,272513,272717,272793}) do
    ns.Relics[id]={hamstring=3}
end
ns.Relics[19577]={hamstring=2}

-- The Tempest's Weapons
ns.CasterEffects[280604]={stormstrikeDamage=.10} -- Rage of Earth, 1309422
ns.CasterEffects[280607]={boltCrit=.01} -- Storm's Grasp, 1309442

-- Breath of Fire (12257) triggers five 12278 hits, doubled against Plants.
ns.SpecialEffects[744]={cd=300,duration=5,damage=5*75,family=8,mult=2}
ns.UseBonuses[7515]={mana=800} -- Celestial Orb, 9253
ns.EquipmentEffects[4264]={rage=30} -- Barbaric Belt, 9174 is in tenths
-- 1293783 and 1294939 are guaranteed triggers with no procChance in db.json.
ns.SpecialEffects[10760]={onlyFamily=7,chance=1,damage=4} -- Swine Fists, Nature
ns.SpecialEffects[274603]={chill=1} -- Dreadfrost Saber
-- Incoming attack rates use the same tank swing clock as Lightning Shield.
ns.LightningShieldProc[7747],ns.LightningShieldProc[274608]=true,true
ns.MagicProc[7747]=true -- Vile Protector is Shadow. Maw of Min'loth is physical.

-- Below-cutoff weapon procs and Red Whelp Gloves require melee attacks.
-- Serpentbane is an on-use, and Holy Might has a broader trigger mask.
ns.MeleeOnlyProc={[274603]=true}
for _,id in ipairs({1482,3194,6681,6909,273841,870,899,1982,3336,3822,4449,5752,6831,7284,10761,10772,
    13051,13054,274484,274952,274963,279895,282703,285102,286650,287005}) do
    ns.MeleeOnlyProc[id]=true
end
for _,id in ipairs({1482,3194,6909,273841,867,870,899,1982,3822,4449,5752,6831,7284,10761,13051,
    274609,274963,279895,285102,286650}) do
    ns.MagicProc[id]=true
end

-- Attack-speed debuffs 16927 and 17331. The strongest active slow wins.
ns.EquipmentEffects[12797]={slow=.25,ppm=1,duration=5} -- Frostguard
ns.EquipmentEffects[13218]={slow=.09,ppm=1.05,duration=10} -- Fang of the Crystal Spider
-- EV-0334. These uses restart the opening swing. Go fires absorbs only on
-- tanks. Serpentbane Crown 274609 restarts too, before any swing is lost.
ns.EquipmentEffects[219345]={restartsSwing=true} -- Infernal Lasso
ns.EquipmentEffects[18340]={restartsSwing=true,absorb=true} -- Eidolon Talisman
ns.EquipmentEffects[5079]={pullSlow=.20,duration=15} -- Cold Eye, 420s cooldown
ns.EquipmentEffects[7717]={ravager=true,ppm=1,duration=9,interval=3,bonus=5}
-- Faerie Fire 13752 refreshes one target debuff, even with two weapons.
ns.EquipmentEffects[869]={armorDebuff=ns.Procs[869][1]}
ns.Custom[869]={} -- handled before the generic and Ret stat paths split

-- EV-0136. Both Hydra strikes accompany the four poison ticks.
ns.Custom[6909]={{0,2,0,12,0,{[20]=50},42+14+4*7}}
-- EV-0328. Sear's guaranteed trigger has no chance field in db.json.
ns.Custom[273003]={{1,0,.01,0,0,{},7}}
-- EV-0297. Each school has the same mean damage against a single target.
ns.Custom[278304]={{0,2.6,0,0,0,{},154}}
ns.Conditions[278304]={proc={{damage=3,families={[19]=1}}}}
ns.LandedSpellProcs={[5028]="Holy Smite",[17780]="Engulfing Shadows",
    [273003]="Sear",[9419]="Firebolt",[10844]="Spire of Hakkar",[274647]="Farraki Kris",
    [278229]="Soulrip",[278304]="Prism of Duality"}
for id in pairs(ns.LandedSpellProcs) do ns.MagicProc[id]=true end
ns.MagicProc[278957],ns.MagicProc[278665],ns.MagicProc[278217]=true,true,true
-- PPM damage that rolls on every landed hit, specials included. Weapons roll
-- on their own hand. Trinkets roll on both hands.
-- EV-0316. 278665 also reacts to casts, but the target dummy never casts.
ns.WeaponHitProc={[1728]=true,[278665]=true,[278217]=true,[17068]=true}
ns.MagicProc[17068]=true -- Deathbringer, Shadow Bolt (1305398)
ns.MagicProc[1728]=true -- Teebu's Blazing Longsword, Fire
-- EV-0338. Avatar of Vengeance grants both kinds of AP. Only melee
-- receives the additional 60 against Demons (1309318, effect 4).
-- Two copies of Quel'Shalla refresh a single Avatar aura.
ns.Conditions[276786]={proc={{ownHand=true,sharedAura=true,mobs={[2]=1},meleeAP=60}}}
-- EV-0337. This trinket rolls on melee and ranged landings against
-- Demons. Use the generated PPM, ICD and damage, not the Left Tusk tooltip.
ns.Custom[280573]={}
ns.EquipmentEffects[280573]={tusk=ns.Procs[280573][1],mob=2}
-- EV-0307. Matron's Call rolls 1305732 on helpful casts during combat.
-- Fireball 1305748 scales with level 60 creature DPS, not player stats.
ns.EquipmentEffects[278551]={matron=true,ppm=4.65,icd=45,duration=15,
    firstMax=3.070,waitMin=.192,waitMax=1.210,cast=3,hit=4.3852307*72.543495}
ns.AnyHitProc={[22321]=true,[19289]=true}
ns.MeleeOnlyProc[19289]=true
-- EV-0322 and EV-0226. The second Thorncurse hit damages the wearer.
ns.Custom[273840]={{1,0,0,0,0,{},2}}
ns.Custom[274159]={{1,0,0,0,0,{},2}}
ns.MagicProc[273840],ns.MagicProc[274159]=true,true
ns.EquipmentEffects[273293]={block=6}
ns.BlockDamage[286982]=22
ns.EquipmentEffects[7682]={poker=true,base=1,perStack=1,cap=10,duration=10}
-- Rune of Metamorphosis (23724), used at pull, five-minute cooldown.
ns.EquipmentEffects[19340]={freeShift=20}
-- The Green Tower has both a permanent Nature shield (1325228) and
-- a temporary shield (18097 -> 17154). Mark of the Dragon Lord is 17252.
ns.EquipmentEffects[1204]={tower=3,thorn=5,chance=.01,duration=30}
ns.EquipmentEffects[13143]={shieldMana=22,period=5}

local _, ns = ...
local function add(stats, values)
    if values then
        for k,v in pairs(values) do stats[k] = stats[k]+v end
    end
end

local function effects(s, list, weapon, id, rules)
    if not list then return end
    for index,v in ipairs(list) do
        local a = v[6]
        local p = {
            id=id,stats=a,scale=1,chance=v[1], ppm=v[2], icd=v[3], duration=v[4], cd=v[5],
            ap=(a[14] or 0)+2*(a[0] or 0)*s.strMult,
            sp=(a[5] or 0)+(a[9] or 0)+(a[3] or 0)*s.intSP,
            crit=(a[18] or 0)/1400+(a[1] or 0)*.000506,
            haste=(a[19] or 0)/1000+(a[60] or 0)/100,
            castHaste=(a[19] or 0)/1000+(a[62] or 0)/100,damage=v[7],extra=v[8] or 0,weapon=weapon
        }
        if ns.MagicProc[id] then p.damage=p.damage*s.magicTaken end
        local rule=rules and rules[index]
        if rule then
            if rule.ownHand then p.hand=weapon and 16 or 17 end
            p.sharedAura=rule.sharedAura
            if rule.areas then
                for area in pairs(rule.areas) do
                    if s.areas and s.areas[area] then
                        local m=rule.amount
                        p.scale=m
                        p.ap,p.sp,p.crit,p.haste,p.damage=p.ap*m,p.sp*m,p.crit*m,p.haste*m,p.damage*m
                        p.castHaste=p.castHaste*m
                        p.duration=p.duration*rule.duration
                        break
                    end
                end
            elseif (rule.mobs and rule.mobs[s.mob]) or (rule.families and rule.families[s.family]) then
                if rule.meleeAP then
                    p.ap=p.ap+rule.meleeAP
                    -- Keep the conditional share local to this candidate.
                    p.stats={}
                    for k,value in pairs(a) do p.stats[k]=value end
                    p.stats[14]=(a[14] or 0)+rule.meleeAP
                end
                p.damage=p.damage*(rule.damage or 1)
                p.crit=p.crit*(rule.crit or 1)
                p.critScale=rule.crit
                p.chance=p.chance*(rule.chance or 1)
            end
        end
        if (p.chance+p.ppm+p.cd)>0 and ((p.ap+p.sp+p.crit+p.haste+p.damage+p.extra)>0 or (s.generic and next(a) and p.duration>0)) then
            s.procs[#s.procs+1] = p
        end
    end
end

-- Match sim/core/character_constants.go. Gear grants skill to a
-- weapon family, regardless of which slot carries the bonus.
local oneHand={[1]=1,[2]=9,[3]=10,[4]=3,[9]=5}
local twoHand={[1]=2,[4]=4,[6]=7,[8]=8,[9]=6}
local function weaponSkill(a,w)
    if not w then return 0 end
    local family=(w[5]==4 and twoHand or oneHand)[w[4]]
    return family and a[80+family] or 0
end

local function weaponFor(g)
    if not g then return end
    local item=ns.Items[g.id]
    local damage=ns.CasterWeapons.suffixes[g.suffix] and ns.CasterWeapons.items[g.id]
    if not damage then return item end
    -- Both hands and all comparisons share the cached base item.
    local weapon={unpack(item)}
    weapon[7],weapon[8]=damage[1],damage[2]
    return weapon
end

-- Level 60 attacker against a level 63 target. Excess skill changes
-- the damage of a glance, while its probability stays at 40%.
function ns.WeaponMiss(skill)
    local diff=15-skill
    return .05+diff*(diff>10 and .002 or .001)
end

function ns.GlanceMultiplier(skill)
    local diff=15-skill
    return (math.min(.91,1.3-.05*diff)+math.min(.99,1.2-.03*diff))*.5
end

function ns.TargetMob(c)
    if c.mob and c.mob~=0 then return c.mob end
    return ns.FamilyMob[c.family] or 0
end

function ns.Build(c, slot, replacement, omit)
    local mob=ns.TargetMob(c)
    local raid, party = c.preset=="raid", c.preset=="party"
    local t, race = c.talents, c.race
    local kings = raid and omit~="kings" and 1.1 or 1
    local s = {generic=c.model and c.model~="Retribution",procs={}, bonuses={}, race=race, talents=t, mob=mob, family=c.family, areas=c.areas, mounted=c.mounted==1,
        exorcism=mob==8 or mob==2,
        windfury=raid and omit~="wind", magicTaken=raid and omit~="magic" and 1.10 or 1, strMult=kings*(1+.02*(t["Divine Strength"] or 0)),
        intSP=kings*.12*(t["Champion of the Light"] or 0)*(1+.02*(t["Divine Intellect"] or 0))}
    local a, counts = {}, {}
    for i=0,95 do a[i]=0 end
    if race=="Dwarf" then
        -- Artisan's Precision adds one percentage point to both hit tables.
        a[52],a[53]=1,1
    end
    local skyborne=race=="HighOrderSkyborne" or race=="WindshaperSkyborne"
    -- Berserking (20554) gets one 15-second use. The Rogue preset
    -- sequences specific racials and does not cast Berserking.
    s.racialSpeed=skyborne and 1.02 or race=="Troll" and c.class~="ROGUE" and 1+.10*15/180 or 1
    local main = slot==16 and replacement or c.gear[16]
    local w = weaponFor(main)
    assert(w and w[6]>0, "Equip a supported main-hand weapon.")
    if main.id==7717 then s.ravager=ns.NewRavager(w[6]) end
    s.two,s.speed,s.min,s.max = w[5]==4,w[6],w[7],w[8]
    local libram, gloves
    for i=1,18 do
        local g = i==slot and replacement or c.gear[i]
        if g and not (i==17 and s.two) then
            local item = ns.Items[g.id]
            if item then
                local group = item[2]
                if group>0 then counts[group]=(counts[group] or 0)+1 end
                if ns.Guardians[g.id] then s.guardian=ns.Guardians[g.id] end
                add(a,item[3])
                local points=ns.SuffixPoints[g.id]
                local suffix=ns.Suffixes[g.suffix]
                if points and suffix then
                    for stat,value in pairs(suffix) do
                        local bonus=stat>=40 and value or math.floor(value*points/10000+.5)
                        a[stat]=a[stat]+bonus
                    end
                end
                local condition=ns.Conditions[g.id]
                if condition then
                    if condition.mob then add(a,condition.mob[mob]) end
                    if condition.area and c.areas then
                        for area,values in pairs(condition.area) do
                            if c.areas[area] then add(a,values) end
                        end
                    end
                end
                add(a,ns.Enchants[g.enchant])
                local enchant=ns.WeaponEnchants[g.enchant]
                if enchant and enchant.mob and enchant.mob~=mob then enchant=nil end
                local flat=ns.EnchantDamage[g.enchant] or (enchant and enchant.flat)
                if flat then
                    if i==16 then
                        s.min,s.max=s.min+flat,s.max+flat
                        s.mainBonus=flat
                    elseif i==17 then a[79]=a[79]+flat
                    elseif i==18 then s.rangedBonus=flat end
                end
                if i==17 and item[4]==7 then s.spike=ns.ShieldSpikes[g.enchant] end
                if i==5 then s.retaliate=ns.Retricutioner[g.enchant] end
                if enchant and (i==16 or i==17) and item[6]>0 then
                    if enchant.damage then
                        -- Expected damage per landed hit, including this hand's PPM normalization.
                        local value=(enchant.chance or enchant.ppm*item[6]/60)*enchant.damage*s.magicTaken
                        if i==16 then s.mainEnchant=value else s.offEnchant=value end
                    elseif enchant.slow and (i==16 or item[4]~=5 and item[4]~=7) then
                        s.chill=enchant
                        s.chillHands=(s.chillHands or 0)+1
                    elseif enchant.power or enchant.spirit or enchant.cast then
                        s.castEnchant=enchant
                    end
                end
                if g.enchant==1900 then
                    effects(s,ns.Crusader,true,1900)
                    s.procs[#s.procs].hand=i
                end
                -- Protection schedules its own Siphon Health from seal hits.
                if not (c.model=="Protection" and i==16 and ns.SiphonHealth[g.id]) and (s.generic or not ns.LightningShieldProc[g.id]) then
                    effects(s,ns.Custom[g.id] or ns.Procs[g.id],i==16,g.id,condition and condition.proc)
                end
                if not ns.Custom[g.id] then effects(s,ns.OnUse[g.id],false,g.id,condition and condition.use) end
                if ns.UseBonuses[g.id] then ns.UseBonus(s,a,ns.UseBonuses[g.id]) end
                ns.SpecialItem(s,c,a,g.id,i,effects,omit)
                ns.EquipmentBonus(s,c,a,g.id,i)
                if i==18 then libram=g.id end
                if i==10 then gloves=g.id end
            end
        end
    end
    for id,n in pairs(counts) do
        local set = ns.Sets[id]
        for threshold,bonus in pairs(set[2]) do
            if n>=threshold and (not set[3] or c.professions and c.professions[set[3]]) then
                s.bonuses[set[1].." "..threshold.."pc"]=true
                add(a,bonus)
            end
        end
    end
    -- Each candidate has its own counts, including the loss of the old
    -- off hand when replacing a one-hander with a two-handed weapon.
    s.setCounts=counts
    ns.DungeonStats(s,c,a)
    ns.TierOneStats(s,c,a)
    ns.OtherSetStats(s,c,a,effects)
    if mob==1 and (race=="Dwarf" or race=="Troll") or mob==4 and skyborne then
        s.versus=1.05
    elseif s.undeadSlaying then s.versus=1.02 end
    ns.ClassSetStats(s,c,a)
    ns.CasterSetStats(s,c,a)
    ns.RelicStats(s,c,a,libram,gloves,slot,replacement)
    local justice = counts[2106] or 0
    if (counts[1673] or 0)>=4 or (counts[188] or 0)>=5 then effects(s,ns.Soulforge,false) end
    if c.consumables then
        local _,stats=ns.ConsumablesFor(ns.ConsumeModel(c),c.consumables)
        add(a,stats)
        if type(omit)=="table" then
            for stat,value in pairs(omit) do a[stat]=a[stat]-value end
        end
    end
    if s.armorDebuff and (not s.generic or c.class=="ROGUE" or c.class=="WARRIOR" or
        c.class=="PALADIN" or c.class=="HUNTER") then
        -- Integrate the probability of at least one proc in the preceding
        -- 30 seconds, including the initial ramp from a clean pull.
        local p=s.armorDebuff
        local rate=p[2]*s.armorHands/60
        local window=p[4]
        local active=1-math.exp(-rate*window)
        a[20]=a[20]+p[6][20]*(window-active/rate+(180-window)*active)/180
    end
    local castEnchant=s.castEnchant
    if castEnchant and castEnchant.power then
        -- Approximate nonstacking refreshes at the usual spell cadence.
        local casts=c.class=="PALADIN" and .25 or .5
        a[5]=a[5]+castEnchant.power*(1-(1-castEnchant.chance)^(casts*castEnchant.duration))
        a[31]=a[31]+5*casts*castEnchant.chance*castEnchant.mana
    end
    ns.CasterBuffs(c,a,omit)
    if c.model=="Feral Cat" or c.model=="Feral Bear" then
        s.skill=a[77]
    else
        s.skill=a[78]+weaponSkill(a,w)
    end
    if s.generic then
        local off=not s.two and weaponFor(slot==17 and replacement or c.gear[17])
        s.offSkill=weaponSkill(a,off)
        if c.class=="HUNTER" then
            local ranged=slot==18 and replacement or c.gear[18]
            local bow=ranged and ns.Items[ranged.id]
            local kind=bow and bow[11] or 0
            s.rangedSkill=kind>=1 and kind<=5 and a[90+kind] or 0
        end
        if c.consumables then
            ns.ResourceItems(s,ns.ConsumeModel(c),omit,c.consumables,w,off,a)
        end
        return ns.PrepareDamage(s,c,a,slot,replacement,omit,w,off)
    end
    local offset=ns.RaceStats[race=="Scourge" and "UNDEAD" or (race or ""):upper()]
    if offset then
        a[0],a[1],a[2]=a[0]+offset.Strength,a[1]+offset.Agility,a[2]+offset.Stamina
        a[3],a[13]=a[3]+offset.Intellect,a[13]+offset.Spirit
    end
    -- Rank 1 preset selectors use the trainer ranks of the two totems.
    local mark = raid and omit~="mark" and 16 or 0
    local floor = math.floor
    s.strength = floor((105+a[0]+mark+(raid and omit~="earth" and 42 or 0))*s.strMult)
    local agi = floor((65+a[1]+mark+(raid and omit~="air" and 77 or 0))*kings)
    local int = floor((70+a[3]+mark+(raid and omit~="int" and 31 or 0))*kings*(1+.02*(t["Divine Intellect"] or 0)))
    local sta = floor((100+a[2]+mark+(raid and omit~="sta" and 70 or 0))*kings)
    -- Battle Shout (11551) and Greater Blessing of Might (25782).
    s.ap = 160+2*s.strength+a[14]+(raid and omit~="shout" and 115 or 0)
        +(raid and omit~="might" and 112 or party and omit~="ap" and 185 or 0)
    s.sp = a[5]+a[9]+int*.12*(t["Champion of the Light"] or 0)
    s.mana = 1232+15*int+a[30]
    -- Reverence retains a fraction of Spirit regeneration while casting.
    local spirit=floor((75+a[13]+mark)*kings*(race=="Human" and 1.1 or 1))
    if castEnchant and castEnchant.spirit then
        spirit=spirit*(1+castEnchant.spirit*(1-(1-castEnchant.chance)^(.25*castEnchant.duration)))
    end
    local spiritRate=math.min(spirit,50)/4+math.max(0,spirit-50)/8
    local castingShare=(t.Reverence or 0)*.15
    s.regen = a[31]/5+castingShare*spiritRate+(omit=="mana" and 0 or raid and 58 or party and 17 or 0)
    s.restRegen=(1-castingShare)*spiritRate
    s.eternal = (counts[506] or 0)>=3
    local instant = 1-.02*(t.Benediction or 0)
    local holy = instant*(1-.2*(t["Holy Conduit"] or 0))
    s.sealCost = ((t["Seal of Command"] or 0)>0 and 210 or 200)*instant*(libram==249442 and .95 or 1)
    s.favor = (t["Divine Favor"] or 0)>0
    local function consumes(id,stats)
        return c.consumables and (c.consumables==true or c.consumables[id]) and omit~=stats
    end
    s.grenade=consumes(ns.HolyGrenade.id,ns.HolyGrenade.stats)
    s.sapper=consumes(10646,ns.SapperStats) and ns.CanUseSapper(c)
    s.rune=consumes(12662,ns.RuneStats)
    s.manaPotion=consumes(13444,ns.ManaPotionStats)
    s.chili=consumes(12217,ns.ChiliStats)
    s.spellblasting=consumes(250937,ns.RetSpellblasting)
    s.weaponCrit=consumes(ns.SharpeningStone.id,ns.SharpeningStone.stats) and ns.SharpeningStone.stats[54]/100 or 0
    -- Go rounds 6% of base mana before applying Benediction.
    s.judgeCost = floor(.06*ns.Classes.PALADIN.Mana+.5)*instant
    -- Hammer receives Holy Conduit but not Benediction, even with Champion
    -- of the Light. Divine Favor also keeps its full base cost.
    s.hammerCost=425*(1-.2*(t["Holy Conduit"] or 0))
    s.favorCost=60
    s.groundCost,s.exoCost,s.shockCost = 565*holy,345*holy,325*instant
    s.hp = 1381+20+15*(sta-20)+a[29]
    -- Forever Human racial grants one point of physical and spell crit.
    local racialCrit=race=="Human" and .01 or 0
    s.expertise = a[21]/1000+a[67]/100
    s.hit = a[52]/100+a[17]/1000+.01*(t.Precision or 0)
    s.spellhit = (a[49]+a[53])/100+a[17]/1000
    s.procResist=math.max(0,.17-s.spellhit)
    s.spellhit=s.spellhit+.04*(t["Divine Precision"] or 0)
    s.crit = racialCrit+a[54]/100+.007+agi*.000506+a[18]/1400+.02*(t.Conviction or 0)+(raid and omit~="crit" and .03 or 0)
    s.spellcrit = racialCrit+a[55]/100+.035+int*.000167+a[18]/1400+(raid and omit~="crit" and .03 or 0)
    s.haste = (1+a[60]/100+a[19]/1000+(s.guardian and s.guardian.meleeHaste or 0))*s.racialSpeed-1
    s.castSpeed = (1+a[62]/100+a[19]/1000)*s.racialSpeed
    s.armor = math.max(0,3731-(omit=="armor" and 0 or raid and 2755 or party and 2250 or 0)-a[20])
    s.arthas=raid and omit~="arthas" and 8 or 0
    s.jotc = (ns.Spells[20303][1][1]+(libram==23203 and 33 or 0)+(ns.Gloves[gloves] and 20 or 0))
        *(1+.05*(t["Improved Seal of the Crusader"] or 0))
    s.judgeCD = 10-(t["Improved Judgement"] or 0)-(justice>=5 and .5 or 0)
    s.wildSky = libram==278278 and mob==1
    s.judgeMult = libram==272435 and 1.04 or 1
    s.shockCrit = libram==279248 and .06 or 0
    s.damageMult = libram==249397 and mob==8 and 1.01 or 1
    if s.costFactor then
        for _,key in ipairs({"sealCost","judgeCost","groundCost","hammerCost","exoCost","shockCost","favorCost"}) do
            s[key]=s[key]*s.costFactor
        end
    end
    s.rotation=c.rotation
    ns.Prepare(s)
    if s.mainEnchant then
        s.weaponFlat=s.weaponFlat+s.mainEnchant*(1-math.max(0,.17-s.spellhit))*(1+.5*s.spellcrit)
    end
    if castEnchant and castEnchant.cast then
        s.castProc=castEnchant.cast*castEnchant.chance*s.magicTaken
    end
    return s
end

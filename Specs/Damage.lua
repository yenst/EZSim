local _,ns=...
local min,max,floor=math.min,math.max,math.floor
local ranks=ns.Ranks
ns.DamageIcons={["Goblin Sapper Charge"]=13241,["Dragonbreath Chili"]=15851}
ns.DamageIcons.Voidwalker,ns.DamageIcons.Felhunter=697,691
ns.DamageIcons["Right Tusk of Umbrinoth"],ns.DamageIcons["Onyxia Whelpling"]=1309323,1305718
for id,r in pairs(ranks) do ns.DamageIcons[r[1]]=id end

local mageChoices={arcane=true,arcaneFire=true,fire=true,ffb=true,frost=true}
local warlockTalents={demoFire="Demonic Brand",demoShadow="Demonic Brand",destro="Incinerate",wrack="Wrack"}

-- Select only spells the loadout can cast. An incompatible saved selection
-- falls back to the same talent detection as a new profile.
function ns.CasterRotation(c)
    local choice,t=c.rotation,c.talents or {}
    if c.model=="Mage" then
        if mageChoices[choice] then return choice end
        local tree=ns.DominantTree("MAGE",t)
        return tree=="Fire" and "fire" or tree=="Arcane" and "arcane" or "frost"
    elseif c.model=="Warlock" then
        if choice=="destroPet" and (t.Incinerate or 0)>0 then return "destro" end
        if choice=="smRuin" or (t[warlockTalents[choice]] or 0)>0 then return choice end
        if (t.Wrack or 0)>0 then return "wrack" end
        if (t.Incinerate or 0)>0 then return "destro" end
        if (t["Demonic Brand"] or 0)>0 then
            return (t["Improved Imp"] or 0)>0 and "demoFire" or "demoShadow"
        end
        return "smRuin"
    end
end

-- Spell data with a secondary effect on the target uses Forever's binary
-- hit check. Piercing also affects damage when the spell lands.
local binary={
    Frostbolt=true, ["Ice Lance"]=true, ["Cone of Cold"]=true, ["Arcane Wrath"]=true, ["Frostfire Bolt"]=true,
    ["Mind Flay"]=true, ["Shadow Word: Death"]=true,
    ["Insect Swarm"]=true, ["Bane of Agony"]=true, ["Earth Shock"]=true,
    Immolate=true, Incinerate=true,
}

-- Experimental single-target DPS rotations. Prepare immutable attack values
-- once per swap. Only timers and accumulated damage change between fights.
-- The priority list a DPS Warrior follows without an explicit choice.
function ns.WarriorRotation(rotation,talents,two)
    if rotation=="simple" then return "fury" end
    if rotation=="fury" or rotation=="fury2h" or rotation=="arms" then return rotation end
    if (talents["Mortal Strike"] or 0)>0 then return "arms" end
    -- Simple Fury now keeps the regular Fury APL when swapping to a
    -- two-hander. Without either capstone use the site's weapon fallback.
    if (talents.Bloodthirst or 0)>0 then return "fury" end
    return two and "arms" or "fury"
end

function ns.PrepareDamage(s,c,a,slot,replacement,omit,main,off)
    local class,model=c.class,c.model
    local b,t=ns.Classes[class],c.talents
    local race=ns.RaceStats[c.race=="Scourge" and "UNDEAD" or c.race:upper()] or {}
    local function rank(name) return t[name] or 0 end
    local function talentValue(name,effect)
        local curve=b.curves[name]
        local row=curve and curve[effect or 1]
        return row and row[rank(name)] or 0
    end
    local function pct(name,effect) return talentValue(name,effect)/100 end
    local function raid(id,n) return c.preset=="raid" and omit~=id and n or 0 end
    local function party(id,n) return c.preset=="party" and omit~=id and n or 0 end
    local function item(index)
        local g=index==slot and replacement or c.gear[index]
        return g and ns.Items[g.id]
    end
    local bow=item(18)
    local hunter=class=="HUNTER"
    if hunter and (c.hunterPet or c.hunterPet==nil and rank("Lone Wolf")==0) then
        -- Profiles saved before family scanning use the Cat/Raptor attacks.
        local families=ns.RotationRanks.HUNTER.families
        s.hunterFamily=families[c.hunterPetFamily] or families.Cat
    end
    local cat,bear=model=="Feral Cat",model=="Feral Bear"
    local rage=bear or class=="WARRIOR"
    local energy=cat or class=="ROGUE"
    local melee=energy or rage or model=="Enhancement" or class=="PALADIN"
    -- A held item can carry a nominal swing speed. Go GetOHWeapon skips it.
    local dual=not s.two and off and off[6]>0 and off[4]~=5 and off[4]~=7 and (class=="ROGUE" or class=="WARRIOR" or hunter)
    local shield=not s.two and off and off[4]==7
    local warriorRotation=model=="DPS Warrior" and ns.WarriorRotation(c.rotation,t,s.two)
    local arms=warriorRotation=="arms"
    local kings=1+raid("kings",.1)
    local mark=raid("mark",16)
    local enemySwing=2
    if (s.chill or s.weaponSlow or s.pullSlow) and (bear or model=="Protection" or model=="Prot Warrior") then
        -- Estimate uptime from landed autos. Icy Chill is at least as
        -- strong as either weapon slow, so only credit uncovered time.
        local hit=a[17]/1000+a[52]/100+pct("Precision")
        local dodge=max(0,.065-a[21]/1000-a[67]/100-pct("Weapon Expertise"))
        local landed=max(0,1-dodge-max(0,(dual and .27 or .08)-hit))
        local rate=landed*(1+a[19]/1000+a[60]/100)*s.racialSpeed/60
        local clear,freq=1,1
        if s.chill then
            clear=math.exp(-rate*s.chillHands*s.chill.ppm*s.chill.duration)
            freq=1-(1-clear)*s.chill.slow/(1+s.chill.slow)
        end
        local v=s.weaponSlow
        local uptime=v and (1-math.exp(-rate*v.ppm*v.duration)) or 0
        if v then freq=freq-clear*uptime*v.slow/(1+v.slow) end
        if s.pullSlow then
            -- Cold Eye displaces the weaker Fang slow, never Icy Chill.
            local slow=s.pullSlow.pullSlow
            local covered=v and uptime*math.min(slow/(1+slow),v.slow/(1+v.slow)) or 0
            freq=freq-clear*s.pullSlow.duration/180*(slow/(1+slow)-covered)
        end
        enemySwing=2/freq
        -- Thunder Clap competes with the stronger slows for all three tanks.
        local strong=1-clear
        if v and v.slow>.20 then strong=strong+clear*uptime end
        s.clapFrequency=(1-strong)/1.20+strong/1.25
    end
    if raid("clap",1)>0 and (bear or model=="Protection" or model=="Prot Warrior") then
        enemySwing=2/(s.clapFrequency or 1/1.2)
    end
    if s.vigilant or s.badge then ns.AvoidanceUses(s,enemySwing,bear) end
    if s.deflecting then
        local v=s.deflecting
        local landed=math.min(1,.855+a[17]/1000+a[52]/100+pct("Precision"))
        s.itemParry=v.parryProc*(1-math.exp(-v.ppm*landed*v.duration/60))
    end
    local itemAvoid=(s.itemDodge or 0)+(s.itemParry or 0)
    if not bear then
        itemAvoid=itemAvoid+a[25]/1200+a[26]/1500+(a[44]+a[45])/100
    end
    local hitTaken=(bear and .70 or .80)-itemAvoid-(s.badgeDefense or 0)*(bear and .0008 or .0012)
    -- Apply temporary stats before class conversions. A use at pull can
    -- contribute even if its cooldown exceeds the entire 180s encounter.
    local function weaponProcRate(p)
        -- Weapon procs roll on every landed strike of their hand. The Go
        -- lists land about one special every two seconds unbuffed, and
        -- Windfury and spare rage raise that to .8 per second in raids.
        local offhand=p.hand==17
        local weapon=offhand and off or main
        local miss=max(0,.08+(dual and .19 or 0)-a[17]/1000-a[52]/100)
        local swings=(1-miss)*(1+a[19]/1000+a[60]/100)*(1+.6*pct("Flurry"))/weapon[6]
        local specials=offhand and 0 or s.windfury and .8 or .5
        local chance=p.ppm>0 and p.ppm*weapon[6]/60 or p.chance
        return chance*(swings+specials)
    end
    local procDPS,lash,sky=0,0,0
    local uptime
    for _,p in ipairs(s.procs) do
        if p.extra==0 then
            local rate,up
            if p.cd>0 then
                local uses=math.ceil(180/p.cd)
                rate=uses/180
                up=((uses-1)*min(p.cd,p.duration)+min(p.duration,180-(uses-1)*p.cd))/180
            else
                rate=p.ppm>0 and p.ppm/60 or p.chance/s.speed
                if (p.id==12802 or ns.MeleeOnlyProc[p.id]) and not melee then rate=0 end
                if ns.LightningShieldProc[p.id] then
                    -- Trigger 13959 rolls on incoming attacks, not weapon swings.
                    rate=(model=="Prot Warrior" or model=="Protection") and hitTaken*p.chance/enemySwing or 0
                end
                if p.hand and not p.weapon and not dual then rate=0
                elseif model=="DPS Warrior" and (p.weapon or p.hand) then rate=weaponProcRate(p)
                elseif hunter and (p.hand or p.id==12590) then
                    -- Only a melee swing or special of the equipped hand can
                    -- grant a weapon buff. Turret shots never roll one.
                    local mode=c.rotation
                    if ns.HunterRangedOnly(c) then rate=0
                    elseif not p.weapon and mode~="normal" and mode~="melee" then rate=0
                    elseif mode~="melee" then rate=rate*min(1,s.speed/(2*(13.19-4.99)/7+1.5)) end
                elseif p.hand and not melee then rate=0 end
                rate=rate/(1+rate*p.icd)
                up=min(1,rate*p.duration)
                if model=="DPS Warrior" and (p.weapon or p.hand) then
                    up=1-math.exp(-rate*p.duration)
                elseif model=="Protection" and p.id==1900 and p.hand==16 then
                    -- Crusader can roll on a swing and its Seal of Fury hit.
                    -- Holy Strike rolls once even with Shieldsworn.
                    local autos=(1+a[19]/1000+a[60]/100)/s.speed
                    local strikes=1/(10-4*rank("Shieldsworn"))
                    local swings=(autos+pct("Reckoning")*.25)*(s.windfury and 1.2 or 1)
                    up=1-math.exp(-rate*p.duration*s.speed*(2*swings+strikes))
                elseif class=="ROGUE" and p.hand then
                    -- Crusader refreshes on landed attacks from the enchanted hand.
                    -- Estimate special attacks from energy income and Shank's cooldown.
                    local shank=dual and 1/(10+talentValue("Flash of Steel",2)/1000) or 0
                    local energy=10+shank*(ns.RotationRanks.ROGUE.Shank.extra+talentValue("Flash of Steel")-ns.RotationRanks.ROGUE.Shank.cost)
                    local builder=ns.RogueBuilder(c,main[4]==2,dual and main[4]==2 and off[4]==2)
                    local ability=ns.RotationRanks.ROGUE[builder] or ns.RogueRanks[builder]
                    local builders=energy/ns.RogueBuilderCost(builder,ability,talentValue)
                    local speed=p.hand==17 and off and off[6] or s.speed
                    local specials=p.hand==17 and shank or builders*(ns.RogueKeepsSlice(c,main[4]==2) and 1 or 1.2)
                    local miss=max(0,.08+(dual and .19 or 0)-a[17]/1000-pct("Precision")-a[52]/100)
                    local swings=(1-miss)*(1+a[19]/1000+a[60]/100)
                    up=1-math.exp(-rate*p.duration*(swings+specials*speed))
                end
            end
            if p.sharedAura then
                -- Each hand adds only the fraction not covered by the other.
                uptime=uptime or {}
                local previous=uptime[p.id] or 0
                up=up*(1-previous)
                uptime[p.id]=previous+up
            end
            if up>0 then
                for k,v in pairs(p.stats) do
                    local scale=(k==18 or k==1) and p.critScale or 1
                    -- Headmaster's Charge is resolved against Intellect below.
                    if not (k==3 and p.id==13937) then
                        a[k]=a[k]+v*up*p.scale*scale
                    end
                end
            end
            -- Melee PPM effects roll on each eligible landed strike.
            if p.id==273840 then s.eye=p.damage
            elseif p.id==274159 then s.thorn=p.damage
            elseif p.id==278957 then
                if hunter then s.buriza=p end
            elseif ns.LandedSpellProcs[p.id] then
                s.spellProcs=s.spellProcs or {}
                s.spellProcs[#s.spellProcs+1]=p
            elseif ns.WeaponHitProc[p.id] then
                local hand=p.weapon and main or off
                local damage=p.damage*p.ppm*hand[6]/60
                if p.weapon then s.mainEnchant=(s.mainEnchant or 0)+damage
                elseif dual then s.offEnchant=(s.offEnchant or 0)+damage end
            elseif ns.FatalWound[p.id] then
                -- Resolve per landed hit from the weapon's own hand.
                if p.weapon then s.fatalMain=p elseif dual then s.fatalOff=p end
            elseif hunter and p.id==260205 then
                -- EV-0131. The Tablet rolls on damaging landed weapon hits,
                -- using each weapon's own speed, including the off hand.
                lash=lash+p.damage*p.ppm/60*s.magicTaken
            elseif (melee and not (cat or bear) or hunter and p.id==22321) and ns.AnyHitProc[p.id] then
                lash=lash+p.damage*p.ppm/60
            elseif dual and p.id==278461 then sky=p.damage*p.ppm/60
            else procDPS=procDPS+rate*p.damage end
        end
    end
    local earth=class=="SHAMAN" and ranks[c.bookEarth and 25362 or 10441][5][1] or raid("earth",42)
    local str=floor((b.Strength+(race.Strength or 0)+a[0]+mark+earth)*kings)
    local agi=floor((b.Agility+(race.Agility or 0)+a[1]+mark+raid("air",77))*kings)
    local int=floor((b.Intellect+(race.Intellect or 0)+a[3]+mark+raid("int",31))*kings)
    local spirit=(b.Spirit+(race.Spirit or 0)+a[13]+mark)*kings*(1+.03*rank("Dark Inspiration"))
    if s.castEnchant and s.castEnchant.spirit then
        local e=s.castEnchant
        spirit=spirit*(1+e.spirit*(1-(1-e.chance)^(.5*e.duration)))
    end
    if cat then spirit=spirit+raid("spirit",40)*kings end
    if c.race=="Human" then spirit=spirit*1.1 end
    local spiritRegen=min(50,spirit)/4+max(0,spirit-50)/8
    local function casterItem(i)
        local g=slot==i and replacement or c.gear[i]
        return g and ns.CasterEffects[g.id]
    end
    if class=="MAGE" and c.preset~="raid" then int=int+31 end
    if c.preset~="raid" and casterItem(16) then int=int+(casterItem(16).intellect or 0) end
    int=floor(int*(1+.02*rank("Heart of the Wild")+.03*rank("Mental Strength")))
    if class=="MAGE" then int=floor(int*(1+pct("Arcane Mind"))) end
    if class=="SHAMAN" then int=floor(int*(1+pct("Ancestral Knowledge"))) end
    if class=="PALADIN" then int=floor(int*(1+pct("Divine Intellect"))) end
    if cat then str=floor(str*(1+.02*rank("Heart of the Wild"))) end
    local ap=b.AttackPower+a[14]+raid("shout",115)+raid("might",112)+party("ap",185)
    if hunter then
        assert(bow and bow[6]>0 and bow[11]<=3,"Equip a bow, gun or crossbow.")
        agi=floor(agi*(1+pct("Lightning Reflexes")))
        -- Greater Blessing of Might (25782) only grants melee AP.
        ap=b.RangedAttackPower+a[15]+2*agi+int*pct("Careful Aim",2)+party("ap",185)
    elseif class=="ROGUE" then
        ap=ap+str+agi
        -- Both 15s Blood Fury uses in the 180s default APL (20572).
        if c.race=="Orc" then ap=ap*(1+.1*30/180) end
    else ap=ap+2*str end
    if cat or bear then ap=ap+a[16]+(cat and agi+120 or 180)+30*rank("Predatory Strikes") end
    if class=="SHAMAN" then ap=ap+int*pct("Mental Dexterity") end
    if model=="Enhancement" then
        if c.imbue=="Rockbiter" then ap=ap+ranks[16313][5][1]*(1+pct("Elemental Weapons")) end
        if c.race=="Orc" then ap=ap*(1+.1*30/180) end
    end
    local usesTotem=class=="WARRIOR" or class=="ROGUE"
    if class=="WARRIOR" then
        -- Both lists cast their own shout. The trainer's 115.8 points
        -- round down for a stat aura. Only a Wrath snapshot adds 30 AP.
        local shout=floor(ranks[c.bookShout and 25289 or 11551][5][1])
        if c.hasBsT2 or (s.setCounts[218] or 0)>=3 then shout=shout+30 end
        ap=ap+shout-raid("shout",115)
        if c.race=="Orc" then ap=ap*(1+.1*30/180) end
    elseif hunter then
        -- Aspect of the Hawk, Hunter's Mark, Trueshot Aura.
        local hawk=c.rotation=="melee" and 0 or ranks[c.bookHawk and 25296 or 14322][5][1]
        -- Hunter.AddRaidBuffs sets the same flag as an external aura.
        ap=ap+max(raid("trueshot",90),90*rank("Trueshot Aura"))
        if s.hunterFamily then s.petRangedAP=ap end
        ap=ap+hawk+ranks[14325][6][1]
        if c.race=="Orc" then ap=ap*(1+.1*30/180) end
    elseif model=="Protection" then
        ap=ap+2*floor(str*pct("Divine Strength"))
    end
    -- Weaponmaster gives each hand's axe or polearm its own crit.
    local function axeCrit(weapon)
        return (weapon[4]==1 or weapon[4]==6) and pct("Weaponmaster") or 0
    end
    local conviction=model=="Protection" and pct("Conviction") or 0
    local crit=a[18]/1400+raid("crit",.03)+pct("Nature's Majesty")+conviction
    -- Human racial in sim/core/racials.go applies to physical and spell crit.
    if c.race=="Human" then crit=crit+.01 end
    local castSpeed=(1+a[19]/1000+a[62]/100)*s.racialSpeed
    local haste=(melee or hunter) and (1+a[19]/1000+a[60]/100)*s.racialSpeed or castSpeed
    -- Spell 30812 effect 2 references client stat 3 (Intellect). Mental
    -- Dexterity and Rockbiter raise AP independently of this conversion.
    local sp=a[5]+int*pct("Mental Quickness",2)
    if class=="PALADIN" then sp=sp+int*pct("Champion of the Light") end
    -- EV-0238. Blood Fury multiplies general and school power. Apply
    -- Warlock's owner bonus after its summoned demon inherits stats.
    local bloodFury=c.race=="Orc" and 1+.1*30/180
    if bloodFury and (class=="SHAMAN" or class=="MAGE") then
        sp=sp*bloodFury
        for school=6,10 do a[school]=a[school]*bloodFury end
    end
    local meleeCrit=crit+b.PhysicalCritPercent/100+agi*b.CritPerAgiMaxLevel+a[54]/100
        +.01*(rank("Malice")+rank("Thundering Strikes")+rank("Cruelty"))+pct("Sharpened Claws")+pct("Lethal Attacks")
    local judgementCrit
    if class=="ROGUE" then s.sheetCrit=meleeCrit end
    if class=="ROGUE" or model=="Prot Warrior" or model=="Protection" or model=="Enhancement" or hunter then
        local aura=meleeCrit-b.PhysicalCritPercent/100-agi*b.CritPerAgiMaxLevel
        -- EV-0249 removes Conviction from ranged attacks before applying
        -- level-based suppression. This matters on low-crit tank gear.
        if model=="Protection" then
            judgementCrit=max(0,meleeCrit-conviction-.03-min(.018,max(0,aura-conviction)))
        end
        meleeCrit=max(0,meleeCrit-.03-min(.018,max(0,aura)))
    end
    if cat or bear then
        if rank("Leader of the Pack")>0 then meleeCrit=meleeCrit+.03-raid("crit",.03) end

    elseif model=="DPS Warrior" then
        -- Arms stays in Battle Stance and Fury in Berserker Stance, which adds
        -- 3% crit. Both lose the level 63 melee crit suppression.
        meleeCrit=max(0,meleeCrit+(arms and 0 or .03)-.03-.018)
    end
    if class=="WARRIOR" then meleeCrit=meleeCrit+axeCrit(main) end
    local spellCrit=crit+b.SpellCritPercent/100+int*b.CritPerIntMaxLevel+a[55]/100
    -- Elune's Light (1259799) grants both crit bonuses for 15s.
    -- The Rogue APL pairs it with Adrenaline Rush under Slice and Dice.
    if c.race=="NightElf" and (class~="ROGUE" or rank("Adrenaline Rush")>0 and ns.RogueKeepsSlice(c,main[4]==2)) then
        meleeCrit=meleeCrit+.10*15/180
        spellCrit=spellCrit+.10*15/180
    end
    local staff=casterItem(16)
    if staff then spellCrit=spellCrit+(staff.spellCrit or 0) end
    -- Surefooted's first two effects shorten snares. Effects 3 and 4
    -- grant matching physical and spell hit chances.
    local hit=a[17]/1000+pct("Precision")+pct("Surefooted",3)+pct("Nature's Reach",2)
    local missBase=ns.WeaponMiss(s.skill)-hit-a[52]/100
    local expertise=a[21]/1000+a[67]/100+pct("Weapon Expertise")
    local dodge=hunter and 0 or max(0,.065-s.skill*.001-expertise)
    if dual then
        local offMiss=ns.WeaponMiss(s.offSkill)-hit-a[52]/100+.19-pct("Furious Precision")
        s.offWhiteMiss=max(0,offMiss)+max(0,.065-s.offSkill*.001-expertise)
    end
    local miss=max(0,missBase)+dodge
    if class=="WARRIOR" then s.warriorMiss=max(0,missBase) end
    local mh=slot==16 and replacement or c.gear[16]
    local ranged,chest=casterItem(18),casterItem(5)
    local emblem,emblems=nil,0
    for i=13,14 do
        local bonus=casterItem(i)
        if bonus and bonus.duration then
            local uptime=bonus.duration/(bonus.cooldown or 180)
            if bonus.chance then
                emblem,emblems=bonus,emblems+1
            else
                spellCrit=spellCrit+(bonus.crit or 0)*uptime
                hit=hit+(bonus.hit or 0)*uptime
                sp=sp+(bonus.sp or 0)*uptime
            end
        end
    end
    -- Revelation affects only the next eligible owner spell.
    local inheritedCrit=spellCrit
    local enchant=ns.CasterEffects[mh.enchant]
    if class~="MAGE" and enchant and enchant.revelation then spellCrit=spellCrit+(1-spellCrit)*enchant.revelation end
    local resist=max(0,.17-hit-(a[49]+a[53])/100-pct("Shadow Focus"))
    if emblem then
        -- Estimate harmful spell landings over the 10s window. Two
        -- copies roll separately and refresh one shared buff.
        local casts=model=="Enhancement" and .25 or model=="Protection" and .125 or not melee and not hunter and .5 or 0
        local chance=1-(1-emblem.chance)^emblems
        local uptime=1-(1-chance*(1-resist))^(emblem.duration*casts)
        sp=sp+emblem.sp*uptime*(emblem.doubleMob==s.mob and 2 or 1)
    end
    -- Go uses only the strongest major and minor armor reduction.
    -- Faerie Fire and Recklessness share MinorArmorReduction.
    local raidArmor=(class=="ROGUE" or class=="WARRIOR" or hunter or model=="Protection" or model=="Enhancement") and 2755 or 3360
    local physical=5500/(5500+max(0,3731-raid("armor",raidArmor)-party("armor",2250)-a[20]))
    if class=="ROGUE" then
        local armor=3731-raid("armor",raidArmor)-party("armor",2250)
        -- Both talents add to the same armor ignore factor before flat penetration.
        local mace=(main[4]==4 or dual and off[4]==4) and pct("Hack and Slash",2) or 0
        physical=5500/(5500+max(0,armor*(1-mace-pct("Serrated Blades"))-a[20]))
    end
    if class=="WARRIOR" then
        local armor=max(raid("armor",raidArmor),party("armor",2250))
        -- Weaponmaster ignores a share of the remaining armor with a mace or
        -- staff in either hand.
        local function blunt(weapon) return weapon[4]==4 or weapon[4]==8 end
        local pierced=(blunt(main) or dual and blunt(off)) and pct("Weaponmaster",2) or 0
        local function armorLeft(reduction) return 5500+max(0,(3731-reduction)*(1-pierced)-a[20]) end
        if model=="Prot Warrior" then
            -- Shield Slam and Shield Block delay the opening Sunders. With
            -- no shield, the filler maintains five stacks after the opener.
            local uptime=shield and 1-9/48 or 1-7/180
            armor=max(armor,2250*(c.preset=="self" and uptime or 1))
        elseif armor==0 then
            -- Fury builds five 450-armor stacks. Apply the ratio to
            -- physical hits only, leaving bleeds and magic unchanged.
            s.sunderScale={}
            for n=0,5 do s.sunderScale[n]=armorLeft(0)/armorLeft(450*n) end
        end
        physical=5500/armorLeft(armor)
        if s.lacerations then s.lacerations.armor=physical end -- Flat damage follows attacker multipliers.
        if model=="Prot Warrior" then
            -- Defensive Stance and the expected Enrage from incoming swings.
            -- Thunder Clap lasts 30s and is refreshed every 20s. A landed
            -- previous cast covers half the next interval after a miss.
            local uptime=(1-resist)*(1+.5*resist)
            s.clapSwing=2/((1-uptime)*2/enemySwing+uptime*(s.clapFrequency or 1/1.2))
            local defense=.0004*(floor(a[22])+s.setDefense+(s.badgeDefense or 0)+talentValue("Anticipation")-15)
            local dodge=agi*b.CritPerAgiMaxLevel+a[25]/1200+a[44]/100+defense+(s.itemDodge or 0)
            s.parry=.05+pct("Deflection")+a[26]/1500+a[45]/100+defense+(s.itemParry or 0)
            s.avoidance=dodge+s.parry
            s.bossHit=max(0,1-s.avoidance-.05-defense-raid("scorpid",.02))
            -- Two charges in seven seconds, refreshed every five. Cap
            -- expected blocks by landed incoming swings and the two charges.
            if shield then
                local block=.05+a[23]/500+a[56]/100+defense+pct("Shield Specialization")+.75
                s.blockRate=min(s.bossHit/s.clapSwing,min(2/5,block/s.clapSwing)+(s.blockBonus or 0))
            end
            -- The boss's one-roll attack table resolves blocks before
            -- crits and crushing blows. Both outcomes increase PreArmorDamage.
            local openHits=max(0,s.bossHit-(s.blockRate or 0)*s.clapSwing)
            local critChance=min(openHits,max(0,.05-defense))
            s.bossDamage=s.bossHit+critChance+.5*min(.15,openHits-critChance)
            local enraged=1-(1-pct("Enrage",2)*s.bossHit)^(12/s.clapSwing)
            physical=physical*.90*(1+enraged*pct("Enrage"))
            -- Defensive Stance passive 7376 reduces damage in all schools.
            s.magicTaken=s.magicTaken*.90
        end
        if shield then physical=physical*(1+pct("Bastion")) end
        -- Bleeds ignore armor but keep these damage bonuses.
        s.damageBonus=(1+.2*rank("Death Wish")*30/180)*(1+(s.two and pct("Two-Handed Weapon Specialization") or 0))
        physical=physical*s.damageBonus
    end
    if cat or bear then
        local armor=max(raid("armor",2755),party("armor",2250)+505)
        physical=5500/(5500+max(0,3731-armor-a[20]))
    end
    local speed=hunter and bow[6] or cat and 1 or bear and 2.5 or s.speed
    local weapon=hunter and bow or main
    if s.hunterFamily then
        local pet=s.hunterFamily
        -- Pets inherit ranged hit and expertise, but no weapon skill
        -- or armor penetration. Dust Cloud shares the minor armor slot.
        local petHit=max(0,hit+(a[52]+a[64])/100)
        s.petMiss=max(0,ns.WeaponMiss(0)-petHit)+max(0,.065-expertise)
        s.petSpellHit=(1-max(.01,.17-petHit*17/8))*.94
        s.petInheritedCrit=meleeCrit+max(0,a[65])/100
        s.petGift=raid("arthas",8)
        s.howl=pet.FuriousHowl and floor(ranks[pet.FuriousHowl][5][1]) or 0
        local dust=pet.DustCloud and -ranks[pet.DustCloud][5][1] or 0
        local armor=max(raid("armor",2755),party("armor",2250)+dust)
        s.petPhysical=5500/(5500+max(0,3731-armor))
        if dust>0 then physical=5500/(5500+max(0,3731-armor-a[20])) end
    end
    local swing=((weapon[7]+weapon[8])/(2*weapon[6])+ap/14)*speed+a[37]
    if hunter then
        -- Thorium ammunition, Ancient Sinew quiver, Rapid Fire averaged over one use.
        swing=swing+(s.rangedBonus or 0)+17.5*speed
    else swing=swing+(s.mainBonus or 0) end
    s.pool=(energy or rage) and 100 or b.Mana+15*int-280+a[30]
    if class=="WARLOCK" then s.pool=s.pool*(1+pct("Fel Vitality",2)) end
    -- Expansive Mind increases the resource cap, not Intellect.
    if c.race=="Gnome" and (class=="MAGE" or class=="PRIEST" or class=="WARLOCK" or class=="WARRIOR") then
        s.pool=s.pool*1.05
    end
    s.start=rage and 20 or s.pool
    s.regen=energy and 10 or rage and 0 or a[31]/5+raid("mana",58)+party("mana",17)
    if not energy and not rage then
        local weaponProc=casterItem(16)
        if weaponProc and weaponProc.manaPerProc and model~="Enhancement" then
            -- Long-run return on eligible spell hits.
            s.regen=s.regen+weaponProc.manaPerProc*weaponProc.ppm*(1-resist)/60
        end
        local share=(rank("Meditation")+rank("Arcane Meditation")+rank("Reflection"))/6
        if hunter then share=share+pct("Bestial Discipline",2) end
        if class=="MAGE" then share=share+.5 end
        if class=="PALADIN" then share=share+pct("Reverence") end
        if class=="SHAMAN" then
            share=share+pct("Mindfulness")
            s.regen=s.regen+5 -- Mana Spring Totem, rank 4
        end
        s.regen=s.regen+spiritRegen*min(1,share)
        s.rest=spiritRegen*max(0,1-share)
        -- Approximate cooldown returns as a single use per 180 second fight.
        if class=="MAGE" then
            -- Evocation adds 1500% of Spirit regen. The underlying regen
            -- already ticks during the channel and MP5 is not multiplied.
            s.restore=8*15*spiritRegen
            s.channel=8
            s.gems=true
        elseif model=="Balance" then
            -- Full Spirit and 400% extra regen, less the normal ticks already credited.
            s.restore=20*(4*(spiritRegen+a[31]/5)+s.rest)
            s.innervateCost=floor(b.Mana*.05)
            s.channel=1.5
        elseif class=="PRIEST" then
            s.restore=(c.race=="Undead" or c.race=="Scourge") and (5*ranks[1277328][6][1]+spirit) or nil
            s.channel=1.5
        elseif class=="SHAMAN" then
            if rank("Water Shield")>0 then s.water=s.pool*ranks[408511][5][1]/100 end
            if rank("Mana Tide Totem")>0 then s.restore,s.channel=4*363,1.5 end
        end
    end
    -- Rage from the reference boss's two-second swing, averaged over time.
    -- No incoming damage or survival score is reported.
    if bear or model=="Prot Warrior" then
        local conversion=.0091107836*63*63+3.225598133*63+4.2652911
        s.regen=2.5*.6*2601*1.25/conversion/enemySwing
        if model=="Prot Warrior" then
            -- EV-0048 uses 40% assumed armor at level 63. A normal white
            -- hit uses pre-armor damage. A partial block still awards rage.
            -- Demoralizing Shout removes 204 AP from the reference boss.
            local damage=2601*(1.25+(320-204)*.00102)*.90
            s.regen=2.5*.6*damage/conversion*s.bossDamage/s.clapSwing
            if shield then
                s.regen=s.regen+5*(s.blockRate*pct("Shield Specialization",2)
                    +s.avoidance/s.clapSwing*pct("Master of Defense"))
            end
        elseif bear then
            -- The tank is targeted by the boss. The player's attack table
            -- still uses the benchmark's rear position, as for other tanks.
            -- Scorpid Sting and Insect Swarm share HitChanceReduction.
            local defense=.0004*(floor(a[22])+s.setDefense+(s.badgeDefense or 0)-15)
            local evasion=.009+agi*b.CritPerAgiMaxLevel+a[25]/1200+a[44]/100+defense+itemAvoid+
                pct("Natural Reaction")+pct("Feral Swiftness")+(c.race=="NightElf" and .01 or 0)
            hitTaken=max(0,1-evasion-.05-defense-raid("scorpid",.02))
            local critChance=min(hitTaken,max(0,.05-defense))
            local crush=min(.15,hitTaken-critChance)
            -- The APL maintains Demoralizing Roar (-204 AP). Incoming
            -- damage grants rage before armor, even on a crushing blow.
            local ragePerHit=2.5*.6*2601*(1.25+(320-204)*.00102)/conversion
            local reaction=5*pct("Natural Reaction",2)
            local income=(ragePerHit*(hitTaken+critChance+.5*crush)+reaction*evasion)/enemySwing
            s.regen=income
            s.bear={swing=enemySwing,income=income,rage=ragePerHit,land=hitTaken,
                dodge=evasion,crit=critChance,crush=crush,reaction=reaction}
            -- Adaptive Bear opens with Enrage at -10s. The live preset
            -- starts empty, the Go test harness adds 25 initial rage.
            s.start=min(100,(c.startingRage or 0)+10+10*2)
        end
    end
    if class=="WARRIOR" then
        -- Arms casts Berserker Rage only before the pull. Fury fits it into
        -- idle globals, which the Hamstring filler takes in raids.
        local berserkerRages=6
        local berserkerGain=talentValue("Improved Berserker Rage")/10
        local bloodrage=1+pct("Improved Bloodrage")
        if arms then
            -- Berserker Rage at -4.5s, Bloodrage and Battle Shout at -3s.
            -- By the pull, three of Bloodrage's ten ticks have fired.
            s.start=berserkerGain+13*bloodrage-10
            berserkerRages=0
            s.bloodrage,s.bloodrageCD=bloodrage,60
        else
            if model=="DPS Warrior" then berserkerRages=s.windfury and 1.6 or 4 end
            s.regen=s.regen+20/60*bloodrage
        end
        s.regen=s.regen+.3*rank("Anger Management")+berserkerRages*berserkerGain/180
    elseif class=="ROGUE" then
        s.pool=(100+talentValue("Vigor"))*(c.race=="Gnome" and 1.05 or 1)
        s.start=s.pool
    end
    if cat then s.bloodFrenzy=pct("Blood Frenzy",2) end
    s.actions,s.sources={},{}
    local function attack(name,value,cd,cost,cast,magic)
        local i=#s.actions+1
        -- On-use effects may speed up one kind of action only.
        local rate=(melee or hunter) and castSpeed or haste
        local d={magic=magic,amount=value*(magic and s.magicTaken or physical),miss=magic and resist or miss,
            crit=magic and spellCrit or meleeCrit,bonus=magic and .5 or 1,
            cd=cd,cost=cost,lock=max(energy and 1 or 1.5,cast or 0)/rate,cast=(cast or 0)/rate}
        s.sources[i],s.actions[i]=name,d
        return d
    end
    -- Core rounds percentage costs before applying talent modifiers.
    local function manaCost(value)
        return value<0 and floor(-value*b.Mana/100+.5) or value
    end
    local function spell(id,school,cd,adjust,index)
        local r=ranks[id]
        local e=r[index or 5]
        local n=e[3]>0 and r[4]/e[3] or 1
        local damage=(e[1]+e[2]*(sp+a[school]))*n
        local cost=manaCost(r[2])
        local d=attack(r[1],damage,cd,cost,max(0,r[3]+(adjust or 0)),true)
        if n>1 then d.dot=r[4] d.crit=0 end
        return d
    end
    local function passive(name,value,period,magic)
        local d=attack(name,value,period,0,0,magic)
        d.passive=true
        return d
    end
    if melee and s.guardian then haste=haste*(1+s.guardian.meleeHaste) end
    if melee or hunter then
        local white=passive(hunter and "Auto Shot" or "White",swing,speed/haste)
        -- Blade Flurry begins at -3s. Approximate the haste of the
        -- second window when the APL unlocks major cooldowns.
        if class=="ROGUE" and rank("Blade Flurry")>0 then
            local blade=ranks[13877]
            local uses=(ns.RogueKeepsSlice(c,main[4]==2) or rank("Death Mark")>0) and 2 or 1
            haste=haste*(1+blade[5][1]/100*(uses*blade[4]-3)/180)
            white.cd=speed/haste
        end
        if hunter then
            -- EV-0302. The pet inherits melee speed and rating. Hawks inherit
            -- ranged speed including the quiver, but exclude haste rating.
            s.hawkSpeed=1.15*(1+a[61]/100)
            local fire=ranks[3045]
            s.focusSpeed=(1+fire[5][1]/100*fire[4]/180)*s.racialSpeed
            s.petSpeed=(1+a[60]/100)*(1+a[19]/1000)*s.focusSpeed
            white.cd=speed/s.hawkSpeed/(1+a[19]/1000)/(1+fire[5][1]/100*fire[4]/180)/s.racialSpeed
        end
        if rage then white.rage=((s.two or bear) and 4.5 or 3.46)*speed end
        if model=="Prot Warrior" then
            -- Parry haste saves up to 40% of a swing, with a 20%
            -- remaining-time floor. Uniform swing phases save 24% on average.
            white.cd=white.cd/(1+.24*white.cd*s.parry/s.clapSwing)
        end
        if not hunter then white.glance=.4 end
        if dual and not hunter then
            white.miss=max(0,missBase+.19)+dodge
            local oh=passive("Off hand",((off[7]+off[8])/2+ap*off[6]/14+(a[79] or 0))*.5*(1+pct("Dual Wield Specialization")),off[6]/haste)
            -- resetOffHandSwing opens halfway through the new weapon's
            -- base swing. There is no timer to inherit from the old pair.
            oh.opener=off[6]/2
            -- Furious Precision is restricted to off-hand attacks.
            oh.miss,oh.glance=s.offWhiteMiss,.4
            if class=="WARRIOR" then oh.crit=oh.crit+axeCrit(off)-axeCrit(main) end
            if rage then oh.rage=1.73*off[6]*(1+pct("Dual Wield Specialization",2)) end
        end
        if s.restartsSwing and (class=="WARRIOR" or model=="Protection" or model=="Enhancement") then
            white.opener=white.cd
            if dual then s.actions[2].opener=s.actions[2].cd/2 end
        end
        local windWeapon=model=="Enhancement" and (not c.imbue or c.imbue=="Windfury")
        if melee and (windWeapon or model~="Enhancement" and s.windfury) and not (cat or bear) then
            white.wind=#s.actions+1
            local bonus=usesTotem and 246 or 315
            local wind=passive("Windfury",(swing+bonus*speed/14)*(model=="Enhancement" and 2 or 1),181)
            wind.trigger=true
        end
        if class=="WARRIOR" and (main[4]==9 or dual and off[4]==9) and rank("Weaponmaster")>0 then
            -- A landed sword hit can grant one more main-hand swing.
            s.extraSwing=passive("Weaponmaster",swing,181)
            s.extraSwing.trigger,s.extraSwing.rage=true,white.rage
            s.extraSwing.miss,s.extraSwing.glance=white.miss,white.glance
        end
    end
    if s.guardian then
        local pet=passive(s.guardian.name,s.guardian.damage/90,2)
        pet.miss,pet.glance,pet.crit=.145,.4,.05
        pet.glanceFactor=.65
    end
    if s.reflect then procDPS=procDPS+s.reflect*hitTaken/enemySwing end
    if s.tower and shield then
        -- Average the refresh chance over prior incoming swings. Use
        -- the Nature school in the spell row, not the physical tooltip.
        local v=s.tower
        local uptime=1-(1-hitTaken*v.chance)^(math.ceil(v.duration/enemySwing)-1)
        procDPS=procDPS+(v.tower+uptime*v.thorn)*hitTaken*s.magicTaken/enemySwing
    end
    if s.perfected then procDPS=procDPS+s.perfected*physical end
    if procDPS>0 then
        local d=passive("Gear procs",procDPS/physical*3,3)
        d.miss,d.crit=0,0
    end

    -- Mean negative resistance against the zero-resistance level 63 target.
    -- Ordinary ticks cannot gain from piercing. Apply it separately to the
    -- direct part of combined attacks and once to full-share spells below.
    local piercing=a[12]-(class=="MAGE" and talentValue("Arcane Subtlety",2) or 0)
    local pierce=piercing>=6 and 1+piercing/(499+piercing) or 1
    if class=="SHAMAN" then
        -- Both talents add spell hit to every school.
        resist=max(0,resist-pct("Tidal Focus",3)-pct("Maelstrom Weapon",4))
        local fire=sp+a[7]
        local r=ranks[c.bookFlameShock and 29228 or 10448]
        local duration=r[4]+talentValue("Call of Flame",3)/1000
        local direct=(r[5][1]+r[5][2]*fire)*pierce
        local ticks=floor(duration/r[6][3])*(r[6][1]+r[6][2]*fire)
        local shock=attack(r[1],(direct+ticks)*(1+pct("Call of Flame")),duration,r[2],0,true)
        shock.dot,shock.period,shock.direct=duration,r[6][3],direct/(direct+ticks)
        shock.shockCD=6+talentValue("Reverberation")/1000
        s.flameShock=shock
        if model=="Elemental" and rank("Lightning Mastery")>0 then
            s.masteryCD=s.masteryCD or 120
            shock.masteryCD=s.masteryCD
        end
        shock.bonus=.5+.1*rank("Elemental Fury")
        shock.cost=shock.cost*(1-.45*rank("Shamanistic Focus"))
    end
    if model=="Balance" then
        -- Moonkin Aura and Moonkin Form. Nature's Grace lasts three seconds.
        local form=rank("Moonkin Form")
        -- Moonkin Form supplies the same aura as the raid's spell crit.
        if form>0 then spellCrit=spellCrit+.03-raid("crit",.03) end
        if rank("Nature's Grace")>0 then s.grace={} end
        local cast=talentValue("Starlight Wrath")/1000
        -- Maintain Moonfire and Insect Swarm with the extended tick counts.
        local r=ranks[9835]
        local duration=r[4]+r[5][3]*rank("Nature's Splendor")
        local moon=sp+a[6]
        local direct=(r[6][1]+r[6][2]*moon)*pierce
        local burn=(r[5][1]+r[5][2]*moon)*duration/r[5][3]*(1+pct("Genesis"))
        local moonfire=attack(r[1],(direct+burn)*(1+pct("Moon and Stars")),duration,r[2],0,true)
        moonfire.dot,moonfire.period=duration,r[5][3]
        moonfire.direct=direct/(direct+burn)
        s.moonfire=moonfire
        moonfire.crit=moonfire.crit+pct("Moon and Stars")
        moonfire.bonus=.5+.1*rank("Vengeance")
        moonfire.cost=moonfire.cost*(1+pct("Moonglow"))
        if rank("Insect Swarm")>0 then
            local insect=ranks[24977]
            local tick=insect[5]
            local swarmDuration=insect[4]+tick[3]*rank("Nature's Splendor")
            if ranged then swarmDuration=swarmDuration+(ranged.swarmSeconds or 0) end
            local amount=(tick[1]+tick[2]*(sp+a[10]))*swarmDuration/tick[3]*(1+pct("Genesis"))
            local swarm=attack(insect[1],amount,swarmDuration,insect[2],0,true)
            swarm.dot,swarm.period,swarm.direct=swarmDuration,tick[3],0
            swarm.cost=swarm.cost*(1+pct("Moonglow"))
            swarm.bonus=moonfire.bonus
        end
        local star=spell(c.bookStarfire and 25298 or 9876,6,0,cast+talentValue("Eclipse",2)/1000)
        local wrath=spell(9912,10,0,cast)
        for _,d in ipairs(s.actions) do
            if not d.passive then
                d.amount=d.amount*(1+.1*form)
                if s.grace then
                    d.graceLock=max(d.cast,1.35/haste)/1.1
                    d.graceTrigger=d.direct~=0
                end
                -- Omen rolls on landed spells using their unhasted cast
                -- times. Instants use 1.5 seconds. Moonkin doubles the rate.
                d.omen=2*(1+form)*(d.cast>0 and d.cast*haste or 1.5)/60
                d.focus=true
                s.omenICD=10-5*form
            end
        end
        -- With no Eclipse aura registered, the Go APL falls back to
        -- unconditional Starfire. Otherwise Wrath grants charges on hit.
        if rank("Eclipse")>0 then
            star.eclipse=true
            wrath.charges,wrath.star=talentValue("Eclipse",3),star
        end
        wrath.travel=20/20
        s.balanceWrath=wrath
        wrath.crit=wrath.crit+pct("Eclipse",5)
        star.bonus,wrath.bonus=.5+.1*rank("Vengeance"),.5+.1*rank("Vengeance")
        star.cost=star.cost*(1+pct("Moonglow"))
        wrath.cost=wrath.cost*(1+pct("Moonglow"))*(1+pct("Starlight Wrath",2))
    elseif cat then
        ns.CatRotation(s,c,attack,swing,ap,physical,talentValue)
        if s.shift then
            local flat=s.relic and s.relic.shiftDiscount or 0
            s.shiftCost=floor((manaCost(ranks[1322605][2])-flat)*(1+pct("Natural Shapeshifter")))
            s.catMana=b.Mana+15*int-280+a[30]
            s.catRegen=a[31]/5+raid("mana",58)+party("mana",17)
            s.catSpirit=spiritRegen
            s.catInnervate=5*(spiritRegen+a[31]/5)-a[31]/5
            s.catCasting=spiritRegen*rank("Reflection")/6
        end
        s.omenICD=10
        s.prepullClearcasting=c.prepullClearcasting
        local tear=1+pct("Rend and Tear")
        -- Windfury Totem hears a paw like any other main hand. Use the
        -- totem's strike rather than creating another auto attack.
        local wf,rip
        if s.windfury then
            wf=passive("Windfury",swing+246*speed/14,181)
            wf.trigger=true
            s.windICD=.1
        end
        local aura=max(0,meleeCrit-b.PhysicalCritPercent/100-agi*b.CritPerAgiMaxLevel)
        local suppressed=max(0,meleeCrit-.03-min(.018,aura))
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if i==1 or not d.passive or d==wf then
                -- Omen rolls on landed paw strikes and specials. A free cast
                -- consumes the charge before that hit can grant the next one.
                if d~=wf then d.omen,d.focus=2/60,not d.passive end
                local gift=not d.dot and raid("arthas",8)*physical or 0
                -- The live preset assumes an external bleed. Otherwise
                -- only Rake's first hit, Bite, Shred and Claw can precede
                -- a bleed. The periodic hits see their own active effect.
                if c.assumeBleed==false and tear>1 and not d.passive then
                    if d.rakeTick then d.initialPenalty=(1-3*d.rakeTick)*(1-1/tear)
                    elseif not d.dot then d.unbled=(d.amount/tear+gift)/(d.amount+gift) end
                end
                d.amount=d.amount+gift
                d.crit=suppressed*(d.passive and 1 or 1-d.miss)
                if wf and d~=wf then d.wind=#s.actions end
            end
            if name=="Rip" then rip=d end
            if name=="Ferocious Bite" and rip then
                -- Adaptive APL pools energy and checks remaining Rip time
                -- before spending the same combo points on a midfight Bite.
                d.rip=rip
                local frenzy=rank("Blood Frenzy")
                d.reserve=(frenzy==2 and 65 or frenzy==1 and 85 or 75)-d.cost
            end
        end
    elseif class=="ROGUE" then
        -- Match the selected UI build's poison hands. The raw Go test
        -- requests Instant on the main hand for all talent combinations.
        s.deadlyMain=c.deadlyMain
        if s.deadlyMain==nil then
            s.deadlyMain=rank("Mutilate")+rank("Venom")+rank("Seal Fate")==0
        end
        if not dual then
            if s.deadlyMain then s.instantPoison=nil else s.deadlyPoison=nil end
        end
        s.rogueMiss=max(0,missBase)
        ns.PreparePoisons(s,c,ap,spellCrit,hit+(a[49]+a[53])/100,omit)
        ns.RogueRotation(s,c,attack,swing,dual and s.actions[2].amount/physical,ap,
            main[4]==2,dual and main[4]==2 and off[4]==2,off and off[6],physical)
    elseif bear then
        local tank=s.bear
        local tear=1+pct("Rend and Tear")
        s.omenICD=10
        -- Cast Barkskin on cooldown and Frenzied Regeneration once.
        local barkCD=60-((s.setCounts[2113] or 0)>=5 and ns.GrovekeeperBarkskinReduction or 0)
        tank.bark=attack("Barkskin",0,barkCD,0,0,true)
        tank.heal=attack("Frenzied Regeneration",0,180,0,0,true)
        tank.bark.opener,tank.heal.opener=enemySwing,2*enemySwing
        tank.bark.miss,tank.heal.miss=0,0
        -- Cover the debuffs ourselves only when the raid does not.
        if raid("armor",1)==0 then
            attack("Faerie Fire",0,40,0,0,true).bearRetry=6
        end
        if c.preset~="raid" then
            attack("Demoralizing Roar",0,30,10,0,true).bearRetry=0
        end
        -- Ferocity (16934) covers Maul, Swipe and Primal Bite. Only
        -- Lacerate uses the rage reduction from Shredding Attacks.
        local rageDiscount=talentValue("Ferocity")/10
        if rank("Primal Bite")>0 then
            tank.bite=attack("Primal Bite",(swing+ranks[1238070][5][1])*tear,6,20+rageDiscount)
        end
        if rank("Lacerate")>0 then
            local r=ranks[1235827]
            local lacerate=attack("Lacerate",swing*r[6][1]/100*tear,0,15+talentValue("Shredding Attacks",2)/10)
            local bleed=passive("Lacerate bleed",r[5][1]*tear*(1+pct("Genesis"))/physical,r[5][3])
            bleed.bleedStacks,bleed.miss,bleed.opener=true,0,181
            lacerate.bleed,lacerate.duration=bleed,r[4]
        else
            local swipe=ranks[9908][5]
            attack("Swipe",(swipe[1]+swipe[4]*ap)*tear*(1+pct("Savage Fury")),0,20+rageDiscount)
        end
        local maul=passive("Maul",(swing+ranks[9881][5][1])*tear*(1+pct("Savage Fury")),181)
        maul.trigger,maul.cost=true,15+rageDiscount
        s.actions[1].queue=maul
        s.actions[1].threshold=maul.cost
        -- EV-0334. A Barkskin restart costs half a swing on average.
        local barks=math.ceil((180-enemySwing)/barkCD)
        s.actions[1].cd=s.actions[1].cd*(1+barks*.5*s.actions[1].cd/180)
        -- The bear paw hears Windfury Totem. Its strike is a weapon
        -- special and generates swing rage, without setting off itself.
        local wf
        if s.windfury then
            wf=passive("Windfury",swing+246*speed/14,181)
            wf.trigger,wf.rage=true,s.actions[1].rage
            tank.wind=wf
            s.windICD=.1
        end
        -- A white swing uses one roll. Specials and the separate Lacerate
        -- hit can only crit after the avoidance roll succeeds.
        -- Gift of Arthas from a consumable shares the raid aura. Outside
        -- the raid, approximate its uptime from the incoming hit rate.
        local gift=raid("arthas",8)
        if gift==0 and s.arthas and hitTaken>0 then
            local rate=.30*hitTaken/enemySwing
            gift=8*(1-(1-math.exp(-180*rate))/(180*rate))
        end
        gift=gift*physical
        local aura=max(0,meleeCrit-b.PhysicalCritPercent/100-agi*b.CritPerAgiMaxLevel)
        local suppressed=max(0,meleeCrit-.03-min(.018,aura))
        for i,d in ipairs(s.actions) do
            if not d.passive then d.lock=1.5 end
            if i==1 or not d.passive and not d.magic or d==maul or d==wf or d.bleedStacks then
                if not d.bleedStacks then
                    -- Existing doses multiply only the weapon hit. The
                    -- application takes Gift once and adds the new bleed last.
                    if d.bleed then d.stacking=d.amount/(d.amount+gift) end
                    if c.assumeBleed==false and i~=1 and d~=wf then
                        d.unbled=(d.amount/tear+gift)/(d.amount+gift)
                    end
                    d.amount=d.amount+gift
                    if wf and d~=wf then d.wind=#s.actions end
                    if rank("Blood Frenzy")>0 then d.bearFrenzy=pct("Blood Frenzy") end
                    -- Maul replaces a paw swing and can both consume and
                    -- grant Clearcasting. Tick damage cannot proc it.
                    if d~=wf then d.omen,d.focus=2*speed/60,i~=1 end
                end
                if d==maul or not d.passive and s.sources[i]~="Swipe" then d.missRefund=.8*d.cost end
                d.crit=suppressed*((i==1 or d.bleedStacks) and 1 or 1-d.miss)
            end
        end
        -- Expected incoming swings after avoidance on the raid boss.
        if raid("thorns",1)>0 and hitTaken>0 then passive("Thorns",18,enemySwing/hitTaken,true).crit=0 end
        if raid("retAura",1)>0 and hitTaken>0 then passive("Retribution Aura",20,enemySwing/hitTaken,true).crit=0 end
        -- The reactive trinket group uses Adaptive Combat Assistant once.
        -- A single landed raid boss hit breaks the shield (1291097).
        if item(13)==ns.Items[272437] or item(14)==ns.Items[272437] then
            passive("Sigmoid Revenge",100,180,true).opener=2*enemySwing
            ns.DamageIcons["Sigmoid Revenge"]=1291099
        end
    elseif hunter then
        -- Trueshot Aura (20906) grants only ranged attack power.
        local map=b.AttackPower+a[14]+str+agi+int*pct("Careful Aim")+raid("shout",115)+raid("might",112)+party("ap",185)
        if s.hunterFamily then
            s.petAP=max(map,s.petRangedAP)*.1
            map=map+s.howl
        end
        if c.rotation=="melee" then map=map+50 end -- Aspect of the Beast
        if c.race=="Orc" then map=map*(1+.1*30/180) end
        ns.HunterRotation(s,c,attack,passive,spell,rank,pct,talentValue,main,map,ap,swing,speed,haste,
            miss,meleeCrit,b.Mana,a[37],max(0,.065-s.skill*.001-expertise),dual and off,a[79],max(0,missBase+.19))
    elseif model=="Mage" then
        local rotation=ns.CasterRotation(c)
        local hybrid=rotation=="arcaneFire"
        local ffb=rotation=="ffb"
        if chest then s.restore=s.restore+(chest.mana or 0) end
        local barrage=pct("Missile Barrage")
        local missiles=c.bookMissiles and 25346 or 10274
        local fireball=c.bookFireball and 25306 or 10151
        local wrathSpell,arcaneBlast
        local function prepareBarrage()
            -- The rank 7 and 8 channels each fire their own missile rank.
            s.barrage=spell(missiles,6,181,2.5)
            -- Fixed half-second ticks, then the default 100–250 ms clip delay.
            s.barrage.cast,s.barrage.lock,s.barrage.firstTick=2.5,2.5+.175,.5
            s.barrage.amount=s.barrage.amount*5
            s.barrage.opener=181
        end
        if (hybrid or rotation=="arcane" and rank("Arcane Blast")>0) and barrage>0 then
            prepareBarrage()
        end
        local function wrath()
            local r=ranks[1326082]
            local cast=r[3]+talentValue("Accelerant")/1000
            local power=sp+a[6]+r[6][1]*s.pool/100
            local d=attack(r[1],r[5][1]+r[5][2]*power,6+cast/haste,r[2],cast,true)
            wrathSpell=d
            if s.barrage then d.barrage=barrage/2 end
        end
        local function fireBlast()
            -- Improved Fire Blast's second effect increases range in yards.
            local blast=spell(10199,7,8+talentValue("Improved Fire Blast")/1000)
            blast.crit=blast.crit+pct("Incineration")
            return blast
        end
        local fireStart,fireEnd
        if (hybrid or rotation=="arcane") and rank("Arcane Wrath")>0 then wrath() end
        if rotation=="fire" or hybrid or ffb then
            -- Deep Fire refreshes Arcane Blast before its 18 second expiry.
            if not ffb and rank("Arcane Blast")>0 then
                local ab=spell(1239700,6,hybrid and 0 or ranks[400573][4])
                arcaneBlast=ab
                if not hybrid then s.fireCharge=ab end
                if not s.barrage and barrage>0 then prepareBarrage() end
                if s.barrage then ab.barrage=barrage end
            end
            fireStart=#s.actions+1
            if rank("Pyroblast")>0 and rank("Heating Up")>0 then
                -- Heating Up (400625) removes 25% of cast time per stack.
                local pyro=spell(18809,7,0,-ranks[18809][3]*.75)
                local tick=ranks[18809][6]
                pyro.burn,pyro.interval=(tick[1]+tick[2]*(sp+a[7]))*s.magicTaken,tick[3]
                if hybrid then pyro.opener=181 end
                s.pyro=pyro
            end
            local blast=fireBlast()
            s.blast=blast
            -- Deep Fire explicitly limits the ordinary 400 ms queue to 200 ms.
            if not hybrid then blast.queueWindow=ffb and .4 or .2 end
            local scorch=spell(10207,7,0)
            s.scorch,s.scorchChance=scorch,pct("Improved Scorch")
            scorch.crit=scorch.crit+pct("Incineration")
            if hybrid then
                -- Scorch is the repeatable filler in arcaneFireFill.apl.json.
                s.ball=scorch
            elseif ffb then
                local r=ranks[1237313]
                local ball=spell(1237313,a[7]>=a[8] and 7 or 8,0,talentValue("Accelerant")/1000,6)
                ball.burn,ball.interval,ball.ticks=r[7][1]*s.magicTaken,r[7][3],r[4]/r[7][3]
                ball.frost=true
                ball.bonus=.5+.1*rank("Ice Shards")
                s.ball=ball
                ns.MageFrostfire(s,pct,talentValue)
                -- Stack Improved Scorch before spending Fire Blast.
                s.actions[#s.actions-2],s.actions[#s.actions-1]=scorch,blast
                s.sources[#s.actions-2],s.sources[#s.actions-1]="Scorch","Fire Blast"
            else
                local ball=spell(fireball,7,0,talentValue("Accelerant")/1000)
                if s.barrage then ball.barrage=barrage/2 end
                local tick=ranks[fireball][6]
                ball.burn,ball.interval=tick[1]*s.magicTaken,tick[3]
                s.ball=ball
            end
            fireEnd=#s.actions
        elseif rotation=="arcane" and rank("Arcane Blast")>0 then
            s.blast=fireBlast()
            fireStart,fireEnd=#s.actions,#s.actions
            local ab=spell(1239700,6,0)
            arcaneBlast=ab
            if s.barrage then ab.barrage=barrage end
        elseif rotation=="arcane" then
            local d=spell(missiles,6,0,5)
            d.cast,d.lock,d.firstTick=5,5+.175,1
            d.amount,d.cost=d.amount*5,ranks[c.bookMissiles and 25345 or 10212][2]
        else
            ns.MageFrost(s,c,spell,attack,rank,pct,talentValue,sp+a[8],b.Mana)
        end
        if hybrid or rotation=="arcane" then
            ns.MageArcane(s,rank,haste,hybrid,arcaneBlast,wrathSpell)
        end
        if arcaneBlast then ns.MageCharges(s,int,arcaneBlast,wrathSpell,missiles,s.fireCharge and fireball) end
        if s.mage then
            -- Wisdom rolls on each landed spell, including each missile.
            s.regen=s.regen-raid("mana",58)+raid("mana",36/5+12/2+4*363/180)
            s.mage.wisdom=raid("mana",59*.5)
        end
        if c.race=="HighOrderSkyborne" then ns.MageLeyline(s,haste,spiritRegen) end
        -- Fire Blast is also cast by Arcane. Allocate Ignite after all spells.
        if fireStart then
            if rank("Combustion")>0 then s.combustion=3 end
            s.scorchChance=s.scorchChance or 0
            local ignite=pct("Ignite")
            if ignite>0 then
                s.ignite=#s.sources+1
                s.sources[s.ignite]="Ignite"
                ns.DamageIcons.Ignite=412538
            end
            for i=fireStart,fireEnd do
                local d=s.actions[i]
                d.frostfire=s.frostfire
                d.firePower=pct("Fire Power")
                d.crit=d.crit+pct("Critical Mass")
                if s.ignite then d.ignite=ignite end
            end
        end
    elseif model=="DPS Priest" then
        local pain=spell(10894,11,18+3*rank("Improved Shadow Word: Pain"))
        pain.amount,pain.dot=pain.amount*pain.cd/18,pain.cd
        -- Devouring Plague is trained. Devouring Contagion only discounts it.
        local plague=spell(19280,11,24)
        plague.cost=plague.cost*(1+pct("Devouring Contagion"))
        local blast=spell(10947,11,8-.5*rank("Improved Mind Blast"))
        blast.cd=blast.cd+blast.cast
        local death=spell(1309636,11,18)
        if rank("Early Demise")>0 then death.earlyDemise=pct("Early Demise") end
        -- Mind Flay channels three fixed ticks. Only completed ticks
        -- count when combat ends, including the Improved Mind Flay ramp.
        local flay
        if rank("Mind Flay")>0 then
            flay=spell(18807,11,0)
            flay.dot,flay.cast,flay.lock,flay.firstTick=nil,ranks[18807][4],ranks[18807][4],ranks[18807][5][3]
            flay.crit=spellCrit
            local ramp=1+pct("Improved Mind Flay")
            local total=1+ramp+ramp*ramp
            flay.amount=flay.amount*total/3
            flay.oneTick,flay.twoTicks=1/total,(1+ramp)/total
            -- Inner Focus gives a free channel. Use the base mana cost before Shadowform.
            if rank("Inner Focus")>0 then
                s.restore=(s.restore or 0)+flay.cost
                if s.matron then flay.innerFocus=true end
            end
        end
        -- Shadowform doubles the crit bonus and enables periodic critical hits.
        for _,d in ipairs(s.actions) do
            if not d.passive and rank("Shadowform")>0 then d.bonus,d.crit=1,spellCrit end
        end
        for _,d in ipairs(s.actions) do
            if not d.passive and d.cast==0 then d.amount=d.amount*(1+pct("Twin Disciplines")) end
        end
        s.weaving={chance=pct("Shadow Weaving"),flay=flay}
        s.potionAt=.25*s.pool
        for _,d in ipairs(s.actions) do
            if not d.passive then
                d.amount=d.amount*(1+.02*rank("Darkness"))*(1+.1*rank("Shadowform"))
                if d.dot then s.weaving[#s.weaving+1]=d end
                d.cost=d.cost*(1-.5*rank("Shadowform"))
            end
        end
    elseif model=="Warlock" then
        s.tap=(424+spirit)*(1+pct("Improved Life Tap")+(s.tapBonus or 0))
        resist=max(0,resist-pct("Suppression"))
        spellCrit=spellCrit+pct("Malevolence")
        local rotation=ns.CasterRotation(c)
        local demo=rotation=="demoFire" or rotation=="demoShadow"
        local active,fire,dark,sac=ns.WarlockDemonEffects(c,rotation,rank,pct)
        if sac=="Voidwalker" then s.felEnergy=.02*s.pool end
        local curse=c.preset=="raid" and 1 or 1.10
        fire,dark=fire*curse,dark*curse
        if s.spellProcs then s.itemShadow,s.itemFire,s.itemCurse=dark,fire,curse end
        if active then
            sp=sp+60*pct("Demonic Knowledge")
            ns.DemonPet(s,c,passive,sp,sp+a[7],sp+a[11],inheritedCrit,resist,a,rank,pct,int)
        end
        if bloodFury then
            sp,a[7],a[11]=sp*bloodFury,a[7]*bloodFury,a[11]*bloodFury
        end
        if demo or rotation=="destro" then
            -- Wisdom, improved Mana Spring and one Mana Tide per fight.
            s.regen=s.regen-raid("mana",58)+raid("mana",36/5+12/2+4*363/180)
            s.wisdom=raid("mana",59*.5)
        end
        haste=(1+a[19]/1000)*(1+a[62]/100)*(1+a[59]/100)*s.racialSpeed
        if demo then
            ns.Demonology(s,c,spell,sp+a[7],sp+a[11],spellCrit,rank,pct,talentValue,fire,dark)
        elseif rotation=="wrack" then
            -- The upstream aff_wrack preset sacrifices the Imp (18789).
            local power=sp+a[11]
            local mult=1+pct("Shadow Mastery")
            local bonus=.5*(1+pct("Pandemic"))
            local corr=spell(11672,11,18,talentValue("Improved Corruption")/1000)
            corr.amount=corr.amount*(1+pct("Improved Corruption",2))
            local agony=spell(11713,11,24)
            agony.amount=agony.amount*(1+pct("Improved Bane of Agony"))
            local base=ranks[11713][5]
            agony.ramp=base[1]/(base[1]+base[2]*power)
            agony.amplify=rank("Amplify Curse")>0
            local dots={corr,agony}
            if rank("Siphon Life")>0 then
                local life=spell(18881,11,30)
                dots[3]=life
            end
            local coil=spell(17926,11,120)
            coil.amount=coil.amount*mult
            local channel=spell(1316697,11,0)
            -- Forever rolls a 100–250 ms delay after a full or clipped channel.
            channel.clipMin,channel.clipRange=.100,.150
            channel.coil=coil
            channel.dots,channel.siphon=dots,pct("Soul Siphon")
            s.wrack=channel
            for i,id in ipairs({11672,11713,18881,1316697}) do
                local d=i==4 and channel or dots[i]
                if d then
                    local period=ranks[id][5][3]
                    if d~=channel then d.step=period/2 end
                    d.amount=d.amount*mult*period/d.dot
                    d.tickCrit,d.tickBonus,d.crit=spellCrit,bonus,0
                end
            end
        elseif rotation=="destro" then
            local f={keep=pct("Shadow and Flame",2),shadow=pct("Shadow and Flame",3),fire=pct("Shadow and Flame",4)}
            s.destro=f
            local start=#s.actions+1
            f.open=spell(17924,7,181,-ranks[17924][3])
            f.doom=spell(603,11,60)
            f.doom.dot=60
            f.agony=spell(11713,11,24)
            f.agony.amount=f.agony.amount*(1+pct("Improved Bane of Agony"))
            f.agony.amplify=rank("Amplify Curse")>0
            f.imm=spell(11668,7,15,talentValue("Bane")/1000,6)
            local tick=ranks[11668][5]
            f.imm.tick=(tick[1]+tick[2]*(sp+a[7]))*s.magicTaken*(1+pct("Agonizing Flames",3))
            f.imm.amount=f.imm.amount*(1+pct("Aftermath",2))
            f.corr=spell(11672,11,18,talentValue("Improved Corruption")/1000)
            f.corr.amount=f.corr.amount*(1+pct("Improved Corruption",2))
            if rank("Conflagrate")>0 then
                f.conflag=spell(18932,7,10)
                f.conflag.crit=f.conflag.crit+pct("Fire and Brimstone",2)
            end
            if rank("Shadowburn")>0 then f.burn=spell(18871,11,15,0,6) end
            f.pain=spell(17923,7,0)
            f.pain.crit=f.pain.crit+pct("Agonizing Flames")
            f.filler=spell(1293813,7,0,talentValue("Bane")/1000)
            f.bonus=ranks[1293813][6][1]/100
            f.dots={f.doom,f.agony,f.imm,f.corr}
            f.agony.base=46/(46+.133*(sp+a[11]))
            f.imm.tick=f.imm.tick*fire
            for i=start,#s.actions do
                local d=s.actions[i]
                d.dark=d==f.burn or d.dot~=nil
                d.amount=d.amount*(d.dark and dark or fire)
                if not d.dot then
                    d.cost=d.cost*(1+pct("Cataclysm"))
                    d.bonus=.5*(1+pct("Ruin"))
                    d.amount=d.amount*(1+pct("Agonizing Flames",2))
                end
            end
            for i,id in ipairs({603,11713,11668,11672}) do
                local d=f.dots[i]
                d.spacing=ranks[id][5][3]
                d.tick=d.tick or d.amount*d.spacing/ranks[id][4]
                d.tickCrit=spellCrit
                d.tickBonus=d==f.imm and d.bonus or .5*(1+pct("Pandemic"))
            end
        else
            local shadow=sp+a[11]
            local periodic=(1+pct("Shadow Mastery"))*(1+spellCrit*.5*(1+pct("Pandemic")))
            -- SM/Ruin opens with Doom, then switches to Agony when the
            -- remaining window cannot fit Doom or its application missed.
            local doom=spell(603,11,60)
            local agony=spell(11713,11,24)
            doom.doom,doom.agony=true,agony
            agony.endPhase,agony.amplify=true,rank("Amplify Curse")>0
            agony.amount=agony.amount*periodic*(1+pct("Improved Bane of Agony"))
            doom.amount=doom.amount*(1+pct("Shadow Mastery"))
            -- Pandemic covers Doom (mask word 1 bit 1). Its single
            -- periodic hit uses the same crit bonus as the other Banes.
            doom.bonus=.5*(1+pct("Pandemic"))
            local corruption=attack("Corruption",6*(57+.2*shadow)*periodic*(1+pct("Improved Corruption",2)),18,290,2+talentValue("Improved Corruption")/1000,true)
            corruption.crit,corruption.dot=0,18
            s.corruption=corruption
            if rank("Siphon Life")>0 then
                local siphon=spell(18881,11,30)
                siphon.amount=siphon.amount*periodic
                siphon.untilTime=160
            end
            local immolate=attack("Immolate",((146+.2*(sp+a[7]))*pierce+5*(52+.13*(sp+a[7])))*(1+pct("Agonizing Flames")),15,370,2+talentValue("Bane")/1000,true)
            immolate.cost=immolate.cost*(1+pct("Cataclysm"))
            immolate.dot=15
            -- Skip final refreshes too short to beat a Shadow Bolt.
            corruption.untilTime,immolate.untilTime=170,167
        end
        if s.destro then
            s.destro.initialShards=max(0,min(32,c.soulShards or 32))
            if not s.destro.demo or s.destro.fireBuild then s.destro.open.shard=true end
            if s.destro.burn then s.destro.burn.shard=true end
        else
            local d=spell(11661,11,0,talentValue("Bane")/1000)
            -- 17794 affects this caster's Shadow school only. A second
            -- Shadow Bolt crit refreshes the 12s window without stacking.
            d.vulnerability=pct("Improved Shadow Bolt")
            for i,aura in ipairs(s.actions) do
                if not aura.passive then
                    aura.amount=aura.amount*(s.sources[i]=="Immolate" and fire or dark)
                    if s.sources[i]~="Immolate" then aura.shadow=d.vulnerability end
                end
            end
            d.cost=d.cost*(1+pct("Cataclysm"))
            d.amount=d.amount*(1+pct("Shadow Mastery"))
            if s.wrack then
                s.wrack.bolt=d
            end
            if rank("Nightfall")>0 then
                s.nightfall=pct("Nightfall")
                d.tranceLock=1.5/haste
            end
            d.bonus=.5+.1*rank("Ruin")
        end
    elseif model=="Elemental" then
        -- Searing is dropped one second before the pull. A refresh needs
        -- both a free global and mana, so a drained Shaman can lose pulses.
        local summon=ranks[10438]
        local discount=1+pct("Totemic Focus")+(s.totemDiscount or 0)
        s.start=s.start-(ranks[c.bookEarth and 25361 or 10442][2]+250+2*100+summon[2])*discount
        local totem=ranks[10436][5]
        local castTime=ranks[10436][3]
        local searing=passive("Searing Totem",(totem[1]+totem[2]*(sp+a[7]))*(1+pct("Call of Flame")),castTime+.225,true)
        searing.opener,searing.bonus=castTime-1,.5+.1*rank("Elemental Fury")
        local recast=attack("Recast Searing Totem",0,summon[4],summon[2]*discount,0,true)
        recast.opener,recast.totemCast,recast.lock=summon[4]-1,true,1
        recast.summon,searing.summoned=searing,recast
        searing.firstPulse=castTime
        local cast=talentValue("Elemental Alacrity")/1000
        local chain=spell(10605,10,6,cast)
        -- Go starts the cooldown on cast completion. The single-target
        -- APL checks Chain Lightning before refreshing Flame Shock.
        chain.cd=chain.cd+chain.cast
        chain.queueWindow=.4
        table.insert(s.actions,1,table.remove(s.actions))
        table.insert(s.sources,1,table.remove(s.sources))
        local bolt=spell(15208,10,0,cast)
        -- The single-target APL holds Chain Lightning while Mastery is up.
        -- Its cast-time reduction applies to the two Lightning Bolt ranks.
        if rank("Lightning Mastery")>0 then
            bolt.masteryLock=max(1.5/haste,bolt.cast-.5/haste)
            s.masteryChain=chain
        end
        chain.bonus,bolt.bonus=.5+.1*rank("Elemental Fury"),.5+.1*rank("Elemental Fury")
        bolt.crit=bolt.crit+.05*rank("Call of Thunder")
        chain.crit=bolt.crit
        if staff and staff.boltCrit then bolt.crit=bolt.crit+staff.boltCrit end
        local low=ranks[10392]
        local cost=1-.5*rank("Call of Thunder")
        chain.cost,bolt.cost=chain.cost*cost,bolt.cost*cost
        bolt.lowCost=low[2]*cost
        local storm=ranged and ranged.lightning or 0
        chain.amount,bolt.amount=chain.amount+storm*s.magicTaken,bolt.amount+storm*s.magicTaken
        bolt.lowRatio=(low[5][1]+low[5][2]*(sp+a[10])+storm)*s.magicTaken/bolt.amount
        local mult=(1+pct("Concussion"))*(1+.5*pct("Lightning Overload"))
        chain.amount,bolt.amount=chain.amount*(1+pct("Concussion"))*(1+pct("Lightning Overload")/6),bolt.amount*mult
    elseif model=="Enhancement" then
        -- Windfury Totem can trigger alongside the weapon imbue.
        local totem=passive("Windfury Totem",swing+246*speed/14,181)
        totem.trigger=true
        totem.wind=s.actions[1].wind
        s.actions[1].totem=totem
        local fire=(1+pct("Call of Flame"))
        -- The opening Magma Totem is active at pull. Recast with two
        -- seconds left only when affordable, ahead of the shock rotation.
        local discount=1+pct("Totemic Focus")+(s.totemDiscount or 0)
        s.start=max(0,s.start-(ranks[c.bookEarth and 25361 or 10442][2]+250+100+650)*discount+4*s.regen)
        local refresh=18+talentValue("Trial by Fire",3)/1000
        local magma=attack("Magma Totem",refresh/2*(73+.033*(sp+a[7]))*fire,refresh,650*discount,0,true)
        magma.dot,magma.totemCast,magma.lock=refresh,true,1
        -- Weapon imbue 439431 has its own 1.5s ICD. Elemental Weapons
        -- multiplies the bonus AP of rank 4 (16361), not the full swing.
        local wind=s.actions[s.actions[1].wind]
        if wind then
            s.windICD=1.5
            wind.amount=2*(swing+333*(1+pct("Elemental Weapons",3))*speed/14)*physical
        end
        local nature=1+pct("Concussion")
        if rank("Stormstrike")>0 then
            local normal=s.two and 3.3 or main[4]==2 and 1.7 or 2.4
            local strike=attack("Stormstrike",swing+(normal-speed)*ap/14,8,manaCost(ranks[17364][2]))
            strike.lock=1.5
            if staff and staff.stormstrikeDamage then strike.amount=strike.amount*(1+staff.stormstrikeDamage) end
            strike.wind,strike.totem=s.actions[1].wind,totem
            s.stormstrike=strike
        end
        if rank("Maelstrom Weapon")>0 then
            -- PPM is effect 2. Landed swings, Stormstrike and both Windfury
            -- Weapon hits can proc a stack. Totem strikes cannot.
            local ppm=talentValue("Maelstrom Weapon",2)
            local bolt=spell(15208,10,181,-2.5)
            bolt.crit=bolt.crit+.05*rank("Call of Thunder")
            bolt.bonus=.5+.1*rank("Elemental Fury")
            if staff and staff.boltCrit then bolt.crit=bolt.crit+staff.boltCrit end
            bolt.opener=181
            local relic=slot==18 and replacement or c.gear[18]
            s.maelstrom=bolt
            bolt.stormCharge=s.stormstrike
            local chance=ppm*speed/60
            if relic and relic.id==272432 then
                -- EV-0344. Only instant bolts use the default 1.5s GCD.
                bolt.stackChance=ppm*.5*(bolt.cast>0 and bolt.cast or 1.5)/60
            end
            for i,d in ipairs(s.actions) do
                local name=s.sources[i]
                if name=="White" or name=="Stormstrike" or name=="Windfury" then
                    d.stackChance=chance
                    d.doubleStack=name=="Windfury"
                end
            end
            bolt.cost,bolt.amount=0,bolt.amount*nature*(1+5*pct("Maelstrom Weapon",5))*(1+.5*pct("Lightning Overload"))
        end
        -- Category 19 starts on either shock, including a miss. A landed
        -- Flame Shock also waits for its own periodic effect to expire.
        local shock=spell(10414,10,s.flameShock.shockCD)
        shock.otherShock,s.flameShock.otherShock=s.flameShock,shock
        shock.shockCD=shock.cd
        shock.bonus=.5+.1*rank("Elemental Fury")
        shock.stormCharge=s.stormstrike
        shock.amount=shock.amount*nature
        shock.cost=shock.cost*(1-.45*rank("Shamanistic Focus"))
        local nova=attack("Fire Nova",(245.5+.143*(sp+a[7]))*fire*(1+pct("Trial by Fire")),10+talentValue("Trial by Fire",2)/1000,375,0,true)
        nova.bonus,nova.fireTotem=shock.bonus,magma
        -- Elemental Devastation (30165) grants physical crit for 10s
        -- following a harmful spell crit. Average the chance of at least one.
        if rank("Elemental Devastation")>0 then
            local inactive=1
            for _,d in ipairs(s.actions) do
                if d.magic and not d.passive and d.cd>0 then
                    inactive=inactive*(1-min(1,d.crit)*(1-d.miss))^(10/d.cd)
                end
            end
            local bonus=pct("Elemental Devastation")*(1-inactive)
            for i,d in ipairs(s.actions) do
                if not d.magic and s.sources[i]~="Gear procs" and not (s.guardian and s.sources[i]==s.guardian.name) then
                    d.crit=d.crit+bonus
                end
            end
        end
    elseif model=="Protection" then
        local fury=ranks[20418][5]
        local sworn=shield and rank("Shieldsworn")>0
        local strikeCD=10-4*rank("Shieldsworn")
        local delay=.25 -- mean 150-350 ms input delay for priority spells
        local strikeRate=(1-miss)/(strikeCD+delay)
        -- Main-hand damage procs also roll on landed Holy Strikes.
        -- The generic gear action already covers the ordinary swing rate.
        for _,p in ipairs(s.procs) do
            if p.weapon and p.ppm>0 and p.damage>0 and p.icd==0 and not ns.WeaponHitProc[p.id] and not ns.LandedSpellProcs[p.id] then
                for i,name in ipairs(s.sources) do
                    if name=="Gear procs" then
                        local bonus=p.damage*p.ppm/60*speed*strikeRate
                        s.actions[i].amount=s.actions[i].amount+3*bonus*(1-resist)*(1+.5*spellCrit)
                    end
                end
            end
        end
        -- Righteous Fury at -20s, Crusader at -1.5s. Account for the
        -- five-second rule between them, then the pull's two instant casts.
        local instant=1+pct("Benediction")
        local judgeCost=manaCost(ranks[20271][2])
        local furyCost=manaCost(ranks[25780][2])*instant
        local bulwark=rank("Templar's Bulwark")>0 and ranks[1311015][2] or 0
        local spent=max(0,furyCost-18.5*s.regen-13.5*s.rest)+ranks[20308][2]*instant
        s.start=max(0,s.start-max(0,spent-1.5*s.regen)-(judgeCost+bulwark)*instant)
        -- Sanctified Judgement refunds a share of the active seal's cost,
        -- including the opening Crusader judgement and Swift Judgement.
        local sanctified=pct("Sanctified Judgement")
        if sanctified>0 then
            local fraction=pct("Sanctified Judgement",2)*instant
            s.judgementChance=sanctified
            s.crusaderReturn=ranks[20308][2]*fraction
            s.furyReturn=200*fraction
        end
        local relic=slot==18 and replacement or c.gear[18]
        local jotc=ns.Spells[20303][1][1]+(relic and relic.id==23203 and 33 or 0)
        -- Defense relative to the level 63 target. Each point adds
        -- 0.04 percentage points each to block, dodge, miss and parry.
        local defense=s.setDefense+floor(a[22])+(s.badgeDefense or 0)+talentValue("Anticipation")-15
            +((s.setCounts[2108] or 0)>=2 and ns.JusticeDefense or 0)
        -- Paladins, like Warriors, can parry and shorten the next swing.
        local parry=.05+pct("Deflection")+a[26]/1500+a[45]/100+.0004*defense+(s.itemParry or 0)
        local white=s.actions[1]
        white.cd=white.cd/(1+.24*white.cd*parry/enemySwing)
        -- When Holy Shield expires mid-GCD, wait on average half a GCD.
        -- Estimate busy time from Consecration, Strike and seal refreshes.
        local occupied=1.5*(1/(8+delay)+1/strikeCD+1/30)
        local uptime=10/(10+delay+.75*occupied)
        -- Redoubt rolls on each attack taken. Four prior swings fit
        -- strictly inside its ten-second window on the boss swing clock.
        local redoubt=pct("Redoubt")*(1-.9^4)
        local baseBlock=.05+a[23]/500+a[56]/100+.0004*defense+redoubt
        local chance=pct("Shield Specialization",2)
        local refund=s.pool*ranks[1310925][5][1]/100
        local strikeMana=sworn and refund*strikeRate*chance or 0
        -- Below full mana coverage, Shield shares the remaining pool
        -- with Consecration after seals, judgements and Holy Strike.
        local budget=s.regen+s.start/180+strikeMana-instant*(200/30+judgeCost/(10+delay-rank("Improved Judgement"))+20*strikeRate)
        if s.furyReturn then
            budget=budget+sanctified*(s.crusaderReturn/180+s.furyReturn*(1/(10+delay-rank("Improved Judgement"))+rank("Swift Judgement")/60))
        end
        local spend=240/10+565*(1+pct("Holy Conduit"))/8
        local blocks=0
        for i=1,3 do
            local income=refund*blocks*chance/(1+enemySwing*blocks*chance)
            local active=min(1,max(0,(budget+income)/spend))
            blocks=shield and (baseBlock+.30*rank("Holy Shield")*uptime*active)/enemySwing or 0
        end
        -- Reckoning also stores charges on incoming crits at 2.5 times
        -- the block proc chance. Neither channel requires a damaging hit.
        local incomingCrit=max(0,.05-.0004*defense)/enemySwing
        local reckon=(blocks+2.5*incomingCrit)*pct("Reckoning")
        local extra=reckon>0 and passive("Reckoning",swing,1/reckon)
        -- 1326084 copies the main-hand auto attack, including glances.
        if extra then
            extra.glance,extra.trigger,extra.reactive=white.glance,true,true
        end
        -- Seal of Fury hears regular, Reckoning and Windfury swings.
        -- The strike itself never triggers Fury. With Shieldsworn and a
        -- shield it also stops rolling the weapon totem.
        local sealRate=(1-miss)*(1/white.cd+reckon)
        if s.windfury then sealRate=sealRate+.2*(1-miss)*(sealRate+(sworn and 0 or strikeRate)) end
        -- The cast pays for the 30s buff. Damage follows each actual
        -- landed swing until the seal expires.
        local hitDamage=(fury[1]+fury[2]*(sp+a[9]))*(1+pct("Improved Seals"))+fury[2]*jotc/s.magicTaken
        local seal=attack("Seal of Fury",0,30,200,0,true)
        seal.offhand=false
        seal.miss,seal.crit,seal.dot,seal.bonus=0,meleeCrit,30,1
        seal.onSwing=hitDamage*s.magicTaken
        white.fury=seal
        if extra then extra.fury=seal end
        if white.wind then s.actions[white.wind].fury=seal end
        s.blockRate=blocks
        local siphon=ns.SiphonHealth[mh.id]
        if siphon then
            local rate=siphon.ppm/60*speed*sealRate
            passive("Siphon Health",siphon.damage,1/rate,true).crit=0
        end
        -- Passive item effects use the average rate. ProtectionSwing
        -- resolves actual blocks, charges and Shield Specialization.
        if shield and s.openingBlock then
            s.blockRate=blocks+s.openingBlock*s.blockWindow/(180*enemySwing)
        end
        local judge=spell(20414,9,10+delay-rank("Improved Judgement"))
        -- Fury uses ranged hit and crit. Swift Judgement has its own
        -- one-minute cooldown and consumes neither mana nor a GCD.
        judge.cost,judge.lock,judge.opener=judgeCost,0,judge.cd
        judge.seal,seal.judge=seal,judge
        s.furyJudge=judge
        judge.amount=judge.amount*(1+pct("Improved Seals"))+ranks[20414][5][2]*jotc
        judge.miss,judge.crit,judge.bonus=max(0,missBase),judgementCrit,1
        if rank("Swift Judgement")>0 then
            local swift=passive("Swift Judgement",judge.amount/s.magicTaken,60,true)
            swift.miss,swift.crit,swift.bonus=judge.miss,judge.crit,1
            swift.seal,seal.swift=seal,swift
        end
        -- Eight single-target ticks of 12 base + 27 marked damage.
        local ground=spell(20924,9,8+delay)
        ground.amount=((39+.042*(sp+a[9]))*s.magicTaken+.042*jotc)*8
        ground.dot,ground.cost=8,ground.cost*(1+pct("Holy Conduit"))
        local bonus=pct("Consecrated Ground")
        -- The target mark lasts 600 ms beyond the last tick (1280353).
        if bonus>0 then ground.markDuration=ground.dot+.6 end
        if rank("Holy Shock")>0 then
            -- The cast pays rank 20930's cost. The damage uses 25902.
            local shock=spell(25902,9,10+delay)
            shock.cost=ranks[20930][2]
            shock.amount=shock.amount+ranks[25902][5][2]*jotc
            shock.conditionalCrit=true
            if relic and relic.id==279248 then shock.crit=shock.crit+.06 end
            if bonus>0 then shock.requireGround=ground end
        end
        local holy
        if shield and rank("Holy Shield")>0 then
            holy=spell(1239570,9,10+delay,0,6)
            holy.dot,holy.shieldCast=10,true
            holy.onBlock=holy.amount+ranks[1239570][6][2]*jotc
            -- 456544 copies the rank's base damage and has the same
            -- coefficient for both the owner's power and the target debuff.
            if sworn then holy.onStrike=holy.onBlock end
            holy.amount=0
        end
        local strike=spell(10333,9,strikeCD)
        local normalized=swing+((s.two and 3.3 or 2.4)-speed)*ap/14
        -- Holy Strike halves weapon, flat and personal spell power together.
        -- The opening Crusader judgement contributes the full coefficient.
        strike.amount=ns.HolyStrikeFactor(t)*(strike.amount+normalized*s.magicTaken)+ranks[10333][5][2]*jotc
        strike.miss,strike.crit,strike.bonus=miss,meleeCrit,1
        -- EV-0155. Even a shield strike can trigger main-hand weapon procs.
        strike.weaponStrike=true
        -- A landed Shieldsworn Holy Strike has its own roll without the cooldown.
        if sworn and chance>0 then strike.strikeManaChance=chance end
        if sworn and holy then strike.shieldCopy=holy end
        if s.windfury then
            local wf=s.actions[1].wind
            if not sworn then strike.wind=wf end
            if extra then extra.wind=wf end
            s.windICD=.1
            s.actions[wf].amount=(swing+246*speed/14)*physical
        end
        -- Retaliate only against swings that were not avoided.
        -- Base miss and parry are 5% each. Paladins have 0.7% dodge
        -- plus the same per-Agility slope as their physical crit chance.
        local avoided=.107+agi*b.CritPerAgiMaxLevel+pct("Deflection")+.0012*defense+itemAvoid+raid("scorpid",.02)
        if shield or extra then
            s.protection={white=white,extra=extra,reckonChance=pct("Reckoning"),swing=enemySwing,
                crit=max(0,.05-.0004*defense),land=max(0,1-avoided),refund=refund,
                block=shield and baseBlock-redoubt or 0,redoubt=shield and pct("Redoubt") or 0,
                holy=holy,refundChance=shield and chance or 0}
        end
        passive("Retribution Aura",20+.06*(sp+a[9]),enemySwing/(1-avoided),true).crit=0
        if s.dragonMark then
            -- One raid boss hit consumes the 500 absorb. A tick requires
            -- avoiding every preceding swing. Average only surviving ticks.
            local v=s.dragonMark
            for tick=v.period,179,v.period do
                s.regen=s.regen+v.shieldMana*avoided^floor(tick/enemySwing)/180
            end
        end
        if raid("thorns",1)>0 then passive("Thorns",18,enemySwing/(1-avoided),true).crit=0 end
        if s.exorcism then
            local exo=spell(10314,9,15*(1+pct("Purifying Power",2)))
            exo.amount=exo.amount+ranks[10314][5][2]*jotc
            exo.cost=exo.cost*(1+pct("Holy Conduit"))
        end
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if d.magic and name~="Gear procs" and name~="Thorns" and name~="Siphon Health" then
                if not d.passive then d.cost=d.cost*(1+pct("Benediction")) end
                -- 1310904's spell mask omits Holy Shield and the retaliation auras.
                if d==ground or name=="Holy Shock" or name=="Exorcism" then
                    d.miss=max(0,d.miss-pct("Divine Precision"))
                end
                if bonus>0 then d.ground,d.groundBonus=ground,bonus end
            end
        end
    elseif class=="WARRIOR" then
        local prot=model=="Prot Warrior"
        if rank("Unbridled Wrath")>0 then s.wrathChance=pct("Unbridled Wrath") end
        local fury2h=warriorRotation=="fury2h"
        -- Fury dances to Battle Stance for these strikes. They lose Berserker
        -- crit, and leaving keeps only the Tactical Mastery rage.
        local function weave(d,maxRage)
            if arms or prot then return end
            d.stanceCap=10+talentValue("Improved Tactical Mastery")
            d.crit,d.maxRage=max(0,d.crit-.03),maxRage
        end
        local function rend()
            local d=attack("Rend",(21+.02*ap)*7*(1+pct("Improved Rend"))*s.damageBonus/physical,21,10)
            d.dot=21
            if prot then d.delay=s.shieldSlam return end
            d.untilTime,s.rend=144,d
            -- Arms can refresh one global early. Fury enters Battle
            -- Stance for an expired Rend, or refreshes while already in it.
            if warriorRotation=="fury" then s.refreshRend=d
            elseif arms then d.cd=d.dot-1.5 end
            weave(d,fury2h and 30 or 35)
        end
        if prot then
            local incoming=s.clapSwing
            -- With a shield the gaps between cooldowns cover shouts.
            if shield then s.regen=s.regen-10/5.25-(10+talentValue("Focused Rage")/10)/45-10/120 end
            -- Revenge has priority over Shield Slam. Without Shield Block,
            -- wait for a dodge or parry plus half the five-second cooldown.
            local interval=shield and 5 or 2.5+incoming/s.avoidance
            local revenge=ranks[c.bookRevenge and 25288 or 11601][5]
            attack("Revenge",(revenge[1]+(s.revengeBonus or 0)+revenge[4]*ap)*(1+pct("Improved Revenge")),interval,5)
            if shield and rank("Shield Slam")>0 then
                local block=floor(a[24]+max(0,str*.05-1))
                s.shieldSlam=attack("Shield Slam",ranks[23925][6][1]+2*block,6,20)
            end
            local clap=attack("Thunder Clap",103+.07*ap,20,20+talentValue("Improved Thunder Clap")/10)
            clap.miss,clap.crit,clap.bonus=resist,spellCrit,.5
            if not shield then
                -- Without Shield Block, shouts compete with the Sunder
                -- filler for globals. Refresh six and ten seconds early.
                local demo=attack("Demoralizing Shout",0,45-6,10)
                demo.opener,demo.miss,demo.crit,demo.retryMiss=9,resist,0,true
                local shout=attack("Battle Shout",0,180,10-talentValue("Focused Rage")/10)
                shout.opener,shout.miss,shout.crit=180-5-10,0,0
            end
            -- The off-hand timer gates Rend. Dual wield also enables the
            -- fallback Sunder cast whenever no higher priority action is ready.
            if dual then rend() end
            local sunder=attack("Sunder Armor",0,dual and 0 or 7,15+talentValue("Improved Sunder Armor")/10)
            sunder.delay=s.shieldSlam
            if not dual and (shield or rank("Shield Slam")==0) then rend() end
            if s.bossHit>0 then
                local counter=passive("Retaliation",swing,incoming/s.bossHit)
                counter.opener,counter.untilTime=incoming,15
            end
        else
            -- Fury APL. Fill the five Sunder stacks before spending on
            -- damage and leave the aura alone until it expires.
            s.fury=true
            if s.sunderScale then
                s.sunder=attack("Sunder Armor",0,0,15)
            end
            local normalized=swing+((s.two and 3.3 or main[4]==2 and 1.7 or 2.4)-speed)*ap/14
            if rank("Improved Overpower")>0 then
                local overpower=attack("Overpower",normalized+35,5,5)
                weave(overpower,fury2h and 70 or 35)
                overpower.crit=overpower.crit+pct("Improved Overpower")
                overpower.miss=max(0,miss-dodge)
                s.overpower=overpower
            end
            local function spearing()
                -- Double damage to Dragonkin, Giants and mounted targets (EV-0335).
                local share=(s.mob==3 or s.mob==5 or s.mounted) and 1.5 or .75
                local spear=attack("Spearing Strike",normalized*share,15,0)
                -- EV-0305 grants rage on cast, including misses and dodges.
                spear.returnPower,spear.missRefund=15,15
                if not arms then spear.untilTime=144 end
                weave(spear,warriorRotation=="fury" and 35 or nil)
                return spear
            end
            local giant=s.mob==3 or s.mob==5
            local spear,whirlwind,mortal
            if not arms and rank("Spearing Strike")>0 then
                spear=spearing()
                -- Fury 2H only switches for the double-damage targets. A
                -- separate cast is allowed while already in Battle Stance.
                if fury2h and not giant then
                    spear.battleOnly=true
                    s.battleSpear=spear
                end
            end
            if not arms then
                -- The Arms list saves Whirlwind for several targets.
                local whirl=normalized+(dual and s.actions[2].amount/physical or 0)
                whirlwind=attack("Whirlwind",whirl*(1+pct("Improved Whirlwind",2)),10+talentValue("Improved Whirlwind")/1000,(s.setCounts[474] or 0)>=5 and 22 or 25)
            end
            -- The Arms APL moves Improved Slam ahead of Mortal Strike. The
            -- untalented version is a filler just after a main-hand swing.
            local function slam(improved)
                local r=ns.SlamRank
                ns.DamageIcons.Slam=r.id
                local cast=r.cast+talentValue("Improved Slam")/1000
                local d=attack("Slam",swing+r.bonus,r.cd+talentValue("Improved Slam",3)/1000,r.cost,cast)
                if improved then
                    d.executeRage=30
                else
                    d.untilTime,d.afterSwing=144,true
                    d.restarts=dual and s.actions[2]
                end
            end
            if arms and rank("Improved Slam")>0 then slam(true) end
            if arms and rank("Mortal Strike")>0 then mortal=attack("Mortal Strike",1.5*(normalized+ranks[21553][6][1]),6,30) end
            local execute=attack("Execute",ranks[20662][5][1],0,15+talentValue("Improved Execute")/10)
            execute.execute=15*physical
            if not arms and rank("Bloodthirst")>0 then
                s.bloodthirst=attack("Bloodthirst",ranks[23894][5][1]+ap*.45,6,30)
            end
            if warriorRotation=="fury" then
                -- Delay Check reserves a full global for both cooldowns.
                s.queueWait=whirlwind
                if spear then spear.waitFor=whirlwind end
                if s.overpower then s.overpower.yieldTo=execute end
            end
            rend()
            if arms and rank("Improved Slam")==0 then slam(false) end
            if arms and rank("Spearing Strike")>0 then spearing() end
            if s.windfury then
                ns.DamageIcons.Hamstring=7373
                local gloves=s.classGloves and s.classGloves.hamstring or 0
                local neck=s.classNeck and s.classNeck.hamstring or 0
                local filler=attack("Hamstring",45,0,10-gloves-neck)
                filler.untilTime=144
                filler.waitFor=mortal or s.queueWait
            end
            if rank("Reckless Swings")>0 then
                s.reckless=attack("Reckless Swings",0,15,0)
                s.reckless.opener=13.5
                s.reckless.miss,s.reckless.crit=0,0
                if arms then s.reckless.belowRage=30
                elseif not fury2h then s.reckless.untilTime=144 end
            end
        end
        -- No manual is selected on the live Rotation tab by default.
        local trained=not c.bookHeroic
        local heroic=passive("Heroic Strike",swing+ranks[trained and 11567 or 25286][5][1],181)
        heroic.trigger,heroic.cost=true,15-rank("Improved Heroic Strike")+talentValue("Focused Rage")/10
        heroic.missRefund=.8*heroic.cost
        heroic.bonus=heroic.bonus+pct("Impale")
        s.actions[1].queue=heroic
        s.actions[1].threshold=prot and 20+.25*s.regen or arms and 80 or fury2h and 70 or 35
        s.executeQueue=arms and math.huge or fury2h and 70 or 60
        if s.ragePotion then s.potionAt=arms and 15 or 30 end
    else error("Unknown damage model") end
    if s.ravager and (hunter or melee) then
        local r=s.ravager
        r.tick=passive("Bladestorm",(r.weapon or swing)+r.bonus,r.interval)
        r.tick.trigger=true
        ns.DamageIcons.Bladestorm=9632
        for i,name in ipairs(s.sources) do
            if name=="White" or name=="Melee" then r.auto=s.actions[i] end
        end
        r.tick.miss=r.auto.miss
    end
    -- Windfury Totem hears main hand hits and melee specials, including Shank.
    -- Off-hand white swings and periodic effects cannot trigger it.
    if model=="Protection" or model=="Enhancement" then
        local gift=raid("arthas",8)*physical
        for i,name in ipairs(s.sources) do
            if name=="White" or name=="Windfury" or name=="Reckoning" or name=="Stormstrike" or name=="Windfury Totem" then
                local hits=name=="Windfury" and model=="Enhancement" and 2 or 1
                s.actions[i].amount=s.actions[i].amount+gift*hits
            end
        end
    end
    if usesTotem then
        local wf,white
        for i,name in ipairs(s.sources) do
            if name=="Windfury" then wf=i elseif name=="White" then white=s.actions[i] end
        end
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if d.amount>0 and not d.dot and name~="Gear procs" then
                -- Gift of Arthas is applied before armor in spell_result.go.
                d.amount=d.amount+raid("arthas",8)*physical*(d.mutilate and 2 or 1)
                if name~="Off hand" and name~="Windfury" and name~="Thunder Clap" and name~="Shield Slam" then d.wind=wf end
            elseif class=="WARRIOR" and (name=="Sunder Armor" or name=="Rend") then
                -- EV-0008. Zero-damage melee applications roll the totem.
                d.wind=wf
            elseif d==s.mark or d==s.garrote or d==s.rupture then
                -- The landed application can roll Windfury even with no
                -- initial damage. Neither its periodic ticks nor Slice can.
                d.wind=wf
            end
        end
        if wf then
            s.windICD=.1
            s.actions[wf].rage=white.rage
            if s.mark then s.mark.windfury=s.actions[wf] end
        end
    end
    if model=="Prot Warrior" and s.bossHit>0 then
        local period=s.clapSwing/s.bossHit
        if raid("thorns",1)>0 then passive("Thorns",18,period,true).crit=0 end
        if raid("retAura",1)>0 then passive("Retribution Aura",20,period,true).crit=0 end
    end
    -- Category 24 shares a one-minute cooldown. Only melee visits bring
    -- Hunters into Sapper range. Effect 2 hits the user and gives no rage.
    local sapper=s.sapper and ns.CanUseSapper(c) and (not hunter or s.hunter.main)
    if sapper then
        passive("Goblin Sapper Charge",600,300,true)
    end
    if s.dynamite or s.ezThro then
        local name=s.ezThro and "Ez-Thro Dynamite II" or "SAF-T Clever Dynamite"
        local bomb=passive(name,s.ezThro and 250 or 400,60,true)
        bomb.opener=sapper and 61 or 1
        ns.DamageIcons[name]=s.ezThro and 23000 or 1269282
    end
    for i,d in ipairs(s.actions) do
        if hunter and d~=s.hunter.mark and not d.passive and not d.hunterMelee then
            d.bonus=d.bonus+pct("Mortal Shots")
            d.cost=d.cost*(1+pct("Efficiency"))
            if d.lowCost then d.lowCost=d.lowCost*(1+pct("Efficiency")) end
        elseif class=="WARRIOR" and not d.passive then
            -- Melee haste leaves casts and the global cooldown alone.
            d.cast=d.cast*castSpeed
            if s.sources[i]=="Slam" then d.cooldownAfterCast=true end
            d.lock=s.sources[i]=="Slam" and ns.SlamRank.cast+talentValue("Improved Slam",2)/1000 or 1.5
            d.bonus=d.bonus+pct("Impale")
            d.cost=max(0,d.cost+talentValue("Focused Rage")/10)
            if model=="Prot Warrior" then
                local name=s.sources[i]
                if name=="Shield Slam" or name=="Revenge" or name=="Rend" or name=="Sunder Armor" then d.missRefund=.8*d.cost end
            end
        elseif class=="DRUID" then
            d.amount=d.amount*(1+pct("Naturalist",2))
            if (cat or bear) and (not d.passive or d.trigger or d.bleedStacks) and not (bear and d==s.bear.wind) then
                d.bonus=d.bonus+pct("Natural Instinct")
            end
        elseif not d.passive and class=="MAGE" then
            if s.sources[i]=="Arcane Missiles" then d.missiles=true end
            local instability=pct("Arcane Instability")
            d.crit=d.crit+instability
            -- Incineration's mask also includes Arcane Blast and Ice Lance.
            if s.sources[i]=="Arcane Blast" or s.sources[i]=="Ice Lance" then
                d.crit=d.crit+pct("Incineration")
            end
            d.amount=d.amount*(1+instability)
            if d.burn then d.burn=d.burn*(1+instability) end
            if s.sources[i]=="Arcane Missiles" or s.sources[i]=="Arcane Blast" or s.sources[i]=="Arcane Wrath" then
                d.crit=d.crit+pct("Arcane Impact")
                d.bonus=d.bonus*(1+pct("Arcane Mind",2))
            end
            -- Aura 24544's spell mask includes Missiles but excludes Blast.
            -- Average the joint crit chance and damage over the active window.
            if s.sources[i]=="Arcane Missiles" then
                for slotIndex=13,14 do
                    local charm=casterItem(slotIndex)
                    if charm and charm.arcaneCrit then
                        local uptime=charm.duration/charm.cooldown
                        local boosted=min(1,d.crit+charm.arcaneCrit)
                        d.crit=d.crit+(boosted-d.crit)*uptime
                        d.bonus=d.bonus+charm.arcaneBonus*uptime*boosted/d.crit
                    end
                end
            end
            -- Eureka! (1259817) lasts 8s with two uses in 180s.
            local eureka=c.race=="Gnome" and .1*16/180 or 0
            d.amount=d.amount*(1+eureka)
            if d.burn then d.burn=d.burn*(1+eureka) end
            -- Clearcasting is triggered by hits. Misses cannot grant it.
            -- Master of Elements refunds base cost on Fire and Frost crits.
            if d.firePower or d.frost then d.refund=d.cost*pct("Master of Elements") end
            if d.frost then d.cost=d.cost*(1+pct("Frost Channeling")) end
            if not s.mage then
                d.cost=d.cost*(1-.02*rank("Arcane Concentration")*(1-d.miss))
            end
            d.cost=d.cost*(1-eureka)
        elseif not d.passive and class=="SHAMAN" then
            d.focus=d.magic and not d.totemCast and rank("Elemental Focus")>0
            if d.magic and not d.totemCast then d.cost=d.cost*(1+pct("Convection")) end
            if d.lowCost then d.lowCost=d.lowCost*(1+pct("Convection")) end
            d.refund=s.water
        end
        if d.magic and not d.passive and (class=="MAGE" or class=="SHAMAN" or class=="WARLOCK" or class=="PRIEST" or model=="Balance") then
            local name=s.sources[i]
            if binary[name] then d.miss=max(0,d.miss-piercing/600) end
            if class=="MAGE" and enchant and enchant.revelation then
                -- Only landed non-crits can grant the next guaranteed crit.
                -- At steady state a charged cast cannot refresh itself.
                local normal=max(0,1-d.crit)
                local chance=enchant.revelation*normal*(1-d.miss)
                d.crit=d.crit+normal*chance/(1+chance)
            end
            if (not d.dot and not d.directScaled) or name=="Insect Swarm" or name=="Devouring Plague" then
                d.amount=d.amount*pierce
            end
        end
    end
    if s.blockProc then s.spike=(s.spike or 0)+s.blockProc end
    if shield and (model=="Protection" or model=="Prot Warrior") then
        local secondary=slot==17 and replacement or c.gear[17]
        local damage=ns.BlockDamage[secondary.id]
        if damage then
            local aegis=secondary.id==7726
            local name=aegis and "Scarlet Retribution" or "Force Reactive Disk"
            local season
            if secondary.id==278216 then
                local areas=s.areas or {}
                season=ns.BulwarkSeasons[areas[14] and 14 or areas[15] and 15 or areas[16] and 16 or 17]
                name="Bulwark of Lost Seasons · "..season.school
                ns.DamageIcons[name]=season.spell
            elseif secondary.id==286982 then
                name="Unearthed Barrier"
                if s.areas and s.areas[5] then damage=damage*2 end
            end
            if aegis then ns.DamageIcons[name]=1293539 end
            local proc=passive(name,damage,1/(s.blockRate or .2),true)
            if aegis then proc.miss,proc.crit=0,0 end
            if s.protection then
                s.protection.proc,proc.trigger,proc.reactive=proc,true,true
            end
            local variance=season and season.variance or ns.BlockVariance[secondary.id]
            if variance then
                proc.rollBase,proc.spread,proc.rollScale=damage,damage*variance,proc.amount/damage
            end
        end
    end
    if s.spike and shield and (model=="Protection" or model=="Prot Warrior") then
        local spike=passive("Shield Spike",s.spike,1/s.blockRate)
        spike.miss,spike.crit=0,0
        if s.protection then
            s.protection.spike,spike.trigger,spike.reactive=spike,true,true
        end
    end
    if s.retaliate and (bear or model=="Protection" or model=="Prot Warrior") then
        passive("Retricutioner",s.retaliate,enemySwing/hitTaken,true).crit=0
    end
    if s.castEnchant and s.castEnchant.cast then
        local e=s.castEnchant
        for _,d in ipairs(s.actions) do
            if d.magic and not d.passive then d.castProc=e.cast*e.chance*s.magicTaken end
        end
        s.castIndex=#s.sources+1
        s.sources[s.castIndex]="Dismantle"
    end
    local function fatal(d,p,hand)
        if not p then return end
        -- Fatal Wound rolls a main-hand special that can itself trigger
        -- the main-hand weapon. Sum that chain's expected landed hits.
        local landed=p.ppm*hand[6]/60*(1-miss)
        d.fatal=p.damage*physical*landed*(1+meleeCrit)/(p.weapon and 1-landed or 1)
        d.fatalArmor=s.sunderScale
        d.fatalBonus=d.fatal*ns.FatalWound[p.id]
        d.onHit=true
    end
    if hunter then
        local h=s.hunter
        local gift=raid("arthas",8)*physical*h.owner
        -- Spell 19507 scales the full attack, including the bonus damage
        -- of Aimed Shot and the ranged abilities dealing magic damage.
        local ranged=1+pct("Ranged Weapon Specialization")
        if h.bleedShare then
            h.bleed=#s.sources+1
            s.sources[h.bleed]="Lacerating Strikes"
        end
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if d.offhand then
                d.hunterHit=h
                fatal(d,s.fatalOff,off)
                if s.offEnchant or lash>0 then
                    d.ppmDamage=((s.offEnchant or 0)+lash*off[6])*max(0,1-resist)*(1+.5*spellCrit)
                    d.onHit=true
                end
            elseif name=="Melee" or name=="Raptor Strike" or name=="Windfury" or name=="Bladestorm" or (d.hunterMelee and not d.magic) then
                d.hunterHit=h
                if s.ravager and d~=s.ravager.tick then d.ravager=s.ravager end
                fatal(d,s.fatalMain,main)
                if s.mainEnchant or lash>0 then
                    d.ppmDamage=((s.mainEnchant or 0)+lash*main[6])*max(0,1-resist)*(1+.5*spellCrit)
                    d.onHit=true
                end
            elseif name=="Auto Shot" or name=="Aimed Shot" or name=="Multi-Shot" or name=="Arcane Shot" or name=="Serpent Sting" or name=="Sniper Shot" then
                d.hunterHit=h
                if lash>0 and not d.dot then
                    d.ppmDamage,d.onHit=lash*speed*max(0,1-resist)*(1+.5*spellCrit),true
                end
                d.amount=d.amount*ranged
                d.miss=max(0,ns.WeaponMiss(s.rangedSkill)-hit-(a[52]+a[64])/100)
                if d.crit>0 then d.crit=d.crit+a[65]/100 end
            end
            -- A weapon proc such as Flame Lash is the hunter's own spell.
            if d.ppmDamage then d.ppmDamage=d.ppmDamage*h.owner end
            if d.hunterHit and not d.magic then d.amount=d.amount+gift end
        end
        if s.buriza then
            -- EV-0314. A single target takes only the first spike. Its
            -- spell hit table uses ranged hit and ranged crit.
            local p=s.buriza
            local land=min(1,.83+hit+(a[52]+a[64])/100)
            local spike=p.damage*p.ppm*speed/60*land*(1+.5*s.actions[1].crit)
            local index=#s.sources+1
            s.sources[index]="Buriza-Do Spike"
            for i,d in ipairs(s.actions) do
                local name=s.sources[i]
                if name=="Auto Shot" or name=="Aimed Shot" or name=="Multi-Shot" or name=="Arcane Shot"
                    or name=="Serpent Sting" or name=="Sniper Shot" or name=="Summon Hawk" then
                    d.weaponDamage,d.weaponIndex=spike,index
                end
            end
        end
        if s.mainEnchant or s.fatalMain or lash>0 then
            s.ppmIndex=#s.sources+1
            s.sources[s.ppmIndex]="Weapon effects"
        end
    end
    if melee then
        local special=class=="ROGUE" and pct("Hack and Slash",3) or 0
        local function sword(w) return w and (w[4]==1 or w[4]==9) end
        if special>0 and (sword(main) or dual and sword(off)) then
            s.procs[#s.procs+1]={chance=special,extra=1,icd=.2,hack=true}
        end
        for _,p in ipairs(s.procs) do
            if p.extra>0 then
                s.extra=s.extra or {}
                s.extra[#s.extra+1]=p
                if p.ppm and p.ppm>0 then
                    p.offhand=not p.weapon
                    local hand=p.offhand and off or main
                    p.chance=p.ppm*hand[6]/60
                end
                p.index=#s.sources+1
                s.sources[p.index]=p.hack and "Hack and Slash" or p.id==11684 and "Ironfoe" or p.id==871 and "Flurry Axe" or p.id==17705 and "Thrash" or "Hand of Justice"
            end
        end
        local storm=class=="ROGUE" and (s.setCounts[142] or 0)>=2
        if storm and s.setCounts[142]>=3 then s.revitalizeSeed=0 end
        if storm or lash+sky>0 or s.mainEnchant or s.offEnchant or s.fatalMain or s.fatalOff then
            s.ppmIndex=#s.sources+1
            s.sources[s.ppmIndex]="Weapon effects"
        end
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if name=="White" then s.white=d end
            -- Fury's 20418 rolls a main-hand weapon proc on each hit.
            if d.onSwing and s.mainEnchant then
                d.sealWeapon=s.mainEnchant*max(0,1-resist)*(1+.5*spellCrit)
            end
            local application=d.weaponStrike or d==s.mark or d==s.garrote or d==s.rupture
                or class=="WARRIOR" and (name=="Sunder Armor" or name=="Rend")
            if application or not d.magic and d.amount>0 and not d.dot and not d.bleedStacks and name~="Gear procs"
                and name~="Shield Spike" and name~="Shield Slam" and name~="Thunder Clap"
                and not (s.guardian and name==s.guardian.name) then
                local oh=name=="Off hand" or name=="Shank"
                local hand=oh and off or main
                if class=="ROGUE" and not application and (hand[4]==2 or hand[4]==3) then
                    d.crit=d.crit+pct("Hack and Slash")
                end
                d.offhand,d.sword=oh,sword(hand)
                if class=="ROGUE" and s.chili then d.chiliChance=d.mutilate and 1-.95^2 or .05 end
                if s.ravager and not oh and d~=s.ravager.tick then d.ravager=s.ravager end
                if s.ppmIndex then
                    local enchant=oh and (s.offEnchant or 0) or (s.mainEnchant or 0)
                    local proc=(d.doubleStack and 2 or 1)*((lash+(oh and 0 or sky))*hand[6]+enchant)
                    if d.mutilate then proc=proc+lash*off[6]+(s.offEnchant or 0) end
                    if storm then
                        -- Stormshroud's 18979 and 23863 both roll per
                        -- landed melee hit, including each Mutilate hand.
                        local hits=d.mutilate and 2 or 1
                        proc=proc+.10*ns.Ranks[18980][5][1]*hits*s.magicTaken
                        if s.revitalizeSeed then d.revitalize=hits end
                    end
                    d.ppmDamage=proc*max(0,1-resist)*(1+.5*spellCrit)
                end
                d.onHit=s.extra or s.poisons or d.ppmDamage
                if oh then fatal(d,s.fatalOff,hand) else fatal(d,s.fatalMain,hand) end
            end
        end
    end
    if s.poisons then
        local n=#s.sources
        s.sources[n+1],s.sources[n+2]="Instant Poison","Deadly Poison"
        s.poisons.instantIndex,s.poisons.deadlyIndex=n+1,n+2
    end
    ns.DungeonActions(s,c)
    ns.TierOneActions(s,c)
    ns.OtherSetActions(s,c)
    ns.ClassSetActions(s,c)
    ns.CasterSetActions(s,c)
    ns.RelicActions(s,c)
    if model=="Enhancement" then
        -- Stormstrike and Windfury can refresh Flurry. Estimate their
        -- frequency after the Spiritcaller's Rage cooldown adjustment.
        local white=s.actions[1]
        local base=white.cd/(1+.3*rank("Rage of the Farseer")*25/180)
        local flurry=pct("Flurry")
        -- Faster swings leave less time for Stormstrikes per charge.
        local period=base
        for i=1,4 do
            local strikes=1+(s.stormstrike and period/s.stormstrike.cd or 0)
            local rolls=3*strikes*(1+.2*(1-white.miss)*(white.wind and 3 or 1))
            local uptime=1-(1-min(white.crit,1))^rolls
            period=base/(1+uptime*flurry)
        end
        white.cd=period
        -- Improved Stormstrike (1238931) rolls on cast and lasts 15s.
        -- A second cast can refresh it before the first buff expires.
        if s.stormstrike and rank("Improved Stormstrike")>0 then
            local p=pct("Improved Stormstrike")
            local overlap=min(1,15/s.stormstrike.cd-1)
            local gain=min(s.rest,.5*spiritRegen)*(p+overlap*(1-p)*p)
            s.regen,s.rest=s.regen+gain,s.rest-gain
        end
    end
    ns.UseActions(s)
    s.dodgeFloor=dodge
    if s.lacerations then
        -- Only melee strikes apply the debuff. Ranged physical shots
        -- benefit from it, while periodic bleeds and Holy hits do not.
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if not d.magic and not d.dot and d.amount>0 and name~="Gear procs" then
                d.laceration=s.lacerations.armor or physical
                d.lacerationHits=(not hunter or d.offhand or name=="Melee" or name=="Raptor Strike" or name=="Windfury" or d.hunterMelee and not d.magic) and 1 or 0
            end
        end
    end
    if class=="WARRIOR" then
        if rank("Flurry")>0 then
            s.flurry=1+pct("Flurry")
            s.offSwing=dual and s.actions[2] or nil
        end
        local share=pct("Deep Wounds")
        if share>0 then
            s.wounds=#s.sources+1
            s.sources[s.wounds]="Deep Wounds"
            ns.DamageIcons["Deep Wounds"]=412609
        end
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            local swing=d.rage or name=="Heroic Strike"
            d.conditionalCrit=not d.passive or name=="Heroic Strike" or name=="Windfury"
            d.feedsRage=(s.reckless or s.wrathChance) and swing
            if s.flurry and not d.magic and not d.dot and d.amount>0 and name~="Gear procs" then
                d.flurry,d.usesFlurry=true,swing and name~="Windfury"
            end
            if s.fury then
                if s.sunderScale and not d.dot and not d.magic and d.amount>0 and name~="Gear procs" then
                    d.armorScale=s.sunderScale
                end
                -- EV-0056. Windfury generates swing rage but counts as a
                -- main-hand special, so it cannot open Bloodthrill.
                if (name=="White" or name=="Weaponmaster" or name=="Heroic Strike") and s.rend then d.thrill=pct("Bloodthrill") end
                if d.amount>0 and not d.magic and not d.dot and name~="Gear procs" and name~="Weaponmaster" and (d.offhand and off or main)[4]==9 then
                    d.extraChance=s.extraSwing and pct("Weaponmaster",3)
                end
                if name=="Rend" or name=="Hamstring" or name=="Bloodthirst" or name=="Overpower" or name=="Sunder Armor" or name=="Mortal Strike" or name=="Slam" then
                    d.missRefund=.8*d.cost
                end
                if not d.magic and name~="Gear procs" and name~="Overpower" then d.dodgeAt=d.miss-dodge end
            end
            if share>0 and d.amount>0 and not d.dot and not d.magic and name~="Gear procs" and name~="Shield Spike" then
                local hand=d.offhand and off or main
                d.wound=share*((hand[7]+hand[8])/2+(d.offhand and a[79] or s.mainBonus or 0))
            end
        end
    end
    ns.EquipmentActions(s,c)
    if s.spellProcs and not hunter then
        -- EV-0321 and EV-0328. Price one roll per landed cast including
        -- DoT applications. Leech is estimated at its full tick duration.
        local index=#s.sources+1
        local caster=model=="Balance" or model=="DPS Priest" or model=="Warlock" or model=="Mage"
        if caster then
            local itemMiss=max(0,.17-hit-(a[49]+a[53])/100-pct("Suppression"))
            local itemCrit=spellCrit-pct("Malevolence")+pct("Arcane Instability")
            ns.PrepareCasterItems(s,c,rank,pct,itemMiss,itemCrit,piercing,pierce)
        else
            s.sources[index]=#s.spellProcs==1 and ns.LandedSpellProcs[s.spellProcs[1].id] or "Spell effects"
        end
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if d.magic and not d.passive and d.amount>0 and name~="Consecration" then
                -- Each missile is a separate cast, unlike a channel pulse.
                local casts=name=="Arcane Missiles" and 5 or 1
                -- Mind Flay and Wrack land once at the start; their ticks
                -- do not roll. Price the instant landing at the 1.5 s floor.
                local channel=d==s.wrack or name=="Mind Flay"
                local seconds=channel and 1.5 or max(1.5,d.cast/casts)
                local amount=0
                for _,p in ipairs(s.spellProcs) do
                    local chance=p.ppm>0 and min(1,p.ppm*seconds/60) or channel and 0 or p.chance
                    -- Engulfing Shadows (EV-0025) rolls on landed spells.
                    -- Enhancement spends much of the fight in melee. Fire
                    -- Nova's triggered hit and Magma pulses cannot proc it.
                    if model=="Enhancement" and p.id==17780 then
                        if d.totemCast or name=="Fire Nova" then chance=0
                        else d.returnPower=(d.returnPower or 0)+ns.CasterEffects[p.id].manaPerProc*chance end
                    end
                    local factor=p.itemFactor or (p.duration>0 and 1 or (1-resist)*(1+.5*spellCrit))
                    local damage=p.damage*chance*factor
                    if caster and chance>0 then
                        d.channelProc=channel
                        d.itemHits=d.itemHits or {}
                        d.itemHits[#d.itemHits+1]={proc=p,damage=damage}
                        if d.missiles and p.ppm>0 then d.itemStart=true end
                    end
                    amount=amount+damage*casts
                end
                if not caster or d.itemHits then d.weaponDamage,d.weaponIndex=amount,index end
            end
        end
    end
    if s.poker or s.eye or s.thorn then ns.PrepareHitEffects(s,hunter,resist,spellCrit) end
    if s.tusk or s.matron then ns.PrepareCombatProcs(s,hunter,speed,dual and off,resist,spellCrit) end
    if s.brandDamage then ns.DemonBrandSource(s) end
    if s.chili then
        -- 15852 rolls on landed melee hits. Both Windfury Weapon hits
        -- can trigger the same 10-second cooldown. 15851 has no SP scaling.
        local index=#s.sources+1
        s.chiliProc={index=index,icd=10,hit=65*s.magicTaken*(1-resist)*(1+.5*spellCrit)}
        s.sources[index]="Dragonbreath Chili"
        if model=="Enhancement" then
            local white=s.actions[1]
            white.chiliChance,white.totem.chiliChance=.05,.05
            if white.wind then s.actions[white.wind].chiliChance=1-.95^2 end
            if s.stormstrike then s.stormstrike.chiliChance=.05 end
        end
    end
    if model=="Enhancement" and (c.imbue=="Flametongue" or c.imbue=="Frostbrand") then
        -- Both roll on landed main-hand hits, including Windfury Totem.
        -- Flametongue scales with unhasted weapon speed. Frostbrand is 9 PPM.
        local fire=c.imbue=="Flametongue"
        local r=ranks[fire and 10444 or 16353]
        local effect=r[fire and 5 or 6]
        local base=effect[1]+effect[2]*(sp+a[fire and 7 or 8])
        if fire then base=base+ranks[16344][5][1]*speed/100 else base=base*min(1,9*speed/60) end
        s.imbueDamage=base*(1+pct("Elemental Weapons",2))*pierce*s.magicTaken*(1-resist)*
            (1+spellCrit*(.5+.1*rank("Elemental Fury")))
        s.imbueIndex=#s.sources+1
        s.sources[s.imbueIndex]=r[1]
        s.actions[1].imbue,s.actions[1].totem.imbue=true,true
        if s.stormstrike then s.stormstrike.imbue=true end
    end
    if s.race=="Scourge" or s.race=="Undead" or s.versus then
        local health
        if s.race=="Scourge" or s.race=="Undead" then
            local sta=floor((b.Stamina+(race.Stamina or 0)+a[2]+mark+raid("sta",70))*kings)
            health=b.Health+20+15*(sta-20)+a[29]
        end
        ns.PrepareRacials(s,c,health,max(0,.17-a[17]/1000-a[53]/100))
    end
    return ns.PrepareActions(s,180)
end

function ns.PrepareActions(s,duration)
    s.duration=duration
    s.clocks,s.priority={},{}
    if s.cat then
        local cat=s.cat
        local hybrid=cat.shred~=cat.builder and cat.frenzy==0 and s.shift
        local ferocity=hybrid and cat.bite.keepEnergy and s.relic and s.relic.rake
        local short=cat.shred~=cat.builder and cat.frenzy==0 and not ferocity and duration<=60
        local howling=hybrid and (s.shiftCD or 8)<8 and not short
        cat.biteWindow=short and 2 or 4
        cat.builderPool=howling and 70 or ferocity and 65 or 60
        cat.shiftAt=howling and 48 or 53
    end
    for i,d in ipairs(s.actions) do
        if s.sliceHaste and (s.sources[i]=="White" or s.sources[i]=="Off hand") then d.swing=true end
        d.index=i
        d.minCombo=d.spendAt or d.slice and 1 or d.finisher or (d.combo and d.combo<0 and 5) or 0
        d.maxCombo=d.limit or d.combo and d.combo>0 and 4 or 5
        d.start=d.opener or d.queued and 0 or d.trigger and 181 or d.execute and 144 or d.endPhase and 120 or 0
        d.modifies=d.charges or d.bleedStacks or d.returnPower or d.stacking or d.doom or d.execute or d.dot
        d.simple=d.passive and not d.wound and not d.refund and not d.queue and not d.untilTime
            and not d.modifies and not d.rage and not d.ground and d.cost==0
        -- Fire spells and Warrior specials roll crit after landing a hit.
        -- Fold both Go rolls into the same uniform draw.
        d.critRoll=1-d.crit*((d.firePower or d.conditionalCrit) and 1-d.miss or 1)
        d.critFactor=1+d.bonus
        d.glanceRoll=d.glance and d.miss+d.glance or 0
        if d.glance and not d.glanceFactor then
            local hand=s.sources[i]=="Off hand" and s.offSkill or s.skill
            d.glanceFactor=ns.GlanceMultiplier(hand or 0)
        end
        d.lastCast=duration-(d.firstTick or d.cast)-(d.travel or 0)
        d.need=d.cost+(d.reserve or 0)
        -- Cache which optional parts of the resolver can affect each action.
        -- Keep state changes and random rolls in event order in DamageFight.
        -- The owning spells cover fields first populated during a fight
        -- (Mage scaling, Garrote after Vanish and the opening Wraths).
        d.readyOverride=d.combatBuff or s.destro or d==s.refreshRend or s.wrack and (d==s.wrack.coil or d==s.wrack)
            or d==s.pyro or s.mage or d==s.scorch or d==s.moonfire or d==s.blast and d.frostfire
        d.readyWindow=d.eclipse or d.delay or d.fireTotem or d.requireGround or d.period or s.fury or d.slice or d.spendAt
            or d.endOnly or d.requireBleed or d==s.shank or d==s.garrote or d.poolForGarrote or d.visit or d.prey or d.raptor
        d.costEffect=d.boot or s.mage or d.focus or d.castProc or d.totemCast or d.helpful or d.innerFocus
        d.castResource=d.prey or d.manaOnCast or d==s.overpower or d==s.reckless or d.stanceCap
        d.cooldownEffect=d.cooldownAfterCast or s.ghost and d==s.garrote or d.otherShock or d.totemCast
            or d==s.pyro or d.doom or d.untilTime or d.judge or d.swift or d.markDuration or d.shieldCast
        d.castTiming=s.mage or d.graceLock or d==s.balanceWrath or d.tranceLock or d.totemCast or d==s.pyro or d.itemStart
            or s.destro or d.masteryLock or d.sharedShot or d.sequenceArcane or d.sequenceHawk
            or d.restarts~=nil or d.weave or d.sniper
        d.damageScaling=d.missiles or s.mage or s.fireCharge and d.chargeScale or d==s.stormstrike
            or d.stormCharge or d.ground or d.modifies or d.biteEnergy or d.ripPoint
            or d.finisher or s.lacerations and d.laceration
        d.critEffect=d.graceTrigger or s.weaving or d.firePower or d.ignite or d.flurry or d.wound
        d.strikeEffect=d.amplify or d.shadow or d.refund or d.combo or d.rage or d.wind or d.extraChance
            or d.bearFrenzy or d==s.rend or d.thrill
        d.hitDamage=d.hunterHit or d.autoMana or d.tuskChance or d.graveChance or d.chiliChance or d.hitEffects or d.weaponDamage
            or d.imbue or d.rakeTick or d.rake or d.ravager or d.shieldCopy or d.fury
        d.hitResource=d.armorScale or d==s.sunder or d.feedsRage or d.omen or d.totem or d.stackChance or d.strikeManaChance
        d.hitTrigger=d.onHit or d.demon or s.mark
        -- Queued strikes replace a scheduled swing and never run independently.
        if not (d.trigger and d.cost>0) then
            local list=d.passive and s.clocks or s.priority
            if d.totemCast or d==s.pyro then table.insert(list,1,d)
            elseif d==s.blast and s.ball and not s.ball.ticks then table.insert(list,s.pyro and 2 or 1,d)
            else list[#list+1]=d end
        end
    end
    if s.brandMax and s.destro and s.destro.fireBuild then
        -- Searing Pain is both the brand refresh and the last filler.
        s.priority[#s.priority+1]=s.destro.pain
    end
    if s.fireCharge then
        -- Deep Fire applies Improved Scorch before Arcane Blast or Missiles.
        -- The other Scorch row is the short gap filler before Fire Blast.
        s.scorchPriority=s.pyro and 3 or 2
        table.insert(s.priority,s.scorchPriority,s.scorch)
    end
    return s
end

-- Merge independent swing clocks with the next affordable priority action.
-- No per-event allocations. Reset all mutable state for paired replay.
local M=2147483647
-- Convert unbuffed swing work to elapsed time, splitting a swing at expiry.
local function swingDelay(work,remaining,haste)
    return work-min(work/haste,remaining)*(haste-1)
end

-- Flurry speeds up or slows down the rest of both swings in progress.
local function rescaleSwings(s,time,rate)
    local main,off=s.actions[1],s.offSwing
    main.ready=time+max(0,main.ready-time)/rate
    if off then off.ready=time+max(0,off.ready-time)/rate end
end

-- ApplyFinisher uses independent rolls for energy and combo point refunds.
local function finisher(d,seed,combo,power,pool)
    if d.relentless and d.relentless>0 then
        seed=seed*16807%M
        if seed/M<d.relentless*combo then power=min(pool,power+25) end
    end
    if d.ruthless and d.ruthless>0 then
        seed=seed*16807%M
        if seed/M<d.ruthless then return seed,1,power end
    end
    return seed,0,power
end

-- Go copies the main-hand swing immediately after a landed melee hit.
-- Use a separate stream so adding a proc preserves the paired rotation rolls.
local function extraAttacks(s,d,time,totals,damage)
    local extras=s.extra
    local seed,white=s.extraSeed,s.white
    for i=1,#extras do
        local p=extras[i]
        if time>=p.ready and (not p.hack or d.sword) and (p.offhand==nil or p.offhand==d.offhand) then
            seed=seed*16807%M
            if seed/M<p.chance then
                p.ready=time+p.icd
                for j=1,p.extra do
                    seed=seed*16807%M
                    local roll=seed/M
                    if roll>=white.miss then
                        local amount=white.amount
                        if roll<white.glanceRoll then amount=amount*white.glanceFactor
                        elseif roll>white.critRoll then amount=amount*white.critFactor end
                        damage=damage+amount
                        if totals then totals[p.index]=(totals[p.index] or 0)+amount/s.duration end
                        -- An extra white swing can contribute to the active
                        -- mark or seal. Do not recurse into another proc.
                        if s.mark then
                            local stored=ns.MarkDamage(s,white,time,amount)
                            damage=damage+stored
                            if totals then totals[s.mark.index]=(totals[s.mark.index] or 0)+stored/s.duration end
                        elseif white.fury and time<white.fury.ready then
                            local holy
                            seed,holy=ns.FuryHit(s,white.fury,time,seed,totals,s.duration)
                            damage=damage+holy
                        end
                    end
                end
            end
        end
    end
    s.extraSeed=seed
    return damage
end

-- 412609 keeps the first three-second clock and rolls the pending
-- damage into four fresh ticks. Settle lazily on crits and fight end.
local function settle(nextTick,left,tick,time)
    if left==0 or time<nextTick then return nextTick,left,0 end
    local n=min(left,1+floor((time-nextTick)/3))
    return nextTick+n*3,left-n,tick*n
end

-- Each landed application replaces its own snapshot. Pay complete ticks
-- through the refresh boundary, independently of the direct crit roll.
local function fireTicks(d,time,duration,totals)
    if not d or not d.burnStart then return 0 end
    local damage=d.snapshot*min(d.ticks or 4,floor((time-d.burnStart)/d.interval))
    if totals then totals[d.index]=(totals[d.index] or 0)+damage/duration end
    return damage
end

-- Wrack adds the midpoints of the original tick grid, including the
-- channel start and excluding its end. Never move a DoT's expiry.
local function wrackTick(w,d,at,scale,totals,duration)
    if at<w.vulnerable then scale=scale*(1+d.shadow) end
    w.seed=w.seed*16807%M
    if w.seed<d.tickCrit*M then scale=scale*(1+d.tickBonus) end
    if d==w or d==w.dots[1] then
        w.proc=w.proc*48271%M
        if w.proc<w.chance then w.trance=max(w.trance,at+10) end
    end
    local damage=d.amount*scale
    if totals then totals[d.index]=(totals[d.index] or 0)+damage/duration end
    return damage
end

local function wrackAdvance(w,stop,totals,duration)
    local sum=0
    for i=1,#w.dots do
        local d=w.dots[i]
        while d.nextTick<=stop and d.nextTick<=d.expires do
            local at=d.nextTick
            -- A new channel at this boundary gets the midpoint. Decide
            -- after the next cast is chosen, even on a back-to-back recast.
            if d.half and at==stop and stop<duration then break end
            if not d.half or (at>=w.begin and at<w.finish) then
                local scale=d.amp
                if d.ramp then
                    local age=at-d.applied
                    scale=scale*(1+d.ramp*(age<=8 and -.5 or age<=16 and 0 or .5))
                end
                sum=sum+wrackTick(w,d,at,scale,totals,duration)
            end
            d.nextTick,d.half=at+d.step,not d.half
        end
    end
    while w.nextTick<=stop and w.nextTick<=w.finish do
        local count=0
        for i=1,#w.dots do
            if w.dots[i].expires>w.nextTick then count=count+1 end
        end
        sum=sum+wrackTick(w,w,w.nextTick,1+count*w.siphon,totals,duration)
        w.nextTick=w.nextTick+1
    end
    return sum
end

local function destructionReady(s,f,d,time,duration)
    if d.shard and f.shards==0 and not (f.fireBuild and time<f.decimate) then return 181 end
    local ready=d.ready
    local left=duration-time
    if d==f.doom and left<=60 then return 181 end
    if d==f.agony and (left<=24 or time<f.doom.expires or time>=f.doom.ready and left>60) then return 181 end
    if d==f.corr and left<=18 then return 181 end
    if f.demo then return ns.DemonReady(s,f,d,time,left) end
    if d==f.conflag and time>=f.imm.expires then return 181 end
    if d==f.pain and left>=f.filler.cast+1 then return 181 end
    if d==f.filler and f.imm.expires<time+d.cast and left>d.cast then return 181 end
    if d==f.imm and ready<time+f.filler.cast and left>f.imm.cast then
        -- Refresh early only when the higher priority instants are on cooldown.
        if time>=ready or (not f.conflag or f.conflag.ready>time) and (not f.burn or f.burn.ready>time) then return time end
    end
    return ready
end

local function destructionTicks(f,stop,totals,duration)
    local sum=0
    for i=1,#f.dots do
        local d=f.dots[i]
        while d.nextTick<=stop and d.nextTick<=d.expires do
            local at=d.nextTick
            local amount=d.tick*d.amp
            if d==f.agony then
                local age=at-d.applied
                amount=amount*(1+d.base*(age<=8 and -.5 or age<=16 and 0 or .5))
            end
            if d.dark and at<f.shadowEnd then amount=amount*(1+f.shadow)
            elseif not d.dark and at<f.fireEnd then amount=amount*(1+f.fire) end
            f.seed=f.seed*16807%M
            if f.seed<d.tickCrit*M then amount=amount*(1+d.tickBonus) end
            sum=sum+amount
            if totals then totals[d.index]=(totals[d.index] or 0)+amount/duration end
            d.nextTick=at+d.spacing
        end
    end
    return sum
end

-- 15258 is a target debuff. Pain and Plague read its current stack count
-- every three seconds, including stacks gained after their application.
local function priestTicks(w,stop,totals,duration)
    local sum=0
    for i=1,#w do
        local d=w[i]
        while d.nextTick<=stop and d.nextTick<=d.expires do
            local amount=d.tickDamage*(d.nextTick<w.expires and 1+.03*w.stacks or 1)
            sum=sum+amount
            if totals then totals[d.index]=(totals[d.index] or 0)+amount/duration end
            d.nextTick=d.nextTick+3
        end
    end
    return sum
end

-- The Adaptive Bear APL checks rage when it queues Maul. A queue
-- already accepted does not need to reserve the same rage a second time.
function ns.BearCanQueue(bite,time,rage,cost)
    return rage>=cost and (not bite or bite.ready>time+1.5 or rage-cost>=bite.cost)
end

-- A missed boss swing pays nothing. A dodge can pay Natural Reaction
-- instead. Keep the incoming hit stream independent of the player's casts.
local function bearEvent(b,time,power)
    if b.drain<=time then
        power=max(0,power-10)
        b.drain=b.drain<b.drainEnd and b.drain+1 or 181
    end
    if b.incoming<=time then
        b.incoming=b.incoming+b.swing
        b.seed=b.seed*48271%M
        local roll=b.seed/M
        if roll<b.land then
            local gain=b.rage*(roll<b.crit and 2 or roll<b.crit+b.crush and 1.5 or 1)
            if time<b.bark.ready-b.bark.cd+15 then gain=gain*.8 end
            power=power+gain
        elseif roll<b.land+b.dodge then power=power+b.reaction end
    end
    b.event=min(b.incoming,b.drain)
    return min(100,power)
end

function ns.DamageFight(s,seed,totals)
    if s.tusk or s.matron or s.grave or s.chiliProc then ns.ResetCombatProcs(s,seed,s.duration) end
    if s.grace then s.grace.pending,s.grace.expires=nil,0 end
    if s.balanceWrath then s.balanceWrath.prepull=2 end
    if s.weaving then
        local state=s.weaving
        state.seed,state.stacks,state.expires=seed*69621%M,0,0
        for i=1,#state do state[i].nextTick,state[i].expires=math.huge,0 end
    end
    if s.ravager then ns.ResetRavager(s.ravager,seed) end
    local nextTick,left,tick,bleed,charges,recklessEnd=0,0,0,0,0,0
    local returnStance,retain=181,0
    local sunderStacks,sunderEnd,overpowerEnd,queued,wrathSeed=0,0,0,false,seed
    local rendEnd,rendTick=0,0
    -- Arms casts Bloodrage at -3s, then only below 30 rage. Its initial
    -- grant is included in starting rage. Seven one-second ticks remain.
    local bloodrageAt,bloodrageEnd=s.bloodrage and s.bloodrageCD-3,7
    local flurry,swingRate=0,1
    if s.reckless then charges,recklessEnd=4,6.5 end
    local burnAt,burnTick,burnLeft,ignite=0,0,0,0
    local heat,heatEnd,scorches,scorchEnd,scorchSeed=0,0,0,0,seed
    local combustion,boost=s.combustion,0
    if s.ball then s.ball.burnStart=nil end
    if s.pyro then s.pyro.burnStart,s.pyro.heatAt=nil,0 end
    if s.mage or s.frostfire then ns.MageReset(s,seed) end
    local lacerations=s.lacerations
    if lacerations then ns.ResetLacerations(lacerations,seed) end
    if s.poker then s.poker.seed,s.poker.stacks,s.poker.expires=seed*69621%M,0,0 end
    local cold,tea=s.coldBlood,s.thistleTea
    if s.autoManaSeed then s.autoManaSeed=(seed+463)*48271%M end
    local hunter=s.hunter
    if hunter then
        hunter.seed,hunter.rapidEnd,hunter.resourceEnd,hunter.preyEnd=seed*69621%M,0,0,0
        hunter.wrathEnd=0
        -- The preset varies the input delay from 150 to 350 ms.
        hunter.delay=.15+.2*(seed*48271%M)/M
        hunter.reach=(13.19-8)/7+hunter.delay
        hunter.applied,hunter.tick,hunter.manaAt,hunter.rangedAt=0,0,0,0
        hunter.arrival,hunter.departure,hunter.shot,hunter.quickEnd=0,0,-181,0
        if hunter.normal then
            -- The first weave follows Aimed Shot and the initial walk from
            -- the 25-yard pull range, stopping for each Auto Shot windup.
            hunter.pull=hunter.aimed.cast+(25-13.19)/7+2*.5/1.15+3*hunter.delay
        end
    end
    if s.boot then s.boot.expires=0 end
    if s.ghost or s.preparation then
        s.garrote.expires,s.garrote.ghostUntil,s.garrote.vanishUsed,s.prepared=0,0,false,false
    end
    if s.mark then
        s.mark.expires,s.garrote.bleedStart=0,nil
        if s.rupture then s.rupture.bleedStart=nil end
    end
    local stackCount,stackExpiry,stackSeed=0,0,seed
    local totemSeed,totemReady=seed*69621%M,0
    if s.stormstrike then s.stormstrike.expires=0 end
    if s.battleSpear then s.battleSpear.window=0 end
    local flaw,focus=false,false
    local vulnerabilityEnd,amplified=0,false
    local corruptAt,corruptLeft,tranceEnd,tranceSeed=0,0,0,seed*69621%M
    local omenReady,omenEnd=0,0
    if s.prepullClearcasting then
        -- The proc and its internal cooldown both start a GCD before pull.
        focus,omenReady,omenEnd=true,s.omenICD-1.5,15-1.5
    end
    local focusSeed=seed*48271%M
    if s.poisons then ns.ResetPoisons(s.poisons,seed) end
    if s.revitalizeSeed then s.revitalizeSeed=seed*69621%M end
    if s.extra then
        s.extraSeed=seed*48271%M
        for i=1,#s.extra do s.extra[i].ready=0 end
    end
    local masteryReady,masteryEnd,flameEnd=0,0,0
    local duration,sliceEnd,rushEnd=s.duration,0,181
    local protection=s.protection
    local blockAt,blockSeed
    if protection then
        -- Each boss opens at a random point on its swing timer.
        blockSeed=seed*48271%M
        blockAt=protection.swing*blockSeed/M
        protection.shieldEnd,protection.redoubtEnd,protection.refundAt=0,0,0
        protection.openingEnd,protection.opening=s.blockWindow or 0,s.openingBlock or 0
        if protection.extra then protection.extra.pending=0 end
    end
    local w=s.wrack
    local f=s.destro
    if s.petSpell then
        local pet=s.petSpell
        pet.mana,pet.updated,pet.cooldown=pet.pool,0,0
    end
    if s.brandMax or f and f.demo then
        s.brandCharges,s.brandSeed,s.brandEnd=0,seed*69621%M,0
        s.pendingBrand=nil
    end
    if f then
        f.fireEnd,f.shadowEnd,f.seed=0,0,seed*48271%M
        f.shards,f.refundSeed=f.initialShards,seed*69621%M
        if f.demo then
            f.pulled,f.decimate,f.decimateVisible=false,0,0
            f.precast=f.fireBuild and f.shards==0 and f.imm or f.open
            f.shadowAt=nil
        end
        for i=1,#f.dots do
            local d=f.dots[i]
            d.nextTick,d.expires=181,0
        end
    end
    if w then
        w.clipSeed=seed*40699%M
        w.seed,w.proc,w.chance=seed*48271%M,seed*69621%M,(s.nightfall or 0)*M
        w.trance,w.vulnerable,w.begin,w.finish,w.nextTick=0,0,0,0,181
        for i=1,#w.dots do
            local d=w.dots[i]
            d.nextTick,d.expires=181,0
        end
    end
    local actions=s.actions
    for i=1,#actions do
        local d=actions[i]
        d.ready=d.start
        if d.spread then d.rollSeed=seed*40699%M end
        if d.totemCast or d.markDuration then d.expires=0 end
        if d.sequenceArcane then d.second=false end
    end
    local time,gcd,power,combo,sum,wind=0,0,s.start,0,0,0
    local sealSeed=s.furyJudge and seed*69621%M
    if s.judgementChance then
        sealSeed=sealSeed*16807%M
        if sealSeed/M<s.judgementChance then power=min(s.pool,power+s.crusaderReturn) end
    end
    local mana,manaAt,spent,innervate=s.catMana,0,-5,0
    local shift,restore,gem,lastSpend=0,s.restore,s.gems and 0 or 181,-5
    local eclipse,stacks,expiry,eclipseEnd=0,0,0,0
    local waterCharges=s.water and 3 or 0
    local clocks,priority,regen=s.clocks,s.priority,s.regen
    if s.bear then
        local b=s.bear
        b.seed,b.incoming,b.event,b.drain=seed*69621%M,b.swing/2,b.swing/2,181
        regen=max(0,regen-b.income)
        queued=0 -- Adaptive Bear queues the first Maul 150ms before the pull.
    end
    local pool,rest,tap,shifting,frenzy=s.pool,s.rest,s.tap,s.shift,s.bloodFrenzy
    local potion,rune=s.potion or 181,s.rune and 0 or 181
    local potionAt=s.potionAt or pool
    local lowPower=pool*.2
    -- Skip all recovery checks for non-mana users and nearly full mana bars.
    -- The Elemental APL calls Mana Tide below 50%, downranking below 20%.
    local restoreAt=s.masteryChain and pool*.5 or s.moonfire and pool*.4 or s.mage and s.mage.restoreAt
        or s.pyro and s.pyro.cost or lowPower
    local itemThreshold=rest and max(restoreAt,pool-1100) or -1
    local nclocks,ncasts=#clocks,#priority
    local builderCost,shank=s.builderCost,s.shank
    -- Cache the common swing and proc clocks in priority order. Additional
    -- guardians and item timers use the same tie rule in the overflow loop.
    local c1,c2,c3,c4,c5=clocks[1],clocks[2],clocks[3],clocks[4],clocks[5]
    local poison=s.poisons
    while time<duration do
        if s.pendingBrand and s.pendingBrand<=math.min(gcd, duration) and
            (not c1 or c1.ready>=s.pendingBrand) and (not c2 or c2.ready>=s.pendingBrand) then
            s.brandCharges,s.brandEnd,s.pendingBrand=s.brandMax,s.pendingBrand+10,nil
        end
        if tea and power<=pool-100 then
            power=power+100
            tea=nil
        end
        if power<=itemThreshold then
            if time>=rune and pool-power>=1200 then
                power=power+1200
                rune=time+120
            end
            if time>=potion and power<=potionAt and pool-power>=1800 then
                power=power+1800
                potion=time+120
            end
            if time>=gem and pool-power>=1100 and
                (not s.mage or not s.mage.bolt or s.mage.fingers==0 or s.mage.frozen>0) then
                power=power+ranks[gem==0 and 10058 or 10057][5][1]
                gem=time+120
            end
            if restore and power<restoreAt and s.innervateCost then
                -- Innervate (29166) starts after the current cast. It boosts
                -- Spirit and MP5, leaving periodic external returns alone.
                local start=max(time,gcd)
                if power+(start-time)*regen>=s.innervateCost then
                    power=power-s.innervateCost
                    lastSpend,innervate=start,start+20
                    if s.matron then ns.MatronCast(s.matron,start) end
                    gcd=start+s.channel
                    restore=nil
                    if totals then totals.innervates=(totals.innervates or 0)+1 end
                end
            elseif restore and power<restoreAt then
                -- Evocation restores the missing Spirit share until the
                -- five-second rule ends. Normal regen covers the remainder.
                if s.gems then
                    gcd=max(gcd,time)
                    if s.leylineAt and gcd>=s.leylineAt then
                        -- Frost queues Read Leyline behind a hard cast. The
                        -- unsequenced channel then fires first in that batch.
                        restore=restore+s.leylineRegen
                        if not (s.mage and s.mage.queued) then restore=restore+s.leylineMana end
                        gcd=gcd+s.leylineGCD
                    end
                    restore=restore+max(0,lastSpend+5-gcd)*rest
                else gcd=time end
                power=min(pool,power+restore)
                restore=nil
                gcd=gcd+s.channel
            end
        end
        if focus and s.omenICD and time>=omenEnd then focus=false end
        if shifting and power<=s.cat.shiftAt and time>=gcd and (shift<=time or innervate==0)
            and not (time>=duration-1 and combo>=2 and (focus or power>=s.cat.bite.cost))
            and not (focus and power>=45 and combo>=4 and s.cat.bite.keepEnergy and
                (combo==5 or s.cat.frenzy>0) and s.cat.rip.ready-time>=s.cat.biteWindow) then
            -- Energy continues regenerating in Cat. Integrate the separate
            -- mana bar only when a shift or Innervate could be selected.
            local boosted=max(0,min(time,innervate)-manaAt)
            local casting=max(0,min(time,spent+5)-manaAt-boosted)
            mana=min(s.catMana,mana+s.catRegen*(time-manaAt)+boosted*s.catInnervate+
                casting*s.catCasting+(time-manaAt-boosted-casting)*s.catSpirit)
            manaAt=time
            local cost=s.freeShift and time<s.freeShift and 0 or s.shiftCost
            if shift<=time and mana>=cost then
                -- A free shift does not restart the five-second rule.
                if cost>0 then mana,spent=mana-cost,time end
                power=min(100,power+shifting)
                shift,gcd=time+(s.shiftCD or 8),time+1
                if totals then totals.shifts=(totals.shifts or 0)+1 end
            elseif innervate==0 and mana<1400 and mana>=62+s.shiftCost and power<=30 and not focus and time<=duration-15 then
                -- Reserve the mana to re-enter Cat after Innervate.
                local returnAt=time+1.5
                mana,spent,innervate=mana-62-s.shiftCost,returnAt,time+20
                -- On re-entry Furor restores its share of stored energy plus
                -- 15 gained in caster form. The event clock adds those 15.
                power=(power+15)*s.cat.furor-15
                if s.matron then ns.MatronCast(s.matron,time) end
                gcd=returnAt+1.5
                actions[1].ready=max(actions[1].ready,returnAt)
                if totals then totals.innervates=(totals.innervates or 0)+1 end
            end
        end
        -- Mighty Rage: the reagent's mean 600 tenths when low on rage.
        if s.ragePotion and time>=potion and power<=potionAt then
            power=min(pool,power+60)
            potion=time+120
        end
        if bloodrageAt and time>=bloodrageAt and power<30 then
            power=min(pool,power+10*s.bloodrage)
            bloodrageAt,bloodrageEnd=time+s.bloodrageCD,time+10
        end
        -- A queued strike can be paid from less rage than the queue threshold.
        if s.fury and not queued then
            if time<144 then queued=power>=actions[1].threshold
            elseif power>s.executeQueue then
                queued=not s.queueWait or (s.queueWait.ready>=time+1.5 and (not s.bloodthirst or s.bloodthirst.ready>=time+1.5))
            end
        elseif s.bear and not queued and (focus or ns.BearCanQueue(s.bear.bite,time,power,actions[1].threshold)) then
            queued=time+.05 -- maul.go delays the press by 50ms.
        end
        local wake,index=duration,nil
        if c1 and c1.ready<wake then index,wake=c1.index,c1.ready end
        if c2 and c2.ready<wake then index,wake=c2.index,c2.ready end
        if c3 and c3.ready<wake then index,wake=c3.index,c3.ready end
        if c4 and c4.ready<wake then index,wake=c4.index,c4.ready end
        if c5 and c5.ready<wake then index,wake=c5.index,c5.ready end
        if nclocks>5 then
            for i=6,nclocks do
                local d=clocks[i]
                if d.ready<wake then index,wake=d.index,d.ready end
            end
        end
        -- Fury's Battle Stance: Wanted holds the stance through the next
        -- global if Rend has at most 15s left and we can pay for it.
        local refresh
        if returnStance<144 and s.refreshRend and gcd<rendEnd and rendEnd<=returnStance+15
            and power+(returnStance-time)*regen>=10 then
            refresh=s.refreshRend
            returnStance=max(returnStance,gcd)
        end
        -- Swings during a global cooldown cannot change which cast is due yet.
        if s.cat and gcd<=wake then
            local at=max(time,gcd)
            local d,ready=ns.CatAction(s,at,combo,min(pool,power+(at-time)*regen),focus and at<omenEnd)
            if d and (ready<wake or ready==wake and index and d.index<index) then
                index,wake=d.index,ready
            end
        elseif s.balanceWrath and s.balanceWrath.prepull>0 then
            index,wake=s.balanceWrath.index,0
        elseif hunter and hunter.sniper and hunter.sniper.ready==0 then
            index,wake=hunter.sniper.index,0
        elseif gcd<=wake or s.furyJudge and s.furyJudge.ready<=wake then
            if s.ghost or s.preparation then ns.RogueCooldowns(s,max(time,gcd),power) end
            if s.mage then ns.MageReady(s,max(time,gcd),power,duration,time) end
            if w then
                sum=sum+wrackAdvance(w,max(time,gcd),totals,duration)
                tranceEnd=w.trance
            end
            -- The cooldown can become available during an existing Flame
            -- Shock. Do not wait for another refresh when that happens.
            if flameEnd>time and flameEnd>gcd and (masteryReady<=time or masteryReady<=gcd) then
                masteryEnd=max(gcd,time)+15
                masteryReady=max(gcd,time)+s.masteryCD
                s.masteryChain.ready=masteryEnd
                if s.matron then ns.MatronCast(s.matron,max(gcd,time)) end
            end
            for i=1,ncasts do
                local d=priority[i]
                local ready=d.ready
                if d.readyOverride then
                    ready=f and destructionReady(s,f,d,max(time,gcd),duration) or d.ready
                    if d==refresh then ready=gcd end
                    if d.combatBuff and max(time,gcd,ready)>=sliceEnd and
                        not (s.mark and max(time,gcd,ready)<s.mark.expires) then ready=181 end
                    if f and f.fireBuild and i==ncasts and f.pulled then ready=d.ready end
                    if w and d==w.coil then
                        ready=max(time,gcd,ready,duration-w.bolt.cast)
                        if ready+20/24>duration or tranceEnd>ready then ready=181 end
                    end
                    if d==w and tranceEnd>max(time,gcd) then ready=181 end
                    if d==s.pyro and d.ready>0 then
                        -- After the precast, the FFB preset refreshes Improved
                        -- Scorch ahead of a three-stack Pyroblast.
                        local at=max(time,gcd)
                        local refresh=s.ball and s.ball.ticks and s.scorchChance>0 and (scorches<5 or scorchEnd-at<5)
                        ready=not refresh and heat==3 and d.heatAt<=at and heatEnd>at and time or 181
                    end
                    if d.frostfire and d==s.blast and ns.FrostfireBlocksBlast(d.frostfire,max(time,gcd)) then ready=181 end
                    if s.mage and (s.mage.queuedCast and d~=s.mage.queuedCast or
                        s.mage.precast and d~=s.mage.precast or
                        not s.mage.precast and d==s.mage.wrath and s.mage.deferWrath) then ready=181 end
                    if d==s.scorch and d~=s.ball and (s.scorchChance==0 or (scorches==5 and scorchEnd-max(time,gcd)>=5)) and
                        (i==s.scorchPriority or s.ball.ticks or s.blast.ready-max(time,gcd)>=s.ball.cast) then ready=181 end
                    if d==s.moonfire and ready>duration-2.5 then ready=duration-2.5 end
                end
                if ready<=wake then
                    -- Finish with three points if the fight is about to end.
                    if combo<d.minCombo then
                        if d.finisher and combo>=3 then ready=max(ready,duration-6)
                        else ready=181 end
                    end
                    if ready<=wake and combo<=d.maxCombo and (not d.eclipse or eclipse>0) then
                        if ready<gcd and not d.seal then ready=gcd end
                        if ready<time then ready=time end
                        local missing=(focus and d.focus and (not d.omen or ready<omenEnd) or time==0 and d.totemCast) and 0 or (d.lowCost and (hunter or power<lowPower) and d.lowCost or d.need)-power
                        if d.boot and ready<d.boot.expires and time+(missing-d.boot.discount)/regen<d.boot.expires then
                            missing=missing-d.boot.discount
                        end
                        if missing>.00001 and not tap then
                            if rest and rest>0 then
                                local delay=max(0,lastSpend+5-time)
                                local wait=missing<=delay*regen and missing/regen or delay+(missing-delay*regen)/(regen+rest)
                                if time+wait>ready then ready=time+wait end
                            elseif regen>0 then
                                local affordable=time+missing/regen
                                -- A wait for a stacked Blast can outlast the
                                -- charges. Recheck at the lower mana cost.
                                if s.mage and d==s.mage.ab and s.mage.stacks>0 and affordable>=s.mage.expires then
                                    d.need=d.cost
                                    affordable=max(s.mage.expires,time+(d.cost-power)/regen)
                                end
                                if affordable>ready then ready=affordable end
                            else ready=181 end
                        end
                        if d.readyWindow then
                            if d.eclipse and ready>=eclipseEnd then ready=181 end
                            -- The Protection APL reserves the next global for
                            -- Shield Slam before starting Rend or a filler Sunder.
                            if d.delay and ready+1.5>d.delay.ready then ready=181 end
                            if d.requireGround and ready>=d.requireGround.expires then ready=181 end
                            if d.fireTotem and ready>=d.fireTotem.expires then ready=181 end
                            if d.period and not d.shockCD and ready>=duration-8 then
                                ready=d==s.moonfire and max(ready,duration-2.5) or 181
                            end
                            if s.fury then
                                if d.afterSwing and ready>actions[1].ready-actions[1].cd/swingRate+.55 then ready=181 end
                                if d.battleOnly and ready>=d.window then ready=181 end
                                if d.untilTime and ready>=d.untilTime then ready=181 end
                                if d.waitFor and (ready+1.5>d.waitFor.ready or s.bloodthirst and ready+1.5>s.bloodthirst.ready) then ready=181 end
                                if d==s.overpower and ready>=overpowerEnd then ready=181 end
                                if d.maxRage or d.belowRage or d.executeRage then
                                    local rage=power+(ready-time)*regen
                                    if d.maxRage and rage>d.maxRage and d~=refresh or d.belowRage and rage>=d.belowRage
                                        or d.executeRage and ready>=144 and rage<d.executeRage
                                        or d.yieldTo and ready>=d.yieldTo.ready and rage>=d.yieldTo.cost then ready=181 end
                                end
                            end
                            if (d.slice or d.spendAt) and ready>=duration-6 then ready=181 end
                            if d.endOnly then ready=max(ready,duration-6) end
                            if d.requireBleed and d.requireBleed.ready<ready+3 then ready=181 end
                            if shank and d==shank and power+(ready-time)*regen>80 then ready=181 end
                            if d.vanishUsed and ready>=d.ghostUntil then ready=181 end
                            -- Hemo + Ghostly pools for the last six seconds
                            -- of Garrote unless energy would reach 75.
                            if d.poolForGarrote and d.poolForGarrote.expires-ready<6 then
                                ready=max(ready,time+(75-power)/regen)
                            end
                            if d.visit then ready=ns.HunterReady(d,ready,power) end
                            if d.prey and ready>=d.prey.preyEnd then ready=181 end
                            -- Max checks Raptor's current 400 ms queue window
                            -- before choosing Multi-Shot over Aimed Shot.
                            if d.raptor and time+.4<d.raptor.ready and power>=d.sharedShot.cost then ready=181 end
                        end
                        if ready<wake or (ready==wake and index and d.index<index) then
                            index,wake=d.index,ready
                            if ready==gcd or d.queueWindow and ready<=max(time,gcd)+d.queueWindow and
                                d.ready==ready and missing<=0 then break end
                        end
                    end
                end
            end
        end
        if rushEnd<duration and rushEnd<wake then
            power=min(pool,power+(rushEnd-time)*regen)
            time,rushEnd,regen=rushEnd,181,regen-10
        elseif s.bear and s.bear.event<wake then
            local at=s.bear.event
            power=bearEvent(s.bear,at,power+(at-time)*regen)
            time=at
        elseif blockAt and blockAt<=wake and blockAt<duration then
            -- Recheck cast priority as soon as a refund can pay for a spell.
            power=power+(blockAt-time)*regen+rest*max(0,blockAt-max(lastSpend+5,time))
            time=blockAt
            local damage
            blockSeed,power,damage=ns.ProtectionSwing(protection,time,blockSeed,power,totals,duration)
            sum=sum+damage
            blockAt=time+protection.swing
            power=min(pool,power)
        elseif not index then break
        else
            if rest then
                if s.innervateCost and innervate>time then
                    local seconds=max(0,min(wake,innervate)-max(time,innervate-20))
                    power=power+seconds*s.restore/20
                end
                local full=max(lastSpend+5,innervate)
                if hunter and time<full then
                    local rapid=max(0,min(wake,full,hunter.rapidEnd)-time)
                    local resource=max(0,min(wake,full,hunter.resourceEnd)-time)
                    power=power+rest*(rapid*hunter.rapid+resource*ns.Ranks[1242688][5][1]/100)
                end
                if wake>full then power=power+rest*(wake-max(time,full)) end
            end
            if wake>=returnStance then
                -- Battle and Berserker Stance share a 1s lockout. Switching
                -- back also discards rage above Tactical Mastery retention.
                -- A refresh pays its rage before switching back.
                local cap=refresh and index==refresh.index and retain+refresh.cost or retain
                power=min(cap,power+(returnStance-time)*regen)+(wake-returnStance)*regen
                returnStance=181
            elseif regen>0 then power=power+(wake-time)*regen end
            if bloodrageAt and time<bloodrageEnd then
                power=power+s.bloodrage*(math.ceil(bloodrageEnd-time)-max(0,math.ceil(bloodrageEnd-wake)))
            end
            if s.felEnergy then power=power+(floor(wake/4)-floor(time/4))*s.felEnergy end
            if power>pool then power=pool end
            time=wake
            local d=actions[index]
            -- An unaffordable priority spell falls through to the filler
            -- before the final Life Tap in the Brand rotations.
            if f and f.demo and f.pulled and not d.passive and power<d.cost and
                power>=f.filler.cost and time+f.filler.cast+(f.fireBuild and 0 or 1)<=duration then
                d,index=f.filler,f.filler.index
            end
            -- Ordinary swings, totems and scheduled procs have no resource or
            -- rotation side effects. Keep these out of the spell resolver.
            local landed,instant
            local cast=d.cast
            local held=hunter and hunter.melee and (d==hunter.main or d==hunter.off) and ns.HunterSwing(hunter,time,power)
            if held then d.ready=held
            elseif hunter and d==hunter.wrath then
                -- Bestial Wrath is off the global cooldown. The second use
                -- can be unaffordable after the opening mana pool runs out.
                d.ready=time+d.cd
                if power>=d.cost then
                    power,lastSpend=power-d.cost,time
                    hunter.wrathEnd=time+d.duration
                end
            elseif d.seal and time>=d.seal.ready then
                -- Fury expired. A new seal wakes the off-GCD cast.
                d.ready=181
            elseif d.simple then
                if d.manaCost then
                    ns.DemonMana(d,time)
                elseif time<sliceEnd and d.swing then
                    d.ready=time+swingDelay(d.cd,sliceEnd-time,s.sliceHaste)
                else d.ready=time+d.cd end
                if d.summoned and d.ready>=d.summoned.ready then d.ready=181 end
                if d.reactive then
                    if d.pending then d.pending=d.pending-1 end
                    d.ready=d.pending and d.pending>0 and time or 181
                end
                seed=seed*16807%M
                local roll=seed/M
                if roll>=d.miss then
                    local amount=d.amount
                    if d.petWrath and time<hunter.wrathEnd then amount=amount*d.petWrath end
                    if d.spread then
                        -- spelldata.Effect.RollAt rounds the base before multipliers.
                        -- A separate stream preserves the paired rotation's rolls.
                        d.rollSeed=d.rollSeed*16807%M
                        amount=floor(d.rollBase+(d.rollSeed/M-.5)*d.spread+.5)*d.rollScale
                    end
                    if lacerations and d.laceration then
                        amount=amount+d.laceration*ns.Lacerations(lacerations,time,d.lacerationHits)
                    end
                    if roll<d.glanceRoll then amount=amount*d.glanceFactor
                    elseif roll>d.critRoll then amount=amount*d.critFactor end
                    if d.wind and time>=wind then
                        seed=seed*16807%M
                        if seed/M<.2 then actions[d.wind].ready=time wind=time+(s.windICD or 3) end
                    end
                    landed=amount
                end
            elseif d.summon then
                power=power-d.cost
                lastSpend,gcd=time,time+d.lock
                d.ready=time+d.cd
                d.summon.ready=time+d.summon.firstPulse
            elseif d.combatBuff then
                power,gcd,d.ready=power-d.cost,time+d.lock,time+d.cd
                -- Adrenaline Rush doubles the base 10 energy per second.
                if d.rush then regen,rushEnd=regen+10,time+d.rush end
            elseif d.slice then
                power=power-(d.boot and ns.BootKnifeCost(d,time) or d.cost)
                gcd=time+d.lock
                local length=(s.sliceBase+3*combo)*s.sliceScale
                seed,combo,power=finisher(d,seed,combo,power,pool)
                sliceEnd=time+length
                d.ready=sliceEnd
                for i=1,nclocks do
                    local swing=clocks[i]
                    if swing.swing then
                        swing.ready=time+swingDelay(swing.ready-time,length,s.sliceHaste)
                    end
                end
                if totals then totals.slice=(totals.slice or 0)+min(length,duration-time)/duration end
            elseif tap and (power+.00001<d.cost or f and f.demo and not d.passive and
                d==f.filler and f.pulled and duration-time>60 and ns.DemonTap(s,f,time,duration-time,power)) then
                power=min(pool,power+tap)
                if s.petSpell and s.petSpell.share>0 then ns.DemonMana(s.petSpell,time,tap) end
                gcd=time+1.5
            else
                local useQueue=d.queue and (s.fury and queued and power>=d.queue.cost or not s.fury and power>=d.threshold)
                if d.queue and s.bear then
                    useQueue=queued and queued<=time and (useQueue or focus and time<omenEnd)
                end
                if d.queue then queued=false end
                if useQueue and (not d.queue.queued or d.queue.ready<=time) then
                    d.ready=time+d.cd/swingRate
                    d=d.queue
                    index=d.index
                end
                local low,free
                if not d.passive then
                    -- Settle ticks before selecting this cast's duration. A proc
                    -- during a hard cast is available only to a later Bolt.
                    while corruptLeft>0 and corruptAt<=time do
                        tranceSeed=tranceSeed*16807%M
                        if tranceSeed<s.nightfall*M then tranceEnd=corruptAt+10 end
                        corruptAt,corruptLeft=corruptAt+3,corruptLeft-1
                    end
                    low=d.lowCost and (hunter and (power<d.cost or d.lowAimed and power<pool*(.8-time/duration))
                        or not hunter and power<lowPower)
                    local cost=low and d.lowCost or d.cost
                    if d.costEffect then
                        if d.boot then
                            cost=ns.BootKnifeCost(d,time)
                            d.missRefund=.8*cost
                        end
                        if s.mage then cost=d.need end
                        -- Focus rolls once per completed cast, misses included. The
                        -- free cast can proc a fresh charge. Keep damage RNG independent.
                        if d.focus then
                            if focus then cost,free=0,true end
                            if d.omen then
                                focus=false
                            else
                                focusSeed=focusSeed*16807%M
                                focus=focusSeed<.10*M or (focus and d==s.maelstrom)
                            end
                        end
                        if d.castProc then
                            sum=sum+d.castProc
                            if totals then totals[s.castIndex]=(totals[s.castIndex] or 0)+d.castProc/duration end
                        end
                        if time==0 and d.totemCast then cost=0 end
                        if d.helpful then ns.MatronCast(s.matron,time)
                        elseif d.innerFocus and not s.matron.usedFocus then
                            s.matron.usedFocus=true
                            ns.MatronCast(s.matron,time)
                        end
                    end
                    if rest and cost>0 then lastSpend=time end
                    if d.castResource then
                        if d.prey then d.prey.preyEnd=0 end
                        if d.manaOnCast then cost=cost-d.manaOnCast end
                        if d==s.overpower then overpowerEnd=0 end
                        if d==s.reckless then charges,recklessEnd=4,time+8 end
                        if d.stanceCap and d~=refresh and not d.battleOnly then
                            retain,returnStance=d.stanceCap,time+1
                            power=min(power,retain)
                            if s.battleSpear and s.battleSpear.ready<=time+d.lock then
                                returnStance=time+d.lock
                                s.battleSpear.window=returnStance+.00001
                            end
                        end
                    end
                    power=power-cost
                    if power<0 then power=0 end
                    if d.eclipse then eclipse=eclipse-1 end
                    if d==s.maelstrom then stackCount=0 end
                    d.ready=time+d.cd
                    if s.bear and d==s.bear.heal then
                        local b=s.bear
                        b.drain,b.drainEnd=time+1,time+10
                        b.event=min(b.incoming,b.drain)
                    end
                    if d.cooldownEffect then
                        if d.cooldownAfterCast then d.ready=d.ready+d.cast end
                        if s.ghost and d==s.garrote then
                            if time>=d.ghostUntil then d.vanishUsed=true end
                            d.ghostUntil=0
                        end
                        if d.otherShock then d.otherShock.ready=max(d.otherShock.ready,time+d.shockCD) end
                        if d.totemCast then d.expires=d.ready+2 end
                        -- The ground is laid even if the application misses.
                        if d.markDuration then d.expires=time+d.markDuration end
                        if d.shieldCast then protection.shieldEnd,protection.charges=time+d.dot,4 end
                        if d==s.pyro then heat,d.ready=0,181 end
                        if d.doom then
                            d.agony.ready=d.ready
                            if d.ready+60>duration then d.ready=181 end
                        end
                        if d.untilTime and d.ready>=d.untilTime then d.ready=181 end
                        if d.judge and d.judge.ready==181 then d.judge.ready=time end
                        if d.swift and d.swift.ready==181 then d.swift.ready=time end
                    end
                    if not d.seal then gcd=time+d.lock end
                    if d.castTiming then
                        -- Arcane Missiles always lands its initial channel.
                        -- A missed missile still loses its own roll (EV-0025).
                        if d.itemStart then sum=sum+ns.CasterItemDamage(s,d,time,0,totals,duration,nil,true) end
                        if s.mage then cast,gcd,instant=ns.MageCast(s.mage,d,time) end
                        if d.graceLock then
                            local grace=s.grace
                            if grace.pending and time>=grace.pending then
                                grace.expires,grace.pending=grace.pending+3,nil
                            end
                            if time<grace.expires then cast,gcd=cast/1.1,time+d.graceLock end
                        end
                        if d.prepull and d.prepull>0 then
                            -- The first Wrath lands 50 ms into the fight. Its
                            -- successor has already spent most of a second casting.
                            if d.prepull==2 then cast,gcd=0,0
                            else cast,gcd=max(0,cast-d.travel+.05),max(0,gcd-d.travel+.05) end
                            d.prepull=d.prepull-1
                        end
                        if d.tranceLock and time<tranceEnd then
                            instant,tranceEnd,gcd=true,0,time+d.tranceLock
                            if w then w.trance=0 end
                        end
                        if time==0 and (d.totemCast or d==s.pyro or f and d==f.open) then
                            gcd=0
                            if d==s.pyro then cast,instant=0,true end
                        end
                        if f and f.demo and d==f.open and f.fireBuild and f.pulled then d.ready=d.ready+d.cast end
                        if time<masteryEnd and d.masteryLock then gcd=time+d.masteryLock end
                        if d.sniper and time==0 then
                            -- Turret starts casting before the pull. Pay for
                            -- the shot and begin its cooldown as combat starts.
                            cast,gcd,d.ready=0,0,d.ready-d.cast
                        end
                        if d.sharedShot then
                            d.sharedShot.ready=d.ready
                            if d.sharedThird then d.sharedThird.ready=d.ready end
                        end
                        if d.sequenceArcane then
                            if d.second then d.sequenceArcane.ready,d.ready=d.ready,181 end
                            d.second=not d.second
                        elseif d.sequenceHawk then d.sequenceHawk.ready=time+d.sequenceHawk.cd end
                        if d.restarts~=nil then
                            -- EV-0334: untalented Slam (11605) holds swings, then
                            -- restarts the main hand and half an off-hand swing.
                            local finish=time+d.cast
                            actions[1].ready=finish+actions[1].cd/swingRate
                            if d.restarts then d.restarts.ready=finish+d.restarts.cd/2/swingRate end
                        end
                        if d.weave then
                            actions[1].ready=max(actions[1].ready,time+d.cast)
                            d.weave.ready=max(d.weave.ready,time+d.cast+(13.19-4.99)/7)
                        end
                    end
                else
                    if s.bear and d.focus and focus and time<omenEnd then
                        focus,free=false,true
                    else power=power-d.cost end
                    if hunter and (d==hunter.raptor or d==hunter.fire) then lastSpend=time end
                    if d.usesFlurry and flurry>0 then
                        flurry=flurry-1
                        if flurry==0 then
                            swingRate=1
                            rescaleSwings(s,time,1/s.flurry)
                        end
                    end
                    local ready=time+d.cd/(d.rage and swingRate or 1)
                    d.ready=d.untilTime and ready>=d.untilTime and 181 or ready
                end
                seed=seed*16807%M
                local roll=seed/M
                if d.frostfire then ns.FrostfireRoll(d.frostfire,d,time+cast,roll) end
                -- EV-0330: a completed bolt rolls Missile Barrage even on a miss.
                if d.barrage and (instant or time<=d.lastCast) then
                    scorchSeed=scorchSeed*48271%M
                    if scorchSeed<d.barrage*M then
                        -- The APL checks the proc with reaction time enabled.
                        -- A spell already queued at completion goes first.
                        s.barrage.ready=min(s.barrage.ready,time+cast+.25)
                    end
                end
                -- Execute's guaranteed cast attack rolls Windfury before
                -- the separate damage hit, even on a dodge (EV-0272).
                if d.execute and d.wind and time>=wind then
                    seed=seed*16807%M
                    if seed/M<.2 then actions[d.wind].ready=time wind=time+s.windICD end
                end
                if d.dodgeAt and roll>=d.dodgeAt and roll<d.miss then overpowerEnd=time+5 end
                if f and not d.passive then
                    local at=time+d.cast
                    if d.shard and not (f.fireBuild and time<f.decimate) then f.shards=f.shards-1 end
                    if f.demo and not f.pulled then
                        -- Fire precasts Soul Fire, then starts Immolate at
                        -- -100 ms. Both builds follow with Curse of the Elements.
                        if f.fireBuild and d==f.open then
                            f.precast,at,gcd=f.imm,f.firstImpact,0
                        else
                            at=f.fireBuild and max(0,d.cast-.1) or 0
                            f.pulled,gcd=true,at+f.doom.lock
                            power=max(0,power-200)
                        end
                    end
                    if f.shadowAt and f.shadowAt<=at then
                        sum=sum+destructionTicks(f,f.shadowAt,totals,duration)
                        f.shadowEnd,f.shadowAt=f.shadowAt+12,nil
                    end
                    sum=sum+destructionTicks(f,min(at,duration),totals,duration)
                    if roll>=d.miss and at<=duration then
                        if d.spacing then
                            d.applied,d.expires,d.nextTick,d.amp=at,at+d.cd,at+d.spacing,1
                            d.ready=d.expires
                            if d.amplify and not amplified then d.amp,amplified=1.5,true end
                        end
                        if d.dot and (d.weaponDamage or d.graveChance) then landed=0 end
                        if not d.dot then
                            landed=d.amount
                            if d.dark and at<f.shadowEnd then landed=landed*(1+f.shadow)
                            elseif not d.dark and at<f.fireEnd then landed=landed*(1+f.fire) end
                            if roll>d.critRoll then landed=landed*d.critFactor end
                            if s.brandMax and d==f.pain then s.pendingBrand=at end
                            power=min(pool,power+s.wisdom)
                            if f.demo then
                                if f.canDecimate and d==f.pain and at>=duration*.65 then
                                    -- Only a fresh Decimation needs reaction time.
                                    if at>=f.decimate then f.decimateVisible=at+.25 end
                                    f.decimate=at+10
                                end
                                if d==f.open and not f.fireBuild and roll>d.critRoll then f.shadowAt=at+1 end
                            elseif d==f.conflag then
                                f.shadowEnd=at+20
                                f.seed=f.seed*48271%M
                                if f.seed>=f.keep*M then f.imm.expires,f.imm.ready=at,at end
                            elseif d==f.burn then
                                f.fireEnd=at+20
                                f.refundSeed=f.refundSeed*48271%M
                                if f.refundSeed<f.keep*M then f.shards=min(32,f.shards+1) end
                            elseif d==f.filler then
                                if at<f.imm.expires then landed=landed*(1+f.bonus) end
                                if at+1>duration then landed=0 end
                            end
                        end
                    elseif d.spacing and d~=f.doom then d.ready=time end
                elseif w and (d==w or d.step) then
                    if roll<d.miss then
                        d.ready=time
                    elseif d==w then
                        local length=6
                        for i=1,2 do
                            length=min(length,max(2,math.ceil(w.dots[i].expires-time)))
                        end
                        w.begin,w.finish,w.nextTick=time,time+length,time+1
                        if d.weaponDamage or d.graveChance then landed=0 end
                        w.clipSeed=w.clipSeed*48271%M
                        gcd=w.finish+w.clipMin+w.clipRange*w.clipSeed/M
                    else
                        local at=time+d.cast
                        d.applied,d.expires,d.ready=at,at+d.dot,at+d.dot
                        d.nextTick,d.half,d.amp=at+d.step,true,1
                        if (d.weaponDamage or d.graveChance) and at<=duration then landed=0 end
                        if d.amplify and not amplified then d.amp,amplified=1.5,true end
                    end
                elseif roll>=d.miss and (instant or time<=d.lastCast or
                    (d.graceLock or d.prepull) and time+cast+(d.prepull==1 and .05 or d.travel or 0)<=duration) then
                    if s.nightfall and d==s.corruption then
                        corruptAt,corruptLeft=time+d.cast+3,6
                    end
                    local amount=low and d.amount*d.lowRatio or d.amount
                    if d.unbled and time>=expiry then amount=amount*d.unbled end
                    if d.damageScaling then
                        if d.ground and time<d.ground.expires then
                            amount=amount*(1+d.groundBonus)
                        end
                        if d.missiles and time+cast>duration then
                            amount=amount*floor((duration-time)/d.firstTick)/5
                        end
                        if d.mageScale then
                            amount=amount*d.mageScale
                            power=min(pool,power+s.mage.wisdom*(d==s.barrage and 5 or 1))
                            ns.MageHit(s.mage,d,time+cast)
                        elseif s.fireCharge and d.chargeScale and s.fireCharge.ready>0 and
                            time+cast<s.fireCharge.ready+s.fireCharge.cast then
                            amount=amount*(1+d.chargeScale)
                        end
                        -- Stormstrike (17364) gives the next landed Earth Shock
                        -- or Lightning Bolt one charge for up to twelve seconds.
                        if d==s.stormstrike then d.expires=time+12
                        elseif d.stormCharge and time+cast<d.stormCharge.expires then
                            amount=amount*1.2
                            d.stormCharge.expires=0
                        end
                        if d.modifies then
                            if d==s.rupture then
                                local r=ns.RogueRanks.Rupture
                                d.dot=(d.ticks+combo)*r.period
                                d.ready=time+d.dot
                                amount=amount*(d.tickBase+combo*r.extra)*(d.ticks+combo)
                            end
                            if d.masteryCD then flameEnd=time+d.dot end
                            if d.charges then
                                -- Only a hit-capped Wrath can queue Starfire
                                -- without waiting to react to the Eclipse proc.
                                if d.miss>0 and (eclipse==0 or time+cast>=eclipseEnd) then
                                    d.star.ready=time+cast+.25
                                end
                                eclipse=min(4,(time+cast<eclipseEnd and eclipse or 0)+d.charges)
                                eclipseEnd=time+cast+ranks[408255][4]
                            end
                            if d.bleedStacks then amount=time<expiry and amount*stacks or 0 end
                            if d.returnPower then
                                power=power+d.returnPower
                                if power>pool then power=pool end
                            end
                            if d.stacking then
                                if time>=expiry then d.bleed.ready=time+d.bleed.cd end
                                stacks=time<expiry and min(5,stacks+1) or 1
                                expiry=time+d.duration
                                amount=amount*(1+(stacks-1)*d.stacking)
                            end
                            if d.doom and time+60>duration then amount=0 end
                            if d.execute then amount=amount+power*d.execute power=0 end
                            if d.period then
                                -- Full ticks only. A periodic crit is independent of
                                -- the application roll, so use its expectation.
                                local ticks=floor(min(d.dot,duration-time)/d.period)
                                local periodic=amount*(1-d.direct)*d.period/d.dot*ticks*(1+d.crit*d.bonus)
                                amount=amount*d.direct
                                sum=sum+periodic
                                if totals then totals[index]=(totals[index] or 0)+periodic/duration end
                            elseif d.dot and not d.rakeTick and not s.weaving then amount=amount*min(1,(duration-time-d.cast)/d.dot) end
                        end
                        if d.biteEnergy then
                            amount=amount*(1-(5-combo)*d.bitePoint+power*d.biteEnergy)
                            if not d.keepEnergy then power=0 end
                        elseif d.ripPoint then
                            amount=amount*(1-(5-combo)*d.ripPoint)
                            expiry=max(expiry,time+d.dot)
                        end
                        if d.finisher then amount=amount-(5-combo)*d.perPoint end
                        if lacerations and d.laceration then
                            amount=amount+d.laceration*ns.Lacerations(lacerations,time,d.lacerationHits)
                        end
                    end
                    local glance=roll<d.glanceRoll
                    local critical=not glance and roll>d.critRoll
                    if d.earlyDemise and time>=duration*.8 then critical=roll>d.critRoll-d.earlyDemise end
                    if d.firePower and combustion and combustion>0 and (boost>0 or
                        (scorches==5 and time<scorchEnd) or s.scorchChance==0 and d~=s.pyro) then
                        -- Combustion starts at one stack. Only landed direct
                        -- hits add stacks, and only crits consume charges.
                        critical=roll>d.critRoll-.1*(1+boost)*(1-d.miss)
                        boost=min(9,boost+1)
                        if critical then combustion=combustion-1 end
                    end
                    if cold and d.finisher and combo>=cold then critical,cold=true,nil end
                    if flaw and d.reveals then critical,flaw=true,false end
                    if d.mutilate then
                        -- Both weapon strikes land on the same attack roll.
                        -- Each rolls crit and the pair can trigger Seal Fate once.
                        focusSeed=focusSeed*48271%M
                        local offCrit=focusSeed>d.critRoll*M
                        if poison and time<poison.expires then amount=amount*(1+d.mutilate) end
                        amount=amount*(1+d.bonus*((critical and 1-d.offShare or 0)+(offCrit and d.offShare or 0)))
                        critical=critical or offCrit
                    elseif glance then amount=amount*d.glanceFactor
                    elseif critical then amount=amount*d.critFactor end
                    -- The batch delay keeps a queued hard cast at its old speed.
                    if d.critEffect then
                        if critical and d.graceTrigger then
                            -- A previous crit may have activated during this cast.
                            if s.grace.pending then s.grace.expires=s.grace.pending+3 end
                            s.grace.pending=time+cast+(d.prepull==1 and .05 or d.travel or 0)+.01
                        end
                        if s.weaving and not d.passive then
                            local state=s.weaving
                            local at=d==state.flay and time or time+cast
                            sum=sum+priestTicks(state,at,totals,duration)
                            if at>=state.expires then state.stacks=0 end
                            -- Immediate procs precede this landing's new stack.
                            if d.itemHits then state.itemStacks=state.stacks end
                            if d.dot then
                                d.nextTick,d.expires,d.tickDamage=at+3,at+d.dot,amount*3/d.dot
                                amount=0
                            elseif d~=state.flay then amount=amount*(1+.03*state.stacks) end
                            state.seed=state.seed*48271%M
                            if state.seed<state.chance*M then
                                state.stacks,state.expires=min(5,state.stacks+1),at+15
                            end
                            if d==state.flay then
                                if time+cast>duration then
                                    amount=amount*(time+2*d.firstTick<=duration and d.twoTicks or d.oneTick)
                                end
                                amount=amount*(1+.03*state.stacks)
                            end
                        end
                        if d.firePower then
                            local impact=time+cast
                            if impact>=scorchEnd then scorches=0 end
                            local active=scorches>0 and 1 or 0
                            -- Mixed-school Frostfire burns do not count for Fire Power.
                            if s.ball and not s.ball.frost and s.ball.burnStart and impact<s.ball.burnStart+s.ball.interval*(s.ball.ticks or 4) then active=active+1 end
                            if s.pyro and s.pyro.burnStart and impact<s.pyro.burnStart+12 then active=active+1 end
                            if burnLeft>0 and impact<burnAt+2 then active=active+1 end
                            local scale=(1+.03*scorches)*(1+d.firePower*active)
                            amount=amount*scale
                            if d.burn then
                                sum=sum+fireTicks(d,impact,duration,totals)
                                d.burnStart,d.snapshot=impact,d.burn*scale
                            end
                            if d==s.scorch then
                                scorchSeed=scorchSeed*48271%M
                                if scorchSeed<s.scorchChance*M then
                                    scorches,scorchEnd=min(5,scorches+1),impact+30
                                end
                            end
                            if d~=s.pyro and (critical or d==s.blast) then
                                local old=impact<heatEnd and heat or 0
                                heat=min(3,old+(critical and 1 or 0)+(d==s.blast and 1 or 0))
                                heatEnd=impact+20
                                -- Heating Up procs after the next cast has queued.
                                if s.pyro and old<3 and heat==3 then s.pyro.heatAt=impact+.01 end
                            end
                        end
                        if critical and d.ignite then
                            -- 412538 pays two ticks. A fresh crit rolls unpaid damage
                            -- into a new four-second window and restarts the timer.
                            local impact=time+cast
                            if burnLeft>0 and impact>=burnAt then
                                local paid=impact>=burnAt+2 and 2 or 1
                                ignite=ignite+paid*burnTick
                                burnLeft=burnLeft-paid
                            end
                            burnTick=(burnLeft*burnTick+amount*d.ignite)/2
                            burnAt,burnLeft=impact+2,2
                        end
                        if critical and d.flurry then
                            if flurry==0 then
                                swingRate=s.flurry
                                rescaleSwings(s,time,swingRate)
                            end
                            flurry=3
                        end
                        if critical and d.wound then
                            local dealt
                            nextTick,left,dealt=settle(nextTick,left,tick,time)
                            bleed=bleed+dealt
                            if left==0 then nextTick=time+3 end
                            tick,left=(left*tick+d.wound)/4,4
                        end
                    end
                    if d.strikeEffect then
                        if d.amplify and not amplified then
                            amount,amplified=amount*1.5,true
                        end
                        if d.shadow then
                            local impact=instant and time or time+d.cast
                            if impact<vulnerabilityEnd then amount=amount*(1+d.shadow) end
                            if critical and d.vulnerability then vulnerabilityEnd=impact+12 end
                            if w then w.vulnerable=vulnerabilityEnd end
                        end
                        if critical and d.refund and (not s.water or waterCharges>0) then
                            power=min(pool,power+d.refund)
                            if s.water then waterCharges=waterCharges-1 end
                        end
                        if d.combo then
                            if s.ghost then
                                if d==s.ghost then
                                    s.garrote.ready=max(time,s.garrote.expires)
                                    s.garrote.ghostUntil=time+d.window
                                elseif d==s.garrote then
                                    d.expires=time+d.dot
                                end
                            end
                            if d.flawChance then
                                seed=seed*16807%M
                                if seed/M<combo*d.flawChance then flaw=true end
                            end
                            if d==s.mark then
                                d.expires=time+ns.RogueRanks.DeathMark.duration
                                d.rate=.12*combo*d.factor
                                d.room=(156+combo*d.capPoint)*d.capScale
                            end
                            if d.finisher or d.spendAt then seed,combo,power=finisher(d,seed,combo,power,pool)
                            else combo=max(0,combo+d.combo) end
                            if critical and d.sealFate then
                                seed=seed*16807%M
                                if seed/M<d.sealFate then combo=combo+1 end
                            end
                            if d.bonusPoint then
                                focusSeed=focusSeed*48271%M
                                if focusSeed<d.bonusPoint*M then
                                    combo=combo+(d.points or 1)
                                    if d==shank then s.boot.expires=time+s.boot.duration end
                                end
                            end
                            if critical and frenzy and d.combo==1 then
                                if frenzy==1 then combo=combo+1
                                elseif frenzy>0 then
                                    seed=seed*16807%M
                                    if seed<frenzy*M then combo=combo+1 end
                                end
                            end
                            if combo>5 then combo=5 end
                        end
                        if d.rage then
                            power=power+d.rage*(critical and 2 or 1)
                            if power>pool then power=pool end
                        end
                        if critical and d.bearFrenzy then
                            focusSeed=focusSeed*48271%M
                            if focusSeed<d.bearFrenzy*M then power=min(pool,power+5) end
                        end
                        if d.wind and time>=wind then
                            seed=seed*16807%M
                            if seed/M<.2 then actions[d.wind].ready=time wind=time+(s.windICD or 3) end
                        end
                        if d.extraChance then
                            seed=seed*16807%M
                            if seed<d.extraChance*M then s.extraSwing.ready=time end
                        end
                        if d==s.rend then
                            -- Bleeds are credited up front. A successful refresh
                            -- replaces only the ticks still to come.
                            if time<rendEnd then
                                local clipped=math.ceil((rendEnd-time)/3)*rendTick
                                sum=sum-clipped
                                if totals then totals[index]=totals[index]-clipped/duration end
                            end
                            rendEnd,rendTick=time+d.dot,amount/7
                        elseif d.thrill and time<rendEnd then
                            seed=seed*16807%M
                            if seed<d.thrill*M then overpowerEnd=time+5 end
                        end
                    end
                    landed=amount
                elseif d.bearRetry then
                    d.ready=time+d.bearRetry
                elseif d.period or d.retryMiss then
                    d.ready=time+(d.shockCD or 0)
                elseif d.doom then
                    d.agony.ready=time
                elseif d.missRefund and roll<d.miss then
                    if not free then power=min(pool,power+d.missRefund) end
                    -- Vanish can still unlock Garrote if Ghostly Strike missed.
                    if d==s.ghost then s.garrote.ready=max(time,s.garrote.expires) end
                    -- Missed bleeds do not start a refresh timer.
                    if d.omen and d.combo and d.dot or d==s.rend then d.ready=time end
                end
                if builderCost and combo<5 and power<builderCost and (combo<3 or time<duration-10) then
                    local ready=time+(builderCost-power-.00001)/regen
                    if shank and shank.ready<ready then ready=shank.ready end
                    if ready>gcd then gcd=ready end
                end
            end
            if s.ravager and d==s.ravager.tick then ns.AdvanceRavager(s.ravager) end
            if hunter and hunter.moves then ns.HunterMove(hunter,d,time,gcd) end
            -- A failed hit still pays the refund. An expired seal above
            -- defers the judgement until its recast and pays nothing.
            if d.seal and s.judgementChance and time<d.seal.ready then
                sealSeed=sealSeed*16807%M
                if sealSeed/M<s.judgementChance then power=min(pool,power+s.furyReturn) end
            end
            if landed then
                if d.hitDamage then
                    if d.autoMana then
                        s.autoManaSeed=s.autoManaSeed*16807%M
                        if s.autoManaSeed<.05*M then
                            -- Auto Shot's missile takes 13.19/40 seconds to
                            -- land. Account for the next input before firing.
                            if hunter and d==hunter.auto then hunter.manaAt=time+13.19/40+hunter.delay end
                            power=min(pool,power+200)
                        end
                    end
                    if d.fury and time<d.fury.ready then
                        local damage
                        sealSeed,damage=ns.FuryHit(s,d.fury,time,sealSeed,totals,duration)
                        -- 20418 is a main-hand special that rolls weapon
                        -- procs independently of the triggering swing.
                        if s.extra then damage=extraAttacks(s,d.fury,time,totals,damage) end
                        sum=sum+damage
                    end
                    if d.shieldCopy and time<protection.shieldEnd then
                        local damage
                        blockSeed,damage=ns.ShieldCopy(d.shieldCopy,time,blockSeed,totals,duration)
                        sum=sum+damage
                    end
                    if d.hunterHit then sum=sum+ns.HunterHit(d.hunterHit,d,time,landed,totals,duration) end
                    if d.tuskChance then ns.RollHitProc(s.tusk,time,d.tuskChance) end
                    if d.chiliChance then ns.RollHitProc(s.chiliProc,time,d.chiliChance) end
                    if d.graveChance and (landed>0 or d.dot) then ns.RollHitProc(s.grave,time,d.graveChance) end
                    if d.hitEffects and landed>0 then
                        local extra=d.hitEffects
                        if d.poker then extra=extra+ns.Torture(d.poker,time) end
                        sum=sum+extra
                        if totals then totals[s.hitIndex]=(totals[s.hitIndex] or 0)+extra/duration end
                    end
                    if d.weaponDamage then
                        if d.itemHits then
                            sum=sum+ns.CasterItemDamage(s,d,time,instant and 0 or cast,totals,duration,vulnerabilityEnd)
                        else
                            local damage=d.weaponDamage
                            sum=sum+damage
                            if totals then totals[d.weaponIndex]=(totals[d.weaponIndex] or 0)+damage/duration end
                        end
                    end
                    if d.imbue then
                        sum=sum+s.imbueDamage
                        if totals then totals[s.imbueIndex]=(totals[s.imbueIndex] or 0)+s.imbueDamage/duration end
                    end
                    if d.rakeTick then
                        d.applied,d.tickDamage=time,landed*d.rakeTick
                        if d.initialPenalty and time>=expiry then landed=landed*(1-d.initialPenalty) end
                        expiry=max(expiry,time+d.dot)
                        landed=landed-d.tickDamage*max(0,3-floor((duration-time)/3))
                    elseif d.rake and landed>0 then
                        local extra=ns.ExtendRake(d.rake,time,duration)
                        expiry=max(expiry,d.rake.ready)
                        sum=sum+extra
                        if totals then totals[d.rake.index]=(totals[d.rake.index] or 0)+extra/duration end
                    end
                    if d.ravager then
                        local finish=ns.StartRavager(d.ravager,time)
                        if finish then gcd=max(gcd,finish) end
                    end
                end
                if d.hitResource then
                    if d.strikeManaChance then
                        blockSeed=blockSeed*16807%M
                        if blockSeed<d.strikeManaChance*M then power=min(pool,power+protection.refund) end
                    end
                    if d.armorScale then landed=landed*d.armorScale[time<sunderEnd and sunderStacks or 0] end
                    if d==s.sunder then
                        sunderStacks=time<sunderEnd and sunderStacks+1 or 1
                        sunderEnd=time+30
                        if sunderStacks==5 then d.ready=sunderEnd end
                    end
                    if d.feedsRage and s.wrathChance then
                        wrathSeed=wrathSeed*48271%M
                        if wrathSeed<s.wrathChance*M then power=min(pool,power+1) end
                    end
                    if charges>0 and d.feedsRage and time<recklessEnd then
                        charges=charges-1
                        power=min(pool,power+5)
                    end
                    if d.omen and time+cast>=omenReady then
                        focusSeed=focusSeed*16807%M
                        if focusSeed<d.omen*M then
                            focus=true
                            omenReady=time+cast+s.omenICD
                            omenEnd=time+cast+15
                        end
                    end
                    if d.totem and time>=totemReady then
                        totemSeed=totemSeed*16807%M
                        if totemSeed<.2*M then
                            d.totem.ready=time
                            totemReady=time+.1
                        end
                    end
                    if d.stackChance then
                        if time>=stackExpiry then stackCount=0 end
                        for j=1,d.doubleStack and 2 or 1 do
                            stackSeed=stackSeed*48271%M
                            if stackSeed/M<d.stackChance then
                                stackCount=stackCount+1
                                stackExpiry=time+30
                                if stackCount==5 then s.maelstrom.ready=time end
                            end
                        end
                    end
                end
                if d.hitTrigger then
                    if d.onHit then
                        if d.revitalize then
                            for hand=1,d.revitalize do
                                s.revitalizeSeed=s.revitalizeSeed*16807%M
                                if s.revitalizeSeed<.03*M then power=min(pool,power+ns.Ranks[23864][5][1]) end
                            end
                        end
                        local damage=poison and ns.PoisonHit(poison,d,shank,time,totals,duration) or 0
                        if d.ppmDamage or d.fatal then
                            local proc=d.ppmDamage or 0
                            if d.fatal then
                                local wound=d.fatal+(time>=duration*.75 and d.fatalBonus or 0)
                                if d.fatalArmor then wound=wound*d.fatalArmor[time<sunderEnd and sunderStacks or 0] end
                                proc=proc+wound
                            end
                            damage=damage+proc
                            if totals then totals[s.ppmIndex]=(totals[s.ppmIndex] or 0)+proc/duration end
                        end
                        if s.extra then damage=extraAttacks(s,d,time,totals,damage) end
                        sum=sum+damage
                    end
                    if d.demon and s.brandMax and s.brandCharges>0 and time<s.brandEnd then
                        sum=sum+ns.DemonBrandHit(s,d,time,totals)
                    end
                    if s.mark then
                        local stored=ns.MarkDamage(s,d,time,landed)
                        sum=sum+stored
                        if totals then totals[s.mark.index]=(totals[s.mark.index] or 0)+stored/duration end
                    end
                end
                sum=sum+landed
                if totals then totals[index]=(totals[index] or 0)+landed/duration end
            end
        end
    end
    if hunter and hunter.bleed then sum=sum+ns.HunterBleed(hunter,duration,0,totals,duration) end
    if poison and poison.venom then sum=sum+ns.VenomTicks(poison,duration,totals,duration) end
    if f then sum=sum+destructionTicks(f,duration,totals,duration) end
    if s.weaving then sum=sum+priestTicks(s.weaving,duration,totals,duration) end
    if w then sum=sum+wrackAdvance(w,duration,totals,duration) end
    if s.ball then
        sum=sum+fireTicks(s.ball,duration,duration,totals)+fireTicks(s.pyro,duration,duration,totals)
    end
    if s.ignite then
        if burnLeft>0 and duration>=burnAt then
            ignite=ignite+burnTick*(duration>=burnAt+2 and 2 or 1)
        end
        sum=sum+ignite
        if totals then totals[s.ignite]=(totals[s.ignite] or 0)+ignite/duration end
    end
    if s.wounds then
        local _,_,dealt=settle(nextTick,left,tick,duration)
        bleed=bleed+dealt
        sum=sum+bleed
        if totals then totals[s.wounds]=(totals[s.wounds] or 0)+bleed/duration end
    end
    if s.chiliProc then
        local p=s.chiliProc
        sum=sum+p.total
        if totals then totals[p.index]=(totals[p.index] or 0)+p.total/duration end
    end
    if s.grave then
        sum=sum+s.grave.total
        if totals then totals[s.grave.index]=(totals[s.grave.index] or 0)+s.grave.total/duration end
    end
    if s.tusk then
        sum=sum+s.tusk.total
        if totals then totals[s.tusk.index]=(totals[s.tusk.index] or 0)+s.tusk.total/duration end
    end
    if s.matron then
        sum=sum+s.matron.total
        if totals then totals[s.matron.index]=(totals[s.matron.index] or 0)+s.matron.total/duration end
    end
    return sum/duration
end

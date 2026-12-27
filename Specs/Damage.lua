local _,ns=...
local min,max,floor=math.min,math.max,math.floor
local ranks=ns.Ranks
ns.DamageIcons={}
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
    Frostbolt=true, ["Mind Flay"]=true, ["Shadow Word: Death"]=true,
    ["Insect Swarm"]=true, ["Bane of Agony"]=true, ["Earth Shock"]=true,
    Immolate=true, Incinerate=true,
}

-- Experimental single-target DPS rotations. Prepare immutable attack values
-- once per swap. Only timers and accumulated damage change between fights.
-- The priority list a DPS Warrior follows without an explicit choice.
function ns.WarriorRotation(rotation,talents,two)
    if rotation=="fury" or rotation=="fury2h" or rotation=="arms" then return rotation end
    if (talents["Mortal Strike"] or 0)>0 then return "arms" end
    -- Simple Fury now keeps the regular Fury APL when swapping to a
    -- two-hander. Without either capstone use the site's weapon fallback.
    if (talents.Bloodthirst or 0)>0 then return "fury" end
    return two and "arms" or "fury"
end

function ns.PrepareDamage(s,c,a,slot,replacement,omit)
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
    local main,off,bow=item(16),item(17),item(18)
    local hunter=class=="HUNTER"
    local cat,bear=model=="Feral Cat",model=="Feral Bear"
    local rage=bear or class=="WARRIOR"
    local energy=cat or class=="ROGUE"
    local melee=energy or rage or model=="Enhancement" or class=="PALADIN"
    -- A held item can carry a nominal swing speed. Go GetOHWeapon skips it.
    local dual=not s.two and off and off[6]>0 and off[4]~=5 and (class=="ROGUE" or class=="WARRIOR")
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
        local rate=landed*(1+a[19]/1000+a[60]/100)/60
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
    end
    if s.vigilant or s.badge then ns.AvoidanceUses(s,a,enemySwing,bear) end
    if s.deflecting then
        local v=s.deflecting
        local landed=math.min(1,.855+a[17]/1000+a[52]/100+pct("Precision"))
        s.itemParry=v.parryProc*(1-math.exp(-v.ppm*landed*v.duration/60))
    end
    local itemAvoid=(s.itemDodge or 0)+(s.itemParry or 0)
    local hitTaken=(bear and .70 or .80)-itemAvoid-(s.badgeDefense or 0)*(bear and .0008 or .0012)
    -- Apply temporary stats before class conversions. A use at pull can
    -- contribute even if its cooldown exceeds the entire 180s encounter.
    -- Mighty Rage also grants 60 Strength for 20s. Go drinks 1.75 on average.
    if s.ragePotion then a[0]=a[0]+60*20*1.75/180 end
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
                elseif p.hand and hunter then
                    -- Only a melee swing or special of the equipped hand can
                    -- grant a weapon buff. Turret shots never roll one.
                    local mode=c.rotation
                    if mode=="turret" or mode=="multi" or mode=="hawks" and rank("Summon Hawk")>0 then rate=0
                    elseif mode~="melee" then rate=rate*min(1,s.speed/(2*(13.19-4.99)/7+1.5)) end
                elseif p.hand and not melee then rate=0 end
                rate=rate/(1+rate*p.icd)
                up=min(1,rate*p.duration)
                if model=="DPS Warrior" and (p.weapon or p.hand) then
                    up=1-math.exp(-rate*p.duration)
                elseif class=="ROGUE" and p.hand then
                    -- Crusader refreshes on landed attacks from the enchanted hand.
                    -- Estimate special attacks from energy income and Shank's cooldown.
                    local shank=dual and 1/(10+talentValue("Flash of Steel",2)/1000) or 0
                    local energy=10+shank*(ns.RotationRanks.ROGUE.Shank.extra+talentValue("Flash of Steel")-ns.RotationRanks.ROGUE.Shank.cost)
                    local builder=ns.RogueBuilder(c,main[4]==2,dual and main[4]==2 and off[4]==2)
                    local ability=ns.RotationRanks.ROGUE[builder] or ns.RogueRanks[builder]
                    local builders=energy/(ability.cost+talentValue("Efficient Strikes"))
                    local speed=p.hand==17 and off and off[6] or s.speed
                    local specials=p.hand==17 and shank or builders*(ns.RogueKeepsSlice(c) and 1 or 1.2)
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
            elseif melee and not (cat or bear) and ns.AnyHitProc[p.id] then lash=lash+p.damage*p.ppm/60
            elseif dual and p.id==278461 then sky=p.damage*p.ppm/60
            else procDPS=procDPS+rate*p.damage end
        end
    end
    local str=floor((b.Strength+(race.Strength or 0)+a[0]+mark+raid("earth",42))*kings)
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
    if class=="SHAMAN" then int=floor(int*(1+pct("Ancestral Knowledge"))) end
    if class=="PALADIN" then int=floor(int*(1+pct("Divine Intellect"))) end
    if cat then str=floor(str*(1+.02*rank("Heart of the Wild"))) end
    local ap=b.AttackPower+a[14]+raid("shout",115)+raid("might",112)+party("ap",185)
    if hunter then
        assert(bow and bow[6]>0 and bow[11]<=3,"Equip a bow, gun or crossbow.")
        agi=floor(agi*(1+pct("Lightning Reflexes")))
        ap=b.RangedAttackPower+a[15]+2*agi+int*pct("Careful Aim")+raid("might",112)+party("ap",185)
    elseif class=="ROGUE" then ap=ap+str+agi
    else ap=ap+2*str end
    if cat or bear then ap=ap+a[16]+(cat and agi+120 or 180)+30*rank("Predatory Strikes") end
    if class=="SHAMAN" then ap=ap+int*pct("Mental Dexterity") end
    if model=="Enhancement" then
        ap=ap+(c.preset~="raid" and 84 or 0)
        if c.race=="Orc" then ap=ap*(1+.1*30/180) end
    end
    local usesTotem=class=="WARRIOR" or class=="ROGUE"
    if class=="WARRIOR" then
        -- The Protection reference snapshots the +30 AP Wrath Battle Shout.
        -- The DPS lists shout at -3s. The 180s buff reaches its refresh
        -- window after the APL's last allowed refresh (30s remaining).
        ap=ap+(model=="Prot Warrior" and 145 or 115)-raid("shout",115)
        if c.race=="Orc" then ap=ap*(1+.1*30/180) end
    elseif hunter then
        -- Aspect of the Hawk, Hunter's Mark, Trueshot Aura.
        ap=ap+(c.rotation=="melee" and 0 or 120)+90+90*rank("Trueshot Aura")
    elseif model=="Protection" then
        ap=ap+2*floor(str*pct("Divine Strength"))
    end
    -- Weaponmaster gives each hand's axe or polearm its own crit.
    local function axeCrit(weapon)
        return (weapon[4]==1 or weapon[4]==6) and pct("Weaponmaster") or 0
    end
    local crit=a[18]/1400+raid("crit",.03)+pct("Nature's Majesty")
    -- Human racial in sim/core/racials.go applies to physical and spell crit.
    if c.race=="Human" then crit=crit+.01 end
    local haste=1+a[19]/1000+a[60]/100
    local sp=a[5]+.15*rank("Mental Quickness")*ap
    if class=="PALADIN" then sp=sp+int*pct("Champion of the Light") end
    if c.race=="Orc" and model=="Enhancement" then sp=sp*(1+.1*30/180) end
    local meleeCrit=crit+b.PhysicalCritPercent/100+agi*b.CritPerAgiMaxLevel+a[54]/100
        +.01*(rank("Malice")+rank("Thundering Strikes")+rank("Cruelty"))+pct("Sharpened Claws")+pct("Lethal Attacks")
    if class=="ROGUE" or model=="Prot Warrior" or model=="Protection" or model=="Enhancement" or hunter then
        local aura=meleeCrit-b.PhysicalCritPercent/100-agi*b.CritPerAgiMaxLevel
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
    local staff=casterItem(16)
    if staff then spellCrit=spellCrit+(staff.spellCrit or 0) end
    local hit=a[17]/1000+pct("Precision")+pct("Surefooted")+pct("Nature's Reach",2)
    local missBase=.08-hit-a[52]/100
    local dodge=hunter and 0 or max(0,.065-a[21]/1000-a[67]/100-pct("Weapon Expertise"))
    local miss=max(0,missBase)+dodge
    if class=="WARRIOR" then s.warriorMiss=max(0,missBase) end
    local mh=slot==16 and replacement or c.gear[16]
    local ranged,chest=casterItem(18),casterItem(5)
    for i=13,14 do
        local bonus=casterItem(i)
        if bonus and bonus.duration then
            local uptime=bonus.duration/(bonus.cooldown or 180)
            spellCrit=spellCrit+(bonus.crit or 0)*uptime
            hit=hit+(bonus.hit or 0)*uptime
            sp=sp+(bonus.sp or 0)*uptime
        end
    end
    -- Revelation affects only the next eligible owner spell.
    local inheritedCrit=spellCrit
    local enchant=ns.CasterEffects[mh.enchant]
    if class~="MAGE" and enchant and enchant.revelation then spellCrit=spellCrit+(1-spellCrit)*enchant.revelation end
    local resist=max(0,.17-hit-(a[49]+a[53])/100-pct("Shadow Focus"))
    -- Go uses only the strongest major and minor armor reduction.
    -- Faerie Fire and Recklessness share MinorArmorReduction.
    local raidArmor=(class=="ROGUE" or class=="WARRIOR" or model=="Protection" or model=="Enhancement") and 2755 or 3360
    local physical=5500/(5500+max(0,3731-raid("armor",raidArmor)-party("armor",2250)-a[20]))
    if class=="ROGUE" and (main[4]==4 or dual and off[4]==4) then
        local armor=3731-raid("armor",raidArmor)-party("armor",2250)
        physical=5500/(5500+max(0,armor*(1-pct("Hack and Slash",2))-a[20]))
    end
    if class=="WARRIOR" then
        local armor=max(raid("armor",raidArmor),party("armor",2250))
        -- Weaponmaster ignores a share of the remaining armor with a mace or
        -- staff in either hand.
        local function blunt(weapon) return weapon[4]==4 or weapon[4]==8 end
        local pierced=(blunt(main) or dual and blunt(off)) and pct("Weaponmaster",2) or 0
        local function armorLeft(reduction) return 5500+max(0,(3731-reduction)*(1-pierced)-a[20]) end
        if model=="Prot Warrior" then
            -- Protection fills between cooldowns, averaging a 4.5s gap.
            armor=max(armor,2250*(c.preset=="self" and (1-9/48) or 1))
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
            s.clapSwing=max(enemySwing,2/(1-uptime*(1-1/1.2)))
            local dodge=agi*.0005
            local avoidance=.10+dodge+pct("Deflection")+.0012*(a[22]+talentValue("Anticipation")-15)+itemAvoid
            local enraged=1-(1-pct("Enrage",2)*(1-avoidance))^(12/s.clapSwing)
            physical=physical*.90*(1+enraged*pct("Enrage"))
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
    if bear then miss=miss+max(0,.14-a[21]/1000) end
    local speed=hunter and bow[6] or cat and 1 or bear and 2.5 or s.speed
    local weapon=hunter and bow or main
    local swing=((weapon[7]+weapon[8])/(2*weapon[6])+ap/14)*speed+a[37]
    if hunter then
        -- Thorium ammunition, Ancient Sinew quiver, Rapid Fire averaged over one use.
        swing=(swing+(s.rangedBonus or 0)+17.5*speed)*(1+pct("Ranged Weapon Specialization"))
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
        if class=="MAGE" then share=share+.5 end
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
        -- Preserve the reference mitigation and adjust only for temporary gear.
        if itemAvoid>0 or s.badgeArmor then
            s.regen=s.regen*hitTaken/(bear and .70 or .80)/(1+(s.badgeArmor or 0)*.6/5755)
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
        -- The Combat SS reference never activates Adrenaline Rush.
    end
    s.bloodFrenzy=rank("Blood Frenzy")
    s.actions,s.sources={},{}
    local function attack(name,value,cd,cost,cast,magic)
        local i=#s.actions+1
        local d={magic=magic,amount=value*(magic and s.magicTaken or physical),miss=magic and resist or miss,
            crit=magic and spellCrit or meleeCrit,bonus=magic and .5 or 1,
            cd=cd,cost=cost,lock=max(energy and 1 or 1.5,cast or 0)/haste,cast=(cast or 0)/haste}
        s.sources[i],s.actions[i]=name,d
        return d
    end
    local function spell(id,school,cd,adjust,index)
        local r=ranks[id]
        local e=r[index or 5]
        local n=e[3]>0 and r[4]/e[3] or 1
        local damage=(e[1]+e[2]*(sp+a[school]))*n
        local cost=r[2]<0 and -r[2]*b.Mana/100 or r[2]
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
        -- The default APL uses Blade Flurry at -3s only.
        if class=="ROGUE" and rank("Blade Flurry")>0 then
            haste=haste*(1+.2*12/180)
            white.cd=speed/haste
        end
        if hunter then
            -- EV-0302. The pet inherits melee speed and rating. Hawks inherit
            -- ranged speed including the quiver, but exclude haste rating.
            s.hawkSpeed=1.15*(1+a[61]/100)
            s.petSpeed=(1+a[60]/100)*(1+a[19]/1000)
            white.cd=speed/s.hawkSpeed/(1+a[19]/1000)/(1+.40*15/180)
        end
        if rage then white.rage=((s.two or bear) and 4.5 or 3.46)*speed end
        if model=="Prot Warrior" then
            -- Parry haste saves up to 40% of a swing, with a 20%
            -- remaining-time floor. Uniform swing phases save 24% on average.
            local parry=.05+pct("Deflection")+.0004*(talentValue("Anticipation")+a[22]-15)+(s.itemParry or 0)
            white.cd=white.cd/(1+.24*white.cd*parry/enemySwing)
        end
        if not hunter then white.glance=.4 end
        if dual then
            white.miss=max(0,missBase+.19)+dodge
            local oh=passive("Off hand",((off[7]+off[8])/2+ap*off[6]/14+(a[79] or 0))*.5*(1+pct("Dual Wield Specialization")),off[6]/haste)
            -- Furious Precision is restricted to off-hand attacks.
            oh.miss,oh.glance=max(0,white.miss-pct("Furious Precision")),.4
            if class=="WARRIOR" then oh.crit=oh.crit+axeCrit(off)-axeCrit(main) end
            if rage then oh.rage=1.73*off[6]*(1+pct("Dual Wield Specialization",2)) end
        end
        if s.restartsSwing and (class=="WARRIOR" or model=="Protection" or model=="Enhancement") then
            white.opener=white.cd
            if dual then s.actions[2].opener=s.actions[2].cd/2 end
        end
        if melee and (s.windfury or model=="Enhancement") and not (cat or bear) then
            white.wind=#s.actions+1
            local bonus=class=="WARRIOR" and 246 or 315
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
    local pierce=a[12]>=6 and 1+a[12]/(499+a[12]) or 1
    if class=="SHAMAN" then
        -- Tidal Focus applies to all schools.
        resist=max(0,resist-pct("Tidal Focus",3))
        local fire=sp+a[7]
        -- Average the default refresh interval as one extra tick per rank.
        local duration=12+3*rank("Trial by Fire")
        local shock=attack("Flame Shock",((253.5+.214*fire)*pierce+floor(duration/3)*(64+.1*fire))*(1+pct("Concussion")),duration,345,0,true)
        shock.dot=duration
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
        if c.race=="NightElf" then spellCrit=spellCrit+.1*15/180 end
        spellCrit=spellCrit+.03*form
        if rank("Nature's Grace")>0 then s.grace={} end
        local cast=talentValue("Starlight Wrath")/1000
        -- Maintain Moonfire and Insect Swarm with the extended tick counts.
        local duration=12+3*rank("Nature's Splendor")
        local moon=sp+a[6]
        local direct=(139.6+.15*moon)*pierce
        local burn=(60+.13*moon)*duration/3*(1+pct("Genesis"))
        local moonfire=attack("Moonfire",(direct+burn)*(1+pct("Moon and Stars")),duration,375,0,true)
        moonfire.dot,moonfire.period=duration,3
        moonfire.direct=direct/(direct+burn)
        s.moonfire=moonfire
        moonfire.crit=moonfire.crit+pct("Moon and Stars")
        moonfire.bonus=.5+.1*rank("Vengeance")
        moonfire.cost=moonfire.cost*(1+pct("Moonglow"))
        if rank("Insect Swarm")>0 then
            local swarmDuration=12+2*rank("Nature's Splendor")
            if ranged then swarmDuration=swarmDuration+(ranged.swarmSeconds or 0) end
            local swarm=attack("Insect Swarm",(31+.158*(sp+a[10]))*swarmDuration/2*(1+pct("Genesis")),swarmDuration,160,0,true)
            swarm.dot,swarm.period,swarm.direct=swarmDuration,2,0
            swarm.cost=swarm.cost*(1+pct("Moonglow"))
            swarm.bonus=moonfire.bonus
        end
        local star=attack("Starfire",477.4+moon,0,315,3.5+cast+talentValue("Eclipse",2)/1000,true)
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
        star.eclipse=rank("Eclipse")>0
        wrath.charges=talentValue("Eclipse",3)
        wrath.crit=wrath.crit+pct("Eclipse",5)
        star.bonus,wrath.bonus=.5+.1*rank("Vengeance"),.5+.1*rank("Vengeance")
        star.cost=star.cost*(1+pct("Moonglow"))
        wrath.cost=wrath.cost*(1+pct("Moonglow"))*(1+pct("Starlight Wrath",2))
    elseif cat then
        ns.CatRotation(s,c,attack,swing,ap,physical,talentValue)
        if s.shift then
            local flat=s.relic and s.relic.shiftDiscount or 0
            s.shiftCost=floor((-ranks[1322605][2]*b.Mana/100-flat)*(1+pct("Natural Shapeshifter")))
            s.catMana=b.Mana+15*int-280+a[30]
            s.catRegen=a[31]/5+raid("mana",58)+party("mana",17)
            s.catSpirit=spiritRegen
            s.catInnervate=5*(spiritRegen+a[31]/5)-a[31]/5
            s.catCasting=spiritRegen*rank("Reflection")/6
        end
        s.omenICD=10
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
                if not d.dot then d.amount=d.amount+raid("arthas",8)*physical end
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
        if not dual then s.deadlyPoison=nil end
        ns.PreparePoisons(s,c,ap,spellCrit,hit+(a[49]+a[53])/100,omit)
        ns.RogueRotation(s,c,attack,swing,dual and s.actions[2].amount/physical,ap,
            main[4]==2,dual and main[4]==2 and off[4]==2,off and off[6],physical)
    elseif bear then
        local tear=1+pct("Rend and Tear")
        -- Ferocity (16934) covers Maul, Swipe and Primal Bite. Only
        -- Lacerate uses the rage reduction from Shredding Attacks.
        local rageDiscount=talentValue("Ferocity")/10
        if rank("Primal Bite")>0 then
            attack("Primal Bite",(swing+ranks[1238070][5][1])*tear,6,20+rageDiscount)
        end
        if rank("Lacerate")>0 then
            local lacerate=attack("Lacerate",swing*.2*tear,0,15+talentValue("Shredding Attacks",2)/10)
            lacerate.stacking=true
            local bleed=passive("Lacerate bleed",ranks[1235827][5][1]*tear/physical,3)
            bleed.bleedStacks,bleed.miss=true,0
        else
            local swipe=ranks[9908][5]
            attack("Swipe",(swipe[1]+swipe[4]*ap)*tear*(1+pct("Savage Fury")),0,20+rageDiscount)
        end
        local maul=passive("Maul",(swing+ranks[9881][5][1])*tear*(1+pct("Savage Fury")),181)
        maul.trigger,maul.cost=true,15+rageDiscount
        s.actions[1].queue=maul
        s.actions[1].threshold=maul.cost
        -- EV-0334: each of three Barkskins restarts the swing. A cast at a
        -- random point in the swing costs half of one on average.
        s.actions[1].cd=s.actions[1].cd*(1+3*.5*s.actions[1].cd/180)
        -- The bear paw hears Windfury Totem. Its strike is a weapon
        -- special and generates swing rage, without setting off itself.
        local wf
        if s.windfury then
            wf=passive("Windfury",swing+246*speed/14,181)
            wf.trigger,wf.rage=true,s.actions[1].rage
            s.windICD=.1
        end
        -- A white swing uses one roll. Specials and the separate Lacerate
        -- hit can only crit after the avoidance roll succeeds.
        local gift=raid("arthas",8)*physical
        local aura=max(0,meleeCrit-b.PhysicalCritPercent/100-agi*b.CritPerAgiMaxLevel)
        local suppressed=max(0,meleeCrit-.03-min(.018,aura))
        for i,d in ipairs(s.actions) do
            if i==1 or not d.passive or d==maul or d==wf or d.bleedStacks then
                if not d.bleedStacks then
                    d.amount=d.amount+gift
                    if wf and d~=wf then d.wind=#s.actions end
                end
                if d==maul or not d.passive and s.sources[i]~="Swipe" then d.missRefund=.8*d.cost end
                d.crit=suppressed*((i==1 or d.bleedStacks) and 1 or 1-d.miss)
            end
        end
        -- Expected incoming swings after avoidance on the raid boss.
        if raid("thorns",1)>0 then passive("Thorns",18,enemySwing/hitTaken,true).crit=0 end
        if raid("retAura",1)>0 then passive("Retribution Aura",20,enemySwing/hitTaken,true).crit=0 end
    elseif hunter then
        -- Trueshot Aura (20906) grants only ranged attack power.
        local map=b.AttackPower+a[14]+str+agi+raid("shout",115)+raid("might",112)+party("ap",185)
        if c.rotation=="melee" then map=map+50 end -- Aspect of the Beast
        ns.HunterRotation(s,c,attack,passive,spell,rank,pct,talentValue,main,map,ap,swing,speed,haste,
            miss,meleeCrit,b.Mana,a[37],max(0,.065-a[21]/1000))
    elseif model=="Mage" then
        local rotation=ns.CasterRotation(c)
        local hybrid=rotation=="arcaneFire"
        local ffb=rotation=="ffb"
        local barrage=pct("Missile Barrage")
        local function prepareBarrage()
            -- The APL channels rank 7 (10212), whose missiles use 10274.
            s.barrage=spell(10274,6,181,2.5)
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
            if s.barrage then d.barrage=barrage/2 end
        end
        local function fireBlast()
            local blast=spell(10199,7,8+talentValue("Improved Fire Blast")/1000)
            blast.amount=blast.amount*(1+pct("Improved Fire Blast",2))
            blast.crit=blast.crit+pct("Incineration")
            return blast
        end
        local fireStart,fireEnd
        if rotation=="fire" or hybrid or ffb then
            -- Deep Fire refreshes Arcane Blast before its 18 second expiry.
            if not ffb and rank("Arcane Blast")>0 then
                sp=sp+.12*int
                local ab=spell(1239700,6,16.5)
                if not s.barrage and barrage>0 then prepareBarrage() end
                if s.barrage then ab.barrage=barrage end
            end
            if hybrid and rank("Arcane Wrath")>0 then wrath() end
            if chest then s.restore=s.restore+(chest.mana or 0) end
            fireStart=#s.actions+1
            if rank("Pyroblast")>0 and rank("Heating Up")>0 then
                local pyro=spell(18809,7,0,-ranks[18809][3])
                local tick=ranks[18809][6]
                pyro.burn,pyro.interval=(tick[1]+tick[2]*(sp+a[7]))*s.magicTaken,tick[3]
                s.pyro=pyro
            end
            local blast=fireBlast()
            s.blast=blast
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
                -- Stack Improved Scorch before spending Fire Blast.
                s.actions[#s.actions-2],s.actions[#s.actions-1]=scorch,blast
                s.sources[#s.actions-2],s.sources[#s.actions-1]="Scorch","Fire Blast"
            else
                local ball=spell(10151,7,0,talentValue("Accelerant")/1000)
                if s.barrage then ball.barrage=barrage/2 end
                local tick=ranks[10151][6]
                ball.burn,ball.interval=tick[1]*s.magicTaken,tick[3]
                s.ball=ball
            end
            fireEnd=#s.actions
        elseif rotation=="arcane" and rank("Arcane Blast")>0 then
            if rank("Arcane Wrath")>0 then wrath() end
            fireBlast()
            fireStart,fireEnd=#s.actions,#s.actions
            local ab=spell(1239700,6,0)
            if s.barrage then ab.barrage=barrage end
        elseif rotation=="arcane" then
            if rank("Arcane Wrath")>0 then wrath() end
            local d=spell(25346,6,0,5)
            d.amount,d.cost=d.amount*5,ranks[25345][2]
        else
            if rank("Ice Lance")>0 and rank("Fingers of Frost")>0 then
                local lance=spell(1240047,8,8)
                lance.amount=lance.amount*(1+ranks[1240047][6][1]/100)
                lance.frost=true
                lance.crit=min(1,lance.crit+pct("Shatter"))
                lance.bonus=.5+.1*rank("Ice Shards")
                lance.opener=181
                s.lance=lance
            end
            local d=spell(25304,8,0,-.1*rank("Improved Frostbolt"),6)
            d.frost=true
            d.bonus=.5+.1*rank("Ice Shards")
            d.lance=s.lance
        end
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
                d.firePower=pct("Fire Power")
                d.crit=d.crit+pct("Critical Mass")
                if s.ignite then d.ignite=ignite end
            end
        end
    elseif model=="DPS Priest" then
        local pain=spell(10894,11,18+3*rank("Improved Shadow Word: Pain"))
        pain.amount,pain.dot=pain.amount*pain.cd/18,pain.cd
        if rank("Devouring Contagion")>0 then
            local plague=attack("Devouring Plague",8*(106+.1*(sp+a[11])),24,985*(1+pct("Devouring Contagion")),0,true)
            plague.crit,plague.dot=0,24
        end
        local blast=spell(10947,11,8-.5*rank("Improved Mind Blast"))
        blast.cd=blast.cd+blast.cast
        spell(1309636,11,18)
        -- Mind Flay channels three fixed ticks. Only completed ticks
        -- count when combat ends, including the Improved Mind Flay ramp.
        local flay=spell(18807,11,0)
        flay.dot,flay.cast,flay.lock,flay.firstTick=nil,ranks[18807][4],ranks[18807][4],ranks[18807][5][3]
        flay.crit=spellCrit
        -- Shadowform doubles the crit bonus and enables periodic critical hits.
        for _,d in ipairs(s.actions) do
            if not d.passive and rank("Shadowform")>0 then d.bonus,d.crit=1,spellCrit end
        end
        for _,d in ipairs(s.actions) do
            if not d.passive and d.cast==0 then d.amount=d.amount*(1+pct("Twin Disciplines")) end
        end
        local ramp=1+pct("Improved Mind Flay")
        local total=1+ramp+ramp*ramp
        flay.amount=flay.amount*total/3
        flay.oneTick,flay.twoTicks=1/total,(1+ramp)/total
        -- Inner Focus gives a free channel. Use the base mana cost before Shadowform.
        if rank("Inner Focus")>0 then
            s.restore=(s.restore or 0)+flay.cost
            if s.matron then flay.innerFocus=true end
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
        if active then
            sp=sp+60*pct("Demonic Knowledge")
            ns.DemonPet(s,c,passive,sp,sp+a[7],sp+a[11],inheritedCrit,resist,a,rank,pct,int)
        end
        if demo or rotation=="destro" then
            -- Wisdom, improved Mana Spring and one Mana Tide per fight.
            s.regen=s.regen-raid("mana",58)+raid("mana",36/5+12/2+4*363/180)
            s.wisdom=raid("mana",59*.5)
        end
        haste=(1+a[19]/1000)*(1+a[62]/100)*(1+a[59]/100)
        if demo then
            ns.Demonology(s,c,spell,sp+a[7],sp+a[11],spellCrit,rank,pct,talentValue,fire,dark)
        elseif rotation=="wrack" then
            -- The upstream aff_wrack preset sacrifices the Imp (18789).
            -- Two 15s Blood Fury windows increase both general and school power.
            if c.race=="Orc" then sp=sp+.1*(sp+a[11])*30/180 end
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
        -- Replace the utility totems once and Searing twice; Mana Tide replaces Mana Spring.
        s.start=s.start-(225+250+2*100+2*170)*(1+pct("Totemic Focus")+(s.totemDiscount or 0))
        local totem=ranks[10436][5]
        passive("Searing Totem",(totem[1]+totem[2]*(sp+a[7]))*(1+pct("Call of Flame")),2.2,true).bonus=.5+.1*rank("Elemental Fury")
        local cast=talentValue("Elemental Alacrity")/1000
        local chain=spell(10605,10,6,cast)
        -- Go starts the cooldown on cast completion. The single-target
        -- APL checks Chain Lightning before refreshing Flame Shock.
        chain.cd=chain.cd+chain.cast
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
        s.start=max(0,s.start-(225+250+100+650)*discount+4*s.regen)
        local magma=attack("Magma Totem",9*(73+.033*(sp+a[7]))*fire,18,650*discount,0,true)
        magma.dot,magma.totemCast,magma.lock=18,true,1
        -- Weapon imbue 439431 has its own 1.5s ICD. Elemental Weapons
        -- multiplies the bonus AP of rank 4 (16361), not the full swing.
        local wind=s.actions[s.actions[1].wind]
        s.windICD=1.5
        wind.amount=2*(swing+333*(1+pct("Elemental Weapons",3))*speed/14)*physical
        local nature=1+pct("Concussion")
        if rank("Stormstrike")>0 then
            local normal=s.two and 3.3 or main[4]==2 and 1.7 or 2.4
            local strike=attack("Stormstrike",swing+(normal-speed)*ap/14,8,-ranks[17364][2]*b.Mana/100)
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
        -- Category 19 is shared. Budget one Flame Shock refresh per DoT
        -- duration, with Earth Shock using the remaining cast opportunities.
        local shared=6+talentValue("Reverberation")/1000
        local refresh=12+3*rank("Trial by Fire")
        local shock=spell(10414,10,1/(1/shared-1/refresh))
        shock.bonus=.5+.1*rank("Elemental Fury")
        shock.opener=shared
        shock.stormCharge=s.stormstrike
        shock.amount=shock.amount*nature
        shock.cost=shock.cost*(1-.45*rank("Shamanistic Focus"))
        local nova=attack("Fire Nova",(245.5+.143*(sp+a[7]))*fire*(1+pct("Trial by Fire")),10+talentValue("Trial by Fire",2)/1000,375,0,true)
        nova.bonus=shock.bonus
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
        -- Seal of the Crusader rank 6 at -1.5s, before Fury.
        s.start=s.start-160
        local relic=slot==18 and replacement or c.gear[18]
        local jotc=ns.Spells[20303][1][1]+(relic and relic.id==23203 and 33 or 0)
        -- Defense relative to the level 63 target. Each point adds
        -- 0.04 percentage points each to block, dodge, miss and parry.
        local defense=s.setDefense+a[22]+talentValue("Anticipation")-15+((s.setCounts[2108] or 0)>=2 and ns.JusticeDefense or 0)
        -- When Holy Shield expires mid-GCD, wait on average half a GCD.
        -- Estimate busy time from Consecration, Strike and seal refreshes.
        local occupied=1.5*(1/(8+delay)+1/strikeCD+1/30)
        local uptime=10/(10+delay+.75*occupied)
        -- Redoubt rolls on each attack taken. Four prior swings fit
        -- strictly inside its ten-second window on the boss swing clock.
        local redoubt=pct("Redoubt")*(1-.9^4)
        local baseBlock=.05+a[23]/500+.0004*defense+redoubt
        local chance=pct("Shield Specialization",2)
        local strikeMana=sworn and .04*s.pool*strikeRate*chance or 0
        -- Below full mana coverage, Shield shares the remaining pool
        -- with Consecration after seals, judgements and Holy Strike.
        local budget=s.regen+s.start/180+strikeMana-200/30-91/(10+delay-rank("Improved Judgement"))-20*strikeRate
        local spend=240/10+565*(1+pct("Holy Conduit"))/8
        local blocks=0
        for i=1,3 do
            local income=.04*s.pool*blocks*chance/(1+enemySwing*blocks*chance)
            local active=min(1,max(0,(budget+income)/spend))
            blocks=shield and (baseBlock+.30*rank("Holy Shield")*uptime*active)/enemySwing or 0
        end
        local reckon=blocks*pct("Reckoning")
        if reckon>0 then passive("Reckoning",swing,1/reckon) end
        local sealRate=(1-miss)*(haste/speed+reckon)+strikeRate
        -- Pay for each 30s seal. Credit expected hits over the remaining
        -- duration, so running out of mana also interrupts seal damage.
        local seal=attack("Seal of Fury",(fury[1]+fury[2]*(sp+a[9]))*(1+pct("Improved Seals"))*30*sealRate,30,200,0,true)
        seal.miss,seal.crit,seal.dot=0,meleeCrit,30
        s.blockRate=blocks
        local siphon=ns.SiphonHealth[mh.id]
        if siphon then
            local rate=siphon.ppm/60*speed*sealRate
            passive("Siphon Health",siphon.damage,1/rate,true).crit=0
        end
        -- A block proc locks out the next two-second swing for 3s.
        -- Shieldsworn has its own independent mana trigger.
        local returns=blocks*chance/(1+enemySwing*blocks*chance)
        if shield and s.openingBlock then
            -- Stabilized is spent at pull. Its extra mana is available
            -- during the opening casts, not during late mana starvation.
            local boosted=blocks+s.openingBlock/enemySwing
            s.blockSwing=enemySwing
            s.openingManaChance=enemySwing*(boosted*chance/(1+enemySwing*boosted*chance)-returns)
            s.blockRate=blocks+s.openingBlock*s.blockWindow/(180*enemySwing)
        end
        s.regen=s.regen+.04*s.pool*(returns+(sworn and strikeRate*chance or 0))
        local judge=spell(20414,9,10+delay-rank("Improved Judgement"))
        -- Fury uses ranged hit and crit. Swift Judgement has its own
        -- one-minute cooldown and consumes neither mana nor a GCD.
        judge.cost,judge.lock,judge.opener=91,0,judge.cd
        judge.amount=judge.amount*(1+pct("Improved Seals"))+ranks[20414][5][2]*jotc
        judge.miss,judge.crit,judge.bonus=max(0,missBase),meleeCrit,1
        if rank("Swift Judgement")>0 then
            local swift=passive("Swift Judgement",judge.amount/s.magicTaken,60,true)
            swift.miss,swift.crit,swift.bonus=judge.miss,judge.crit,1
            swift.seal,seal.swift=seal,swift
        end
        -- Eight single-target ticks of 12 base + 27 marked damage.
        local ground=spell(20924,9,8+delay)
        ground.amount=((39+.042*(sp+a[9]))*s.magicTaken+.042*jotc)*8
        ground.dot,ground.cost=8,ground.cost*(1+pct("Holy Conduit"))
        if shield and rank("Holy Shield")>0 then
            local holy=spell(1239570,9,10+delay,0,6)
            -- Only the Shieldsworn copy can crit. Prorate the final activation.
            local copies=sworn and strikeRate or 0
            holy.dot=10
            -- 456544 copies the rank's base damage without the block
            -- spell's spell-power coefficient (paladin/holy_shield.go).
            local copyDamage=ranks[1239570][6][1]*s.magicTaken
            if s.openingBlock then holy.openingDamage=holy.amount*s.openingBlock/enemySwing end
            holy.amount=10*(holy.amount*(baseBlock+.30)/enemySwing+copyDamage*copies)
            holy.crit=holy.crit*copies/(blocks+copies)
        end
        local strike=spell(10333,9,strikeCD)
        local normalized=swing+((s.two and 3.3 or 2.4)-speed)*ap/14
        -- Holy Strike halves weapon, flat and personal spell power together.
        -- The opening Crusader judgement contributes the full coefficient.
        strike.amount=.5*(strike.amount+normalized*s.magicTaken)+ranks[10333][5][2]*jotc
        strike.miss,strike.crit,strike.bonus=miss,meleeCrit,1
        if s.windfury then
            strike.wind=s.actions[1].wind
            s.windICD=.1
            s.actions[strike.wind].amount=(swing+246*speed/14)*physical
        end
        -- Retaliate only against swings that were not avoided.
        local avoided=.15+pct("Deflection")+.0012*defense+itemAvoid
        passive("Retribution Aura",20,enemySwing/(1-avoided),true).crit=0
        if s.dragonMark then
            -- One raid boss hit consumes the 500 absorb. A tick requires
            -- avoiding every preceding swing. Average only surviving ticks.
            local v=s.dragonMark
            for tick=v.period,179,v.period do
                s.regen=s.regen+v.shieldMana*avoided^floor(tick/enemySwing)/180
            end
        end
        if raid("thorns",1)>0 then passive("Thorns",18,enemySwing/(1-avoided),true).crit=0 end
        if s.exorcism then spell(10314,9,15) end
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
            if prot then return end
            d.untilTime,s.rend=144,d
            -- Arms can refresh one global early. Fury enters Battle
            -- Stance for an expired Rend, or refreshes while already in it.
            if warriorRotation=="fury" then s.refreshRend=d
            elseif arms then d.cd=d.dot-1.5 end
            weave(d,fury2h and 30 or 35)
        end
        if prot then
            local incoming=s.clapSwing
            -- Shield Block and shouts consume rage outside our damaging casts.
            s.regen=s.regen-(shield and 10/5 or 0)-10/30-10/120
            -- Revenge has priority over Shield Slam. Without Shield Block,
            -- wait for a dodge or parry plus half the five-second cooldown.
            local avoid=.05+pct("Deflection")+agi*.0005+.0008*(a[22]+talentValue("Anticipation")-15)+itemAvoid
            local interval=shield and 5 or 2.5+incoming/avoid
            local revenge=ranks[c.bookRevenge and 25288 or 11601][5]
            attack("Revenge",(revenge[1]+(s.revengeBonus or 0)+revenge[4]*ap)*(1+pct("Improved Revenge")),interval,5)
            if shield and rank("Shield Slam")>0 then
                local block=floor(a[24]+max(0,str*.05-1))
                attack("Shield Slam",ranks[23925][6][1]+2*block,6,20)
            end
            local clap=attack("Thunder Clap",103+.07*ap,20,20+talentValue("Improved Thunder Clap")/10)
            clap.miss,clap.crit,clap.bonus=resist,spellCrit,.5
            -- The off-hand timer gates Rend. Dual wield also enables the
            -- fallback Sunder cast whenever no higher priority action is ready.
            if dual then rend() end
            attack("Sunder Armor",0,dual and 0 or 7,15).miss=0
            if not dual and (shield or rank("Shield Slam")==0) then rend() end
            local counter=passive("Retaliation",swing,incoming/hitTaken)
            counter.opener,counter.untilTime=incoming,15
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
            if not arms and rank("Spearing Strike")>0 and (giant or not fury2h) then spear=spearing() end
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
            if s.windfury and (arms or s.bloodthirst) then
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
        -- Old profiles have no spellbook data. Use the reference rank for
        -- their rotation, but always respect explicit live spellbook values.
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
                d.amount=d.amount+raid("arthas",8)*(class=="ROGUE" and physical or 1)
                if name~="Off hand" and name~="Windfury" and name~="Thunder Clap" then d.wind=wf end
            end
        end
        if wf then
            s.windICD=.1
            s.actions[wf].rage=white.rage
        end
    end
    for i,d in ipairs(s.actions) do
        if hunter and not d.passive and not d.hunterMelee then
            d.bonus=d.bonus+pct("Mortal Shots")
            d.cost=d.cost*(1+pct("Efficiency"))
        elseif class=="WARRIOR" and not d.passive then
            -- Melee haste leaves casts and the global cooldown alone.
            d.cast=d.cast*haste
            d.lock=s.sources[i]=="Slam" and ns.SlamRank.cast+talentValue("Improved Slam",2)/1000 or 1.5
            d.bonus=d.bonus+pct("Impale")
            d.cost=max(0,d.cost+talentValue("Focused Rage")/10)
            if model=="Prot Warrior" then
                local name=s.sources[i]
                if name=="Shield Slam" or name=="Revenge" or name=="Rend" then d.missRefund=.8*d.cost end
            end
        elseif class=="DRUID" then
            d.amount=d.amount*(1+pct("Naturalist",2))
            if (cat or bear) and (not d.passive or d.trigger or d.bleedStacks) then d.bonus=d.bonus+pct("Natural Instinct") end
        elseif not d.passive and class=="MAGE" then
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
            d.cost=d.cost*(1-.02*rank("Arcane Concentration")*(1-d.miss))*(1-eureka)
        elseif not d.passive and class=="SHAMAN" then
            d.focus=d.magic and rank("Elemental Focus")>0
            if d.magic and not d.totemCast then d.cost=d.cost*(1+pct("Convection")) end
            if d.lowCost then d.lowCost=d.lowCost*(1+pct("Convection")) end
            d.refund=s.water
        end
        if d.magic and not d.passive and (class=="MAGE" or class=="SHAMAN" or class=="WARLOCK" or class=="PRIEST" or model=="Balance") then
            local name=s.sources[i]
            if binary[name] then d.miss=max(0,d.miss-a[12]/600) end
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
            if secondary.id==286982 then
                name="Unearthed Barrier"
                if s.areas and s.areas[5] then damage=damage*2 end
            end
            if aegis then ns.DamageIcons[name]=1293539 end
            local proc=passive(name,damage,1/(s.blockRate or .2),true)
            if aegis then proc.miss,proc.crit=0,0 end
        end
    end
    if s.spike and shield and (model=="Protection" or model=="Prot Warrior") then
        -- Warrior Shield Block covers roughly one incoming attack every five seconds.
        local spike=passive("Shield Spike",s.spike,1/(s.blockRate or .2))
        spike.miss,spike.crit=0,0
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
        d.fatal=p.damage*physical*p.ppm*hand[6]/60
        d.fatalBonus=d.fatal*ns.FatalWound[p.id]
        d.onHit=true
    end
    if hunter then
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if name=="Melee" or name=="Raptor Strike" or name=="Windfury" or name=="Bladestorm" or (d.hunterMelee and not d.magic) then
                if s.ravager and d~=s.ravager.tick then d.ravager=s.ravager end
                fatal(d,s.fatalMain,main)
                if s.mainEnchant then
                    d.ppmDamage=s.mainEnchant*max(0,1-resist)*(1+.5*spellCrit)
                    d.onHit=true
                end
            elseif name=="Auto Shot" or name=="Aimed Shot" or name=="Multi-Shot" or name=="Arcane Shot" or name=="Serpent Sting" or name=="Sniper Shot" then
                d.miss=max(0,d.miss-a[64]/100)
                if d.crit>0 then d.crit=d.crit+a[65]/100 end
            end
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
        if s.mainEnchant or s.fatalMain then
            s.ppmIndex=#s.sources+1
            s.sources[s.ppmIndex]="Weapon effects"
        end
    end
    if s.dynamite then
        -- Average the throw as a separate fire hit on the 60s explosive cooldown.
        local bomb=passive("SAF-T Clever Dynamite",400,60,true)
        bomb.opener=1
        ns.DamageIcons["SAF-T Clever Dynamite"]=1269282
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
        if lash+sky>0 or s.mainEnchant or s.offEnchant or s.fatalMain or s.fatalOff then
            s.ppmIndex=#s.sources+1
            s.sources[s.ppmIndex]="Weapon effects"
        end
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if name=="White" then s.white=d end
            if not d.magic and d.amount>0 and not d.dot and not d.bleedStacks and name~="Gear procs"
                and name~="Shield Spike" and not (s.guardian and name==s.guardian.name) then
                local oh=name=="Off hand" or name=="Shank"
                local hand=oh and off or main
                if class=="ROGUE" and (hand[4]==2 or hand[4]==3) then
                    d.crit=d.crit+pct("Hack and Slash")
                end
                d.offhand,d.sword=oh,sword(hand)
                if s.ravager and not oh and d~=s.ravager.tick then d.ravager=s.ravager end
                if s.ppmIndex then
                    local enchant=oh and (s.offEnchant or 0) or (s.mainEnchant or 0)
                    d.ppmDamage=(d.doubleStack and 2 or 1)*((lash+(oh and 0 or sky))*hand[6]+enchant)*max(0,1-resist)*(1+.5*spellCrit)
                end
                d.onHit=s.extra or s.poisons or d.ppmDamage
                if oh then fatal(d,s.fatalOff,hand) else fatal(d,s.fatalMain,hand) end
            end
        end
    end
    if s.poisons then
        local n=#s.sources
        s.sources[n+1],s.sources[n+2]="Instant Poison","Deadly Poison"
        s.poisons.main,s.poisons.off=n+1,n+2
    end
    ns.DungeonActions(s,c)
    ns.TierOneActions(s,c)
    ns.OtherSetActions(s,c,main,off)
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
            local rolls=3*strikes*(1+.2*(1-white.miss)*3)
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
                d.lacerationHits=(not hunter or name=="Melee" or name=="Raptor Strike" or name=="Windfury" or d.hunterMelee and not d.magic) and 1 or 0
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
            d.feedsRage=(s.reckless or s.wrathChance) and swing
            if s.flurry and not d.magic and not d.dot and d.amount>0 and name~="Gear procs" then
                d.flurry,d.usesFlurry=true,swing
            end
            if s.fury then
                if s.sunderScale and not d.dot and not d.magic and d.amount>0 and name~="Gear procs" then
                    d.armorScale=s.sunderScale
                end
                if (d.rage and not d.offhand or name=="Heroic Strike") and s.rend then d.thrill=pct("Bloodthrill") end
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
        s.sources[index]=#s.spellProcs==1 and ns.LandedSpellProcs[s.spellProcs[1].id] or "Spell effects"
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if d.magic and not d.passive and d.amount>0 and d~=s.wrack
                and name~="Mind Flay" and name~="Consecration" then
                -- Each missile is a separate cast, unlike a channel pulse.
                local casts=name=="Arcane Missiles" and 5 or 1
                local amount=0
                for _,p in ipairs(s.spellProcs) do
                    local chance=p.ppm>0 and min(1,p.ppm*max(1.5,d.cast/casts)/60) or p.chance
                    -- Engulfing Shadows (EV-0025) rolls on landed spells.
                    -- Enhancement spends much of the fight in melee. Fire
                    -- Nova's triggered hit and Magma pulses cannot proc it.
                    if model=="Enhancement" and p.id==17780 then
                        if d.totemCast or name=="Fire Nova" then chance=0
                        else d.returnPower=(d.returnPower or 0)+ns.CasterEffects[p.id].manaPerProc*chance end
                    end
                    local factor=p.duration>0 and 1 or (1-resist)*(1+.5*spellCrit)
                    amount=amount+p.damage*chance*factor*casts
                end
                d.weaponDamage,d.weaponIndex=amount,index
            end
        end
    end
    if s.poker or s.eye or s.thorn then ns.PrepareHitEffects(s,hunter,resist,spellCrit) end
    if s.tusk or s.matron then ns.PrepareCombatProcs(s,hunter,speed,dual and off,resist,spellCrit) end
    if s.brandMax then ns.DemonBrandSource(s) end
    return ns.PrepareActions(s,180)
end

function ns.PrepareActions(s,duration)
    s.duration=duration
    s.clocks,s.priority={},{}
    for i,d in ipairs(s.actions) do
        if s.sliceHaste and (s.sources[i]=="White" or s.sources[i]=="Off hand") then d.swing=true end
        d.index=i
        d.minCombo=d.spendAt or d.slice and 1 or d.finisher or (d.combo and d.combo<0 and 5) or 0
        d.maxCombo=d.limit or d.combo and d.combo>0 and 4 or 5
        d.start=d.opener or d.queued and 0 or d.trigger and 181 or d.execute and 144 or d.endPhase and 120 or 0
        d.modifies=d.charges or d.bleedStacks or d.returnPower or d.stacking or d.doom or d.execute or d.dot
        d.simple=d.passive and not d.wound and not d.refund and not d.queue and not d.untilTime and not d.modifies and not d.rage and d.cost==0
        d.critRoll=1-d.crit
        d.critFactor=1+d.bonus
        d.glanceRoll=d.glance and d.miss+d.glance or 0
        d.lastCast=duration-(d.firstTick or d.cast)
        d.need=d.cost+(d.reserve or 0)
        -- Queued strikes replace a scheduled swing and never run independently.
        if not (d.trigger and d.cost>0) then
            local list=d.passive and s.clocks or s.priority
            if d.totemCast or d==s.pyro then table.insert(list,1,d) else list[#list+1]=d end
        end
    end
    if s.brandMax and s.destro and s.destro.fireBuild then
        -- Searing Pain is both the brand refresh and the last filler.
        s.priority[#s.priority+1]=s.destro.pain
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
                        if roll<white.glanceRoll then amount=amount*.65
                        elseif roll>white.critRoll then amount=amount*white.critFactor end
                        damage=damage+amount
                        if totals then totals[p.index]=(totals[p.index] or 0)+amount/s.duration end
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

function ns.DamageFight(s,seed,totals)
    if s.tusk or s.matron then ns.ResetCombatProcs(s,seed,s.duration) end
    if s.grace then s.grace.pending,s.grace.expires=nil,0 end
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
    if s.pyro then s.pyro.burnStart=nil end
    if s.lance then s.lance.cooldown=0 end
    local lacerations=s.lacerations
    if lacerations then ns.ResetLacerations(lacerations,seed) end
    if s.poker then s.poker.seed,s.poker.stacks,s.poker.expires=seed*69621%M,0,0 end
    local cold,tea=s.coldBlood,s.thistleTea
    if s.mark then
        s.mark.expires,s.garrote.bleedStart=0,nil
        if s.rupture then s.rupture.bleedStart=nil end
    end
    local stackCount,stackExpiry,stackSeed=0,0,seed
    local totemSeed,totemReady=seed*69621%M,0
    if s.stormstrike then s.stormstrike.expires=0 end
    local flaw,focus=false,false
    local vulnerabilityEnd,amplified=0,false
    local corruptAt,corruptLeft,tranceEnd,tranceSeed=0,0,0,seed*69621%M
    local omenReady,omenEnd=0,0
    local focusSeed=seed*48271%M
    if s.poisons then ns.ResetPoisons(s.poisons,seed) end
    if s.extra then
        s.extraSeed=seed*48271%M
        for i=1,#s.extra do s.extra[i].ready=0 end
    end
    local masteryReady,masteryEnd,flameEnd=0,0,0
    local duration,sliceEnd=s.duration,0
    local blockAt,blockSeed=s.blockSwing,s.blockSwing and seed*48271%M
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
            f.pulled,f.decimate=f.fireBuild and f.shards==0,0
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
        if d.sequenceArcane then d.second=false end
    end
    local time,gcd,power,combo,sum,wind=0,0,s.start,0,0,0
    local mana,manaAt,spent,innervate=s.catMana,0,-5,0
    local shift,restore,gem,lastSpend=0,s.restore,s.gems and 0 or 181,-5
    local eclipse,stacks,expiry,eclipseEnd=0,0,0,0
    local waterCharges=s.water and 3 or 0
    local clocks,priority,regen=s.clocks,s.priority,s.regen
    local pool,rest,tap,shifting,frenzy=s.pool,s.rest,s.tap,s.shift,s.bloodFrenzy==2
    local potion,rune=s.potion or 181,s.rune and 0 or 181
    local potionAt=s.potionAt or pool
    local lowPower=pool*.2
    -- Skip all recovery checks for non-mana users and nearly full mana bars.
    -- The Elemental APL calls Mana Tide below 50%, downranking below 20%.
    local restoreAt=s.masteryChain and pool*.5 or s.moonfire and pool*.4 or lowPower
    local itemThreshold=rest and max(restoreAt,pool-1100) or -1
    local nclocks,ncasts=#clocks,#priority
    local builderCost,shank=s.builderCost,s.shank
    -- Cache the common swing and proc clocks in priority order. Additional
    -- guardians and item timers use the same tie rule in the overflow loop.
    local c1,c2,c3,c4,c5=clocks[1],clocks[2],clocks[3],clocks[4],clocks[5]
    -- Cache independent hand streams. Only successful Deadly procs
    -- need the tick and stack calculations.
    local poison=s.poisons
    local instantSeed,deadlySeed,instantChance,deadlyChance
    if poison then
        instantSeed,deadlySeed=poison.instantSeed,poison.deadlySeed
        instantChance,deadlyChance=poison.instantChance,poison.deadlyChance
    end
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
            if time>=gem and pool-power>=1100 then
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
                if s.gems then restore=restore+max(0,lastSpend+5-time)*rest end
                power=min(pool,power+restore)
                restore=nil
                gcd=time+s.channel
            end
        end
        if focus and s.omenICD and time>=omenEnd then focus=false end
        if shifting and power<=53 and time>=gcd and (shift<=time or innervate==0) then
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
        if gcd<=wake then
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
                local ready=f and destructionReady(s,f,d,max(time,gcd),duration) or d.ready
                if d==refresh then ready=gcd end
                if f and f.fireBuild and i==ncasts and f.pulled then ready=d.ready end
                if w and d==w.coil then
                    ready=max(time,gcd,ready,duration-w.bolt.cast)
                    if ready+20/24>duration or tranceEnd>ready then ready=181 end
                end
                if d==w and tranceEnd>max(time,gcd) then ready=181 end
                if d==s.pyro and d.ready>0 then
                    ready=heat==3 and heatEnd>max(time,gcd) and time or 181
                end
                if d==s.scorch and d~=s.ball and (s.scorchChance==0 or (scorches==5 and scorchEnd-max(time,gcd)>5)) and
                    (s.ball.ticks or s.blast.ready-max(time,gcd)>=s.ball.cast) then ready=181 end
                if d==s.moonfire and ready>duration-2.5 then ready=duration-2.5 end
                if ready<=wake then
                    -- Finish with three points if the fight is about to end.
                    if combo<d.minCombo then
                        if d.finisher and combo>=3 then ready=max(ready,duration-6)
                        else ready=181 end
                    end
                    if ready<=wake and combo<=d.maxCombo and (not d.eclipse or eclipse>0) then
                        if ready<gcd then ready=gcd end
                        if ready<time then ready=time end
                        local missing=(focus and d.focus and (not d.omen or ready<omenEnd) or time==0 and d.totemCast) and 0 or (d.lowCost and power<lowPower and d.lowCost or d.need)-power
                        if missing>.00001 and not tap then
                            if rest and rest>0 then
                                local delay=max(0,lastSpend+5-time)
                                local wait=missing<=delay*regen and missing/regen or delay+(missing-delay*regen)/(regen+rest)
                                if time+wait>ready then ready=time+wait end
                            elseif regen>0 then
                                local affordable=time+missing/regen
                                if affordable>ready then ready=affordable end
                            else ready=181 end
                        end
                        if d.eclipse and ready>=eclipseEnd then ready=181 end
                        if d.period and ready>=duration-8 then
                            ready=d==s.moonfire and max(ready,duration-2.5) or 181
                        end
                        if s.fury then
                            if d.afterSwing and ready>actions[1].ready-actions[1].cd/swingRate+.55 then ready=181 end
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
                        if d.rip and ready<duration-8 and d.rip.ready<ready+4 then ready=181 end
                        if (d.slice or d.spendAt) and ready>=duration-6 then ready=181 end
                        if d.endOnly then ready=max(ready,duration-6) end
                        if d.requireBleed and d.requireBleed.ready<ready+3 then ready=181 end
                        if shank and d==shank and power+(ready-time)*regen>80 then ready=181 end
                        if d.raptor and ready<d.raptor.ready and power>=d.sharedShot.cost then ready=181 end
                        if ready<wake or (ready==wake and index and d.index<index) then
                            index,wake=d.index,ready
                            if ready==gcd then break end
                        end
                    end
                end
            end
        end
        if not index then break
        else
            if rest then
                if s.innervateCost and innervate>time then
                    local seconds=max(0,min(wake,innervate)-max(time,innervate-20))
                    power=power+seconds*s.restore/20
                end
                local full=max(lastSpend+5,innervate)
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
            if blockAt then
                while blockAt<=wake and blockAt<s.blockWindow do
                    blockSeed=blockSeed*16807%M
                    if blockSeed<s.openingManaChance*M then power=power+.04*pool end
                    blockAt=blockAt+s.blockSwing
                end
                if blockAt>=s.blockWindow then blockAt=nil end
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
            local landed
            local cast=d.cast
            if d.seal and time>=d.seal.ready then
                -- Fury expired. A new seal wakes the off-GCD cast.
                d.ready=181
            elseif d.simple then
                if d.manaCost then
                    ns.DemonMana(d,time)
                elseif time<sliceEnd and d.swing then
                    d.ready=time+swingDelay(d.cd,sliceEnd-time,s.sliceHaste)
                else d.ready=time+d.cd end
                seed=seed*16807%M
                local roll=seed/M
                if roll>=d.miss then
                    local amount=d.amount
                    if lacerations and d.laceration then
                        amount=amount+d.laceration*ns.Lacerations(lacerations,time,d.lacerationHits)
                    end
                    if roll<d.glanceRoll then amount=amount*.65
                    elseif roll>d.critRoll then amount=amount*d.critFactor end
                    if d.wind and time>=wind then
                        seed=seed*16807%M
                        if seed/M<.2 then actions[d.wind].ready=time wind=time+(s.windICD or 3) end
                    end
                    landed=amount
                end
            elseif d.slice then
                power=power-d.cost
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
                d==f.filler and f.pulled and duration-time>60 and power<pool*f.tapAt and
                (not f.fireBuild or s.brandCharges>0 and s.brandEnd-time>=2.5)) then
                power=min(pool,power+tap)
                if s.petSpell and s.petSpell.share>0 then ns.DemonMana(s.petSpell,time,tap) end
                gcd=time+1.5
            else
                local useQueue=d.queue and (s.fury and queued and power>=d.queue.cost or not s.fury and power>=d.threshold)
                if d.queue then queued=false end
                if useQueue and (not d.queue.queued or d.queue.ready<=time) then
                    d.ready=time+d.cd/swingRate
                    d=d.queue
                    index=d.index
                end
                local low,free,instant
                if not d.passive then
                    -- Settle ticks before selecting this cast's duration. A proc
                    -- during a hard cast is available only to a later Bolt.
                    while corruptLeft>0 and corruptAt<=time do
                        tranceSeed=tranceSeed*16807%M
                        if tranceSeed<s.nightfall*M then tranceEnd=corruptAt+10 end
                        corruptAt,corruptLeft=corruptAt+3,corruptLeft-1
                    end
                    low=d.lowCost and power<lowPower
                    local cost=low and d.lowCost or d.cost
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
                    if rest and cost>0 then lastSpend=time end
                    if d==s.overpower then overpowerEnd=0 end
                    if d==s.reckless then charges,recklessEnd=4,time+8 end
                    if d.stanceCap and d~=refresh then
                        retain,returnStance=d.stanceCap,time+1
                        power=min(power,retain)
                    end
                    power=power-cost
                    if power<0 then power=0 end
                    if d.eclipse then eclipse=eclipse-1 end
                    if d==s.maelstrom then stackCount=0 end
                    d.ready=time+d.cd
                    if d==s.pyro then heat,d.ready=0,181 end
                    if d==s.lance then d.cooldown,d.ready=time+d.cd,181 end
                    if d.doom then
                        d.agony.ready=d.ready
                        if d.ready+60>duration then d.ready=181 end
                    end
                    if d.untilTime and d.ready>=d.untilTime then d.ready=181 end
                    if d.swift and d.swift.ready==181 then d.swift.ready=time end
                    gcd=time+d.lock
                    if d.graceLock then
                        local grace=s.grace
                        if grace.pending and time>=grace.pending then
                            grace.expires,grace.pending=grace.pending+3,nil
                        end
                        if time<grace.expires then cast,gcd=cast/1.1,time+d.graceLock end
                    end
                    if d.tranceLock and time<tranceEnd then
                        instant,tranceEnd,gcd=true,0,time+d.tranceLock
                        if w then w.trance=0 end
                    end
                    if time==0 and (d.totemCast or d==s.pyro or f and d==f.open) then gcd=0 end
                    if f and f.demo and d==f.open and f.fireBuild and f.pulled then d.ready=d.ready+d.cast end
                    if time<masteryEnd and d.masteryLock then gcd=time+d.masteryLock end
                    if d.sharedShot then d.sharedShot.ready=d.ready end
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
                else
                    power=power-d.cost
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
                -- EV-0330: a completed bolt rolls Missile Barrage even on a miss.
                if d.barrage and time<=d.lastCast then
                    scorchSeed=scorchSeed*48271%M
                    if scorchSeed<d.barrage*M then s.barrage.ready=time+d.cast end
                end
                if d.dodgeAt and roll>=d.dodgeAt and roll<d.miss then overpowerEnd=time+5 end
                if f and not d.passive then
                    local at=time+d.cast
                    if d.shard and not (f.fireBuild and time<f.decimate) then f.shards=f.shards-1 end
                    if f.demo and not f.pulled then
                        -- Precast lands on pull. Curse of the Elements
                        -- (1311680) occupies the first global in both APLs.
                        at,f.pulled,gcd=0,true,f.doom.lock
                        power=max(0,power-200)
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
                        if d.dot and d.weaponDamage then landed=0 end
                        if not d.dot then
                            landed=d.amount
                            if d.dark and at<f.shadowEnd then landed=landed*(1+f.shadow)
                            elseif not d.dark and at<f.fireEnd then landed=landed*(1+f.fire) end
                            if roll>d.critRoll then landed=landed*d.critFactor end
                            if s.brandMax and d==f.pain then s.pendingBrand=at end
                            power=min(pool,power+s.wisdom)
                            if f.demo then
                                if f.canDecimate and d==f.pain and at>=duration*.65 then f.decimate=at+10 end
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
                        w.clipSeed=w.clipSeed*48271%M
                        gcd=w.finish+w.clipMin+w.clipRange*w.clipSeed/M
                    else
                        local at=time+d.cast
                        d.applied,d.expires,d.ready=at,at+d.dot,at+d.dot
                        d.nextTick,d.half,d.amp=at+d.step,true,1
                        if d.weaponDamage and at<=duration then landed=0 end
                        if d.amplify and not amplified then d.amp,amplified=1.5,true end
                    end
                elseif roll>=d.miss and (instant or time<=d.lastCast or d.graceLock and time+cast<=duration) then
                    if s.nightfall and d==s.corruption then
                        corruptAt,corruptLeft=time+d.cast+3,6
                    end
                    local amount=low and d.amount*d.lowRatio or d.amount
                    -- Stormstrike (17364) gives the next landed Earth Shock
                    -- or Lightning Bolt one charge for up to twelve seconds.
                    if d==s.stormstrike then d.expires=time+12
                    elseif d.stormCharge and time+cast<d.stormCharge.expires then
                        amount=amount*1.2
                        d.stormCharge.expires=0
                    end
                    if d.openingDamage and time<s.blockWindow then
                        amount=amount+d.openingDamage*min(d.dot,s.blockWindow-time)
                    end
                    if d.modifies then
                        if d==s.rupture then
                            local r=ns.RogueRanks.Rupture
                            d.dot=(r.ticks+combo)*r.period
                            d.ready=time+d.dot
                            amount=amount*(d.tickBase+combo*r.extra)*(r.ticks+combo)
                        end
                        if d.masteryCD then flameEnd=time+d.dot end
                        if d.charges then
                            eclipse=min(4,(time+cast<eclipseEnd and eclipse or 0)+d.charges)
                            eclipseEnd=time+cast+15
                        end
                        if d.bleedStacks then amount=time<expiry and amount*stacks or 0 end
                        if d.returnPower then
                            power=power+d.returnPower
                            if power>pool then power=pool end
                        end
                        if d.stacking then
                            stacks=time<expiry and min(5,stacks+1) or 1
                            expiry=time+15
                            amount=amount*stacks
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
                        amount=amount*(1+power*d.biteEnergy)
                        if not d.keepEnergy then power=0 end
                    end
                    if d.finisher then amount=amount-(5-combo)*d.perPoint end
                    if lacerations and d.laceration then
                        amount=amount+d.laceration*ns.Lacerations(lacerations,time,d.lacerationHits)
                    end
                    local glance=roll<d.glanceRoll
                    local critical=not glance and roll>d.critRoll
                    if d.firePower and combustion and combustion>0 and (boost>0 or
                        (scorches==5 and time<scorchEnd) or s.scorchChance==0 and d~=s.pyro) then
                        -- Combustion starts at one stack. Only landed direct
                        -- hits add stacks, and only crits consume charges.
                        critical=roll>d.critRoll-.1*(1+boost)
                        boost=min(9,boost+1)
                        if critical then combustion=combustion-1 end
                    end
                    if cold and d.finisher and combo>=cold then critical,cold=true,nil end
                    if d.lance then
                        -- Approximate queuing Lance on the last Fingers of Frost
                        -- charge with one opportunity per landed Frostbolt proc.
                        scorchSeed=scorchSeed*48271%M
                        local impact=time+d.cast
                        if scorchSeed<.15*M and impact>=d.lance.cooldown then d.lance.ready=impact end
                    end
                    if flaw and d.reveals then critical,flaw=true,false end
                    if glance then amount=amount*.65
                    elseif critical then amount=amount*d.critFactor end
                    -- The batch delay keeps a queued hard cast at its old speed.
                    if critical and d.graceTrigger then
                        -- A previous crit may have activated during this cast.
                        if s.grace.pending then s.grace.expires=s.grace.pending+3 end
                        s.grace.pending=time+cast+.01
                    end
                    if s.weaving and not d.passive then
                        local state=s.weaving
                        local at=d==state.flay and time or time+cast
                        sum=sum+priestTicks(state,at,totals,duration)
                        if at>=state.expires then state.stacks=0 end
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
                        local impact=time+d.cast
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
                            heat=min(3,(impact<heatEnd and heat or 0)+(critical and 1 or 0)+(d==s.blast and 1 or 0))
                            heatEnd=impact+20
                        end
                    end
                    if critical and d.ignite then
                        -- 412538 pays two ticks. A fresh crit rolls unpaid damage
                        -- into a new four-second window and restarts the timer.
                        local impact=time+d.cast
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
                        else combo=combo+d.combo end
                        if critical and d.sealFate then
                            seed=seed*16807%M
                            if seed/M<d.sealFate then combo=combo+1 end
                        end
                        if critical and frenzy and d.combo==1 then combo=combo+1 end
                        if combo>5 then combo=5 end
                    end
                    if d.rage then
                        power=power+d.rage*(critical and 2 or 1)
                        if power>pool then power=pool end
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
                    landed=amount
                elseif d.period then
                    d.ready=time
                elseif d.doom then
                    d.agony.ready=time
                elseif d.missRefund and roll<d.miss then
                    if not free then power=min(pool,power+d.missRefund) end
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
            if landed then
                if d.tuskChance then ns.TuskHit(s.tusk,time,d.tuskChance) end
                if d.hitEffects and landed>0 then
                    local extra=d.hitEffects
                    if d.poker then extra=extra+ns.Torture(d.poker,time) end
                    sum=sum+extra
                    if totals then totals[s.hitIndex]=(totals[s.hitIndex] or 0)+extra/duration end
                end
                if d.weaponDamage then
                    sum=sum+d.weaponDamage
                    if totals then totals[d.weaponIndex]=(totals[d.weaponIndex] or 0)+d.weaponDamage/duration end
                end
                if d.rakeTick then
                    d.applied,d.tickDamage=time,landed*d.rakeTick
                    landed=landed-d.tickDamage*max(0,3-floor((duration-time)/3))
                elseif d.rake and landed>0 then
                    local extra=ns.ExtendRake(d.rake,time,duration)
                    sum=sum+extra
                    if totals then totals[d.rake.index]=(totals[d.rake.index] or 0)+extra/duration end
                end
                if d.ravager then
                    local finish=ns.StartRavager(d.ravager,time)
                    if finish then gcd=max(gcd,finish) end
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
                if d.onHit then
                    local damage=0
                    if poison then
                        if d.offhand then
                            deadlySeed=deadlySeed*48271%M
                            if deadlySeed<deadlyChance then damage=ns.DeadlyTrigger(poison,time) end
                        else
                            instantSeed=instantSeed*48271%M
                            if instantSeed<instantChance then damage=poison.instant end
                        end
                        if totals and damage>0 then
                            local source=d.offhand and poison.off or poison.main
                            totals[source]=(totals[source] or 0)+damage/duration
                        end
                    end
                    if d.ppmDamage or d.fatal then
                        local proc=d.ppmDamage or 0
                        if d.fatal then proc=proc+d.fatal+(time>=duration*.75 and d.fatalBonus or 0) end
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
                sum=sum+landed
                if totals then totals[index]=(totals[index] or 0)+landed/duration end
            end
        end
    end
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

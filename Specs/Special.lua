local _,ns=...

-- EV-0337. A single Tusk ICD covers both hands and ranged attacks.
-- An application can land without direct damage. Ticks and pets never roll.
local shots={["Auto Shot"]=true,["Aimed Shot"]=true,["Multi-Shot"]=true,["Arcane Shot"]=true,
    ["Serpent Sting"]=true,["Sniper Shot"]=true,["Summon Hawk"]=true}
local function tuskChances(s,hunter,speed,off)
    local proc=s.tusk
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        local chance
        if hunter then
            if shots[name] then chance=speed*proc.rate
            elseif name=="Melee" or name=="Windfury" or name=="Raptor Strike" or name=="Bladestorm"
                or d.hunterMelee and not d.magic then chance=s.speed*proc.rate end
        elseif name=="Holy Strike" or name=="Sunder Armor" or d.offhand~=nil
            or not d.passive and not d.magic and (d.dot or d==s.mark) then
            chance=(d.offhand and off[6] or speed)*proc.rate
            -- Two landings are folded into one action in the Lua rotation.
            -- A successful first roll locks the second out for 100 ms.
            if d.doubleStack then chance=1-(1-chance)^2
            elseif off and (name=="Whirlwind" or name=="Mutilate") then
                chance=1-(1-chance)*(1-off[6]*proc.rate)
            end
        end
        d.tuskChance=chance
    end
end

function ns.PrepareCombatProcs(s,hunter,speed,off,resist,crit)
    local function source(p,name)
        p.index=#s.sources+1
        s.sources[p.index]=name
    end
    if s.tusk then
        source(s.tusk,"Right Tusk of Umbrinoth")
        s.tusk.hit=s.tusk.hit*(1-resist)*(1+.5*crit)
        tuskChances(s,hunter,speed,off)
    end
    if s.matron then
        source(s.matron,"Onyxia Whelpling")
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            d.helpful=name=="Seal of Fury" or name=="Holy Shield"
        end
    end
end

-- Keep item rolls independent of the strike stream and of other gear.
local M=2147483647
function ns.ResetCombatProcs(s,seed,duration)
    local p=s.tusk
    if p then p.seed,p.ready,p.total=(seed+149)*48271%M,0,0 end
    p=s.matron
    if p then
        p.seed,p.ready,p.total,p.stop,p.usedFocus=(seed+157)*48271%M,0,0,duration,false
        if p.barkskin then
            -- The Bear model budgets three Barkskins, one per minute.
            for time=6,duration-1,60 do ns.MatronCast(p,time) end
        elseif p.farseer then
            ns.MatronCast(p,0)
        end
    end
end

function ns.TuskHit(p,time,chance)
    if time<p.ready then return end
    p.seed=p.seed*16807%M
    if p.seed<chance*M then
        p.ready,p.total=time+p.icd,p.total+p.hit
    end
end

-- EV-0307. Only helpful instants are in these DPS rotations. Roll once
-- per cast, then count completed Fireballs before despawn or fight end.
function ns.MatronCast(p,time)
    if time<p.ready or time>=p.stop then return end
    p.seed=p.seed*16807%M
    if p.seed>=p.chance then return end
    local v=p.data
    p.ready=time+v.icd
    p.seed=p.seed*16807%M
    local at=time+v.firstMax*p.seed/M+v.cast
    local stop=math.min(p.stop,time+v.duration)
    while at<stop do
        p.total=p.total+p.hit
        p.seed=p.seed*16807%M
        at=at+v.cast+v.waitMin+(v.waitMax-v.waitMin)*p.seed/M
    end
end

-- EV-0226 and EV-0322. Distinguish real strikes from scheduled item
-- damage and pets. Shank rolls Torture only for a main-hand Poker.
function ns.PrepareHitEffects(s,hunter,resist,crit)
    s.hitIndex=#s.sources+1
    s.sources[s.hitIndex]="On-hit effects"
    local factor=(1-resist)*(1+.5*crit)
    if s.poker then
        s.poker.hit=(1-resist)*2147483647
        s.poker.scale=s.magicTaken
    end
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        local melee=d.offhand~=nil or hunter and (name=="Melee" or name=="Windfury" or name=="Raptor Strike"
            or d.hunterMelee and not d.magic)
        local direct=not d.passive and not d.dot and d.amount>0 and d~=s.wrack
            and name~="Mind Flay" and name~="Consecration" and name~="Summon Hawk"
        if melee or s.eye and (direct or name=="Auto Shot") then
            local hits=d.doubleStack and 2 or name=="Arcane Missiles" and 5 or 1
            local eye=s.eye and not d.dot and s.eye or 0
            local thorn=melee and s.thorn or 0
            if melee and s.poker then
                local off=name=="Off hand"
                if s.poker.off==off or d.doubleStack then d.poker=s.poker end
            end
            if d.poker or eye+thorn>0 then d.hitEffects=(eye+thorn)*hits*factor end
        end
    end
end

function ns.Torture(p,time)
    p.seed=p.seed*48271%2147483647
    if p.seed>=p.hit then return 0 end
    if time>=p.expires then p.stacks=0 end
    local v=p.values
    local damage=v.base+v.perStack*p.stacks
    p.stacks=math.min(v.cap,p.stacks+1)
    p.expires=time+v.duration
    return damage*p.scale
end

-- Convert summoned attacks into expected damage per activation, keeping
-- the regular use timer or weapon trigger. No pet events in the fight loop.
function ns.SpecialItem(s,c,a,id,slot,effects,omit)
    local v=ns.SpecialEffects[id]
    if not v or (v.onlyFamily and v.onlyFamily~=s.family) then return end
    if not v.chill and not v.onlyFamily and (ns.Procs[id] or ns.OnUse[id]) then return end
    local damage=v.damage
    local chance,ppm=v.chance or 0,v.ppm or 0
    local magic=.83*s.magicTaken
    if v.swings then
        -- Approximate level 60 guardian attacks against a level 63 boss.
        local armor=3731-(omit=="armor" and 0 or c.preset=="raid" and 2755 or c.preset=="party" and 2250 or 0)
        damage=v.swings*v.hit*(1-.145-.4*.35+.05)*5500/(5500+armor)
        if v.buffets then
            -- Flame Buffet and Flame Breath have priority over autoattacks.
            -- One stack gives +60 fire damage at the spell coefficient for 45s.
            local landed=v.buffets*.83
            a[7]=a[7]+landed*60*45/180
            damage=damage+magic*(v.buffets*60+v.breaths*300)
        end
    elseif v.spits then
        -- Level 57 whelp versus a +6 target. Hardcasts hold its swings.
        damage=v.spits*v.hit*.50*s.magicTaken
    elseif v.chill then
        damage=v.chill*s.magicTaken
        chance=1
        if slot==17 then ppm,chance=60/ns.Items[id][6],0 end
    else
        if v.cast and (c.class=="ROGUE" or c.class=="WARRIOR" or c.model=="Feral Cat" or c.model=="Feral Bear") then return end
        if (v.mob and v.mob==s.mob) or (v.family and v.family==s.family) then
            damage=damage*v.mult
        end
        damage=damage*(v.always and s.magicTaken or magic)
    end
    effects(s,{{chance,ppm,v.icd or 0,v.duration or 0,v.cd or 0,{},damage}},slot==16,id)
end

function ns.UseBonus(s,a,v)
    if v.mana then a[31]=a[31]+5*v.mana/180 end
    if v.spellCrit then a[55]=a[55]+v.spellCrit end
    if v.sp then a[5]=a[5]+v.sp end
    if v.haste then a[19]=a[19]+1000*v.haste end
    if v.physical then
        a[37]=a[37]+v.physical
        s.min,s.max=s.min+v.physical,s.max+v.physical
    end
    if v.resource then s.resourceBonus=v.resource end
    if v.poison then s.poisonBonus=v.poison end
    if v.vulnerability then s.magicTaken=s.magicTaken*(1+v.vulnerability) end
    if v.nature then s.natureUse=v.nature end
    if v.pet then s.petUse=v.pet end
    if v.detonation then s.detonation=v.detonation end
    if v.destruction then s.destruction=v.destruction end
end

function ns.UseActions(s)
    if s.resourceBonus then s.regen=s.regen+s.resourceBonus/180 end
    if s.beltRage then s.regen=s.regen+s.beltRage/180 end
    if not (s.natureUse or s.petUse or s.destruction) then return end
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if s.natureUse and (name=="Lightning Bolt" or name=="Chain Lightning" or name=="Earth Shock") then
            d.amount,d.cost=d.amount*(1+s.natureUse),d.cost*(1+s.natureUse)
        elseif s.petUse and (name=="Succubus" or name=="Lash of Pain" or name=="Imp" or name=="Voidwalker" or name=="Felhunter") then
            d.amount=d.amount*(1+s.petUse)
        elseif s.destruction and (name=="Shadow Bolt" or name=="Immolate" or name=="Searing Pain") then
            d.crit=d.crit+s.destruction
        end
    end
end

-- Reuse the prebuilt target state. The hit applying a stack only benefits
-- from earlier stacks. Proc RNG must not perturb the weapon's hit rolls.
function ns.ResetLacerations(p,seed)
    p.seed,p.stacks,p.expires=(seed+743)*48271%2147483647,0,0
end

function ns.Lacerations(p,time,hits)
    if time>=p.expires then p.stacks=0 end
    local bonus=p.stacks*p.data.laceration
    for i=1,hits do
        p.seed=p.seed*16807%2147483647
        if p.seed<p.threshold then
            p.stacks=math.min(p.stacks+1,p.data.cap)
            p.expires=time+p.data.duration
        end
    end
    return bonus
end

function ns.EquipmentBonus(s,c,a,id,slot)
    local v=ns.EquipmentEffects[id]
    if not v then return end
    if v.tusk and s.mob==v.mob then
        s.tusk={rate=v.tusk[2]/60,icd=v.tusk[3],hit=v.tusk[7]*s.magicTaken}
    end
    if v.matron then
        s.matron={data=v,chance=v.ppm*1.5*M/60,hit=v.hit*.83*s.magicTaken,barkskin=c.model=="Feral Bear",
            farseer=c.model=="Enhancement" and (c.talents["Rage of the Farseer"] or 0)>0}
    end
    if v.poker then s.poker={off=slot==17,values=v} end
    local tank=c.model=="Protection" or c.model=="Prot Warrior" or c.model=="Feral Bear"
    if tank and v.dodgeUse then
        if v.charges then s.vigilant=v
        else
            local amount=v.dodgeUse*(v.area and s.areas and s.areas[v.area] and 2 or 1)
            s.itemDodge=(s.itemDodge or 0)+amount*v.duration/180
        end
    end
    if tank and v.defenseStack then s.badge=v end
    if tank and v.parryProc and c.model~="Feral Bear" then s.deflecting=v end
    if v.freeShift and c.model=="Feral Cat" then s.freeShift=v.freeShift end
    if v.restartsSwing and (tank or not v.absorb) then s.restartsSwing=true end
    if tank and v.pullSlow then s.pullSlow=v end
    if v.armorDebuff and (slot==16 or slot==17) then
        s.armorDebuff=v.armorDebuff
        s.armorHands=(s.armorHands or 0)+1
    end
    if v.slow and tank and (slot==16 or slot==17) then s.weaponSlow=v end
    if v.rage and (c.class=="WARRIOR" or c.model=="Feral Bear") then
        s.beltRage=v.rage
    end
    if v.stationarySP then a[5]=a[5]+v.stationarySP end
    if v.executeCrit then
        local bonus=v.executeCrit*v.portion
        a[54],a[55]=a[54]+bonus,a[55]+bonus
    end
    if v.cost then s.costFactor=v.cost end
    if v.offHit then s.offHit=v.offHit end
    if v.petDamage then s.petDamage=(1+(s.petDamage or 0))*(1+v.petDamage)-1 end
    if v.petCrit then s.petCrit=v.petCrit end
    if tank and v.reflect then s.reflect=(s.reflect or 0)+v.reflect end
    if tank and slot==17 and v.tower then s.tower=v end
    -- Absorb-only cooldowns are automatically used by tanks only
    -- (core/major_cooldown.go). Only Protection Paladins consume mana.
    if v.shieldMana and c.model=="Protection" then s.dragonMark=v end
    if v.edward then s.edward=v end
    if v.laceration then s.lacerations={data=v,threshold=2147483647*v.ppm*s.speed/60} end
    if tank and v.blockChance then
        -- Average the incoming swing proc with the cooldown, then convert
        -- block chance to the rating used by Protection's block resolver.
        local extra
        if v.ppm then
            local ppm=v.ppm*(s.mob==8 and v.undead or 1)
            extra=v.blockChance*v.duration/(v.icd+60/ppm)
        else
            -- One use at pull. The six-minute cooldown exceeds the fight.
            extra=v.blockChance*v.duration/180*(s.areas and s.areas[v.area] and 2 or 1)
            s.blockWindow=v.duration
            s.openingBlock=extra*180/v.duration
        end
        if v.ppm then a[23]=a[23]+500*extra end
        if c.model=="Prot Warrior" then s.blockRate=(s.blockRate or .2)+.3*extra end
    end
    if tank and v.block then s.blockProc=(s.blockProc or 0)+v.block end
    if v.onHitMana and c.model=="Protection" then a[31]=a[31]+5*v.onHitMana/(v.icd+2/v.chance) end
    if v.meleeMana then a[31]=a[31]+v.meleeMana*v.ppm/12*(s.family==4 and 3 or 1) end
    if v.spellMana then a[31]=a[31]+v.spellMana*v.ppm/12 end
    if v.mana then
        a[31]=a[31]+5*v.mana/180
        a[3]=a[3]-v.intPenalty*v.duration/180
    end
    if v.retry then s.retry,s.retryHand,s.retryICD=v.retry,slot,v.icd end
    if v.resetShots then s.resetShots=true end
    if v.stacks then
        -- Each complete group of landed melee hits grants Perfected Form.
        local hits=180*(1/s.speed+1/6)*.9
        local triggers=math.floor(hits/v.stacks)
        local uptime=math.min(triggers*v.duration,180-180*v.stacks/hits)/180
        for _,k in ipairs({0,1,2,3,13}) do a[k]=a[k]+v.allStats*uptime end
        s.perfected=triggers*v.damage/180
    end
end

-- Expected exposure over 180s. Only run when preparing a tank with
-- charged trinkets. The regular boss swings are the only incoming attacks.
function ns.AvoidanceUses(s,a,interval,bear)
    local v=s.vigilant
    if v then
        -- Chance of having spent zero, one or two charges before each hit.
        local p=math.min(1,v.dodgeUse+(bear and .20 or .05))
        local zero,one,two,active=1,0,0,0
        for t=0,v.duration-.00001,interval do
            active=active+math.min(interval,v.duration-t)*(zero+one+two)
            zero,one,two=zero*(1-p),one*(1-p)+zero*p,two*(1-p)+one*p
        end
        s.itemDodge=(s.itemDodge or 0)+v.dodgeUse*active/180
    end
    v=s.badge
    if v then
        local exposure=0
        for start=0,179,v.cd do
            local duration=math.min(180-start,v.duration)
            local stacks=v.stacksOnUse
            for t=0,duration-.00001,interval do
                exposure=exposure+stacks*math.min(interval,duration-t)
                stacks=math.max(0,stacks-(bear and .70 or .80))
            end
        end
        s.badgeArmor=v.armorStack*exposure/180
        s.badgeDefense=v.defenseStack*exposure/180
        a[22]=a[22]+s.badgeDefense
    end
end

function ns.EquipmentActions(s,c)
    if not (s.costFactor or s.offHit or s.petDamage or s.petCrit or s.retry or s.resetShots) then return end
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if s.costFactor and not d.passive and d.magic then
            d.cost=d.cost*s.costFactor
            if d.lowCost then d.lowCost=d.lowCost*s.costFactor end
        end
        if name=="Pet" then
            d.amount=d.amount*(1+(s.petDamage or 0))
            d.crit=d.crit+(s.petCrit or 0)
        elseif (name=="Off hand" or name=="Shank") and s.offHit then
            d.miss=math.max(s.dodgeFloor or 0,d.miss-s.offHit)
        elseif s.resetShots and (name=="Aimed Shot" or name=="Multi-Shot" or name=="Arcane Shot") then
            -- One extra cooldown over 180s from Refocus.
            d.cd=d.cd/(1+d.cd/180)
        end
        if s.retry and name==(s.retryHand==16 and "White" or "Off hand") then
            local rate=math.max(0,d.miss-(s.dodgeFloor or 0))*s.retry/d.cd
            d.amount=d.amount*(1+d.cd*rate/(1+rate*s.retryICD))
        end
    end
end

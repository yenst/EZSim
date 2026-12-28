local _,ns=...
local max=math.max

-- ui/specs/rogue/dps/presets.ts shares rotation settings across gear tiers.
-- The builder comes from the actual loadout, never from a preset talent import.
ns.RoguePresets={
    configurable={builds="Mutilate, Combat Venom, Combat Sinister Strike, Hemo Seal Fate, Subtlety Death Mark"},
    backstab={slice=true,backstab=true,
        builds="Combat Backstab (requires a main-hand dagger)"},
    direct={slice=false,builds="Subtlety Death Mark"},
}

function ns.RoguePreset(c,dagger)
    local id=c.rotation or c.roguePreset
    -- Resolve the whole preset again when a swap removes the dagger.
    if id=="backstab" and dagger==false then return "configurable" end
    if ns.RoguePresets[id] then return id end
    return "configurable"
end

-- WoWSims turns Slice and Dice off in Configurable below 3/3 Improved Slice and Dice.
function ns.RogueKeepsSlice(c,dagger)
    local id=ns.RoguePreset(c,dagger)
    if id=="configurable" then return c.talents["Improved Slice and Dice"]==3 end
    return ns.RoguePresets[id].slice
end

function ns.RogueBuilder(c,dagger,pair)
    if ns.RoguePresets[ns.RoguePreset(c)].backstab and dagger then return "Backstab" end
    if pair and (c.talents.Mutilate or 0)>0 then return "Mutilate" end
    if (c.talents.Hemorrhage or 0)>0 then return "Hemorrhage" end
    return "Sinister Strike"
end

-- Efficient Strikes (13732) masks only Sinister Strike and Hemorrhage.
function ns.RogueBuilderCost(name,ability,talent)
    if name=="Sinister Strike" or name=="Hemorrhage" then return ability.cost+talent("Efficient Strikes") end
    return ability.cost
end

function ns.RogueRotation(s,c,attack,swing,off,ap,dagger,pair,offSpeed,physical)
    local spells=ns.RotationRanks.ROGUE
    local function talent(name,i)
        local curve=ns.Classes.ROGUE.curves[name]
        local values=curve and curve[i or 1]
        return values and values[c.talents[name]] or 0
    end
    local function pct(name) return talent(name)/100 end
    local name=ns.RogueBuilder(c,dagger,pair)
    local ability=spells[name=="Backstab" and c.bookBackstab and "Backstab IX" or name] or ns.RogueRanks[name]
    -- Autocast other cooldowns is gated on Slice (or a Death Mark).
    -- The raw Direct APL never meets that condition on Combat builds.
    if ns.RogueKeepsSlice(c,dagger) or (c.talents["Death Mark"] or 0)>0 then
        if (c.talents["Adrenaline Rush"] or 0)>0 then
            local r=ns.Ranks[13750]
            local d=attack(r[1],0,300,r[2])
            d.combatBuff,d.rush=true,r[4]
        end
        if (c.talents["Blade Flurry"] or 0)>0 then
            local r=ns.Ranks[13877]
            local d=attack(r[1],0,120,r[2])
            d.combatBuff,d.opener=true,117
        end
    end
    local mark=(c.talents["Death Mark"] or 0)>0
    local ghost=(c.talents["Ghostly Strike"] or 0)>0
    local flawless=(c.talents["Flawless Execution"] or 0)>0
    local splatter=(c.talents["Blood Splatter"] or 0)>0 and ns.Ranks[1329256]
    -- Hemorrhage boosts this rogue's two bleeds. Assume the 15s debuff
    -- stays up when it is the regular builder.
    local hemo=name=="Hemorrhage" and 1+ns.Ranks[16511][7][1]/100 or 1
    local length=18+(splatter and splatter[6][1]/1000 or 0)
    local tick=(109+.0291*1.185*ap)*(1+talent("Opportunity",2)/100)*hemo
    local garrote=attack("Garrote",tick*(length/3)/physical,300,50+talent("Dirty Deeds"))
    -- Vanish at 1s, or wait for Ghostly Strike's permission to Garrote.
    garrote.opener,garrote.dot,garrote.combo,garrote.missRefund=ghost and 181 or 1,length,1,.8*garrote.cost
    if s.rogueMiss then garrote.miss=s.rogueMiss end
    if pct("Initiative")>0 then garrote.bonusPoint=pct("Initiative") end
    s.garrote=garrote
    local shank=off and spells.Shank
    if shank then
        local d=attack("Shank",off*shank.base/100,10+talent("Flash of Steel",2)/1000,shank.cost)
        -- shank.go uses OutcomeMeleeSpecialCritOnly and always gives energy.
        d.miss=0
        d.returnPower=shank.extra+talent("Flash of Steel")
        if pct("Boot Knife")>0 then
            local r=ns.Ranks[1329285]
            d.limit,d.combo,d.bonusPoint,d.points=3,0,pct("Boot Knife"),r[5][1]
            s.boot={duration=r[4],discount=-r[7][1]}
        end
        s.shank=d
        -- Shank has priority over simultaneous swings.
        table.insert(s.actions,1,table.remove(s.actions))
        table.insert(s.sources,1,table.remove(s.sources))
        for _,action in ipairs(s.actions) do if action.wind then action.wind=action.wind+1 end end
    end
    if not ability then return end
    if (c.talents.Premeditation or 0)>0 then
        local d=attack("Premeditation",0,120,0)
        d.combo,d.limit,d.lock,d.miss,d.crit=ns.Ranks[14183][5][1],3,0,0,0
        s.premed=d
    end
    s.preparation=(c.talents.Preparation or 0)>0 and (s.premed~=nil or ghost)
    -- default.apl.json orders Death Mark and Rupture ahead of Slice.
    local function spender(d,points)
        d.combo,d.spendAt,d.missRefund=-5,points,.8*d.cost
        d.ruthless,d.relentless=pct("Ruthlessness"),pct("Relentless Strikes")
        d.boot=s.boot
        return d
    end
    if mark then
        local r=ns.RogueRanks.DeathMark
        local grimstitch=(s.setCounts and s.setCounts[2099] or 0)>=5
        local d=attack("Death Mark",0,r.cd,r.cost-(grimstitch and 5 or 0))
        d.factor=(1+pct("Coup de Grace"))
        -- VersusFight applies the racial to the stored hits after the fight.
        -- Adjust the unmodified cap so its payout never gains it a second time.
        d.capScale=1.5*d.factor*(1+(s.sheetCrit or d.crit or 0))/(s.versus or 1)
        d.capPoint=245+.04*ap
        d.crit,d.miss=0,s.rogueMiss or d.miss
        s.mark=spender(d,4)
    end
    if not flawless and (name=="Hemorrhage" or splatter) then
        local r=ns.RogueRanks.Rupture
        local madcap=(s.setCounts and s.setCounts[478] or 0)>=5
        local d=attack("Rupture",hemo*(1+talent("Serrated Blades",2)/100)/physical,0,r.cost-(madcap and 5 or 0))
        d.ticks=r.ticks+(splatter and splatter[5][1]/1000/r.period or 0)
        d.dot,d.tickBase=r.period*d.ticks,r.base+.03*1.175*ap
        s.rupture=spender(d,mark and 4 or 3)
    end
    local slice=ns.RogueKeepsSlice(c,dagger) and spells["Slice and Dice"]
    if slice then
        local d=attack("Slice and Dice",0,0,slice.cost-((s.setCounts and s.setCounts[498] or 0)>=3 and 10 or 0))
        d.slice,d.miss,d.crit=true,0,0
        d.boot=s.boot
        if mark then d.limit=3 end
        d.ruthless,d.relentless=pct("Ruthlessness"),pct("Relentless Strikes")
        s.sliceHaste=1+slice.base/100
        s.sliceBase,s.sliceScale=slice.duration,1+pct("Improved Slice and Dice")
    end
    local fin=c.bookEvis and spells["Eviscerate IX"] or spells.Eviscerate
    local aggression=1+pct("Aggression")
    if fin then
        local amount=fin.base+5*(fin.extra+ap*.032277)
        -- Composure modifies the single-use Poised opener, never recurring finishers.
        local cost=max(0,fin.cost-(s.evisDiscount or 0)-15*(c.talents["Flawless Execution"] or 0))
        -- Go pctModTable applies each SPELLMOD_DAMAGE percentage multiplicatively.
        local d=attack("Eviscerate",amount*aggression*(1+pct("Coup de Grace"))*((s.setCounts and s.setCounts[497] or 0)>=5 and 1.15 or 1),0,cost)
        d.combo,d.ruthless,d.missRefund=-5,pct("Ruthlessness"),.8*cost
        d.boot=s.boot
        d.relentless=pct("Relentless Strikes")
        if (c.talents["Cold Blood"] or 0)>0 then
            s.coldBlood=name=="Mutilate" and 4 or 5
        end
        d.finisher=name=="Mutilate" and 3 or name=="Backstab" and 4 or 5
        d.perPoint=d.amount*(fin.extra+ap*.032277)/amount
        d.endOnly=mark and not flawless
        if not flawless and (c.talents["Serrated Blades"] or 0)>0 then d.requireBleed=s.rupture end
    end
    -- Go normalizes only the AP component of these special attacks.
    local normalized=swing+((dagger and 1.7 or 2.4)-s.speed)*ap/14
    if ghost then
        local r=ns.Ranks[14278]
        local d=attack("Ghostly Strike",normalized*r[dagger and 8 or 5][1]/100,20,r[2])
        d.combo,d.missRefund,d.window=r[7][1],.8*d.cost,ns.Ranks[1329326][4]
        d.bonus=d.bonus+pct("Lethality")
        if pct("Seal Fate")>0 then d.sealFate=pct("Seal Fate") end
        s.ghost=d
    end
    local damage,offShare
    if name=="Mutilate" then
        local normalizedOff=off+(1.7-offSpeed)*ap/28*(1+pct("Dual Wield Specialization"))
        damage=normalized+normalizedOff+ability.extra
        offShare=(normalizedOff+ability.off)/damage
    elseif name=="Hemorrhage" then damage=normalized*(dagger and ability.dagger or ability.weapon)
    elseif name=="Backstab" then damage=(normalized+ability.base)*1.5
    else damage=normalized+ability.base end
    -- Spell masks 18427 and 14057 distinguish the builder from Eviscerate.
    if name=="Sinister Strike" then damage=damage*aggression
    elseif name=="Backstab" or name=="Mutilate" then damage=damage*(1+pct("Opportunity")) end
    local builder=attack(name,damage,0,ns.RogueBuilderCost(name,ability,talent))
    if offShare then builder.mutilate,builder.offShare=ability.poison,offShare end
    builder.missRefund=.8*builder.cost
    if (c.talents["Puncturing Wounds"] or 0)>0 then
        if name=="Backstab" then
            -- The extra point rolls on each landed Backstab, including non-crits.
            builder.crit=builder.crit+pct("Puncturing Wounds")
            builder.bonusPoint=talent("Puncturing Wounds",2)/100
        elseif name=="Mutilate" then
            builder.crit=builder.crit+talent("Puncturing Wounds",3)/100
        end
    end
    if pct("Seal Fate")>0 then builder.sealFate=pct("Seal Fate") end
    if fin or slice then builder.combo=name=="Mutilate" and 2 or 1 end
    builder.bonus=builder.bonus+pct("Lethality")
    if not slice and not mark and not s.rupture and name=="Sinister Strike" then s.builderCost=builder.cost end
end

-- Bleeds are booked on application in EZSim. Credit only the ticks that
-- overlap a successful six-second mark, including bleeds already running.
local function overlap(d,time,expires)
    if not d or not d.bleedStart then return 0 end
    local remaining=math.min(expires,d.bleedStart+d.dot)-time
    return max(0,remaining)*d.bleedDamage/d.dot
end

function ns.MarkDamage(s,d,time,amount)
    local m=s.mark
    if d==s.garrote or d==s.rupture then
        d.bleedStart,d.bleedDamage=time,amount
        amount=2*overlap(d,time,m.expires)
    elseif d==m then
        amount=2*(overlap(s.garrote,time,m.expires)+overlap(s.rupture,time,m.expires))
    elseif d.sword==nil or d==m.windfury then return 0
    end
    if time>=m.expires then return 0 end
    local gain=math.min(m.room,amount*m.rate)
    m.room=m.room-gain
    return gain
end

-- A Shank proc has a single charge. A missed finisher or a Slice also
-- consumes it. Keep the unmodified action cost for later casts and replays.
function ns.BootKnifeCost(d,time)
    if time>=d.boot.expires then return d.cost end
    d.boot.expires=0
    return max(0,d.cost-d.boot.discount)
end

function ns.RogueCooldowns(s,time,power)
    -- Ghostly Strike can unlock the next Garrote up to four seconds
    -- before the bleed falls off. Keep the bleed expiry across resets.
    if s.ghost then s.ghost.ready=max(s.ghost.ready,s.garrote.expires-4) end
    if s.preparation and not s.prepared and power<=75 and (not s.shank or s.shank.ready>time)
        and (not s.mark or s.rupture and s.rupture.ready>time)
        and (not s.ghost or s.ghost.ready>time) and (not s.premed or s.premed.ready>time) then
        s.prepared=true
        s.garrote.vanishUsed=false
        if s.shank then s.shank.ready=time end
        if s.ghost then s.ghost.ready=max(time,s.garrote.expires-4) end
        if s.premed then s.premed.ready=time end
    end
end

function ns.CatRotation(s,c,attack,swing,ap,physical,talent)
    local spells=ns.RotationRanks.DRUID
    local tear=1+talent("Rend and Tear")/100
    local genesis=1+talent("Genesis")/100
    local ferocity=c.talents.Ferocity or 0
    local cat={frenzy=c.talents["Blood Frenzy"] or 0,furor=talent("Furor",2)/100}
    s.cat=cat
    local rip,rake,bite=spells.Rip,spells.Rake,spells[c.bookBite and "Ferocious Bite VI" or "Ferocious Bite"]
    if rip then
        local tick=rip.base+5*rip.extra+4*rip.apCoef*ap
        local d=attack("Rip",tick*6/physical*tear*genesis,12,rip.cost)
        d.combo,d.dot,d.missRefund=-5,12,.8*d.cost
        -- Four and five points share the same AP scaling, even with an extra idol tick.
        d.ripPoint=rip.extra/tick
        cat.rip=d
    end
    if rake then
        local value=rake.base+3*rake.extra+4*rake.apCoef*ap
        local d=attack("Rake",value/physical*tear*genesis*(1+talent("Savage Fury")/100),9,rake.cost-ferocity)
        d.combo,d.dot,d.missRefund=1,9,.8*d.cost
        d.rakeTick=(rake.extra+rake.apCoef*ap)/value
        cat.rake=d
    end
    if (c.talents["Shifting Power"] or 0)>0 then s.shift=ns.Ranks[1322605][5][1] end
    if bite then
        local value=bite.base+5*(bite.extra+ap*bite.apCoef)
        local d=attack("Ferocious Bite",value*tear,0,bite.cost)
        d.combo,d.missRefund=-5,.8*d.cost
        d.biteEnergy=bite.energy/value
        d.bitePoint=(bite.extra+ap*bite.apCoef)/value
        d.keepEnergy=(c.talents["Predatory Discipline"] or 0)>0
        cat.bite=d
    end
    local function builder(name,discount)
        local a=spells[name]
        local d=attack(name,(swing+a.base)*a.extra/100*tear*(1+talent("Savage Fury")/100),0,a.cost+discount)
        d.combo,d.missRefund=1,.8*d.cost
        return d
    end
    -- Adaptive Cat spends Clearcasting on Shred even in the Claw build.
    cat.shred=builder("Shred",talent("Shredding Attacks"))
    cat.builder=(c.talents["Shredding Attacks"] or 0)>0 and cat.shred or builder("Claw",-ferocity)
end

-- Single-target branch of the Adaptive Cat APL. Compare the next affordable
-- times so a waiting finisher leaves room for an earlier Rake or swing.
function ns.CatAction(s,at,combo,energy,free)
    local cat,finish,regen=s.cat,s.duration,s.regen
    local rip,rake,bite,builder=cat.rip,cat.rake,cat.bite,cat.builder
    local nextSpell,when,pooling=nil,finish,false
    if combo>=2 then
        local costAt=free and at or at+max(0,bite.cost-energy)/regen
        local last=combo==5 and at>finish-8 and (bite.keepEnergy or energy<=55) and at or finish-1
        nextSpell,when=bite,max(last,costAt)
        if bite.keepEnergy and combo>=(cat.frenzy>0 and 4 or 5) and rip.ready-at>=cat.biteWindow then
            pooling=true
            local reduced=combo==5 or cat.frenzy==2 and builder~=cat.shred
            local need=free and 45 or reduced and 60 or bite.need
            local ready=at+max(0,need-energy)/regen
            if ready<=rip.ready-cat.biteWindow and ready<when then when=ready end
        end
        if when==at then return bite,at end
    end
    if free then return cat.shred,at end
    -- Both bleed checks include reaction time after expiry. Use the middle
    -- of the 150-350 ms preset range and keep the actual expiry for Bite.
    if combo>=4 then
        local ready=max(at,rip.ready>0 and rip.ready+.25 or 0,at+(rip.cost-energy)/regen)
        -- At four points, build once more if the next global still funds Rip.
        if ready<=finish-8 and ready<when and (combo==5 or cat.frenzy==2 and not s.shift
            or ready>finish-9 or energy+(ready-at)*regen+10<builder.cost+rip.cost) then
            nextSpell,when=rip,ready
        end
    end
    local ready=max(at,rake.ready>0 and rake.ready+.25 or 0,at+(rake.cost-energy)/regen)
    if ready<finish-3 and ready<when then nextSpell,when=rake,ready end
    if not pooling then
        local need=combo>=4 and cat.builderPool or builder.cost
        ready=at+max(0,need-energy)/regen
        if ready<when then return builder,ready end
    end
    return nextSpell,when
end

-- Apply shared shot scaling and hit tables after resolving the trained rank.
function ns.HunterShots(sting,arcane,ap,miss,crit,improved,magicTaken)
    local scaled=ap*(magicTaken or 1)
    if sting then
        sting.amount=(sting.amount+.05*scaled*5)*(1+improved)
        -- Nature damage, but each tick uses a ranged physical crit.
        sting.miss,sting.crit,sting.bonus=miss,crit,1
    end
    if arcane then
        arcane.amount=arcane.amount+.105*scaled
        arcane.miss,arcane.crit,arcane.bonus=miss,crit,1
    end
end

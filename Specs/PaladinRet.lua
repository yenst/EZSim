local _, ns = ...
local min, max, floor = math.min, math.max, math.floor
local M = 2147483647
local log=math.log
local chiliScale=1/log(.95)
local function rank(id)
    local effect=ns.Spells[id][1]
    return effect[1]+effect[2]*(60-effect[3]),effect[4]
end
local strikeBase,coefficient=rank(10333)
local righteousness=rank(20293)/100
local judgeRight,judgeCommand=rank(20286),rank(20966)/2
local hammerBase,shockBase,exoBase=rank(24239),rank(25902),rank(10314)
-- Park-Miller steps are inlined below to avoid calls per hit in Lua 5.1.

ns.Sources = {
    "White", "Righteousness", "Command", "Fury", "Judgement", "Holy Strike",
    "Consecration", "Hammer of Wrath", "Exorcism", "Holy Shock",
    "Weapon procs", "Gear procs", "Touch of the Grave", "Windfury", "Dragonbreath Chili", "Holy Hand Grenade",
    "Right Tusk of Umbrinoth", "Onyxia Whelpling", "Goblin Sapper Charge",
}

-- The first stack is immediate. Anchor ticks to this activation so a
-- delayed use or an intervening aura update cannot move the next tick.
function ns.RampAP(p,expires,time)
    local ramp=p.ramp
    local start=expires-p.duration
    local stacks=1+floor((time-start+1e-9)/ramp.period)
    return min(stacks,p.duration/ramp.period)*ramp.ap,start+stacks*ramp.period
end

-- Sacred Arbiter scales the weapon and spell power together, before
-- Judgement of the Crusader adds its full coefficient.
function ns.HolyStrikeFactor(t)
    return .5*(1+.2*(t["Sacred Arbiter"] or 0))
end

-- Prepare once per loadout. Mutable arrays belong to this loadout, never the
-- shared item descriptors. Fights can alternate between two prepared profiles.
function ns.Prepare(s)
    local t = s.talents
    s.avoid = max(0,ns.WeaponMiss(s.skill)-s.hit)
    s.dodge = max(0,.065-s.skill*.001-(s.expertise or 0))
    s.glance = ns.GlanceMultiplier(s.skill)
    s.resist = max(0, .17 - s.spellhit)
    s.physical = 5500 / (5500 + max(0,s.armor))
    s.general = s.damageMult * (1 + (s.two and .02*(t["Two-Handed Weapon Specialization"] or 0) or 0))
    s.improved = 1 + .03*(t["Improved Seals"] or 0)
    s.arbiter = ns.HolyStrikeFactor(t)
    s.vengeance = .01*(t.Vengeance or 0)
    s.ground = 1 + .05*(t["Consecrated Ground"] or 0)
    local curves=ns.Classes.PALADIN.curves
    -- Forever EV-0249 excludes ranged attacks from Conviction. Melee
    -- already receives its bonus in Stats, spells also receive the full rank.
    s.rangedPenalty=(curves.Conviction[1][t.Conviction] or 0)/100
    s.spellcrit=s.spellcrit+s.rangedPenalty
    -- EV-0310 limits the sharpening stone to weapon attacks.
    s.rangedPenalty=s.rangedPenalty+s.weaponCrit
    s.move=7*(1+(curves["Pursuit of Justice"][1][t["Pursuit of Justice"]] or 0)/100)
    local purify=curves["Purifying Power"][2][t["Purifying Power"]] or 0
    s.exoCD=15*(1+purify/100)
    local refund=curves["Sanctified Judgement"]
    local rank=t["Sanctified Judgement"]
    s.refundChance=(refund[1][rank] or 0)*M/100
    s.refundFraction=(refund[2][rank] or 0)/100
    s.command = (t["Seal of Command"] or 0)>0
    -- SoR and Fury cost 200 mana at max rank, Command costs 210.
    -- Preserve the same talent and libram reductions for each.
    s.otherSealCost=s.command and s.sealCost*(200/210) or s.sealCost
    s.strikeCost=20*(1-.02*(t.Benediction or 0))*(s.costFactor or 1)
    s.twist = ns.TwistsSeals(t,s.rotation)
    s.groundMin=max(s.groundCost,s.mana*.1)
    s.exoMin=max(s.exoCost,s.mana*.1)
    s.shock = (t["Holy Shock"] or 0)>0
    -- Incompatible selections retain the talent-driven simple rotation.
    if s.rotation=="default" then
        s.shock=false
    elseif s.rotation=="sorSof" and s.twist then
        s.furyTwist,s.shock,s.command=true,false,false
        s.sealCost=s.otherSealCost
    end
    s.touch = s.race=="Scourge" or s.race=="Undead"
    s.sorBase = righteousness*s.speed*(s.two and 1.2 or .85-.17*max(0,2-s.speed))
    s.sorCoef = s.two and .12 or .10
    s.procReady, s.procEnd, s.damage = {}, {}, {}
    s.triggered,s.waiting,s.timed={},{},{}
    s.weaponFlat,s.gearFlat=0,0
    if s.tusk then
        s.tusk.chance=s.speed*s.tusk.rate
        s.tusk.hit=s.tusk.hit*(1-s.procResist)*(1+.5*max(0,s.spellcrit-.03))
    end
    for i,p in ipairs(s.procs) do
        if s.shock and s.command and p.id==9449 then s.pummelerHaste=i end
        p.ramp=ns.APRamps[p.id]
        if p.cd>0 or p.duration>0 then s.timed[#s.timed+1]=i end
        local chance=min(1,p.ppm>0 and p.ppm*s.speed/60 or p.chance)
        if p.cd==0 and chance>0 then
            if ns.LandedSpellProcs[p.id] then
                -- Exorcism and Holy Shock use the 1.5 second PPM floor.
                -- Hammer of Wrath uses the ranged special proc mask.
                local rate=p.ppm>0 and p.ppm*1.5/60 or p.chance
                s.spellGear=(s.spellGear or 0)+p.damage*rate
            elseif p.icd==0 and p.duration==0 and p.extra==0 then
                -- A flat proc with no cooldown or secondary effect is independent.
                if ns.FatalWound[p.id] then
                    local wound=p.damage*chance*s.physical
                    s.weaponFlat=s.weaponFlat+wound
                    s.fatalBonus=wound*ns.FatalWound[p.id]
                elseif p.weapon then s.weaponFlat=s.weaponFlat+p.damage*chance
                else s.gearFlat=s.gearFlat+p.damage*chance end
            else
                -- Sample the number of eligible hits until the next proc.
                p.scale=chance==1 and 0 or 1/log(1-chance)
                p.index=i
                s.triggered[#s.triggered+1]=p
                s.waiting[#s.triggered]=0
            end
        end
        s.procReady[i], s.procEnd[i] = 0,0
    end
    for i=1,#ns.Sources do s.damage[i]=0 end
    return s
end

-- A failed mana check starts neither a cooldown nor a global.
-- Allow for the five-second rule and check on the next reaction interval.
local function affordable(s,time,mana,untilTime,cost,delay)
    local need=cost-mana
    if need<=0 then return time end
    if cost>s.mana or s.regen+s.restRegen<=0 then return 999 end
    local wait=max(0,untilTime-time)
    if need<=wait*s.regen then wait=need/s.regen
    else wait=wait+(need-wait*s.regen)/(s.regen+s.restRegen) end
    return math.ceil((time+wait)/delay)*delay
end

-- holy_shock.apl.siml, fixed weapon. A tie goes to the first affordable
-- action. Judgement is off the global cooldown and requires an active seal.
local function shockReady(s,time,mana,locked,gcd,judge,sealEnd,sealCost,ground,strike,shock,favor,hammer,exo,haste,delay)
    local j=max(judge,affordable(s,time,mana,locked,s.judgeCost,delay))
    if j>=sealEnd then j=999 end
    local wake=max(ground,gcd,affordable(s,time,mana,locked,s.groundCost,delay))
    local spell="ground"
    local renewal=max(sealEnd-10,gcd,affordable(s,time,mana,locked,sealCost,delay))
    if renewal+1.5/haste>min(ground,strike,shock,exo) then renewal=max(renewal,sealEnd) end
    if renewal<wake then wake,spell=renewal,"seal" end
    local at=max(strike,gcd,affordable(s,time,mana,locked,s.strikeCost,delay))
    if at<wake then wake,spell=at,"strike" end
    if favor<wake then
        at=max(favor,shock,gcd,affordable(s,time,mana,locked,s.favorCost,delay))
        if at<wake then wake,spell=at,"favor" end
    end
    at=max(shock,gcd,affordable(s,time,mana,locked,s.shockCost,delay))
    if at<wake then wake,spell=at,"shock" end
    if hammer<wake then
        at=max(hammer,gcd,affordable(s,time,mana,locked,s.hammerCost,delay))
        if at<wake then wake,spell=at,"hammer" end
    end
    if exo<wake then
        at=max(exo,gcd,affordable(s,time,mana,locked,s.exoCost,delay))
        if at<wake then wake,spell=at,"exo" end
    end
    -- Resolve Judgement first if the same reaction covers both spells.
    if j>wake and j-wake<delay then wake=j end
    return j,wake,spell
end

-- Level 60, behind a level 63 boss. Timers advance to the next event in
-- seconds. Independent gear rolls keep a new proc from shifting every swing.
function ns.Fight(s,seed,totals)
    if s.sources then
        if s.versus then return ns.VersusFight(s,seed,totals) end
        return ns.DamageFight(s,seed,totals)
    end
    local d, procs, ready, expires = s.damage,s.procs,s.procReady,s.procEnd
    -- Keep fixed spell costs and frequently checked effects local to this fight.
    local judgeCost,judgeCD,groundMin,strikeCost,hammerCost=s.judgeCost,s.judgeCD,s.groundMin,s.strikeCost,s.hammerCost
    local isShock,furyTwist,pummelerHaste,wildSky,eternal=s.shock,s.furyTwist,s.pummelerHaste,s.wildSky,s.eternal
    local arthas,physical,glance,sorBase,sorCoef=s.arthas,s.physical,s.glance,s.sorBase,s.sorCoef
    local castProc,fatalBonus,spellGear,spellblasting=s.castProc,s.fatalBonus,s.spellGear,s.spellblasting
    local refundChance,refundFraction,magicTaken,procResist=s.refundChance,s.refundFraction,s.magicTaken,s.procResist
    local matron,tusk=s.matron,s.tusk
    local ravager=s.ravager
    if ravager then ns.ResetRavager(ravager,seed) end
    local triggered,waiting=s.triggered,s.waiting
    local count=#triggered
    local weaponFlat,gearFlat=s.weaponFlat,s.gearFlat
    local n,timed = #procs,s.timed
    for i=1,#d do d[i]=0 end
    for i=1,n do ready[i],expires[i]=0,0 end
    local procSeed = ((seed+12345)*48271)%M
    local triggerSeed=((seed+123456)*16807)%M
    local pendingWeapon,pendingEquip,nearest,blocked=0,0,math.huge,0
    for i=1,count do
        triggerSeed=(triggerSeed*48271)%M
        waiting[i]=log(triggerSeed/M)*triggered[i].scale
        if waiting[i]<nearest then nearest=waiting[i] end
    end
    local ap,sp,crit,sc,haste = s.ap,s.sp,s.crit-.048,s.spellcrit-.03,1+s.haste
    local castSpeed=s.castSpeed
    local lacerations=s.lacerations
    if lacerations then ns.ResetLacerations(lacerations,seed) end
    local speed,low,spread = s.speed,s.min,s.max-s.min
    local miss,avoid,resist = s.avoid,s.avoid+s.dodge,s.resist
    local norm,jotc,imp = s.two and 3.3 or 2.4,s.jotc,s.improved
    local swing,judge,strike,ground,hammer,exo,shock = 0,0,0,0,144,s.exorcism and 0 or 999,isShock and 0 or 999
    local tickEnd,gcd = -1,0
    local pulseDamage,pulseSP,pulseMult,pulseCrit
    local vengeance,untilV,stacks,untilStack,commandCD = 0,0,0,0,0
    local primary = s.command and not pummelerHaste and 3 or 2
    local echoAt,desired=0
    local seal,stored = primary,primary
    local extra,wf,grave,refresh,useCD = 0,0,0,0,0
    local windReady=0
    -- Judgement of the Crusader opens at 10 yards before the first damaging judgement.
    local delay=.15+.20*((seed*69621)%M)/M
    -- The default sequence checks range on each input, then waits one more
    -- input delay between the opening Judgement and the first seal.
    local reach=15/s.move
    local opening=isShock and reach+delay or math.ceil(reach/delay)*delay
    local firstSeal=isShock and opening or opening+delay
    if tusk or matron then
        ns.ResetCombatProcs(s,seed,180)
        -- The opening judgement is followed by the first in-combat seal.
        if matron then ns.MatronCast(matron,firstSeal) end
    end
    local time,cast = 0,20/s.move
    swing=cast
    cast=max(swing,firstSeal+1.5/castSpeed)
    ground,strike=cast,cast
    if s.restartsSwing then swing=swing+speed/haste end
    local favor,sealEnd=s.favor and 0 or 999,30+firstSeal
    local judgeReady,chosen,favorActive=opening+judgeCD
    gcd=cast
    local chiliSeed=((seed+311)*48271)%M
    local chili=s.chili and 0 or 999
    local chiliHits=log(chiliSeed/M)*chiliScale
    local refundSeed=((seed+769)*16807)%M
    local sealCost=primary==3 and s.sealCost or s.otherSealCost
    -- Pre-pull Seal of the Crusader and its opening judgement.
    local crusader=160*(1-.02*(s.talents.Benediction or 0))*(s.costFactor or 1)
    if refundChance>refundSeed then crusader=crusader*(1-refundFraction) end
    local mana,lastMana,regen = s.mana-sealCost-crusader-judgeCost,0,s.regen
    local castingUntil=isShock and 5 or firstSeal+5
    -- The cooldown manager only drinks when the maximum roll and five
    -- seconds of regeneration fit. Spellblasting takes both potion slots.
    local rune=s.rune and 0 or 999
    local potion=s.manaPotion and not spellblasting and 0 or 999
    -- The assigned seal is cast 1.5 seconds before the pull.
    mana=mana+1.5*regen
    local lastSwing,focusEnd,focusSeed=-1,0,seed
    local instantHammer=(s.talents["Champion of the Light"] or 0)>=5
    local focus=not instantHammer and s.edward
    local groundBonus,vengeanceRank,baseMult=s.ground,s.vengeance,s.general
    local maxMana,twist,windfury,touch=s.mana,s.twist,s.windfury,s.touch
    local commandThreshold=M*7*speed/60
    local playerCrit,playerSpellCrit=s.crit-.048,s.spellcrit-.03
    while true do
        if extra==0 then
            if isShock then
                -- Holy Shock keeps Righteousness for the Pummeler's Haste.
                -- Recast Command as soon as the aura ends, even if the
                -- current Righteousness still has time left.
                local swap=pummelerHaste and seal==2 and expires[pummelerHaste]>0 and lastMana>=expires[pummelerHaste]
                judge,cast,chosen=shockReady(s,lastMana,mana,castingUntil,gcd,judgeReady,
                    swap and lastMana or sealEnd,swap and s.sealCost or sealCost,
                    ground,strike,shock,favor,hammer,exo,castSpeed,delay)
            else
                -- default.apl.siml and uw_sor_sof.apl.siml. Judgement is independent
                -- of the global cooldown. Reconsider the next cast after it or a swing,
                -- since either event can change mana, the active seal or the Echo stacks.
                judge=judgeReady<lastMana and lastMana or judgeReady
                if seal==4 or judge>=sealEnd then judge=999
                elseif mana<judgeCost then
                    judge=max(judge,affordable(s,lastMana,mana,castingUntil,judgeCost,delay))
                    if judge>=sealEnd then judge=999 end
                end
                local wake=swing<judge and swing or judge
                cast,chosen,desired=999,nil,nil
                if gcd<wake and lastMana<wake then
                    local global=gcd<lastMana and lastMana or gcd
                    if hammer<wake then
                        local at=hammer<global and global or hammer
                        if mana<hammerCost then at=max(at,affordable(s,lastMana,mana,castingUntil,hammerCost,delay)) end
                        if at<wake then wake,chosen=at,"hammer" end
                    end
                    -- Holy Strike and seals wait one input delay after Judgement.
                    local lock=judgeReady-judgeCD+delay
                    if lock<global then lock=global end
                    if strike<wake and lock<wake then
                        local at=strike<lock and lock or strike
                        if mana<strikeCost then at=max(at,affordable(s,lastMana,mana,castingUntil,strikeCost,delay)) end
                        if at<wake then wake,chosen=at,"strike" end
                    end
                    if lock<wake then
                        local at=lock
                        if not twist then
                            if sealEnd<=swing then desired=primary end
                        elseif seal==stored and lock<untilStack and
                            (seal~=primary and stacks>=1 or seal==primary and stacks==3 and
                            (judgeReady>=swing+1.5/castSpeed or sealEnd<=lock and not furyTwist)) then
                            -- The return seal needs a landed swing with the other seal up.
                            desired=seal~=primary and primary or furyTwist and 4 or 2
                            if at<echoAt then at=echoAt end
                        elseif sealEnd<=swing then
                            desired=primary
                            if at<sealEnd then at=sealEnd end
                        end
                        if desired and at<wake then
                            local need=desired==3 and s.sealCost or s.otherSealCost
                            -- Judgement of Fury taunts. Reserve the return to Righteousness.
                            if desired==4 then need=need+s.sealCost end
                            if mana<need then at=max(at,affordable(s,lastMana,mana,castingUntil,need,delay)) end
                            if at<wake then wake,chosen=at,"seal" end
                        end
                    end
                    if ground<wake and global<wake then
                        local at=ground<global and global or ground
                        if mana<groundMin then at=max(at,affordable(s,lastMana,mana,castingUntil,groundMin,delay)) end
                        if at<wake then wake,chosen=at,"ground" end
                    end
                    if exo<wake and global<wake then
                        local at=exo<global and global or exo
                        if mana<s.exoMin then at=max(at,affordable(s,lastMana,mana,castingUntil,s.exoMin,delay)) end
                        if at<wake then wake,chosen=at,"exo" end
                    end
                    if chosen then cast=wake end
                end
                if ravager then judge=max(judge,ravager.finish) end
            end
            time=swing<judge and swing or judge
            if cast<time then time=cast end
            if ravager and ravager.nextTick<time then time=ravager.nextTick end
            -- Resolve aura expirations before the next cast if pulses remain.
            if tickEnd>=refresh and refresh<time then time=refresh end
            if vengeance>0 and tickEnd>=untilV and untilV<time then time=untilV end
        end
        if time>=180 then break end
        -- Only rebuild the aura totals on a change. Shared trinket cooldowns
        -- stagger successive uses. Refreshes never stack the same aura twice.
        if time>=refresh then
            refresh=999
            ap,sp,crit,sc,haste=s.ap,s.sp,playerCrit,playerSpellCrit,1+s.haste
            castSpeed=s.castSpeed
            -- Spell 1251932 has its own cooldown, independent of trinkets.
            if spellblasting and time<150 then
                if time<30 or time>=120 then sp=sp+47 end
                refresh=time<30 and 30 or time<120 and 120 or 150
            end
            for k=1,#timed do
                local i=timed[k]
                local p=procs[i]
                if p.cd>0 then
                    if time>=ready[i] and time>=useCD then
                        expires[i],ready[i]=time+p.duration,time+p.cd
                        useCD=time+min(20,p.duration)
                        d[12]=d[12]+p.damage
                    end
                    refresh=min(refresh,max(ready[i],useCD))
                end
                if time<expires[i] then
                    if p.ramp then
                        local bonus,nextTick=ns.RampAP(p,expires[i],time)
                        ap=ap+bonus
                        refresh=min(refresh,nextTick)
                    else
                        ap,sp=ap+p.ap,sp+p.sp
                    end
                    crit,sc,haste=crit+p.crit,sc+p.crit,haste+p.haste
                    castSpeed=castSpeed+p.castHaste
                    refresh=min(refresh,expires[i])
                end
            end
        end
        if time>=untilV then vengeance=0 end
        local mult=baseMult*(1+vengeance*vengeanceRank)
        local holy=mult*(time<=tickEnd and groundBonus or 1)
        -- Ticks never proc anything. Book their conditional expectation when
        -- casting and adjust the remaining whole pulses on each aura change.
        if tickEnd>time and (sp~=pulseSP or mult~=pulseMult or sc~=pulseCrit) then
            local damage=((39+.042*sp)*mult*groundBonus+.042*jotc)*(1-resist)*(1+.5*sc)
            d[7]=d[7]+(damage-pulseDamage)*(-floor(time-tickEnd))
            pulseDamage,pulseSP,pulseMult,pulseCrit=damage,sp,mult,sc
        end
        local storm=ravager and time==ravager.nextTick
        if time==swing or time==judge or time==cast or extra>0 or storm then
            if time>lastMana then
                mana=mana+(time-lastMana)*regen
                if time>castingUntil then mana=mana+(time-max(lastMana,castingUntil))*s.restRegen end
                if time>=rune and mana+1500+5*regen<=maxMana then
                    mana,rune=mana+1200,time+120
                end
                if time>=potion and mana+2250+5*regen<=maxMana then
                    mana,potion=mana+1800,time+120
                end
                if mana>maxMana then mana=maxMana end
                lastMana=time
            end

            local weaponHits,equipHits,racialHits,crits=0,0,0,0
            if extra>0 or time==swing or storm then
                local normal=extra==0 and not storm
                local wind=wf>0 and not storm
                if storm then
                    ns.AdvanceRavager(ravager)
                elseif normal then
                    lastSwing=time
                    swing=time+speed/haste
                    if time>=untilStack then stacks=0 end
                else
                    extra=extra-1
                    if wind then wf=wf-1 end
                end
                seed=(seed*48271)%M
                local roll=seed/M
                if roll>=avoid then
                    local factor=1
                    if not wind and not storm and roll<avoid+.4 then factor=glance
                    elseif roll>1-crit then factor,crits=2,1 end
                    seed=(seed*48271)%M
                    local weapon=low+spread*seed/M+(ap+(wind and 246 or 0))*speed/14
                    if storm then weapon=weapon+ravager.bonus end
                    local slot=storm and 11 or wind and 14 or 1
                    d[slot]=d[slot]+(weapon*mult+arthas)*factor*physical
                    if lacerations then
                        d[slot]=d[slot]+ns.Lacerations(lacerations,time,0)*factor*physical
                    end
                    weaponHits,equipHits,racialHits=1,1,1

                    local copies,echo=0,stored
                    if twist and normal and time<sealEnd then
                        if stored~=seal then copies,stacks,stored=stacks,0,seal end
                        if stacks<3 then stacks,echoAt=stacks+1,time+delay end
                        untilStack=time+15
                    end
                    -- The active seal resolves before accumulated echoes. Command
                    -- echoes still roll PPM but ignore the ordinary one-second ICD.
                    for k=0,time<sealEnd and copies or -1 do
                        local kind=k==0 and seal or echo
                        local hit,damage=false,0
                        if kind==3 then
                            seed=(seed*48271)%M
                            if (k>0 or time>=commandCD) and seed<commandThreshold then
                                if k==0 then commandCD=time+1 end
                                seed=(seed*48271)%M
                                if seed>=M*avoid then
                                    seed=(seed*48271)%M
                                    damage=(low+spread*seed/M+ap*speed/14+.29*sp)*.70*imp*holy+.29*jotc
                                    hit=true
                                    equipHits,racialHits=equipHits+1,racialHits+1
                                end
                            end
                        else
                            hit=true
                            if kind==2 then damage=(sorBase+sorCoef*(sp+jotc))*imp*holy
                            else damage=(29+.082*sp)*imp*holy+.082*jotc end
                        end
                        if hit then
                            seed=(seed*48271)%M
                            if seed<M*crit then damage,crits=damage*2,crits+1 end
                            d[kind]=d[kind]+damage
                            weaponHits=weaponHits+1
                        end
                    end
                end
            else
                local kind,damage,fail,chance=0,0,miss,crit
                if time==judge then
                    if mana>=judgeCost and time<sealEnd then
                        judgeReady=time+judgeCD
                        castingUntil=time+5
                        mana=mana-judgeCost
                        -- Sanctified Judgement triggers on the cast even if the
                        -- judgement misses. Keep refunds independent of hit RNG.
                        if refundChance>0 then
                            if refundChance<M then refundSeed=(refundSeed*48271)%M end
                            if refundSeed<refundChance then
                                mana=min(maxMana,mana+sealCost*refundFraction)
                            end
                        end
                        if wildSky then strike=max(time,strike-1) end
                        if eternal then
                            procSeed=(procSeed*48271)%M
                            if procSeed<.2*M then mana=mana+100 end
                        end
                        kind=5
                    end
                    local command=seal==3
                    if not command then chance=crit-s.rangedPenalty end
                    damage=(((command and judgeCommand or judgeRight)+coefficient*sp)*holy*imp*s.judgeMult+coefficient*jotc)
                else
                    gcd=time+1.5/castSpeed
                    -- The APL waits for the 200 ms post-swing window unless
                    -- Focus makes Hammer instant. Both use a one-second GCD.
                    if time>=hammer and not instantHammer and time>=focusEnd and time-lastSwing>=.2 then hammer=swing end
                    -- holy_shock.apl.siml prioritizes Consecration and
                    -- casts Hammer after Holy Strike and Holy Shock.
                    if chosen=="favor" then
                        mana=mana-s.favorCost
                        favor,favorActive=time+120,true
                        gcd,castingUntil=time,time+5
                        if matron then ns.MatronCast(matron,time) end
                    elseif chosen=="hammer" and time>=hammer then
                        hammer,gcd=time+6,time+1
                        mana,kind,focusEnd=mana-hammerCost,8,0
                        chance=crit-s.rangedPenalty
                        damage=(hammerBase+coefficient*sp)*holy+coefficient*jotc
                    elseif chosen=="strike" then
                        strike=time+10
                        gcd=time+1.5
                        if mana>=strikeCost then mana=mana-strikeCost kind,fail=6,avoid end
                        seed=(seed*48271)%M
                        damage=(low+spread*seed/M+ap*norm/14+strikeBase+coefficient*sp)*s.arbiter*holy+coefficient*jotc
                    elseif chosen=="seal" then
                        if desired then seal,sealCost=desired,desired==3 and s.sealCost or s.otherSealCost end
                        if pummelerHaste and time>=expires[pummelerHaste] then seal,sealCost=3,s.sealCost end
                        mana,sealEnd=mana-sealCost,time+30
                        if matron then ns.MatronCast(matron,time) end
                        castingUntil=time+5
                    elseif chosen=="shock" then
                        shock=time+(s.shockCD or 10)
                        if mana>=s.shockCost then
                            mana=mana-s.shockCost
                            kind,fail,chance=10,resist,sc+s.shockCrit
                            if favorActive then chance,favorActive=1,false end
                        end
                        damage=(shockBase+coefficient*sp)*holy+coefficient*jotc
                    elseif chosen=="exo" then
                        exo=time+s.exoCD
                        if mana>=s.exoCost then
                            mana=mana-s.exoCost
                            kind,fail,chance=9,resist,sc
                        end
                        damage=(exoBase+coefficient*sp)*holy+coefficient*jotc
                    elseif chosen=="ground" then
                        ground=time+8
                        if mana>=s.groundCost then
                            if castProc then d[12]=d[12]+castProc end
                            mana=mana-s.groundCost
                            castingUntil=time+5
                            local pulses=time<172 and 8 or floor(179.999999-time)
                            tickEnd=time+pulses
                            pulseDamage=((39+.042*sp)*mult*groundBonus+.042*jotc)*(1-resist)*(1+.5*sc)
                            pulseSP,pulseMult,pulseCrit=sp,mult,sc
                            d[7]=d[7]+pulseDamage*pulses
                        end
                    else
                        gcd=time
                    end
                end
                if kind>0 then
                    castingUntil=time+5
                    if castProc and kind~=6 then d[12]=d[12]+castProc end
                    seed=(seed*48271)%M
                    if seed>=M*fail then
                        seed=(seed*48271)%M
                        if seed<M*chance then
                            damage=damage*((kind>=9) and 1.5 or 2)
                            crits=1
                        end
                        d[kind]=d[kind]+damage
                        if kind>=9 and spellGear then
                            d[12]=d[12]+spellGear*(1-resist)*(1+.5*sc)
                        end
                        racialHits=1
                        if kind==6 or (kind==5 and seal==3) then weaponHits,equipHits=1,1 end
                    end
                end
            end

            if crits>0 then
                vengeance,untilV=vengeance+crits,time+30
                if vengeance>5 then vengeance=5 end
            end
            if touch and time>=grave then
                for i=1,racialHits do
                    procSeed=(procSeed*48271)%M
                    if procSeed<.2*M then
                        grave=time+15
                        d[13]=d[13]+s.hp*.04*(1-procResist)
                        break
                    end
                end
            end
            -- Windfury rolls on landed melee specials including Command.
            -- Its 100 ms ICD excludes its own extra strike.
            if windfury and equipHits>0 and time>=windReady then
                for i=1,equipHits do
                    seed=(seed*48271)%M
                    if seed<.2*M then
                        wf,extra,windReady=1,extra+1,time+.1
                        break
                    end
                end
            end
            if weaponHits>0 then
                if ravager and not storm then
                    local finish=ns.StartRavager(ravager,time)
                    if finish then
                        swing=swing+ravager.duration
                        judge,cast,gcd=max(judge,finish),max(cast,finish),max(gcd,finish)
                        judgeReady=max(judgeReady,finish)
                    end
                end
                if focus then
                    for i=1,weaponHits do
                        focusSeed=focusSeed*16807%M
                        if focusSeed<focus.ppm*speed*M/60 then focusEnd=time+focus.duration end
                    end
                end
                if lacerations then ns.Lacerations(lacerations,time,weaponHits) end
                -- Independent roll in hit space. The food spell has a 10s
                -- cooldown and cannot trigger further attacks.
                if time>=chili then
                    chiliHits=chiliHits-equipHits
                    if chiliHits<0 then
                        chili=time+10
                        chiliSeed=(chiliSeed*48271)%M
                        chiliHits=log(chiliSeed/M)*chiliScale
                        -- Forever 15851 no longer has a spell power coefficient.
                        d[15]=d[15]+65*magicTaken*(1-procResist)*(1+.5*sc)
                    end
                end
                d[11]=d[11]+weaponFlat*weaponHits
                if fatalBonus and time>=135 then d[11]=d[11]+fatalBonus*weaponHits end
                d[12]=d[12]+gearFlat*equipHits
                if tusk then
                    for i=1,equipHits do ns.RollHitProc(tusk,time,tusk.chance) end
                end
                -- Batch eligible hits until a proc can fire. While any
                -- cooldown is running, check each hit against its own timer.
                if count>0 then
                    pendingWeapon,pendingEquip=pendingWeapon+weaponHits,pendingEquip+equipHits
                    if time<blocked or pendingWeapon>nearest or pendingEquip>nearest then
                        nearest=math.huge
                        for i=1,count do
                            local p=triggered[i]
                            local j=p.index
                            if time>=ready[j] then
                                local left=waiting[i]-(p.weapon and pendingWeapon or pendingEquip)
                                while left<0 do
                                    local slot=p.weapon and 11 or 12
                                    d[slot]=d[slot]+p.damage
                                    if p.duration>0 then expires[j],refresh=time+p.duration,time end
                                    if p.extra>0 then extra=extra+p.extra end
                                    triggerSeed=(triggerSeed*48271)%M
                                    local nextHit=log(triggerSeed/M)*p.scale
                                    if p.icd>0 or p.extra>0 then
                                        ready[j]=time+max(.001,p.icd)
                                        if ready[j]>blocked then blocked=ready[j] end
                                        left=nextHit
                                        break
                                    end
                                    left=nextHit+floor(left)+1
                                end
                                waiting[i]=left
                            end
                            if waiting[i]<nearest then nearest=waiting[i] end
                        end
                        pendingWeapon,pendingEquip=0,0
                    end
                end
            end
        end
    end
    -- Settle any deferred hits before returning the prepared state.
    if pendingWeapon>0 then
        for i=1,count do
            waiting[i]=waiting[i]-(triggered[i].weapon and pendingWeapon or pendingEquip)
        end
    end
    if s.grenade then
        -- Sapper takes a shared cooldown only when it can be used.
        d[16]=(s.sapper and 2 or 3)*(400+jotc)*magicTaken*(1-procResist)*(1+.5*playerSpellCrit)
    end
    -- Curse of the Elements (1311680) affects all magic schools in Forever.
    -- Touch of the Grave ignores attacker and target damage modifiers.
    if magicTaken~=1 then
        for i=2,10 do d[i]=d[i]*magicTaken end
    end
    if s.perfected then d[11]=d[11]+s.perfected*180*physical end
    if tusk then d[17]=tusk.total end
    if s.versus then
        for i=1,17 do if i~=13 then d[i]=d[i]*s.versus end end
    end
    if s.sapper then
        -- Count only the enemy-facing effect of 13241.
        d[19]=600*magicTaken*(1-procResist)*(1+.5*playerSpellCrit)*(s.versus or 1)
    end
    if s.guardian then d[12]=d[12]+s.guardian.damage*physical*.75 end
    if matron then d[18]=matron.total end
    local sum=0
    for i=1,#d do
        sum=sum+d[i]
        if totals then totals[i]=(totals[i] or 0)+d[i]/180 end
    end
    return sum/180
end

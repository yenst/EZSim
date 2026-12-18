local _, ns = ...
local min, max = math.min, math.max
local M = 2147483647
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
    "Weapon procs", "Gear procs", "Touch of the Grave", "Windfury",
}

-- Prepare once per loadout. Mutable arrays belong to this loadout, never the
-- shared item descriptors. Fights can alternate between two prepared profiles.
function ns.Prepare(s)
    local t = s.talents
    s.avoid = max(0, .08 - s.hit - min(s.skill,5)*.004 - max(0,s.skill-5)*.001)
    s.dodge = max(0, .065 - s.skill*.001 - (s.expertise or 0))
    s.glance = min(.95, .65 + .04*s.skill)
    s.resist = max(.01, .17 - s.spellhit)
    s.physical = 5500 / (5500 + max(0,s.armor))
    s.general = s.damageMult * (1 + (s.two and .02*(t["Two-Handed Weapon Specialization"] or 0) or 0))
    s.improved = 1 + .03*(t["Improved Seals"] or 0)
    s.arbiter = .5 * (1 + .2*(t["Sacred Arbiter"] or 0))
    s.vengeance = .01*(t.Vengeance or 0)
    s.ground = 1 + .05*(t["Consecrated Ground"] or 0)
    s.rangedPenalty = .02*(t.Conviction or 0)
    s.command = (t["Seal of Command"] or 0)>0
    s.twist = (t["Unsealed Wrath"] or 0)>0
    s.shock = (t["Holy Shock"] or 0)>0
    s.touch = s.race=="Scourge" or s.race=="Undead"
    s.sorBase = righteousness*s.speed*(s.two and 1.2 or .85-.17*max(0,2-s.speed))
    s.sorCoef = s.two and .12 or .10
    s.procReady, s.procEnd, s.odds, s.damage = {}, {}, {}, {}
    for i,p in ipairs(s.procs) do
        s.odds[i] = M*(p.ppm>0 and p.ppm*s.speed/60 or p.chance)
        s.procReady[i], s.procEnd[i] = 0,0
    end
    for i=1,#ns.Sources do s.damage[i]=0 end
    return s
end

-- Level 60, behind a level 63 boss. Timers advance to the next event in
-- seconds. Independent gear rolls keep a new proc from shifting every swing.
function ns.Fight(s,seed,totals)
    if s.sources then return ns.DamageFight(s,seed,totals) end
    local d, procs, ready, expires, odds = s.damage,s.procs,s.procReady,s.procEnd,s.odds
    local n = #procs
    for i=1,#d do d[i]=0 end
    for i=1,n do ready[i],expires[i]=0,0 end
    local procSeed = ((seed+12345)*48271)%M
    local ap,sp,crit,sc,haste = s.ap,s.sp,s.crit-.048,s.spellcrit-.03,1+s.haste
    local speed,low,spread = s.speed,s.min,s.max-s.min
    local miss,avoid,resist = s.avoid,s.avoid+s.dodge,s.resist
    local norm,jotc,imp = s.two and 3.3 or 2.4,s.jotc,s.improved
    local swing,judge,strike,ground,hammer,exo,shock = 0,0,0,0,144,s.exorcism and 0 or 999,s.shock and 0 or 999
    local tick,tickEnd,gcd = 999,-1,0
    local vengeance,untilV,stacks,untilStack,commandCD = 0,0,0,0,0
    local primary = s.command and not s.pummeler and 3 or 2
    local other = primary==3 and 2 or 4
    local seal,stored = primary,primary
    local extra,wf,grave,refresh,useCD = 0,0,0,0,0
    local windReady=0
    local time,cast = 0,0
    local mana,lastMana,regen = s.mana-s.sealCost,0,s.regen
    local reserve = .1*s.mana
    local groundBonus,vengeanceRank,baseMult=s.ground,s.vengeance,s.general
    while true do
        if extra==0 then
            time=swing<judge and swing or judge
            if cast<time then time=cast end
            if tick<time then time=tick end
        end
        if time>=180 then break end
        -- Only rebuild the aura totals on a change. Shared trinket cooldowns
        -- stagger successive uses. Refreshes never stack the same aura twice.
        if time>=refresh then
            refresh=999
            ap,sp,crit,sc,haste=s.ap,s.sp,s.crit-.048,s.spellcrit-.03,1+s.haste
            for i=1,n do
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
                    ap,sp=ap+p.ap,sp+p.sp
                    crit,sc,haste=crit+p.crit,sc+p.crit,haste+p.haste
                    refresh=min(refresh,expires[i])
                end
            end
        end
        if time>=untilV then vengeance=0 end
        local mult=baseMult*(1+vengeance*vengeanceRank)
        local holy=mult*(time<=tickEnd and groundBonus or 1)
        -- Periodic ticks cannot trigger equipment, racial effects or Vengeance.
        -- Defer mana regeneration until the next event that can spend it.
        if time==tick and extra==0 and time~=swing and time~=judge then
            tick=time+1<=tickEnd and time+1 or 999
            seed=(seed*48271)%M
            if seed>=M*resist then
                seed=(seed*48271)%M
                local damage=(39+.042*sp)*holy+.042*jotc
                d[7]=d[7]+damage*(seed<M*sc and 1.5 or 1)
            end
        else
            if time>lastMana then
                mana=mana+(time-lastMana)*regen
                if mana>s.mana then mana=s.mana end
                lastMana=time
            end

            local weaponHits,equipHits,racialHits,crits=0,0,0,0
            if extra>0 or time==swing then
                local normal=extra==0
                local wind=wf>0
                if normal then
                    swing=time+speed/haste
                    if time>=untilStack then stacks=0 end
                    if s.twist and time>=gcd then
                        local desired=primary
                        if stored==primary and stacks==3 and judge>time+1.5 then desired=other end
                        if desired~=seal and mana>=2*s.sealCost then
                            mana=mana-s.sealCost
                            seal=desired
                            gcd=time+1.5/haste
                            if cast<gcd then cast=gcd end
                        end
                    end
                else
                    extra=extra-1
                    if wind then wf=wf-1 end
                end
                seed=(seed*48271)%M
                local roll=seed/M
                if roll>=avoid then
                    local factor=1
                    if not wind and roll<avoid+.4 then factor=s.glance
                    elseif roll>1-crit then factor,crits=2,1 end
                    seed=(seed*48271)%M
                    local weapon=low+spread*seed/M+(ap+(wind and 246 or 0))*speed/14
                    local slot=wind and 14 or 1
                    d[slot]=d[slot]+weapon*factor*mult*s.physical
                    weaponHits,equipHits,racialHits=1,1,1

                    local copies,echo=0,stored
                    if s.twist and normal then
                        if stored~=seal then copies,stacks,stored=stacks,0,seal end
                        stacks,untilStack=min(3,stacks+1),time+15
                    end
                    -- The active seal resolves before accumulated echoes. Command
                    -- echoes still roll PPM but ignore the ordinary one-second ICD.
                    for k=0,copies do
                        local kind=k==0 and seal or echo
                        local hit,damage=false,0
                        if kind==3 then
                            seed=(seed*48271)%M
                            if (k>0 or time>=commandCD) and seed<M*7*speed/60 then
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
                            if kind==2 then damage=(s.sorBase+s.sorCoef*(sp+jotc))*imp*holy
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
                    judge=time+s.judgeCD
                    if mana>=91 then
                        mana=mana-s.judgeCost
                        if s.wildSky then strike=max(time,strike-1) end
                        if s.eternal then
                            procSeed=(procSeed*48271)%M
                            if procSeed<.2*M then mana=mana+100 end
                        end
                        kind=5
                    end
                    local command=seal==3
                    if not command then chance=crit-s.rangedPenalty end
                    damage=(((command and judgeCommand or judgeRight)+coefficient*sp)*holy*imp*s.judgeMult+coefficient*jotc)
                else
                    gcd=time+1.5/haste
                    if time>=hammer then
                        hammer,gcd=time+6,time+1
                        if mana>=s.hammerCost then mana=mana-s.hammerCost kind=8 end
                        chance=crit-s.rangedPenalty
                        damage=(hammerBase+coefficient*sp)*holy+coefficient*jotc
                    elseif time>=strike then
                        strike=time+10
                        if mana>=20 then mana=mana-20 kind,fail=6,avoid end
                        seed=(seed*48271)%M
                        damage=(low+spread*seed/M+ap*norm/14+strikeBase+coefficient*sp)*s.arbiter*holy+coefficient*jotc
                    elseif time>=shock then
                        shock=time+10
                        if mana>=s.shockCost then
                            mana=mana-s.shockCost
                            kind,fail,chance=10,resist,sc+s.shockCrit
                        end
                        damage=(shockBase+coefficient*sp)*holy+coefficient*jotc
                    elseif time>=exo then
                        exo=time+15
                        if mana>=s.exoCost and mana>=reserve then
                            mana=mana-s.exoCost
                            kind,fail,chance=9,resist,sc
                        end
                        damage=(exoBase+coefficient*sp)*holy+coefficient*jotc
                    else
                        ground=time+8
                        if mana>=s.groundCost and mana>=reserve then
                            mana=mana-s.groundCost
                            tick,tickEnd=time+1,time+8
                        end
                    end
                    cast=min(strike,ground,hammer,exo,shock)
                    if cast<gcd then cast=gcd end
                end
                if kind>0 then
                    seed=(seed*48271)%M
                    if seed>=M*fail then
                        seed=(seed*48271)%M
                        if seed<M*chance then
                            damage=damage*((kind>=9) and 1.5 or 2)
                            crits=1
                        end
                        d[kind]=d[kind]+damage
                        racialHits=1
                        if kind==6 or (kind==5 and seal==3) then weaponHits,equipHits=1,1 end
                    end
                end
            end

            if crits>0 then vengeance,untilV=min(5,vengeance+crits),time+30 end
            if s.touch and time>=grave then
                for i=1,racialHits do
                    procSeed=(procSeed*48271)%M
                    if procSeed<.2*M then
                        grave=time+15
                        d[13]=d[13]+s.hp*.04
                        break
                    end
                end
            end
            -- Windfury rolls on landed melee specials including Command.
            -- Its 100 ms ICD excludes its own extra strike.
            if s.windfury and equipHits>0 and time>=windReady then
                for i=1,equipHits do
                    seed=(seed*48271)%M
                    if seed<.2*M then
                        wf,extra,windReady=1,extra+1,time+.1
                        break
                    end
                end
            end
            if weaponHits>0 then
                for i=1,n do
                    local p=procs[i]
                    if p.cd==0 and time>=ready[i] then
                        for j=1,(p.weapon and weaponHits or equipHits) do
                            procSeed=(procSeed*48271)%M
                            if procSeed<odds[i] then
                                local slot=p.weapon and 11 or 12
                                d[slot]=d[slot]+p.damage
                                if p.duration>0 then expires[i],refresh=time+p.duration,time end
                                if p.extra>0 then extra=extra+p.extra end
                                if p.icd>0 or p.extra>0 then
                                    ready[i]=time+max(.001,p.icd)
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- Curse of the Elements (1311680) affects all magic schools in Forever.
    -- Apply once to Holy sources and Touch of the Grave. Weapon and gear
    -- damage can be physical, so their school is handled per descriptor.
    if s.magicTaken~=1 then
        for i=2,10 do d[i]=d[i]*s.magicTaken end
        d[13]=d[13]*s.magicTaken
    end
    local sum=0
    for i=1,#d do
        sum=sum+d[i]
        if totals then totals[i]=(totals[i] or 0)+d[i]/180 end
    end
    return sum/180
end

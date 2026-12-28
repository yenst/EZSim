local _,ns=...
local max,min,floor=math.max,math.min,math.floor
local M=2147483647
local travel=(13.19-4.99)/7
-- core.MinRangedRange measures the eight yards from both units' reach.
local rangedMin=5+8-4/3

-- The unlearned Hawks preset falls back to Weave. Turret rotations
-- never enter melee range and cannot trigger melee-only item sets.
function ns.HunterRangedOnly(c)
    return c.rotation=="turret" or c.rotation=="multi"
        or c.rotation=="hawks" and (c.talents["Summon Hawk"] or 0)>0
end

-- ui/specs/hunter/dps/defaults.siml selects Weave with all three shots.
-- Build the priority list once per loadout. Movement uses mean travel times.
function ns.HunterRotation(s,c,attack,passive,spell,rank,pct,talentValue,main,map,ap,swing,speed,haste,miss,crit,mana,flat,dodge,off,offBonus,dualMiss)
    local mode=c.rotation
    if mode=="hawks" and rank("Summon Hawk")==0 then mode="max" end
    local turret=ns.HunterRangedOnly(c)
    local melee=mode=="melee"
    local normalWeave=mode=="normal"
    local savage=pct("Savage Strikes")
    local edge=pct("Predator's Edge")
    local auto=s.actions[1]
    local ranks,r=ns.Ranks,ns.HunterRanks
    local meleeCost=(1+pct("Efficiency"))*(1+pct("Resourcefulness"))
    local h={expose=pct("Expose Prey"),resource=pct("Resourcefulness",2),rapid=pct("Rapid Recuperation")}
    s.hunter=h
    -- The pre-pull Mark at -22s is paid back before combat. Refresh it
    -- from either range on a global. Rapid Fire is off the global cooldown.
    local mark,fire=ranks[14325],ranks[3045]
    h.mark=attack(mark[1],0,mark[4],mark[2],0,true)
    h.mark.opener,h.mark.miss,h.mark.crit=mark[4]-22,0,0
    h.fire=passive(fire[1],0,300,true)
    h.fire.opener,h.fire.cost,h.fire.miss,h.fire.crit=normalWeave and 0 or 5,fire[2],0,0
    -- Quick Shots (6150) rolls on each shot, even a miss. Quick Strikes
    -- (1299448) rolls on landed melee autos. Both refresh a 12s haste buff.
    if rank("Deadly Aspects")>0 then
        if melee then
            local rate=(1/main[6]+(off and 1/off[6] or 0))*haste*(1-(off and dualMiss or miss)-dodge)
            local quick=1+.30*(1-(1-pct("Deadly Aspects",2))^(12*rate))
            haste,s.petSpeed=haste*quick,s.petSpeed*quick
        else
            local quick=1+.30*(1-(1-pct("Deadly Aspects"))^(12/auto.cd))
            auto.cd,s.hawkSpeed=auto.cd/quick,s.hawkSpeed*quick
            s.focusSpeed=s.focusSpeed*quick
        end
    end
    local weave,raptor,weapon
    if turret then
        -- No melee swings, including when a two-hander is a stat stick.
        s.ravager=nil
    else
        -- Rapid Fire 3045 also grants 40% melee haste for 15 seconds.
        haste=haste*(1+fire[8][1]/100*fire[4]/180)
        local walk=(melee or normalWeave) and 0 or 2*travel+.5+4*.25
        -- Melee starts 25 yards out and waits through the first Auto
        -- Shot windup before coming in from the shooting spot.
        local pull=max((25-13.19)/7+.5,auto.cd+.25)+travel
        if melee then h.reload,auto.cd=auto.cd,181
        elseif not normalWeave then auto.cd=max(auto.cd,walk,main[6]/haste) end
        weapon=(main[7]+main[8])/2+map*main[6]/14+flat+(s.mainBonus or 0)
        weave=passive("Melee",weapon,max(main[6]/haste,walk))
        weave.opener=normalWeave and 181 or melee and pull or travel+.5
        h.auto,h.main,h.normal,h.melee=auto,weave,normalWeave,melee
        h.moves=melee or normalWeave or off
        if off then
            -- The dual-wield penalty applies to both melee autos only.
            -- Raptor replaces a main-hand swing and uses the special table.
            local amount=((off[7]+off[8])/2+map*off[6]/14+offBonus)*.5*(1+pct("Predator's Edge",2))
            local oh=passive("Off hand",amount,off[6]/haste)
            oh.miss,oh.glance,oh.offhand=s.offWhiteMiss,.4,true
            oh.opener=melee and weave.opener+oh.cd/2 or 181
            h.off=oh
        end
        if s.ravager then
            s.ravager.ranged=auto
            s.ravager.weapon=weapon
        end
        weave.miss,weave.glance=(off and dualMiss or miss)+dodge,.4
        raptor=passive("Raptor Strike",weapon+70,6)
        raptor.crit=raptor.crit+savage
        -- raptor_strike.go adds a second scaled share on top of the spell mod.
        raptor.bonus=raptor.bonus+edge+edge*(1+edge)
        raptor.miss,raptor.cost,raptor.trigger,raptor.queued=miss+dodge,100*meleeCost,true,true
        h.raptor=raptor
        weave.queue,weave.threshold=raptor,raptor.cost
        if s.windfury then
            local wind=passive("Windfury",weapon+246*main[6]/14,181)
            wind.miss,wind.trigger=raptor.miss,true
            raptor.wind,weave.wind,s.windICD=#s.actions,#s.actions,.1
        end
    end
    local normalized=swing+(2.8-speed)*ap/14+9
    local function multi()
        local d=attack("Multi-Shot",normalized*(1+pct("Barrage")),6,floor(-ranks[2643][2]*mana/100+.5),.5/1.15)
        d.cd=d.cd+d.cast
        h.multi=d
        return d
    end
    local function aimed()
        -- Every level 60 hunter trains Aimed Shot. Sniper Shot is separate.
        local d=attack("Aimed Shot",(normalized+ranks[20904][5][1])*(1+pct("Barrage")),6,ranks[20904][2],2/1.15)
        d.cd=d.cd+d.cast
        h.aimed=d
        if not normalWeave then d.weave=weave end
        return d
    end
    if mode=="multi" then multi() end
    if mode=="normal" then aimed() end
    local sting=spell(c.bookSting and 25295 or 13555,10,15)
    h.sting=sting
    local hawk
    if (mode=="hawks" or melee) and rank("Summon Hawk")>0 then
        local h=r.hawk
        -- Fold guardian swings into the dive. In a continuous melee cycle a
        -- third summon replaces the first after two cooldowns.
        local owner=ap+14*(main[7]+main[8])/(2*main[6])
        local hit=(.125*h.baseDps+.8*owner/112)*h.speed/(1.2*1.02)
        local uptime=melee and 2*h.cd or h.duration
        local swings=math.ceil(uptime*s.hawkSpeed/h.speed)
        local guardian=hit*swings*(1+pct("Unleashed Fury"))
        hawk=attack("Summon Hawk",h.base+h.share*ap+guardian,h.cd,floor(h.cost*mana+.5))
        hawk.guardianShare=guardian/(h.base+h.share*ap+guardian)
        hawk.miss=0
    end
    local arcane=attack("Arcane Shot",196,6+talentValue("Improved Arcane Shot")/1000,floor(-ranks[14287][2]*mana/100+.5),0,true)
    h.arcane=arcane
    if s.detonation then passive("Arcane Detonation",s.detonation,120,true) end
    ns.HunterShots(sting,arcane,ap,miss,crit,pct("Improved Stings"),s.magicTaken)
    if (s.setCounts[477] or 0)>=5 then
        sting.amount,sting.cd,sting.dot=sting.amount*1.2,18,18
    end
    if turret then
        -- Both Sting ranks share one active DoT. Aimed also downranks
        -- whenever mana trails remaining fight time by more than 20%.
        sting.lowCost=ranks[13551][2]
        sting.lowRatio=(ranks[13551][5][1]+.05*ap)/(ranks[c.bookSting and 25295 or 13555][5][1]+.05*ap)
        if hawk then
            -- Two hawks, then Arcane Shot on the shared shot cooldown.
            hawk.sequenceArcane=arcane
            arcane.opener,arcane.cd,arcane.sequenceHawk=181,181,hawk
        end
        if mode~="multi" then
            local d=aimed()
            d.lowAimed,d.lowCost=true,ranks[19434][2]
            d.lowRatio=(normalized+ranks[19434][5][1])/(normalized+ranks[20904][5][1])
        end
        if rank("Sniper Shot")>0 then
            local v=r.sniper
            local d=attack("Sniper Shot",normalized-9+v.base,v.cd,v.cost,v.cast/1.15)
            d.cd=d.cd+d.cast
            d.sniper,h.sniper=true,d
        end
    else
        if melee then
            -- With mana to spare the melee APL runs back out to refresh Sting.
            h.reserve=.3*s.pool
            sting.cd=sting.cd+travel
            multi()
            if hawk then hawk.opener=r.hawk.cd end
        end
        local normal=s.two and 3.3 or main[4]==2 and 1.7 or 2.4
        local damage=weapon+(normal-main[6])*map/14
        local function strike(name,value,cd,cost)
            local d=attack(name,value,cd,cost*meleeCost)
            d.crit=d.crit+savage
            d.bonus=d.bonus+edge
            d.miss,d.wind,d.hunterMelee=raptor.miss,weave.wind,true
            return d
        end
        local function trap()
            local d=attack("Immolation Trap",(5*r.trap.tick+.1*ap)*(1+pct("Clever Traps")),
                r.trap.cd*(1+pct("Survivalist's Discipline")),r.trap.cost*(1+pct("Resourcefulness")),0,true)
            if (s.setCounts[2101] or 0)>=3 then d.cd=d.cd-r.trap.wildstalker end
            d.dot,d.hunterMelee=r.trap.duration,true
            d.miss=max(0,d.miss-pct("Survival Tactics"))
            h.trap=d
        end
        local function kick()
            if rank("Strider Kick")>0 then h.kick=strike("Strider Kick",damage,r.kick.cd,floor(r.kick.cost*mana+.5)) end
        end
        local function bite()
            if h.expose>0 then
                h.bite=strike("Mongoose Bite",damage+r.bite.base,r.bite.cd,r.bite.cost)
                h.bite.prey=h
                if rank("Lacerating Strikes")>0 then
                    local dot=ranks[1310536]
                    h.ticks,h.bleedCrit=dot[4]/dot[5][3],crit
                    h.interval,h.bleedShare=dot[5][3],ranks[1310533][5][1]/100/h.ticks
                end
            end
        end
        -- Melee and the three weave APLs order the same abilities differently.
        if melee then trap() bite() kick() else kick() bite() trap() end
        local clip=strike("Wing Clip",r.clip.base,0,r.clip.cost)
        if normalWeave or melee then
            h.clip=clip
            for _,d in ipairs(s.actions) do
                if not d.passive and d~=hawk and d~=h.mark then d.visit=h end
            end
        else
            clip.waitForKick=h.kick
            if mode=="clean" then multi()
            elseif mode~="normal" then
                multi().raptor=raptor
                aimed()
            end
            for _,d in ipairs(s.actions) do
                if not d.passive and d~=h.mark then d.visit=d.hunterMelee and weave or auto end
            end
        end
        -- All three use spell category 2. Kick's eight seconds can
        -- postpone either shot, and either shot can postpone Kick.
        if h.aimed and h.multi then
            h.aimed.sharedShot,h.multi.sharedShot=h.multi,h.aimed
            if h.kick then
                h.aimed.sharedThird,h.multi.sharedThird=h.kick,h.kick
                h.kick.sharedShot,h.kick.sharedThird=h.aimed,h.multi
            end
        elseif h.kick then
            local shot=h.aimed or h.multi
            h.kick.sharedShot,shot.sharedShot=shot,h.kick
        end
    end
    -- Focused Fire needs an active companion and buffs both it and its owner.
    local lone=rank("Lone Wolf")>0
    local pet=s.hunterFamily
    if pet then
        local data=ns.RotationRanks.HUNTER
        local critical=min(1,s.petInheritedCrit+pct("Ferocity"))
        local hit=1-s.petMiss
        -- Average the pet's focus budget over the fight. Dash/Dive spend
        -- 20 on the pull. Claw usually consumes focus before the pricier
        -- Bite is ready again, except during the opening and Rapid Fire.
        local bite,claw=ranks[pet.Bite],ranks[pet.Claw]
        local breath=ranks[pet.LightningBreath or pet.LavaBreath]
        local focus=80/180+10*s.focusSpeed*(1+pct("Bestial Discipline"))
        local casts=bite and (claw and 2/180 or .1) or 0
        local special=bite and casts*bite[5][1] or 0
        focus=focus-(bite and casts*bite[2] or 0)
        local magic=0
        if claw then
            special=special+focus/claw[2]*claw[5][1]
            casts=casts+focus/claw[2]
        elseif breath then
            magic=focus/breath[2]*breath[5][1]*(1+.5*pct("Ferocity"))*s.petSpellHit
        end
        -- EV-0302. Faster Attack is normalized, so only hit frequency
        -- changes. Frenzy can refresh from either a swing or a special.
        local speed=s.petSpeed
        if pet.TrickstersDance then
            local dance=ranks[pet.TrickstersDance]
            speed=speed*(1+dance[6][1]/100*dance[4]/180)
        end
        local rate=pet==data.families.Cat and 1+ranks[1263100][5][1]/100 or 1
        local frenzy=ranks[19615]
        local chance=critical*pct("Frenzy")
        local attacks=speed*.5*rate+casts*hit
        speed=speed*(1+frenzy[5][1]/100*(1-(1-chance)^(frenzy[4]*attacks)))
        -- EV-0072. The AP snapshot precedes Blood Fury, Mark and the
        -- aspect. Fold the two combat tables into one periodic source.
        local white=(data.baseDps+(s.petAP+(s.petSetAP or 0)+s.howl)/14)*data.auto
        local swing=speed*(hit-.4*(1-ns.GlanceMultiplier(0))+critical)
        local physical=white*swing+special*hit*(1+critical)
        local gift=s.petGift*s.petPhysical*(swing*.5*rate+casts*hit*(1+critical))
        local factor=1.25*(1+pct("Unleashed Fury"))*(c.race=="Orc" and 1.05 or 1)/(lone and 1.15 or 1)
        if rank("Bestial Wrath")>0 then
            local wrath=ranks[19574]
            h.wrath=passive(wrath[1],0,120,true)
            h.wrath.cost,h.wrath.duration=floor(-wrath[2]*mana/100+.5),wrath[4]
        end
        local d=passive("Pet",0,2/s.petSpeed)
        d.petWrath=h.wrath and 1+ranks[19574][6][1]/100
        d.miss,d.crit=0,0
        d.amount=d.cd*((physical*s.petPhysical*pet.damage+magic)*factor+gift/(1+pct("Focused Fire")))
    end
    local mult=pet and 1+pct("Focused Fire") or lone and 1.15 or 1
    -- track.apl.siml matches the target before the pull. The damage
    -- multiplier belongs to the Hunter's attack table, not the pet's.
    local tracked=s.mob>=1 and s.mob<=8 and s.mob~=7
    local owner=mult*(tracked and 1+pct("Improved Tracking") or 1)
    h.owner=owner
    for i,d in ipairs(s.actions) do d.amount=d.amount*(s.sources[i]=="Pet" and mult or owner) end
    if s.tusk then s.tusk.hit=s.tusk.hit*owner end
end

-- normal_weave.apl.siml waits for melee cooldowns due within a second.
local function meleeSoon(h,at)
    local kick,trap=h.kick.ready,h.trap.ready
    local bite=h.bite and h.preyEnd>at and h.bite.ready or 181
    local soon=at+1
    local count=(kick<=soon and 1 or 0)+(trap<=soon and 1 or 0)+(bite<=soon and 1 or 0)
    return count,min(kick,trap,bite)
end

-- Start moving out as Sting expires. The Go APL drops the speed aura
-- condition when Strider Kick was never learned.
local function leaving(h,time,power)
    local leave=h.sting.ready-travel
    return leave>0 and time>=leave and power>h.reserve and (not h.kick or h.quickEnd>time)
end

-- A swing due on the way out waits for the return. In melee, either
-- hand restarts the ranged timer even on a miss (core/attack.go).
function ns.HunterSwing(h,time,power)
    if leaving(h,time,power) then return max(time,h.sting.ready)+travel end
    h.rangedAt=time+h.reload
end

-- A weave has a ranged window around Auto Shot and a short melee visit
-- after the swing. The APL waits up to 400 ms for a melee global or kick.
function ns.HunterReady(d,ready,power)
    local swing=d.visit
    if swing.melee then
        if d==swing.sting then
            if ready>0 and power<=swing.reserve then return 181 end
            if ready>0 and swing.kick and ready>=swing.quickEnd then return 181 end
            return ready
        end
        if d.hunterMelee then
            ready=max(ready,swing.arrival)
            if leaving(swing,ready,power) then return 181 end
            return ready
        end
        return ready<swing.shot and ready or 181
    elseif swing.normal then
        if d.hunterMelee then
            if d==swing.clip and (not swing.kick or meleeSoon(swing,max(ready,swing.arrival))>0) then return 181 end
            return ready<=swing.departure and swing.arrival>0 and max(ready,swing.arrival) or 181
        end
        if d==swing.arcane and swing.aimed.ready<=ready+.5 then return 181 end
        if swing.departure>0 then
            return max(ready,swing.departure+(d==swing.aimed and travel or (8-4.99)/7))
        end
        return ready
    end
    if d.hunterMelee then
        if ready>swing.ready-swing.cd+.4 then ready=max(ready,swing.ready) end
        if d.waitForKick and d.waitForKick.ready<=ready+1.5 then return 181 end
    elseif swing.autoMana and ready<swing.hunterHit.manaAt and power<d.cost+200 then
        -- The Auto Shot refund reaches the hunter while walking in.
        -- Only shots already affordable at release can use this visit.
        ready=max(ready,swing.ready-.5/1.15-(d.cast==0 and swing.hunterHit.reach or 0))
    elseif d.cast==0 then
        -- Approximate the time in range on either side of the hasted
        -- Auto Shot windup. Instants can fire while walking.
        local reach=swing.hunterHit.reach
        if ready>swing.ready-swing.cd+reach then ready=max(ready,swing.ready-reach-.5/1.15) end
    elseif ready>swing.ready-swing.cd+.4 then
        -- Cast-time shots need the hunter to be standing still. The walk
        -- out ends at Auto Shot's windup, beyond the dead zone.
        ready=max(ready,swing.ready-.5/1.15)
    end
    return ready
end

-- Auto Shot stops melee attacks. Walking back in starts a fresh half
-- swing on the off hand from start_attack, or from arrival without it.
function ns.HunterMove(h,d,time,gcd)
    local off=h.off
    if h.melee then
        if d==h.kick then h.quickEnd=time+3 end
        if d==h.sting then
            local run=h.kick and travel/1.3 or travel
            -- The DoT starts on impact, after the 40 yd/s missile.
            d.ready=d.ready+(time==0 and 25 or 13.19)/40
            if time>0 then
                -- A held Auto Shot waits a reaction and its windup. The
                -- APL checks once per input interval after the release.
                h.auto.ready=max(time+h.delay+.5/1.15,h.rangedAt)
                local start=h.auto.ready+1.5*h.delay
                h.shot,h.arrival=start+(13.19-rangedMin)/7,start+run
            else h.shot,h.arrival=2.5,h.main.start end
            h.main.ready=max(h.main.ready,h.arrival)
            if off then off.ready=h.arrival+off.cd/2 end
        end
    elseif h.normal then
        if d==h.aimed then h.auto.ready=max(h.auto.ready,time+d.cast) end
        if d==h.auto then h.shot=time end
        if (d==h.auto or d==h.arcane) and h.aimed.ready>time+1 and h.arcane.ready>time+1
            and time-h.shot<=1 and time>=h.pull and time>=h.departure then
            -- Normal starts the attack on the way in, once both shots cool.
            -- Without Strider Kick the APL's melee_cooldowns_off stays false.
            local delay=h.delay
            local arrival=time+travel+delay
            local leave=181
            if h.kick then
                local count,nextCD=meleeSoon(h,arrival)
                -- The APL polls through the global cooldown. Allow half
                -- an input interval to see the swing, then react to leave.
                leave=arrival+1.5*delay+max(0,gcd-arrival,count>0 and nextCD-arrival or 0)
                    +1.5*max(0,count-1)
            end
            h.arrival,h.departure=arrival,leave
            h.auto.ready=leave+travel+.5/1.15
            h.main.ready=arrival
            if off then
                local first=arrival+max(0,off.cd/2-travel)
                off.ready=first<=leave and first or 181
            end
        elseif d==h.main or d==h.raptor then
            if h.main.ready>h.departure then h.main.ready=181 end
        elseif d==off and off.ready>h.departure then off.ready=181 end
    elseif d==h.main or d==h.raptor then
        -- Max and Clean start on arrival and wait up to 400 ms for a
        -- melee global or kick. Most off hands cannot finish in that time.
        local wait=gcd-time
        if h.kick and h.kick.ready<=time+.4 then wait=max(wait,h.kick.ready-time) end
        if wait>0 and wait<=.4 and off.cd/2<=wait+h.delay then off.ready=time+off.cd/2 end
    elseif d==off then off.ready=181 end
end

-- A new Mongoose Bite replaces unticked Lacerating Strikes damage.
function ns.HunterBleed(h,time,amount,totals,duration)
    local ticks=min(h.ticks,floor((time-h.applied)/h.interval))
    local damage=h.tick*ticks
    if totals then totals[h.bleed]=(totals[h.bleed] or 0)+damage/duration end
    h.applied,h.tick=time,amount*h.bleedShare*(1+h.bleedCrit)
    return damage
end

function ns.HunterHit(h,d,time,amount,totals,duration)
    if d==h.sting and h.rapid>0 then h.rapidEnd=time+ns.Ranks[1242512][4] end
    if h.resource>0 and not d.dot and (not d.passive or d==h.raptor) and amount>d.amount then
        h.seed=h.seed*48271%M
        if h.seed<h.resource*M then h.resourceEnd=time+ns.Ranks[1242688][4] end
    end
    if h.bite and not d.dot then
        h.seed=h.seed*48271%M
        if h.seed<h.expose*M then h.preyEnd=time+ns.Ranks[1310726][4] end
        if d==h.bite and h.bleed then return ns.HunterBleed(h,time,amount,totals,duration) end
    end
    return 0
end

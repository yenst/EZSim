local _,ns=...
local max=math.max

-- ui/specs/hunter/dps/defaults.siml selects Weave with all three shots.
-- Build the priority list once per loadout. Movement uses mean travel times.
function ns.HunterRotation(s,c,attack,passive,spell,rank,pct,talentValue,main,map,ap,swing,speed,haste,miss,crit,mana,flat,dodge)
    local mode=c.rotation
    if mode=="hawks" and rank("Summon Hawk")==0 then mode="max" end
    local turret=mode=="turret" or mode=="multi" or mode=="hawks"
    local melee=mode=="melee"
    local savage=pct("Savage Strikes")
    local edge=pct("Predator's Edge")
    local auto=s.actions[1]
    local ranks,r=ns.Ranks,ns.HunterRanks
    local weave,raptor,weapon
    if turret then
        -- No melee swings, including when a two-hander is a stat stick.
        s.ravager=nil
    else
        local walk=melee and 0 or 2*(13.19-4.99)/7+.5+4*.25
        auto.cd=melee and 181 or max(auto.cd,walk,main[6]/haste)
        weapon=(main[7]+main[8])/2+map*main[6]/14+flat+(s.mainBonus or 0)
        weave=passive("Melee",weapon,max(main[6]/haste,walk))
        if s.ravager then
            s.ravager.ranged=auto
            s.ravager.weapon=weapon
        end
        weave.miss,weave.glance=miss+dodge,.4
        raptor=passive("Raptor Strike",weapon+70,6)
        raptor.crit=raptor.crit+savage
        -- raptor_strike.go adds a second scaled share on top of the spell mod.
        raptor.bonus=raptor.bonus+edge+edge*(1+edge)
        raptor.miss,raptor.cost,raptor.trigger,raptor.queued=weave.miss,100,true,true
        weave.queue,weave.threshold=raptor,raptor.cost
        if s.windfury then
            local wind=passive("Windfury",weapon+246*main[6]/14,181)
            wind.miss,wind.trigger=weave.miss,true
            raptor.wind,weave.wind,s.windICD=#s.actions,#s.actions,.1
        end
    end
    local normalized=swing+(2.8-speed)*ap/14+9
    local function multi()
        return attack("Multi-Shot",normalized*(1+pct("Barrage")),6,-ranks[2643][2]*mana/100,.5)
    end
    local function aimed()
        if rank("Aimed Shot")+rank("Sniper Shot")==0 then return end
        local d=attack("Aimed Shot",normalized+ranks[20904][5][1],6,310,2/1.15)
        d.cd=d.cd+d.cast
        d.weave=weave
        return d
    end
    if mode=="multi" then multi() end
    if mode=="normal" then aimed() end
    local sting=spell(25295,10,15)
    sting.amount=100*5*s.magicTaken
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
        hawk=attack("Summon Hawk",h.base+h.share*ap+guardian,h.cd,h.cost*mana)
        hawk.miss=0
    end
    local arcane=attack("Arcane Shot",196,6+talentValue("Improved Arcane Shot")/1000,-ranks[14287][2]*mana/100,0,true)
    if s.detonation then passive("Arcane Detonation",s.detonation,120,true) end
    ns.HunterShots(sting,arcane,ap,miss,crit,pct("Improved Stings"),s.magicTaken)
    if (s.setCounts[477] or 0)>=5 then
        sting.amount,sting.cd,sting.dot=sting.amount*1.2,18,18
    end
    if turret then
        if hawk then
            -- Two hawks, then Arcane Shot on the shared shot cooldown.
            hawk.sequenceArcane=arcane
            arcane.opener,arcane.cd,arcane.sequenceHawk=181,181,hawk
        end
        if mode~="multi" then aimed() end
        if rank("Sniper Shot")>0 then
            local v=r.sniper
            local d=attack("Sniper Shot",normalized-9+v.base,v.cd,v.cost,v.cast/1.15)
            d.cd=d.cd+d.cast
        end
    elseif melee then
        -- Ranged shots on the walk in. Remain in melee after the opener.
        sting.cd,arcane.cd=181,181
        multi().cd=181
        if hawk then hawk.opener=r.hawk.cd end
        local normal=s.two and 3.3 or main[4]==2 and 1.7 or 2.4
        local damage=weapon+(normal-main[6])*map/14
        local function strike(name,value,cd,cost)
            local d=attack(name,value,cd,cost)
            d.crit=d.crit+savage
            d.bonus=d.bonus+edge
            d.miss,d.wind,d.hunterMelee=weave.miss,weave.wind,true
        end
        local trap=attack("Immolation Trap",(5*r.trap.tick+.1*ap)*(1+pct("Clever Traps")),r.trap.cd,r.trap.cost,0,true)
        if (s.setCounts[2101] or 0)>=3 then trap.cd=trap.cd-r.trap.wildstalker end
        trap.dot,trap.crit,trap.hunterMelee=r.trap.duration,0,true
        -- Approximate Expose Prey as a mean wait for a proc from melee hits.
        local chance=pct("Expose Prey")
        if chance>0 then strike("Mongoose Bite",damage+r.bite.base,max(r.bite.cd,1/chance),r.bite.cost) end
        if rank("Strider Kick")>0 then strike("Strider Kick",damage,r.kick.cd,r.kick.cost*mana) end
        strike("Wing Clip",r.clip.base,0,r.clip.cost)
    elseif mode=="clean" then multi()
    elseif mode~="normal" then
        local m,a=multi(),aimed()
        if a then m.raptor,m.sharedShot,a.sharedShot=raptor,a,m end
    end
    -- Focused Fire needs an active companion and buffs both it and its owner.
    local lone=rank("Lone Wolf")>0
    if not lone then
        passive("Pet",(90+.09*ap+(s.petSetAP or 0)*2/14)*(1+pct("Unleashed Fury")),2/s.petSpeed)
    end
    local mult=lone and 1.15 or 1+pct("Focused Fire")
    -- track.apl.siml matches the target before the pull. The damage
    -- multiplier belongs to the Hunter's attack table, not the pet's.
    local tracked=s.mob>=1 and s.mob<=8 and s.mob~=7
    local owner=mult*(tracked and 1+pct("Improved Tracking") or 1)
    for i,d in ipairs(s.actions) do d.amount=d.amount*(s.sources[i]=="Pet" and mult or owner) end
    if s.tusk then s.tusk.hit=s.tusk.hit*owner end
end

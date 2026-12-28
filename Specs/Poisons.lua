local _,ns=...
local floor,min,max=math.floor,math.min,math.max
local M=2147483647

-- Each poison rolls only on hits with the hand carrying its imbue.
-- Mutilate rolls once for each hand. Omission checks remove one poison.
function ns.PreparePoisons(s,c,ap,spellCrit,hit,omit)
    if not (s.instantPoison or s.deadlyPoison) then return end
    local curves=ns.Classes.ROGUE.curves
    local improved=c.talents["Improved Poisons"]
    local vile=c.talents["Vile Poisons"]
    local extra=(s.poisonBonus or 0)+(curves["Improved Poisons"][1][improved] or 0)/100
    -- Combine proc and spell hit rolls. Crit and Instant's whole-hit
    -- variance use their means, as neither changes the poison stack state.
    local land=M*(1-max(0,.17-hit))
    local mult=s.magicTaken*(1+.5*min(1,max(0,spellCrit)))
    -- sim/rogue/poisons.go, EV-0086. Both AP shares rose in build 71309.
    s.poisons={
        deadlyMain=s.deadlyMain,
        instantChance=s.instantPoison and land*(.2+extra) or 0,
        deadlyChance=s.deadlyPoison and land*(.3+extra) or 0,
        instant=(106+ap*.0100*1.205)*mult*(1+(curves["Vile Poisons"][1][vile] or 0)/100),
        tick=(24+ap*.0089*24/18)*mult*(1+(curves["Vile Poisons"][2][vile] or 0)/100),
        instantSeed=0,deadlySeed=0,origin=0,expires=-1,stacks=0,booked=0,
    }
    if (c.talents.Venom or 0)>0 then
        local p,r=s.poisons,ns.Ranks[1310703]
        p.venom=r[4]
        p.boost=land*r[7][1]/100
        p.instantBoost=1+r[5][1]/100
        p.tickBoost=1+r[6][1]/100
    end
end

function ns.ResetPoisons(p,seed)
    -- Separate streams keep paired off-hand outcomes stable when comparing
    -- two different main hands, and vice versa.
    p.instantSeed=(seed+1297)*48271%M
    p.deadlySeed=(seed+2819)*16807%M
    p.expires,p.stacks,p.booked=-1,0,0
    p.venomEnd,p.nextTick=0,0
end

function ns.DeadlyTrigger(p,time,duration)
    -- Refresh preserves the 3s tick clock. Credit all pending ticks now,
    -- subtracting the previous stacks already credited for those ticks.
    if time>=p.expires then
        p.origin,p.stacks,p.booked,p.nextTick=time,0,0,time+3
    end
    local elapsed=floor((time-p.origin)/3)
    local last=floor((min(time+12,duration or 180)-p.origin)/3)
    local pending=max(0,p.booked-elapsed)*p.stacks
    p.stacks=min(5,p.stacks+1)
    p.expires,p.booked=time+12,last
    if p.venom then return 0 end
    return ((last-elapsed)*p.stacks-pending)*p.tick
end

-- Venom can begin or end with Deadly Poison active. Settle the original
-- tick clock before a stack or a new Shank changes its damage.
function ns.VenomTicks(p,time,totals,duration)
    local damage=0
    while p.nextTick<=time and p.nextTick<=p.expires do
        damage=damage+p.tick*p.stacks*(p.nextTick<p.venomEnd and p.tickBoost or 1)
        p.nextTick=p.nextTick+3
    end
    if totals and damage>0 then totals[p.deadlyIndex]=(totals[p.deadlyIndex] or 0)+damage/duration end
    return damage
end

function ns.PoisonHit(p,d,shank,time,totals,duration)
    local damage=0
    local deadly=p.deadlyMain and not d.offhand or not p.deadlyMain and d.offhand
    if p.venom and (deadly or d.mutilate or d==shank) then
        damage=ns.VenomTicks(p,time,totals,duration)
        if d==shank then p.venomEnd=time+p.venom end
    end
    local active=time<p.venomEnd
    local bonus=active and p.boost or 0
    if (not deadly or d.mutilate) and p.instantChance>0 then
        p.instantSeed=p.instantSeed*48271%M
        if p.instantSeed<p.instantChance+bonus then
            local instant=p.instant*(active and p.instantBoost or 1)
            damage=damage+instant
            if totals then totals[p.instantIndex]=(totals[p.instantIndex] or 0)+instant/duration end
        end
    end
    if (deadly or d.mutilate) and p.deadlyChance>0 then
        p.deadlySeed=p.deadlySeed*48271%M
        if p.deadlySeed<p.deadlyChance+bonus then
            local deadly=ns.DeadlyTrigger(p,time,duration)
            damage=damage+deadly
            if totals and deadly>0 then totals[p.deadlyIndex]=(totals[p.deadlyIndex] or 0)+deadly/duration end
        end
    end
    return damage
end

local _,ns=...
local floor,min,max=math.floor,math.min,math.max
local M=2147483647

-- Forever Combat SS uses Instant VI (8928) on the main hand and Deadly
-- IV (8985) on the off hand. ResourceItems resolves individual omissions.
function ns.PreparePoisons(s,c,ap,spellCrit,hit,omit)
    if not (s.instantPoison or s.deadlyPoison) then return end
    local curves=ns.Classes.ROGUE.curves
    local improved=c.talents["Improved Poisons"]
    local vile=c.talents["Vile Poisons"]
    local extra=(curves["Improved Poisons"][1][improved] or 0)/100
    -- Combine proc and spell hit rolls. Crit and Instant's whole-hit
    -- variance use their means, as neither changes the poison stack state.
    local land=M*(1-max(0,.17-hit))
    local mult=s.magicTaken*(1+.5*min(1,max(0,spellCrit)))
    -- sim/rogue/poisons.go, EV-0086. Both AP shares rose in build 71309.
    s.poisons={
        instantChance=s.instantPoison and land*(.2+extra) or 0,
        deadlyChance=s.deadlyPoison and land*(.3+extra) or 0,
        instant=(106+ap*.0100*1.205)*mult*(1+(curves["Vile Poisons"][1][vile] or 0)/100),
        tick=(24+ap*.0089*24/18)*mult*(1+(curves["Vile Poisons"][2][vile] or 0)/100),
        instantSeed=0,deadlySeed=0,origin=0,expires=-1,stacks=0,booked=0,
    }
end

function ns.ResetPoisons(p,seed)
    -- Separate streams keep paired off-hand outcomes stable when comparing
    -- two different main hands, and vice versa.
    p.instantSeed=(seed+1297)*48271%M
    p.deadlySeed=(seed+2819)*16807%M
    p.expires,p.stacks,p.booked=-1,0,0
end

function ns.PoisonHit(p,time,offhand)
    if not offhand then
        p.instantSeed=p.instantSeed*48271%M
        return p.instantSeed<p.instantChance and p.instant or 0
    end
    p.deadlySeed=p.deadlySeed*48271%M
    if p.deadlySeed>=p.deadlyChance then return 0 end

    -- Refresh preserves the 3s tick clock. Credit all pending ticks now,
    -- subtracting the previous stacks already credited for those ticks.
    if time>=p.expires then
        p.origin,p.stacks,p.booked=time,0,0
    end
    local elapsed=floor((time-p.origin)/3)
    local last=floor((min(time+12,180)-p.origin)/3)
    local pending=max(0,p.booked-elapsed)*p.stacks
    p.stacks=min(5,p.stacks+1)
    p.expires,p.booked=time+12,last
    return ((last-elapsed)*p.stacks-pending)*p.tick
end

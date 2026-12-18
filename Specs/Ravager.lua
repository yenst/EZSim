local _,ns=...
local M=2147483647

-- Forever items_weapons.go, spells 9632 and 9633. This state belongs to
-- one loadout, separate from the shared equipment descriptor.
function ns.NewRavager(speed)
    local v=ns.EquipmentEffects[7717]
    return {chance=v.ppm*speed*M/60,duration=v.duration,interval=v.interval,bonus=v.bonus}
end

function ns.ResetRavager(r,seed)
    r.seed,r.finish,r.nextTick=(seed+9632)*48271%M,-1,181
end

function ns.StartRavager(r,time)
    if time<=r.finish then return end
    r.seed=r.seed*16807%M
    if r.seed>=r.chance then return end
    r.finish=time+r.duration
    r.nextTick=time+r.interval
    if r.tick then
        r.tick.ready=r.nextTick
        r.auto.ready=r.auto.ready+r.duration
        if r.ranged then r.ranged.ready=math.max(r.ranged.ready,r.finish) end
    end
    return r.finish
end

function ns.AdvanceRavager(r)
    local nextTick=r.nextTick+r.interval
    r.nextTick=nextTick<=r.finish and nextTick or 181
    if r.tick then r.tick.ready=r.nextTick end
end

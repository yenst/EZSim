local _,ns=...
local ranks=ns.Ranks

-- The two Forever single-target presets use opposite sacrifices.
function ns.Demonology(s,c,spell,firePower,shadowPower,crit,rank,pct,value,flame,dark)
    local fire=ns.CasterRotation(c)=="demoFire"
    local f={demo=true,fireBuild=fire,shadow=pct("Improved Shadow Bolt"),fire=0}
    s.destro=f
    -- Searing Pain applies the aura even with no demon out. Without a pet
    -- the stacks expire naturally, allowing the rest of the APL to run.
    s.brandMax=value("Demonic Brand",2)
    f.tapAt=fire and .35 or .30
    local bane=value("Bane")/1000
    local first=#s.actions+1
    f.doom=spell(603,11,60)
    f.doom.dot=60
    f.pain=spell(17923,7,0)
    f.pain.crit=f.pain.crit+pct("Agonizing Flames")
    f.agony=spell(11713,11,24)
    f.agony.base=46/(46+.133*shadowPower)
    f.agony.amount=f.agony.amount*(1+pct("Improved Bane of Agony"))
    f.agony.amplify=rank("Amplify Curse")>0
    if fire then
        f.imm=spell(11668,7,15,bane,6)
        local tick=ranks[11668][5]
        f.imm.tick=(tick[1]+tick[2]*firePower)*s.magicTaken*flame*(1+pct("Agonizing Flames",3))
        f.imm.amount=f.imm.amount*(1+pct("Aftermath",2))
    end
    f.corr=spell(11672,11,18,value("Improved Corruption")/1000)
    f.corr.amount=f.corr.amount*(1+pct("Improved Corruption",2))
    f.coil=spell(17926,11,120)
    if fire then
        local cast=(ranks[17924][3]+value("Bane",2)/1000)*(1+pct("Decimation"))
        f.canDecimate=rank("Decimation")>0
        f.open=spell(17924,7,60*(1+pct("Decimation",2)),cast-ranks[17924][3])
        -- The precast starts 90% of a normal cast plus travel before pull.
        f.firstImpact=.1*(f.open.cast/(1+pct("Decimation"))+20/24)
        f.filler=f.pain
    else
        f.open=spell(11661,11,0,bane)
        f.filler=f.open
    end
    for i=first,#s.actions do
        local d=s.actions[i]
        d.dark=d.dot~=nil or d==f.coil or (not fire and d==f.open)
        d.amount=d.amount*(d.dark and dark or flame)
        if not d.dot and d~=f.coil then
            d.amount=d.amount*(1+pct("Agonizing Flames",2))
            d.cost=d.cost*(1+pct("Cataclysm"))
            d.bonus=.5*(1+pct("Ruin"))
            if d==f.pain or d==f.filler then d.amount=d.amount*(1+pct("Decimation",4)) end
        end
    end
    f.dots={f.doom,f.agony,f.corr,f.imm}
    for i,id in ipairs({603,11713,11672,11668}) do
        local d=f.dots[i]
        if d then
            d.spacing=ranks[id][5][3]
            d.tick=d.tick or d.amount*d.spacing/ranks[id][4]
            d.tickCrit=crit
            d.tickBonus=d==f.imm and d.bonus or .5*(1+pct("Pandemic"))
        end
    end
end

function ns.DemonReady(s,f,d,time,left)
    if not f.pulled then return d==f.precast and 0 or 181 end
    if d==f.coil then return left<f.pain.cast and left>=20/24 and d.ready or 181 end
    if d==f.imm and left<=15 then return 181 end
    if d==f.pain then
        if left<f.pain.cast then return 181 end
        if s.brandCharges==0 or s.brandEnd-time<2.5 then return time end
        if not f.fireBuild and left<f.open.cast+1 then return time end
        return 181
    end
    if f.fireBuild and d==f.open then
        if time>=f.decimate or time<f.decimateVisible or left<=d.cast+20/24 then return 181 end
        -- The Cooldowns group prioritises Searing Pain in Doom's final 15s.
        local doom=f.doom.expires-time
        if doom>0 and doom<15 then return 181 end
    end
    return d.ready
end

function ns.DemonTap(s,f,time,left,power)
    if f.fireBuild then
        if s.brandCharges==0 or s.brandEnd-time<2.5 then return false end
        local doom=f.doom.expires-time
        if doom>0 and doom<15 then return false end
        -- The group's earlier Life Tap also runs when no further Doom fits
        -- in the fight, using the preset's five-second allowance.
        if (doom>0 or left<65) and doom<22 and power<2600 then return true end
    end
    return power<s.pool*f.tapAt
end

local _,ns=...
local ranks=ns.Ranks

-- The two Forever single-target presets use opposite sacrifices. Improved
-- Imp distinguishes the fire build when scanning live or saved talents.
function ns.Demonology(s,c,spell,firePower,shadowPower,crit,rank,pct,value)
    local fire=rank("Improved Imp")>0
    local owner=(1+.03*rank("Soul Link"))*(c.preset=="raid" and 1 or 1.10)
    local school=1+pct("Master Demonologist",fire and 1 or 3)
    if rank("Demonic Pact")>0 and rank("Demonic Sacrifice")>0 then school=school*1.15 end
    local flame,dark=owner*(fire and school or 1),owner*(fire and 1 or school)
    local f={demo=true,fireBuild=fire,shadow=pct("Improved Shadow Bolt"),fire=0}
    s.destro=f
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
    if not f.pulled then return d==f.open and 0 or 181 end
    if d==f.coil then return left<f.pain.cast and left>=20/24 and d.ready or 181 end
    if d==f.imm and left<=15 then return 181 end
    if d==f.pain then
        if left<f.pain.cast then return 181 end
        if s.brandCharges==0 or s.brandEnd-time<2.5 then return time end
        if not f.fireBuild and left<f.open.cast+1 then return time end
        return 181
    end
    if f.fireBuild and d==f.open and (time>=f.decimate or left<=d.cast+20/24) then return 181 end
    return d.ready
end

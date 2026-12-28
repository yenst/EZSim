local _,ns=...
local ranks=ns.Ranks
local min,max,floor=math.min,math.max,math.floor
local M=2147483647
local queueWindow=.4 -- core.MaxSpellQueueWindow in seconds

function ns.MageArcane(s,rank,haste,hybrid,ab,wrath)
    local m={ab=ab,wrath=wrath,open=wrath,hybrid=hybrid,gcd=1.5/haste,
        barrage=s.barrage,concentration=.02*rank("Arcane Concentration"),
        presence=rank("Presence of Mind")>0,restoreAt=s.pool*.10}
    s.mage=m
    if rank("Arcane Power")>0 then m.powerCD=(s.setCounts[2098] or 0)>=5 and 120 or 180 end
end

function ns.MageCharges(s,int,ab,wrath,missiles,fireball)
    -- Store the relative gain so charges also inherit equipment modifiers
    -- applied later. Each of the five missiles uses the missile coefficient.
    local bonus=int*ranks[400573][5][1]/100*s.magicTaken
    local function charge(d,id,count)
        if d then d.chargeScale=bonus*ranks[id][5][2]*(count or 1)/d.amount end
    end
    charge(ab,1239700)
    charge(wrath,1326082)
    charge(s.barrage,missiles,5)
    charge(s.blast,10199)
    charge(s.pyro,18809)
    charge(s.scorch,10207)
    if fireball then charge(s.ball,fireball) end
end

local function fingersChance(s)
    return (ranks[400647][6][1]+((s.setCounts[2098] or 0)>=5 and 5 or 0))/100
end

function ns.MageFrostfire(s,pct,talentValue)
    local fingers=talentValue("Fingers of Frost")
    if fingers>0 then
        s.frostfire={bolt=s.ball,fingers=fingers,proc=fingersChance(s),shatter=pct("Shatter")}
    end
end

function ns.FrostfireBlocksBlast(m,at)
    -- The APL queues Fire Blast before the current cast spends its charge.
    if at<m.batchEnd then return m.before>=2 end
    return m.frozen>=2 and at>=m.visible and at<m.thaw
end

function ns.FrostfireRoll(m,d,at,roll)
    -- EV-0030. A queued instant shares the previous cast's frozen target.
    -- Charge uses in that batch cannot remove a new grant from the bolt.
    if at>=m.batchEnd then
        if at>=m.thaw then m.frozen=0 end
        m.batchEnd,m.before,m.granted=at+.01,m.frozen,false
    end
    local frozen=m.before>0
    d.critRoll=1-(d.crit+(frozen and m.shatter or 0))*(1-d.miss)
    if frozen and not m.granted then m.frozen=max(0,m.frozen-1) end
    if d==m.bolt and roll>=d.miss then
        m.seed=m.seed*16807%M
        if m.seed<m.proc*M then
            m.frozen,m.thaw,m.visible,m.granted=m.fingers,at+ranks[400669][4],at+.25,true
        end
    end
end

function ns.MageFrost(s,c,spell,attack,rank,pct,talentValue,sp,baseMana)
    local m={fingers=talentValue("Fingers of Frost"),shatter=pct("Shatter"),
        concentration=pct("Arcane Concentration"),
        chill=pct("Winter's Chill",2),snap=rank("Cold Snap")>0,restoreAt=s.pool*.05}
    s.mage=m
    m.proc=fingersChance(s)
    local function frost(d)
        d.bonus=.5*(1+pct("Ice Shards"))
        d.frost=true
        return d
    end
    -- The single-target APL spends all five Winter's Chill stacks at once.
    if m.chill>0 then
        local r,w=ranks[10161],ranks[12579]
        local amount=(r[6][1]+sp*(r[6][2]+5*w[6][1]/100))*(1+5*w[5][1]/100)
        m.cone=frost(attack(r[1],amount*(1+pct("Improved Cone of Cold")),10,r[2],0,true))
        m.cone.opener=181
    end
    if rank("Ice Lance")>0 and m.fingers>0 then
        local d=frost(spell(1240047,8,8))
        d.amount=d.amount*(1+ranks[1240047][6][1]/100)
        d.travel=10/38
        d.opener=181
        m.lance=d
    end
    -- Blink and the initial Ice Barrier precede the pull. Refresh Frigid
    -- Power when three seconds remain, accounting for the GCD and mana.
    s.start=s.start-floor(-ranks[1953][2]*baseMana/100+.5)
    if rank("Ice Barrier")>0 then
        local r=ranks[13033]
        local cost=r[2]*(1+pct("Frost Channeling"))
        s.start=s.start-cost
        m.barrier=attack(r[1],0,r[4]-3,cost,0,true)
        m.barrier.miss,m.barrier.opener=1,r[4]-3
        m.shield=(1+r[6][1]/100)*(1+ranks[1326891][5][1]/100)
    end
    m.bolt=frost(spell(c.bookFrostbolt and 25304 or 10181,8,0,talentValue("Improved Frostbolt")/1000,6))
    -- Blink closes the starting 30 yards to ten.
    m.bolt.travel=10/28
    m.open=m.bolt
end

-- Arcane spends Read Leyline before pulling. The other APLs pair it with
-- Evocation. Energized multiplies regen but leaves item returns unchanged.
function ns.MageLeyline(s,haste,spiritRegen)
    local gcd=1.5/haste
    local wrath=s.mage and s.mage.wrath
    local prep=wrath and gcd+wrath.cast or 0
    s.leylineAt=wrath and 120-prep or 0
    s.leylineGCD=gcd
    s.leylineMana=.5*s.channel*15*spiritRegen
    s.leylineRegen=.5*15*s.regen
    if prep>0 then s.regen=s.regen+.5*(15-prep)*s.regen/180 end
end

function ns.MageReset(s,seed)
    local m=s.mage or s.frostfire
    m.seed=seed*48271%M
    if s.frostfire then
        m.batchEnd,m.frozen,m.thaw=0,0,0
        return
    end
    m.precast,m.stacks,m.expires,m.free=m.open,0,0,false
    m.queuedCast=nil
    if m.bolt then
        m.frozen,m.thaw,m.usedSnap=0,0,false
        m.queued=false
        m.shieldEnd=m.barrier and ranks[13033][4] or 0
        if m.lance then m.lance.cooldown=0 end
        if m.cone then m.cone.cooldown=0 end
    else
        m.nextPower,m.powerEnd,m.instant=0,0,m.presence
    end
end

function ns.MageReady(s,at,mana,duration,time)
    local m=s.mage
    m.queuedCast=nil
    if at>=m.expires then m.stacks=0 end
    if m.bolt then
        if at>=m.thaw then m.frozen=0 end
        if m.cone then m.cone.ready=m.stacks==5 and m.cone.cooldown or 181 end
        for i=1,#s.priority do
            local d=s.priority[i]
            d.need=m.free and d~=m.barrier and 0 or d.cost
        end
        return
    end
    local wrath,ab=m.wrath,m.ab
    local barrage=s.barrage and s.barrage.ready<=at
    local wrathReady=wrath and wrath.ready<=at+(m.hybrid and 0 or queueWindow)
    if m.powerCD and at>=m.nextPower and not m.precast and
        (barrage or wrathReady) then
        m.powerEnd,m.nextPower=at+ranks[12042][4],at+m.powerCD
    end
    local power=at<m.powerEnd and 1+ranks[12042][6][1]/100 or 1
    for i=1,#s.priority do
        local d=s.priority[i]
        d.need=m.free and 0 or d.cost*power
    end
    if ab then ab.need=ab.need*(1+m.stacks*ranks[400573][6][1]/100) end
    if m.hybrid and ab then
        -- arcaneFireFill prioritises building charges over hard-casting
        -- Wrath. At four stacks it burns spare mana or falls back to Scorch.
        local build=m.stacks<4 or m.expires-at<ab.cast
        m.deferWrath=build and not m.instant and mana>=ab.need
        ab.ready=(build or mana>=s.pool*(.20+.013*(duration-at))) and at or 181
    elseif ab and not m.precast and not barrage then
        -- Arcane queues Wrath, then Fire Blast, ahead of the filler. Keep
        -- the cooldown's real finish time. A queue needs the mana available
        -- at the decision, before waiting for that cooldown.
        local blast=s.blast
        mana=min(s.pool,mana+s.regen*(at-(time or at)))
        if wrathReady and mana>=wrath.need then
            if wrath.ready>at then m.queuedCast=wrath end
        elseif blast and blast.ready>at and blast.ready<=at+queueWindow and mana>=blast.need then
            m.queuedCast=blast
        end
    end
end

function ns.MageCast(m,d,at)
    local cast,gcd=d.cast,at+d.lock
    if d==m.precast then
        m.precast,cast,gcd=nil,0,at
        d.ready=d.ready-d.cast
    elseif d==m.wrath and m.instant then
        m.instant,cast,gcd=false,0,at+m.gcd
        d.ready=d.ready-d.cast
    end
    local finish=at+cast
    if m.bolt then
        m.queued=cast>0
        if d~=m.barrier then m.free=false end
        if m.lance and d~=m.lance then m.lance.ready=181 end
        if d==m.barrier then
            m.shieldEnd=at+ranks[13033][4]
        elseif d==m.cone then
            d.cooldown=m.snap and not m.usedSnap and at or d.ready
            m.usedSnap=true
        elseif d==m.lance then
            d.cooldown,d.ready=d.ready,181
        end
        -- A Lance queued on the last Frostbolt shares its charge (EV-0030).
        local frozen=m.frozen>0 and finish<m.thaw
        d.critRoll=1-d.crit-((frozen or d==m.lance) and m.shatter or 0)
        if frozen and d~=m.barrier then
            m.frozen=m.frozen-1
            if d==m.bolt and m.frozen==0 and m.lance and finish>=m.lance.cooldown then
                m.lance.ready=finish
            end
        end
        d.mageScale=finish<m.shieldEnd and m.shield or 1
    else
        -- A free Missile Barrage channel preserves active Clearcasting.
        if d~=m.barrage then m.free=false end
        -- EV-0190. Cost uses the old stacks. The new charge applies before
        -- the hit roll and only the first one starts the 18 second timer.
        if finish>=m.expires then m.stacks=0 end
        if d==m.ab then
            if m.stacks==0 then m.expires=finish+ranks[400573][4] end
            m.stacks=min(4,m.stacks+1)
        end
        d.mageScale=1+m.stacks*(d.chargeScale or 0)
        if finish<m.powerEnd then d.mageScale=d.mageScale*(1+ranks[12042][5][1]/100) end
    end
    -- Precast and Presence of Mind Wraths finish immediately, including
    -- when the ordinary cast would run past the end of the encounter.
    return cast,gcd,d==m.wrath and cast==0
end

function ns.MageHit(m,d,at)
    m.seed=m.seed*16807%M
    if m.seed<m.concentration*M then m.free=true end
    if not m.bolt then return end
    if d==m.cone then
        m.stacks=0
    elseif m.cone then
        m.seed=m.seed*16807%M
        if m.seed<m.chill*M then
            m.stacks,m.expires=min(5,(at<m.expires and m.stacks or 0)+1),at+ranks[12579][4]
        end
    end
    if m.fingers>0 and d~=m.lance then
        m.seed=m.seed*16807%M
        if m.seed<m.proc*M then m.frozen,m.thaw=m.fingers,at+ranks[400669][4] end
    end
end

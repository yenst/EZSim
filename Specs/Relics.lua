local _,ns=...
local max,min=math.max,math.min

-- EV-0331. A partial interval gives a full tick only at natural expiry.
-- Reprice the remaining ticks when a later Shred moves that last tick.
local function rakeTicks(rake,duration)
    if rake.ready<=duration then return math.ceil((rake.ready-rake.applied)/3-1e-9) end
    return math.floor((duration-rake.applied)/3)
end
function ns.ExtendRake(rake,time,duration)
    if time>=rake.ready then return 0 end
    local old=rakeTicks(rake,duration)
    rake.ready=min(time+rake.dot,rake.ready+rake.extension)
    return (rakeTicks(rake,duration)-old)*rake.tickDamage
end
function ns.RelicStats(s,c,a,libram,gloves,slot,replacement)
    if not s.generic then
        -- Ret uses a separate swing loop. Estimate landed autos and Holy Strikes.
        local g=ns.Relics[gloves]
        if g and g.manaHit then a[31]=a[31]+5*g.manaHit*.9*(1/s.speed+1/6) end
        return
    end
    local function equipped(k)
        local g=slot==k and replacement or c.gear[k]
        return g and ns.Relics[g.id]
    end
    local r=ns.Relics[libram]
    s.relic=r
    s.classGloves=ns.Relics[gloves]
    s.crusaderGloves=ns.Gloves[gloves]
    local head,neck=equipped(1),equipped(2)
    s.shiftEnergy=head and head.shiftEnergy
    s.classNeck=neck
    if r and r.spirit then a[13]=a[13]+r.spirit*(a[13]+ns.Classes[c.class].Spirit) end
end

-- Extend only the periodic share of a combined direct and periodic spell.
local function extend(d,seconds,share)
    d.amount=d.amount*(1+share*seconds/d.dot)
    d.dot,d.cd=d.dot+seconds,d.cd+seconds
end

local manaHits={
    White=true, ["Off hand"]=true, Windfury=true, Stormstrike=true, ["Holy Strike"]=true,
    Melee=true, ["Raptor Strike"]=true, ["Auto Shot"]=true, ["Arcane Shot"]=true,
    ["Multi-Shot"]=true, ["Aimed Shot"]=true, ["Serpent Sting"]=true,
}
function ns.RelicActions(s,c)
    local r,g,n=s.relic,s.classGloves,s.classNeck
    if s.shift and s.shiftEnergy then s.shift=s.shift+s.shiftEnergy end
    if not (r or g or n or s.crusaderGloves) then return end
    if n and n.totemCost then s.start=s.start+n.totemCost*(c.model=="Elemental" and 2 or 1) end
    if r and r.shift and s.shift then s.shiftCD=(s.shiftCD or 8)-r.shift end
    if r and r.enrage and c.model=="Feral Bear" then s.regen=s.regen+r.enrage/60 end
    if r and r.meditation and s.rest then
        local bonus=min(s.rest,r.meditation*(s.spiritRegen or s.rest))
        s.regen,s.rest=s.regen+bonus,s.rest-bonus
    end
    local swarm,wrath,flame,nova,earth,storm,lacerate,bite,rake,shred
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if n and n.balanceCrit and (name=="Wrath" or name=="Starfire") then d.crit=d.crit+n.balanceCrit end
        if g and g.manaHit and manaHits[name] and
            (c.class=="HUNTER" or c.class=="SHAMAN" or c.class=="PALADIN") then
            d.returnPower=(d.returnPower or 0)+g.manaHit
        end
        if g and g.arcane and name=="Arcane Shot" then d.cost=max(0,d.cost-g.arcane) end
        if g and g.multi and name=="Multi-Shot" then d.amount=d.amount*(1+g.multi) end
        if s.crusaderGloves then
            if name=="Consecration" then d.amount=d.amount+.042*20*8
            elseif name=="Holy Strike" then d.amount=d.amount+ns.Ranks[10333][5][2]*20 end
        end
        if r then
            if r.chargedFlames and (name=="Lightning Bolt" or name=="Flame Shock") then
                local cut=r.chargedFlames*(1+(ns.Classes.SHAMAN.curves.Convection[1][c.talents.Convection] or 0)/100)
                if name=="Lightning Bolt" then cut=cut*(1-.5*(c.talents["Call of Thunder"] or 0)) end
                d.cost=max(0,d.cost-cut)
                if d.lowCost then d.lowCost=max(0,d.lowCost-cut) end
            end
            if name=="Rip" and r.rip then extend(d,r.rip,1)
            elseif name=="Rake" or name=="Claw" then
                if r.rake then d.cost=d.cost-r.rake d.missRefund=.8*d.cost end
                if name=="Rake" then rake=d end
            elseif name=="Shred" then shred=d
            elseif r.rage and (name=="Maul" or name=="Swipe") then
                d.cost=d.cost-r.rage
                if name=="Maul" then s.actions[1].threshold=d.cost d.missRefund=.8*d.cost end
            elseif name=="Lacerate" then lacerate=d
            elseif name=="Primal Bite" then bite=d
            elseif name=="Moonfire" and r.moonfire then d.amount=d.amount+r.moonfire*s.magicTaken
            elseif name=="Wrath" then wrath=d
            elseif name=="Insect Swarm" then swarm=d
            elseif name=="Lightning Bolt" and r.bolt then d.crit=d.crit+r.bolt
            elseif name=="Flame Shock" then flame=d
            elseif name=="Earth Shock" then earth=d
            elseif name=="Stormstrike" then storm=d
            elseif name=="Fire Nova" then nova=d
            elseif name=="Seal of Fury" and r.seal then d.cost=d.cost*(1-r.seal)
            elseif name=="Swift Judgement" and r.swift then d.cd=d.cd-r.swift
            elseif (name=="Judgement of Fury" or name=="Swift Judgement") and r.judge then d.amount=d.amount*(1+r.judge)
            elseif name=="Holy Strike" and r.wild and s.mob==1 then d.cd=d.cd/(1+.1)
            end
            if r.undead and s.mob==8 then d.amount=d.amount*(1+r.undead) end
        end
    end
    if not r then return end
    if r.shredExtend and rake and shred then
        rake.extension=s.mob==2 and 3 or 1
        shred.rake=rake
    end
    if bite and lacerate and r.reset then
        -- A landed Lacerate reset saves the remaining half cooldown on average.
        bite.cd=bite.cd/(1+r.reset*(1-lacerate.miss)*bite.cd/(2*lacerate.lock))
    end
    if wrath and r.wrathMana then wrath.cost=max(0,wrath.cost-r.wrathMana) end
    if swarm and wrath and r.wrathExtend then
        -- Expected critical Wraths per refresh, excluding DoTs and Starfire.
        local casts=max(0,swarm.dot-3)/(wrath.lock*1.5)
        extend(swarm,casts*wrath.crit*(1-wrath.miss)*(s.mob==1 and 3 or 1),1)
    end
    if flame then
        if r.shock then
            flame.amount=flame.amount*(1+r.shock)
            if earth then earth.amount=earth.amount*(1+r.shock) end
        end
        local extension=r.flame or (nova and r.nova and flame.dot/nova.cd*(1-nova.miss)*(s.mob==1 and 3 or 1))
        if extension then
            local direct=flame.amount*flame.direct
            extend(flame,extension,1-flame.direct)
            flame.direct=direct/flame.amount
        end
        if storm and r.storm and s.mob==8 then
            storm.cd=storm.cd/(1+r.storm/(earth and earth.cd or flame.cd))
        end
    end
end

local _,ns=...
local min=math.min
local M=2147483647

-- Both shield hits use the same coefficient. Only a Shieldsworn copy
-- can crit, and that copy never spends a charge.
local function shieldDamage(d,amount,time,seed,totals,duration)
    seed=seed*16807%M
    if seed<d.miss*M then return seed,0 end
    if d.ground and time<d.ground.expires then amount=amount*(1+d.groundBonus) end
    if totals then totals[d.index]=(totals[d.index] or 0)+amount/duration end
    return seed,amount
end

-- Resolve the target's attack table before checking mana for the next cast.
-- Redoubt rolls on attacks taken (including avoided swings), after this
-- swing's outcome. Holy Shield has four charges. The next main-hand auto
-- spends up to four stored Reckoning attacks.
function ns.ProtectionSwing(p,time,seed,power,totals,duration)
    local damage=0
    seed=seed*16807%M
    local roll=seed/M
    local active=time<p.shieldEnd
    local chance=p.block+(active and .30 or 0)+(time<p.redoubtEnd and p.redoubt or 0)
    if time<p.openingEnd then chance=chance+p.opening end
    local gain=false
    if roll<p.land then
        if roll<chance then
            if active then
                seed,damage=shieldDamage(p.holy,p.holy.onBlock,time,seed,totals,duration)
                p.charges=p.charges-1
                if p.charges==0 then p.shieldEnd=time end
            end
            if time<p.redoubtEnd then
                p.redoubtLeft=p.redoubtLeft-1
                if p.redoubtLeft==0 then p.redoubtEnd=time end
            end
            if p.proc then p.proc.ready=time end
            if p.spike then p.spike.ready=time end
            if time>=p.refundAt and p.refundChance>0 then
                seed=seed*16807%M
                if seed<p.refundChance*M then
                    power=power+p.refund
                    p.refundAt=time+3
                end
            end
            if p.extra then
                seed=seed*16807%M
                gain=seed<p.reckonChance*M
            end
        elseif p.extra and roll<chance+p.crit then
            seed=seed*16807%M
            gain=seed<2.5*p.reckonChance*M
        end
    end
    if gain then
        p.extra.pending=min(4,p.extra.pending+1)
        p.extra.ready=p.white.ready
    end
    if p.redoubt>0 then
        seed=seed*16807%M
        -- The trigger lands one spell batch after the incoming attack.
        if seed<M*.10 then p.redoubtEnd,p.redoubtLeft=time+10.01,5 end
    end
    return seed,power,damage
end

function ns.ShieldCopy(d,time,seed,totals,duration)
    seed=seed*16807%M
    local amount=d.onStrike
    if seed<d.crit*M then amount=amount*1.5 end
    return shieldDamage(d,amount,time,seed,totals,duration)
end

-- Trigger 20418 once per landed regular, Windfury or Reckoning attack
-- while the seal is active. Its weapon enchant has its own hit check.
function ns.FuryHit(s,seal,time,seed,totals,duration)
    seed=seed*16807%M
    local amount=seal.onSwing
    if seed<seal.crit*M then amount=2*amount end
    if seal.ground and time<seal.ground.expires then amount=amount*(1+seal.groundBonus) end
    if totals then totals[seal.index]=(totals[seal.index] or 0)+amount/duration end
    if seal.sealWeapon then
        amount=amount+seal.sealWeapon
        if totals then totals[s.ppmIndex]=(totals[s.ppmIndex] or 0)+seal.sealWeapon/duration end
    end
    return seed,amount
end

local _,ns=...
local min,max,floor=math.min,math.max,math.floor

-- Expected damage over a short same-level pull. The sheet already includes
-- equipment, attributes and active stat modifiers. Never feed these into Build.
function ns.LevelingEstimate(c)
    local duration=20
    local r={mode="equipped",model=c.model,plan={damage=true},rows={},breakdown={},dps=0,snapshot=c}
    local function add(name,damage)
        if damage<=0 then return end
        local dps=damage/duration
        r.breakdown[name]=(r.breakdown[name] or 0)+dps
        r.dps=r.dps+dps
    end
    local spells=c.spells
    -- Only apply selected ability modifiers which do not appear in sheet stats.
    local function talent(name)
        local curve=ns.Classes[c.class].curves[name]
        return curve and curve[1][c.talents[name]] or 0
    end
    local function multiplier(name)
        if c.class=="WARLOCK" then return 1+talent("Shadow Mastery")/100 end
        if c.class=="SHAMAN" then return 1+talent("Concussion")/100 end
        if name=="Mind Blast" or name=="Shadow Word: Pain" then return 1+talent("Darkness")/100 end
        if name=="Judgement" or name=="Righteousness" or name=="Command" then return 1+talent("Improved Seals")/100 end
        return 1
    end
    local function hit(s)
        return s.damage*.96*(1+.5*s.crit)
    end
    local mana=c.mana
    local function cast(name,time)
        local s=spells[name]
        if not s or mana<s.cost or time+s.cast>duration then return end
        mana=mana-s.cost
        if s.period>0 then
            local ticks=floor(min(duration-time-s.cast,s.duration)/s.period)
            add(name,s.damage*.96*ticks*multiplier(name))
        else
            add(name,hit(s)*multiplier(name))
        end
        return max(1.5,s.cast)
    end
    local meleeTime=duration
    if c.caster then
        local best,rate
        for _,name in ipairs({"Fireball","Frostbolt","Shadow Bolt","Smite","Lightning Bolt","Wrath","Starfire"}) do
            local s=spells[name]
            if s and s.cost<=mana then
                local value=hit(s)/max(1.5,s.cast)
                if not rate or value>rate then best,rate=name,value end
            end
        end
        assert(best,"No trained damage spell found. Check your spellbook or switch model.")
        local t=cast("Shadow Word: Pain",0) or cast("Corruption",0) or 0
        local ready=0
        while t<duration do
            local elapsed
            if t>=ready and spells["Mind Blast"] and hit(spells["Mind Blast"])*multiplier("Mind Blast")>rate*1.5 then
                elapsed=cast("Mind Blast",t)
                if elapsed then ready=t+8 end
            end
            elapsed=elapsed or cast(best,t)
            if not elapsed then break end
            t=t+elapsed
        end
        meleeTime=mana<spells[best].cost and duration-t or 0
    elseif c.ranged then
        add("Auto Shot",duration*c.ranged/c.speed*.95*.75*(1+c.crit))
        local t=cast("Serpent Sting",0) or 0
        for time=t,duration-.01,6 do cast("Arcane Shot",time) end
        meleeTime=0
    end
    if meleeTime>0 and c.speed>0 then
        -- Approximate 25% armor reduction, 5% dodge, higher dual-wield miss.
        local landed=c.offSpeed and .71 or .90
        local swings=meleeTime/c.speed
        local physical=.75*(1+c.crit)
        add("White",swings*c.weapon*landed*physical)
        if c.offSpeed then add("Off hand",meleeTime/c.offSpeed*c.off*landed*physical) end
        local function strike(name,count,extra)
            local s=spells[name]
            if s then add(name,(s.damage+extra)*count*.9*physical) end
        end
        if c.class=="ROGUE" or c.cat then
            local name=c.cat and "Claw" or "Sinister Strike"
            local s=spells[name]
            if s then strike(name,floor((100+10*(duration-1))/max(1,s.cost)),c.weapon) end
        elseif c.class=="WARRIOR" or c.bear then
            -- Budget 45 rage over the pull. These replace a swing, so only
            -- the bonus damage is added to the auto-attack line.
            local name=c.bear and "Maul" or "Heroic Strike"
            local cost=c.bear and 15 or 15+talent("Improved Heroic Strike")/10
            strike(name,min(swings,45/cost),0)
        elseif c.class=="HUNTER" then
            strike("Raptor Strike",min(swings,4),0)
        elseif c.class=="SHAMAN" and not c.caster then
            for t=0,duration-1,6 do cast("Earth Shock",t) end
        elseif c.class=="PALADIN" then
            local command=spells["Seal of Command"]
            local seal=command or spells["Seal of Righteousness"]
            if seal then
                if command then
                    local triggers=swings*landed*min(1,7*c.speed/60)
                    add("Command",triggers*.9*.70*(c.weapon+command.bonus)*(1+c.crit)*multiplier("Command"))
                else
                    add("Righteousness",swings*landed*multiplier("Righteousness")*(seal.base/100*c.speed+seal.bonus))
                end
                for t=0,duration-1,10 do cast("Judgement",t) end
            end
            local holy=spells["Holy Strike"]
            if holy then
                for t=0,duration-1,8 do
                    if mana>=holy.cost then
                        mana=mana-holy.cost
                        add("Holy Strike",(c.weapon+holy.damage)*.9*(1+c.crit))
                    end
                end
            end
        end
    end
    assert(r.dps>0,"No usable attack found. Equip a weapon or check your spellbook.")
    return r
end

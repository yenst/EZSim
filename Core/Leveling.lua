local _,ns=...
local min,max=math.min,math.max

-- Adapt sheet stats and learned ranks to the same event queue as level 60.
-- A short same-level pull starts with full mana/energy and optional stat bonuses.
function ns.PrepareLeveling(c)
    local spells,class=c.spells,c.class
    local energy=class=="ROGUE" or c.cat
    local rage=class=="WARRIOR" or c.bear
    local pool=energy and (c.energy or 100) or rage and 100 or c.mana
    local s={actions={},sources={},pool=pool,start=rage and 0 or pool,regen=energy and 10 or 0}
    local function talent(name,i)
        local curve=ns.Classes[class].curves[name]
        local values=curve and curve[i or 1]
        return values and values[c.talents[name]] or 0
    end
    local function pct(name) return talent(name)/100 end
    local function attack(name,value,cd,cost,cast,magic)
        local i=#s.actions+1
        local d={amount=value*(magic and 1 or .75),miss=magic and .04 or .10,
            crit=c.crit,bonus=magic and .5 or 1,cd=cd,cost=cost,
            lock=max(energy and 1 or 1.5,cast or 0),cast=cast or 0}
        s.sources[i],s.actions[i]=name,d
        return d
    end
    local function spell(name,cd,mult)
        local a=spells[name]
        if not a then return end
        local d=attack(name,a.damage*(mult or 1),cd,a.cost,a.cast,true)
        d.crit,d.spellHit=a.crit,true
        if a.period>0 then
            d.dot,d.crit,d.cd=a.duration,0,a.duration
            d.amount=d.amount*a.duration/a.period
        end
        return d
    end
    local function swing(name,value,speed)
        if not speed or speed<=0 then return end
        local d=attack(name,value,speed,0)
        d.passive=true
        d.miss=c.ranged and .05 or c.offSpeed and .29 or .10
        if rage then d.rage=(name=="Off hand" and 1.73 or c.bear and 4.5 or 3.46)*speed end
        return d
    end
    if c.caster then
        local best,rate
        for _,name in ipairs({"Fireball","Frostbolt","Shadow Bolt","Smite","Lightning Bolt","Wrath","Starfire"}) do
            local a=spells[name]
            if a and a.cost<=pool then
                local value=a.damage*(1+.5*a.crit)/max(1.5,a.cast)
                if not rate or value>rate then best,rate=name,value end
            end
        end
        assert(best,"No trained damage spell found. Check your spellbook or switch model.")
        local shadow=1+pct("Shadow Mastery")+pct("Darkness")
        spell("Shadow Word: Pain",0,shadow)
        spell("Corruption",0,shadow)
        spell("Mind Blast",8-.5*(c.talents["Improved Mind Blast"] or 0),shadow)
        spell(best,0,best=="Shadow Bolt" and shadow or 1+pct("Concussion"))
    elseif c.ranged then
        swing("Auto Shot",c.ranged,c.speed)
        local sting=spell("Serpent Sting",0)
        local shot=spell("Arcane Shot",6+talent("Improved Arcane Shot")/1000)
        if shot then shot.spellHit=false end
        if sting then sting.spellHit=false end
        ns.HunterShots(sting,shot,c.ap or 0,.05,c.crit,pct("Improved Stings"))
    else
        local white=swing("White",c.weapon,c.speed)
        if c.offSpeed then swing("Off hand",c.off,c.offSpeed) end
        if class=="ROGUE" then
            ns.RogueRotation(s,c,attack,c.weapon,c.off,c.ap or 0,c.dagger,c.dagger and c.offDagger and c.offSpeed)
        elseif c.cat then
            s.bloodFrenzy=c.talents["Blood Frenzy"]
            ns.CatRotation(s,c,attack,c.weapon,c.ap or 0,.75,talent)
        elseif rage or class=="HUNTER" then
            local name=c.bear and "Maul" or rage and "Heroic Strike" or "Raptor Strike"
            local a=spells[name]
            if white and a then
                local cost=c.bear and a.cost/10-(c.talents.Ferocity or 0)
                    or rage and (a.cost+talent("Improved Heroic Strike"))/10 or a.cost
                local d=attack(name,c.weapon+a.base,rage and 181 or 6,cost)
                d.passive,d.trigger,d.queued=true,true,not rage
                white.queue,white.threshold=d,cost
            end
        elseif class=="SHAMAN" then
            spell("Earth Shock",6+talent("Reverberation")/1000,1+pct("Concussion"))
        elseif class=="PALADIN" then
            local command=spells["Seal of Command"]
            local seal=command or spells["Seal of Righteousness"]
            local improved=1+pct("Improved Seals")
            if white and seal then
                local value=seal.base/100*c.speed+seal.bonus
                if command then value=.9*.70*(c.weapon+command.bonus)*min(1,7*c.speed/60) end
                local d=attack(command and "Command" or "Righteousness",value*improved,c.speed,0,0,true)
                d.passive,d.miss,d.crit,d.bonus=true,white.miss,command and c.crit or 0,1
                spell("Judgement",10,improved)
            end
            local holy=spell("Holy Strike",8)
            if holy then
                holy.amount=holy.amount+c.weapon
                holy.miss,holy.crit,holy.bonus,holy.spellHit=.1,c.crit,1,false
            end
        end
    end
    for _,d in ipairs(s.actions) do
        if not d.slice then d.miss=max(0,d.miss-(d.spellHit and c.spellHit or c.hit or 0)) end
    end
    return ns.PrepareActions(s,20)
end

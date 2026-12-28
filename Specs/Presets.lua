local _,ns=...

-- Only rotations belong here. WoWSims build presets can also replace gear
-- and talents, which must stay fixed for a paired comparison.
ns.Rotations={
    Rogue={{"configurable","Configurable"},{"backstab","Combat Backstab"},{"direct","Direct APL"}},
    Hunter={{"max","Melee Weave (Max)"},{"normal","Melee Weave (Normal)"},{"clean","Clean Weave"},
        {"turret","Turret"},{"multi","Turret (Multi-Shot)"},{"hawks","Turret (Hawks)","Summon Hawk"},{"melee","Melee"}},
    Mage={{"arcane","Arcane"},{"arcaneFire","Arcane Fire"},{"ffb","FFB"},{"fire","Fire"},{"frost","Frost"}},
    Warlock={{"demoFire","Demo (Fire Brand)","Demonic Brand"},{"demoShadow","Demo (Shadow Brand)","Demonic Brand"},
        {"destro","Destro","Incinerate"},{"destroPet","Destro (Pet)","Incinerate"},
        {"smRuin","SM/Ruin"},{"wrack","Aff (Wrack)","Wrack"}},
    Retribution={{"default","Default"},{"shock","Holy Shock","Holy Shock"},{"sorSof","Unsealed Wrath SoR/SoF","Unsealed Wrath"}},
    ["DPS Warrior"]={{"fury","Fury"},{"fury2h","Fury 2H"},{"arms","Arms"}},
}
local single={Balance="Default",["Feral Cat"]="Adaptive Cat",["Feral Bear"]="Adaptive Bear",
    ["DPS Priest"]="Default",Protection="Default",Elemental="Default",Enhancement="Default",["Prot Warrior"]="Generic"}

function ns.RotationOption(model,id)
    local options=ns.Rotations[model]
    if options then
        for _,option in ipairs(options) do
            if option[1]==id then return option end
        end
    end
end

function ns.RotationChoice(model,settings)
    local id=settings.rotations and settings.rotations[model]
    if not id and model=="Rogue" then id=settings.roguePreset end
    return ns.RotationOption(model,id) and id or "auto"
end

function ns.RotationRequirement(option,talents,main)
    if option[3] and (talents[option[3]] or 0)==0 then return option[3] end
    if option[1]=="backstab" and (not main or main[4]~=2) then return "a main-hand dagger" end
end

-- Use the same auto choices for the General panel and historical results.
local function resolve(c,main,selection)
    local model,t=c.model,c.talents
    if not ns.Rotations[model] then return single[model] or "Default" end
    local choice=ns.RotationOption(model,selection)
    local reason=choice and ns.RotationRequirement(choice,t,main)
    if choice and not reason then return choice[2],nil,choice[1] end
    local id
    if model=="Rogue" then id="configurable"
    elseif model=="Hunter" then id="max"
    elseif model=="Mage" or model=="Warlock" then id=ns.CasterRotation({model=model,talents=t})
    elseif model=="Retribution" then
        id=(t["Holy Shock"] or 0)>0 and "shock" or "default"
    elseif model=="DPS Warrior" then
        id=ns.WarriorRotation(nil,t,main and main[5]==4)
    end
    local resolved=ns.RotationOption(model,id)
    return resolved and "Auto · "..resolved[2] or "Auto",reason,id
end

local descriptions={
    Rogue={
        configurable="Chooses a builder from your weapons and talents. Maintains Slice and Dice with 3/3 Improved Slice and Dice.",
        backstab="Builds combo points with Backstab and maintains Slice and Dice.",
        direct="Uses the raw action list with Slice and Dice turned off.",
    },
    Hunter={
        max="Weaves melee swings between shots. Multi-Shot and Aimed Shot share a cooldown.",
        normal="Weaves melee swings with Aimed Shot when available. Skips Multi-Shot.",
        clean="Weaves melee swings with Multi-Shot. Skips Aimed Shot.",
        turret="Stays at range and uses Aimed Shot when available. Skips Multi-Shot.",
        multi="Stays at range and uses Multi-Shot instead of Aimed Shot.",
        hawks="Stays at range. Summons two hawks, then uses Arcane Shot.",
        melee="Opens with ranged shots, then stays in melee for Raptor Strike and Wing Clip.",
    },
    Mage={
        arcane="Uses Arcane Blast when learned, otherwise Arcane Missiles.",
        arcaneFire="Uses Scorch between Arcane casts and spends Missile Barrage on Arcane Missiles.",
        ffb="Builds Improved Scorch stacks when talented, then casts Frostfire Bolt.",
        fire="Casts Fireball between Fire Blasts and refreshes Arcane Blast if learned.",
        frost="Casts Frostbolt and uses Ice Lance with Fingers of Frost when talented.",
    },
    Warlock={
        demoFire="Uses the Fire Brand rotation and Major Firestone.",
        demoShadow="Uses the Shadow Brand rotation and Major Spellstone.",
        destro="Casts Incinerate with Major Firestone.",
        destroPet="Keeps the Succubus active even with Demonic Sacrifice. Uses Major Firestone.",
        smRuin="Legacy Shadow Mastery/Ruin rotation. Uses Shadow Bolt between damage-over-time spells.",
        wrack="Channels Wrack between Corruption, Bane of Agony and Siphon Life refreshes.",
    },
    ["DPS Warrior"]={
        fury="Queues Heroic Strike at 35 rage before Execute. Uses the same priority with a two-handed weapon.",
        fury2h="Legacy two-handed Fury priority. Queues Heroic Strike at 70 rage before Execute.",
        arms="Stays in Battle Stance. Queues Heroic Strike at 80 rage before Execute. During Execute, Improved Slam takes priority at 30 rage or more.",
    },
}

-- The default APL's special Pummeler twist requires an active swap set.
-- An equipped weapon alone leaves the ordinary Command rules in place.
function ns.TwistsSeals(t,selection)
    if (t["Unsealed Wrath"] or 0)==0 then return false end
    if selection=="sorSof" then return true end
    if selection~="default" and (t["Holy Shock"] or 0)>0 then return false end
    return (t["Seal of Command"] or 0)>0
end

local function retInfo(t,main,selection)
    local twist=ns.TwistsSeals(t,selection)
    if selection=="sorSof" and twist then
        return "Builds three echoes of Seal of Righteousness, then switches to Seal of Fury for one swing before Judgement. Skips Seal of Command.",
            "Righteousness + Fury"
    end
    local shock=selection~="default" and (t["Holy Shock"] or 0)>0
    local prefix=shock and "Casts Holy Shock. " or ""
    local command=(t["Seal of Command"] or 0)>0
    if shock and command and main==ns.Items[9449] then
        return "Casts Holy Shock. Uses Seal of Righteousness during Pummeler haste, then switches to Seal of Command.",
            "Righteousness then Command"
    end
    local first=command and "Command" or "Righteousness"
    if not twist then
        return prefix.."Keeps Seal of "..first.." active.",first
    end
    local second=command and "Righteousness" or "Fury"
    return "Builds three echoes of Seal of "..first.." with Unsealed Wrath, then switches to Seal of "..second.." to release them.",
        first.." + "..second
end

-- Pass an explicit selection to preview a menu row without changing the loadout.
function ns.RotationLabel(c,main,selection)
    selection=selection or c.rotation or c.roguePreset or "auto"
    local label,reason,id=resolve(c,main,selection)
    if c.model=="Retribution" then
        local description,seals=retInfo(c.talents,main,selection)
        return label,reason,description,seals
    end
    local options=descriptions[c.model]
    local description=options and options[id]
    if c.model=="Warlock" then
        local pet,sac=ns.WarlockOptions(c,id=="destroPet" and "destro" or id,selection)
        if sac=="Succubus" then description=description.." Sacrifices the Succubus for 15% more Fire damage."
        elseif sac=="Imp" then description=description.." Sacrifices the Imp for 15% more Shadow damage."
        elseif sac=="Voidwalker" then description=description.." Sacrifices the Voidwalker for 2% mana every 4 seconds."
        elseif sac=="Felhunter" then description=description.." Sacrifices the Felhunter for health regeneration." end
        description=description.."\nActive demon · "..pet.."   Soul Shards · "..(c.soulShards or 32)
    end
    if c.model=="Rogue" and description then
        description=description.."\n"..ns.RoguePresets[id].builds
    end
    return label,reason,description
end

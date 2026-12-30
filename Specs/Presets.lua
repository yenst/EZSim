local _,ns=...

-- These choices keep the current items and ranks. WoWSims full builds are
-- separate, explicit edits in Gear & talents.
ns.Rotations={
    Rogue={{"configurable","Configurable"},
        {"mutilate","Mutilate","Mutilate",builder="Mutilate"},
        {"venom","Combat Venom","Venom",builder="Sinister Strike"},
        {"sinister","Combat Sinister Strike",builder="Sinister Strike"},
        {"backstab","Combat Backstab",builder="Backstab",slice=true},
        {"subtlety","Subtlety Death Mark","Death Mark",slice=false},
        {"subtletySlice","Death Mark with Slice","Death Mark",slice=true},
        {"hemo","Hemo Seal Fate","Hemorrhage",builder="Hemorrhage"},
        {"direct","Direct APL",slice=false}},
    Hunter={{"simple","Simple"},{"max","Melee Weave (Max)",hint="SV Weave"},{"normal","Melee Weave (Normal)"},{"clean","Clean Weave"},
        {"turret","Turret",hint="MM / SV"},{"multi","Turret (Multi-Shot)"},{"hawks","Turret (Hawks)","Summon Hawk",hint="BM"},
        {"melee","Melee",hint="SV Melee"}},
    Mage={{"arcane","Arcane"},{"arcaneFire","Arcane Fire"},{"ffb","FFB"},{"fire","Fire"},{"frost","Frost",hint="Frost Incin / Med"}},
    Warlock={{"demoFire","Demo (Fire Brand)","Demonic Brand"},{"demoShadow","Demo (Shadow Brand)","Demonic Brand"},
        {"destro","Destro","Incinerate"},{"destroPet","Destro (Pet)","Incinerate"},
        {"smRuin","SM/Ruin"},{"wrack","Aff (Wrack)","Wrack"}},
    Retribution={{"simple","Simple"},{"default","Default"},{"shock","Holy Shock","Holy Shock"},{"sorSof","Unsealed Wrath SoR/SoF","Unsealed Wrath"}},
    ["DPS Warrior"]={{"simple","Simple"},{"fury","Fury"},{"fury2h","Fury 2H"},{"arms","Arms"}},
}
local single={Balance="Moonkin · Default",["Feral Cat"]="Adaptive Cat",["Feral Bear"]="Adaptive Bear",
    ["DPS Priest"]="Shadow · Default",Protection="Default",Elemental="Default",Enhancement="Default",["Prot Warrior"]="Generic"}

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

local function requirement(option,talents,dagger,pair)
    if option[3] and (talents[option[3]] or 0)==0 then return option[3] end
    if option[1]=="hemo" and (talents["Seal Fate"] or 0)==0 then return "Seal Fate" end
    if option[1]=="backstab" and not dagger then return "a main-hand dagger" end
    if option[1]=="mutilate" and not pair then return "two daggers" end
end

function ns.RotationRequirement(option,talents,main,off)
    local dagger=main and main[4]==2
    return requirement(option,talents,dagger,dagger and off and off[4]==2)
end

-- A weapon swap can invalidate a named rotation. Check the candidate hands
-- again, using the same fallback as the menu and the results.
function ns.RoguePreset(c,dagger,pair)
    local option=ns.RotationOption("Rogue",c.rotation or c.roguePreset)
    if option and not requirement(option,c.talents,dagger,pair) then return option[1],option end
    return "configurable",ns.Rotations.Rogue[1]
end

-- Use the same auto choices for the General panel and historical results.
local function resolve(c,main,selection)
    local model,t=c.model,c.talents
    if not ns.Rotations[model] then return single[model] or "Default" end
    local choice=ns.RotationOption(model,selection)
    local off=c.gear and c.gear[17]
    local reason=choice and ns.RotationRequirement(choice,t,main,off and ns.Items[off.id])
    if choice and not reason then return choice[2],nil,choice[1] end
    local id
    if model=="Rogue" then
        id="configurable"
        if (t["Death Mark"] or 0)>0 then
            id=t["Improved Slice and Dice"]==3 and "subtletySlice" or "subtlety"
        end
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
        mutilate="Builds with Mutilate using two daggers. Uses Slice and Dice with 3/3 Improved Slice and Dice.",
        venom="Uses Sinister Strike with Venom. Uses Slice and Dice with 3/3 Improved Slice and Dice.",
        sinister="Builds with Sinister Strike. Uses Slice and Dice with 3/3 Improved Slice and Dice.",
        backstab="Builds combo points with Backstab and maintains Slice and Dice.",
        subtlety="Prioritizes Death Mark and bleeds. Uses Hemorrhage when learned. Skips Slice and Dice.",
        subtletySlice="Prioritizes Death Mark and bleeds, and maintains Slice and Dice.",
        hemo="Builds with Hemorrhage and Seal Fate. Uses Slice and Dice with 3/3 Improved Slice and Dice.",
        direct="Uses the raw action list with Slice and Dice turned off.",
    },
    Hunter={
        simple="WoWSims Simple defaults. Uses Melee Weave (Max) with the available shots.",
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
        simple="WoWSims Simple defaults. Uses the Fury priority, including with a two-handed weapon.",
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
    return label,reason,description
end

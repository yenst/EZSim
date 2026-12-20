local _,ns=...

-- Only rotations belong here. WoWSims build presets can also replace gear
-- and talents, which must stay fixed for a paired comparison.
ns.Rotations={
    Rogue={{"configurable","Configurable"},{"backstab","Combat Backstab"},{"direct","Direct APL"}},
    Hunter={{"max","Melee Weave (Max)"},{"normal","Melee Weave (Normal)"},{"clean","Clean Weave"},
        {"turret","Turret"},{"multi","Turret (Multi-Shot)"},{"hawks","Turret (Hawks)","Summon Hawk"},{"melee","Melee"}},
    Mage={{"arcane","Arcane"},{"arcaneFire","Arcane Fire"},{"ffb","FFB"},{"fire","Fire"},{"frost","Frost"}},
    Warlock={{"demoFire","Demo (Fire Brand)","Demonic Brand"},{"demoShadow","Demo (Shadow Brand)","Demonic Brand"},
        {"destro","Destro","Incinerate"},{"smRuin","SM/Ruin"},{"wrack","Aff (Wrack)","Wrack"}},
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
function ns.RotationLabel(c,main)
    local model,t=c.model,c.talents
    if not ns.Rotations[model] then return single[model] or "Default" end
    local choice=ns.RotationOption(model,c.rotation or c.roguePreset)
    local reason=choice and ns.RotationRequirement(choice,t,main)
    if choice and not reason then return choice[2] end
    local id
    if model=="Rogue" then id="configurable"
    elseif model=="Hunter" then id="max"
    elseif model=="Mage" or model=="Warlock" then id=ns.CasterRotation(c)
    elseif model=="Retribution" then
        id=(t["Holy Shock"] or 0)>0 and "shock" or "default"
    elseif model=="DPS Warrior" then
        id=(t["Mortal Strike"] or 0)>0 and "arms" or main and main[5]==4 and "fury2h" or "fury"
    end
    local resolved=ns.RotationOption(model,id)
    return resolved and "Auto · "..resolved[2] or "Auto",reason
end

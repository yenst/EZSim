local _,ns=...

-- WoWSims encodes ranks in the same row order as our generated talent trees.
-- Decode only the selected entry. A failed validation never changes the draft.
local function decodeTalents(class,code)
    local ranks,tree={},0
    for part in (code.."-"):gmatch("(%d*)%-") do
        tree=tree+1
        local layout=ns.TalentLayout[class][tree]
        if not layout or #part>#layout.nodes then return nil,"Incompatible talent layout." end
        for pos=1,#part do
            local points=tonumber(part:sub(pos,pos))
            if points>0 then
                local edited,err=ns.EditTalent(class,ranks,layout.nodes[pos].id,points)
                if not edited then return nil,err end
                ranks=edited
            end
        end
    end
    local _,spent=ns.TalentTotals(class,ranks)
    if spent~=51 then return nil,"Incomplete talent preset." end
    return ranks
end

-- Validate a whole set against its new partner slots, including rings,
-- trinkets and both hands. The outgoing equipment must not block a swap.
local function decodeGear(c,items)
    local test={class=c.class,race=c.race,model=c.model,professions=c.professions,gear={}}
    for slot,link in pairs(items) do
        local g=ns.Parse(link)
        if not g or not ns.Items[g.id] then return nil,"Unsupported preset item in "..ns.SlotNames[slot].."." end
        test.gear[slot]=g
    end
    for slot,g in pairs(test.gear) do
        local eligible=ns.SlotFilter(test,slot)
        local fits,_,reason=eligible(g.id,ns.Items[g.id])
        if not fits then return nil,reason or "Incompatible preset item in "..ns.SlotNames[slot].."." end
    end
    local missing=ns.MissingWeapon(test)
    if missing then return nil,"This set needs "..missing.."." end
    return test.gear
end

function ns.PresetParts(model,kind,index)
    local presets=ns.BuildPresets[model]
    local row=presets and presets[kind] and presets[kind][index]
    if not row then return end
    if kind=="builds" then return row,presets.talents[row.talents],presets.gear[row.gear] end
    if kind=="talents" then return row,row end
    if kind=="gear" then return row,nil,row end
end

function ns.LoadPreset(c,kind,index)
    local row,talents,gear=ns.PresetParts(c.model,kind,index)
    if not row or ns.ModelFor(c.class,c.model)~=c.model then return nil,"Select a preset for this damage model." end
    local out,err={name=row.name}
    if talents then
        out.talents,err=decodeTalents(c.class,talents.code)
        if not out.talents then return nil,err end
    end
    if gear then
        out.gear,err=decodeGear(c,gear.items)
        if not out.gear then return nil,err end
    end
    if kind=="builds" then
        -- Keep the character's race, books, professions, encounter and buff
        -- controls identical on both sides. Class options belong to this draft.
        local opts={rotations={[c.model]=row.rotation},name=row.name,
            demon=row.demon,sacrifice=row.sacrifice,soulShards=row.soulShards,imbue=row.imbue}
        if row.pet then
            opts.hunterPet=row.pet~="None"
            opts.hunterPetFamily=opts.hunterPet and row.pet or nil
        end
        out.options=opts
    end
    return out
end

-- Once there are temporary edits, a rotation or pet change belongs to
-- that side of the comparison. Never borrow the saved rotations table.
function ns.ModelSettings(model,edit)
    local saved=ns.profiles[ns.db.activeProfile] or ns.db
    local draft=ns.draft
    if not draft then return saved end
    local options=draft.options
    if options and options.rotations[model] then return options end
    if not edit then return saved end
    options=options or {rotations={}}
    options.rotations[model]=ns.RotationChoice(model,saved)
    if model=="Warlock" then
        options.demon,options.sacrifice,options.soulShards=saved.demon,saved.sacrifice,saved.soulShards
    elseif model=="Enhancement" then
        options.imbue=saved.imbue
    end
    draft.options=options
    return options
end

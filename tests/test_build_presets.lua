local ns=dofile("tests/load.lua")
local rotations=dofile("tests/preset_rotations.lua")
local simpleDefaults={Hunter="max",Retribution="auto",["DPS Warrior"]="fury"}
-- Counts from the public Configurations, Saved Talents and Gear Sets lists,
-- in that order. Feral Cat has no Configurations on the site.
local expected={
    Balance={1,1,2},["Feral Cat"]={0,2,2},["Feral Bear"]={1,2,2},Hunter={5,5,9},Mage={6,8,6},
    Protection={2,1,2},Retribution={2,2,6},["DPS Priest"]={1,1,2},Rogue={12,7,8},
    Elemental={1,2,3},Enhancement={1,1,2},Warlock={4,4,8},["DPS Warrior"]={4,2,4},["Prot Warrior"]={4,2,4},
}
local function setup(class,model)
    local p={class=class,model=model,race="Human",talents={},links={},professions={Engineering=300},
        rotations={Rogue="direct"},demon="Voidwalker",sacrifice="None",soulShards=1,imbue="Frostbrand",
        hunterPet=true,hunterPetFamily="Wolf"}
    ns.profiles[1],ns.db.activeProfile,ns.draft=p,1,nil
    return p
end
local function edit(...)
    local draft,reason=ns.MakeDraft(ns.Snapshot(),...)
    assert(not reason,reason)
    ns.draft=draft
    return ns.Snapshot()
end
local function preset(kind,name)
    local _,model=ns.CurrentModel()
    for i,entry in ipairs(ns.BuildPresets[model][kind]) do
        if entry.name==name then return edit("preset",kind,i) end
    end
    error(name)
end
local function checkGear(c,items)
    assert(not ns.MissingWeapon(c))
    for k=1,18 do
        local g=c.gear[k]
        assert((g and g.link)==items[k],c.model.." "..k)
        if g then
            assert(ns.Items[g.id] and ns.CatalogDisplay(g),g.link)
            assert(g.suffix==0 or ns.Suffixes[g.suffix],g.link)
        end
    end
end
-- Gear-only and talent-only changes can invalidate a previously selected
-- rotation. Check the fallback for every pairing, including both hands.
local function checkRotations(c)
    local main=ns.Items[c.gear[16].id]
    local function run(id)
        c.rotation=id
        local s=ns.Build(c)
        local damage=ns.Fight(s,98363)
        assert(damage>0 and damage<math.huge,id)
        ns.Fight(s,86519)
        assert(damage==ns.Fight(s,98363),id.." replay")
        return damage
    end
    local auto=run("auto")
    for _,option in ipairs(ns.Rotations[c.model] or {}) do
        local _,reason=ns.RotationLabel(c,main,option[1])
        local damage=run(option[1])
        if reason then assert(damage==auto,option[2].." fallback requires "..reason) end
    end
end
local count,paired,priorities=0,0,0
for class,models in pairs(ns.Models) do
    for _,model in ipairs(models) do
        local d,n=ns.BuildPresets[model],expected[model]
        local saved=setup(class,model)
        -- Exact labels from the published Rotation tabs. Extra EZSim choices
        -- are allowed, including aliases for distinct builds of the same APL.
        local names={}
        for _,option in ipairs(ns.Rotations[model] or {}) do names[option[2]]=true end
        if not ns.Rotations[model] then
            local label=ns.RotationLabel(ns.Snapshot())
            names[label:gsub("^.+ · ","")]=true
        end
        for _,name in ipairs(rotations[model]) do
            assert(names[name],model.." is missing "..name)
            priorities=priorities+1
        end
        assert(#d.talents==n[2] and #d.gear==n[3],model)
        for i,entry in ipairs(d.talents) do
            ns.draft=nil
            local c=edit("preset","talents",i)
            assert(not next(c.gear) and not c.options and c.rotation==c.original.rotation)
            assert(c.talentPreset==entry.name and select(2,ns.TalentTotals(class,c.talents))==51)
        end
        for i,entry in ipairs(d.gear) do
            ns.draft=nil
            local c=edit("preset","gear",i)
            assert(not next(c.talents) and not c.options and c.rotation==c.original.rotation)
            assert(c.gearPreset==entry.name)
            checkGear(c,entry.items)
            for j=1,#d.talents do
                checkRotations(edit("preset","talents",j))
            end
        end
        local public=0
        for i,entry in ipairs(d.builds) do
            local c=edit("preset","builds",i)
            assert(c.original and not c.original.original and not next(c.original.gear))
            assert(c.original.race==c.race and c.professions.Engineering==300)
            assert(not next(c.original.talents) and not c.original.options and not ns.MissingWeapon(c))
            assert(c.rotation==entry.rotation and c.options.name==entry.name,entry.name)
            assert(select(2,ns.TalentTotals(class,c.talents))==51)
            checkGear(c,d.gear[entry.gear].items)
            local label,reason=ns.RotationLabel(c,ns.Items[c.gear[16].id])
            assert(label and not reason,entry.name.." needs "..tostring(reason))
            local damage=ns.Fight(ns.Build(c),3571)
            assert(damage>0,model.." "..entry.name)
            -- The configurable defaults share an APL with named entries.
            -- Compare the seeded actions as well as the visible labels.
            local simple=simpleDefaults[model]
            if simple then
                c.rotation="simple"
                local actual=ns.Fight(ns.Build(c),3571)
                c.rotation=simple
                assert(actual==ns.Fight(ns.Build(c),3571),model.." Simple")
                c.rotation=entry.rotation
            end
            if entry.combined then
                assert(model=="Feral Cat")
                paired=paired+1
            else public=public+1 end
            if class=="HUNTER" then
                assert(c.original.hunterPetFamily=="Wolf" and c.hunterPet==(entry.pet~="None"))
                assert((c.hunterPetFamily or "None")==entry.pet)
            elseif class=="WARLOCK" then
                assert(c.original.demon=="Voidwalker" and c.original.soulShards==1)
                assert(c.demon==entry.demon and c.sacrifice==entry.sacrifice and c.soulShards==entry.soulShards)
            elseif model=="Enhancement" then
                assert(c.imbue=="Windfury" and c.original.imbue=="Frostbrand")
            elseif model=="DPS Priest" then
                assert(c.talents["Shadowform"]==1 and label=="Shadow · Default")
            end
        end
        assert(public==n[1] and #d.builds<=12,model)
        assert(not next(saved.links) and not next(saved.talents) and saved.rotations.Rogue=="direct")
        count=count+1
    end
end
assert(count==14 and paired==2 and priorities==34)

-- A saved Backstab setup is the baseline even when a whole different
-- configuration is loaded. Neither the saved profile nor old results move.
local p=setup("ROGUE","Rogue")
p.links,p.talents,p.rotations.Rogue={[16]="item:12590",[2]="item:99999999"},{["Malice"]=5},"backstab"
local sub=preset("builds","Subtlety Death Mark · BiS")
local function split(c) return table.concat(ns.TalentTotals(c.class,c.talents),"/") end
assert(sub.rotation=="subtlety" and sub.talents["Death Mark"]==1 and split(sub)=="13/7/31")
assert(sub.original.rotation=="backstab" and sub.original.omitted[2] and not sub.omitted)
local result=ns.Run(sub,"equipped",{},100,function() end)
assert(result.change and result.partial and result.rotationLabel=="Subtlety Death Mark")
assert(result.breakdown.Hemorrhage and result.breakdown.Rupture and result.breakdown["Death Mark"])
assert(not result.sliceUptime)
local subWith=preset("talents","Death Mark with Slice")
assert(subWith.gear[16]==sub.gear[16] and subWith.rotation=="subtlety" and split(subWith)=="14/6/31")
assert(not ns.Build(subWith).sliceHaste)
ns.draft.options.rotations.Rogue="subtletySlice"
local sliced=ns.Snapshot()
assert(ns.Run(sliced,"equipped",{},100,function() end).sliceUptime>0)
assert(sub.options.rotations.Rogue=="subtlety" and subWith.rotation=="subtlety")
local new=preset("gear","Backstab · Pre-raid")
assert(new.rotation=="subtletySlice" and split(new)==split(sliced) and new.gear[16].id~=sliced.gear[16].id)
local m=preset("builds","Mutilate · BiS")
assert(m.rotation=="mutilate" and m.talents.Mutilate==1)
local single=edit("empty",17)
local label,reason=ns.RotationLabel(single,ns.Items[single.gear[16].id])
assert(label=="Auto · Configurable" and reason=="two daggers")
assert(ns.RogueBuilder(single,true,false)=="Sinister Strike")
assert(ns.RogueBuilder(m,true,true)=="Mutilate")
local reset=edit("resetGear")
assert(reset.gear[16].id==12590 and reset.omitted[2] and reset.talents.Mutilate==1)
assert(edit("resetTalents").talents.Malice==5 and ns.Snapshot().rotation=="mutilate")
ns.draft=nil
assert(ns.Snapshot().rotation=="backstab" and ns.Snapshot().talents.Malice==5)
assert(not ns.LoadPreset(ns.Snapshot(),"builds",99))
assert(not ns.LoadPreset(ns.Snapshot(),"unknown",1))
local slot=ns.BuildPresets.Rogue.gear[1].items
local saved=slot[16]
slot[16]="item:99999999"
local bad,err=ns.MakeDraft(ns.Snapshot(),"preset","gear",1)
slot[16]=saved
assert(not bad and err and p.links[16]=="item:12590" and not ns.draft)

-- Deliberately choosing an identical preset still isolates the next edit.
local same=setup("ROGUE","Rogue")
same.talents=sub.talents
for slot,g in pairs(sub.gear) do same.links[slot]=g.link end
for _,kind in ipairs({"talents","gear"}) do
    ns.draft=nil
    local c=preset(kind,kind=="talents" and "Death Mark no Slice" or "Hemorrhage · BiS")
    assert(c.original and not c.changedTalents and not next(c.changedSlots))
    ns.ModelSettings("Rogue",true).rotations.Rogue="subtlety"
    local edited=ns.Snapshot()
    assert(edited.rotation=="subtlety" and edited.original.rotation=="direct" and same.rotations.Rogue=="direct")
end
print("14 models, 34 rotations, 44 WoWSims builds, 2 Cat pairings, 40 talent presets, 60 gear sets and isolated Subtlety comparisons passed")

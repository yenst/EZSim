-- Drive the same picker in both skins, using a Rogue profile saved from Live.
local ns,frames,visible,click,drain,fixed,scheduler=...
local function find(tip)
    for _,button in ipairs(frames) do
        if button.tip==tip and visible(button) then return button end
    end
end
local saved=ns.profiles[ns.db.activeProfile]
local gear=saved.links[16]
local function unchanged()
    assert(saved.links[16]==gear and saved.rotations.Rogue=="backstab" and not saved.talents["Death Mark"])
    local live=ns.Snapshot(true)
    assert(live.rotation=="backstab" and live.gear[16].link==gear and not live.talents["Death Mark"])
    assert(fixed() and not scheduler.scripts.OnUpdate)
end
click("Rotation")
local sub=find("Subtlety Death Mark")
assert(sub.disabled and sub.reason:find("Requires Death Mark") and sub.reason:find("Presets"))
click("Presets")
local name="Subtlety Death Mark · BiS"
local row=find(name)
assert(row and row.reason:find("Death Mark no Slice") and row.reason:find("Hemorrhage"))
assert(row.cells.points:GetText()=="13 / 7 / 31" and row.reason:find("Rotation · Subtlety Death Mark"))
assert(row.reason:find("Main hand · "..row.cells.detail:GetText(),1,true))
click("Talents only")
assert(not find(name) and find("Death Mark with Slice").cells[1]:GetText()==14)
click("Back to talents")
assert(not ns.draft and not find("Full builds"))
click("Presets")
click("Talents only")
click("Death Mark with Slice")
local t=ns.Snapshot()
assert(t.talents["Death Mark"]==1 and t.rotation=="backstab" and t.gear[16].link==gear)
assert(not find("Full builds") and find("Presets"))
click("Done")
assert(find("Profiles").label:GetText():find("Talents · Death Mark with Slice",1,true))
click("Rotation")
click("Death Mark with Slice")
assert(ns.Snapshot().rotation=="subtletySlice" and ns.Snapshot().original.rotation=="backstab")
unchanged()
click("Gear & talents")
click("Reset all")
click("Presets")
click("Gear only")
click("Mutilate · BiS")
local g=ns.Snapshot()
assert(g.gear[16].link~=gear and not g.talents["Death Mark"] and g.rotation=="backstab")
click("Presets")
click("Full builds")
click(name)
local c=ns.Snapshot()
assert(c.rotation=="subtlety" and c.talents["Death Mark"]==1 and c.original.rotation=="backstab")
unchanged()
click("Done")
assert(find("Profiles").label:GetText():find(name,1,true) and find("Profiles").reason:find("Original"))
assert(find("Rotation").label:GetText()=="Subtlety Death Mark")
click("Rotation")
assert(not find("Death Mark with Slice").disabled)
click("Death Mark with Slice")
assert(ns.Snapshot().rotation=="subtletySlice" and c.options.rotations.Rogue=="subtlety")
click("Rotation")
click("Subtlety Death Mark")
assert(ns.Snapshot().rotation=="subtlety")
unchanged()
local finish,last=ns.Finish
ns.Finish=function(result,err) last=result return finish(result,err) end
click("Run sim")
drain()
assert(last and last.change and last.rotationLabel=="Subtlety Death Mark" and last.setup:find(name,1,true))
assert(last.breakdown.Hemorrhage and last.breakdown.Rupture and last.breakdown["Death Mark"] and not last.sliceUptime)
click("Gear & talents")
click("Reset all")
click("Done")
assert(not ns.draft and ns.Snapshot().rotation=="backstab")
click("Results")
click("Resim")
drain()
assert(last.historical and last.snapshot.options.name==name and last.snapshot.rotation=="subtlety")
assert(last.snapshot.original.rotation=="backstab" and last.breakdown["Death Mark"] and not ns.draft)
ns.Finish=finish
click("General")
unchanged()
print("Rogue preset navigation, comparisons, replay and saved profile isolation passed")

-- Reuse the same 12 rows when changing profiles. Check for stale labels,
-- hidden rows left clickable, and closures applying the previous model.
local original=ns.db.activeProfile
local tabs={builds="Full builds",gear="Gear only",talents="Talents only"}
for class,models in pairs(ns.Models) do
    for _,model in ipairs(models) do
        local presets=ns.BuildPresets[model]
        ns.profiles[-1]={class=class,model=model,race="Human",character="Test",name="Sample",
            links={},talents={}}
        assert(ns.SelectProfile(-1))
        for kind,tab in pairs(tabs) do
            for i,entry in ipairs(presets[kind]) do
                click("Presets")
                click(tab)
                local count,selected=0
                for _,b in ipairs(frames) do
                    if b.cells and visible(b) then
                        count=count+1
                        if b.tip==entry.name then selected=b end
                    end
                end
                assert(count==#presets[kind] and selected and selected.reason,entry.name)
                selected.scripts.OnClick(selected)
                local applied=ns.Snapshot()
                if kind=="builds" then assert(applied.options.name==entry.name and applied.rotation==entry.rotation) end
                if kind=="gear" then assert(applied.gearPreset==entry.name) end
                if kind=="talents" then assert(applied.talentPreset==entry.name) end
                if kind~="talents" then
                    assert(applied.gear[16].link==presets.gear[entry.gear or i].items[16])
                end
                click("Done")
                assert(fixed() and not scheduler.scripts.OnUpdate)
            end
        end
        assert(ns.SelectProfile(original) and not ns.draft)
        ns.profiles[-1]=nil
    end
end
unchanged()
print("All build, talent and gear rows passed across 14 models")

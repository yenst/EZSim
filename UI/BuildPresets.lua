local _,ns=...
local Theme=ns.Theme

local groups={
    {"builds","Full builds","Replace simulated gear, talents, rotation and class options. Keep your buffs and encounter."},
    {"talents","Talents only","Replace simulated talent points. Keep your gear and rotation selection."},
    {"gear","Gear only","Replace all simulated combat slots and enchants. Keep your talents and rotation selection."},
}

local function split(code)
    local points={0,0,0}
    local tree=1
    for ch in code:gmatch(".") do
        if ch=="-" then tree=tree+1 else points[tree]=points[tree]+tonumber(ch) end
    end
    return points
end

local function weapon(gear)
    local main=ns.Parse(gear.items[16])
    local name,quality=ns.CatalogDisplay(main)
    if name then return Theme.Hex(ns.GearColor(quality))..name.."|r" end
    return "Item "..main.id
end

local function describe(model,entry,talents,gear,main)
    local option=ns.RotationOption(model,entry.rotation)
    local rotation=option and option[2] or ns.RotationLabel({model=model,talents={}})
    local lines={"Talents · "..talents.name,"Gear · "..gear.name,"Main hand · "..main,"Rotation · "..rotation}
    if entry.pet then lines[#lines+1]="Pet · "..entry.pet end
    if entry.demon then
        lines[#lines+1]="Demon · "..entry.demon.."    Sacrifice · "..entry.sacrifice.."    Shards · "..entry.soulShards
    end
    if entry.imbue then lines[#lines+1]="Main-hand imbue · "..entry.imbue end
    if entry.combined then lines[#lines+1]="EZSim pairs the matching WoWSims talent and gear presets." end
    return table.concat(lines,"\n")
end

-- Share the talent panel's space. Only create buttons when the picker is
-- opened. The largest list is the twelve Pre-raid and BiS Rogue builds.
function ns.CreatePresetPanel(parent,ui,apply,close)
    local panel=CreateFrame("Frame",nil,parent)
    panel:SetPoint("TOPRIGHT",-12,-12)
    panel:SetSize(600,426)
    local title=ui.label(panel,0,4,436,13)
    local back=ui.button(panel,"Back to talents",132,24,close)
    back:SetPoint("TOPRIGHT")
    local help=ui.label(panel,0,68,600,11,Theme.muted)
    local foot=ui.label(panel,0,403,600,11,Theme.muted)
    local rows,tabs={},{}
    local function cell(parent,x,width,color,justify)
        local f=ui.text(parent,11,color,justify)
        f:SetPoint("LEFT",x,0)
        f:SetWidth(width)
        return f
    end
    local function columnsFor(parent,color)
        local cells={points=cell(parent,240,112,color,"CENTER"),detail=cell(parent,358,234,color)}
        for i=1,3 do cells[i]=cell(parent,240+(i-1)*120,116,color,"CENTER") end
        return cells
    end
    local header=CreateFrame("Frame",nil,panel)
    header:SetSize(600,22)
    header:SetPoint("TOPLEFT",0,-86)
    local columns=columnsFor(header,Theme.muted)
    columns.name=cell(header,9,230,Theme.muted)
    local function layout(cells,kind)
        cells.points:SetShown(kind~="talents")
        cells.detail:SetShown(kind~="talents")
        for i=1,3 do cells[i]:SetShown(kind=="talents") end
    end
    local function newRow(i)
        local b=ui.button(panel,"Preset",600,23,function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            apply(panel.model,panel.kind,i,self.tip)
        end)
        b:SetPoint("TOPLEFT",0,-110-(i-1)*24)
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT",9,0)
        b.label:SetWidth(230)
        b.label:SetJustifyH("LEFT")
        b.cells=columnsFor(b,Theme.muted)
        rows[i]=b
        return b
    end
    local function render(group)
        local kind=groups[group][1]
        panel.kind=kind
        for i,tab in ipairs(tabs) do tab:SetSelected(group==i) end
        help:SetText(groups[group][3])
        local combined=kind=="builds" and panel.model=="Feral Cat"
        foot:SetText(combined and "EZSim pairs the WoWSims Cat and Hybrid sets with their matching talents."
            or "Click a row to apply it to the sim. Reset all restores your original setup.")
        layout(columns,kind)
        columns.name:SetText(kind=="builds" and "Build" or kind=="gear" and "Gear set" or "Talent preset")
        if kind=="talents" then
            for i,tree in ipairs(ns.TalentLayout[panel.class]) do columns[i]:SetText(tree.name) end
        else
            columns.points:SetText(kind=="gear" and "Items" or "Points")
            columns.detail:SetText("Main hand")
        end
        local list=ns.BuildPresets[panel.model][kind]
        for i,entry in ipairs(list) do
            local row=rows[i] or newRow(i)
            row:Show()
            row.label:SetText(entry.name)
            row.tip=entry.name
            local cells=row.cells
            layout(cells,kind)
            local _,talents,gear=ns.PresetParts(panel.model,kind,i)
            if kind=="talents" then
                local points=split(talents.code)
                local lines={}
                for j,tree in ipairs(ns.TalentLayout[panel.class]) do
                    cells[j]:SetText(points[j])
                    lines[j]=tree.name.." · "..points[j]
                end
                row.reason=table.concat(lines,"\n")
            else
                local main=weapon(gear)
                cells.detail:SetText(main)
                if kind=="builds" then
                    cells.points:SetText(table.concat(split(talents.code)," / "))
                    row.reason=describe(panel.model,entry,talents,gear,main)
                else
                    local count=0
                    for _ in pairs(gear.items) do count=count+1 end
                    cells.points:SetText(count)
                    row.reason="Main hand · "..main.."\nIncludes preset enchants and random suffixes."
                end
            end
        end
        for i=#list+1,#rows do rows[i]:Hide() end
    end
    for i,info in ipairs(groups) do
        local tab=ui.button(panel,info[2],196,28,function() render(i) end,nil,info[2])
        tab:SetPoint("TOPLEFT",(i-1)*202,-32)
        tab.reason=info[3]
        tabs[i]=tab
    end
    function panel:Refresh(c)
        local changed=self.model~=c.model
        self.model,self.class=c.model,c.class
        title:SetText("Presets    "..Theme.Hex(Theme.accent)..c.model.."|r")
        if changed or not self:IsShown() then render(1) end
        self:Show()
    end
    panel:Hide()
    return panel
end

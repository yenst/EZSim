local ADDON, ns = ...

-- UI/Window.lua — the on-demand /ezsim control window.
--
-- Defines the view-side contract consumed by the engine:
--   ns.Toggle()                       show/hide the window
--   ns.Progress(done, total, paused)  live progress of a running job
--   ns.Finish(result, err)            job completed; "quick" results are
--                                     forwarded to UI/Tooltip.lua
--
-- Consumes the engine contract provided elsewhere:
--   ns.Start(mode, link, plan)
--   ns.Cancel()
--   ns.Cached(link)        best cached row for a link, or nil
--   ns.Configure(preset, consumables)
--   ns.db.preset ("raid" | "party" | "self"), ns.db.mob, ns.db.family, ns.db.mounted, ns.db.areas, ns.db.consumables
--
-- result = { mode, dps, ci, breakdown = { [name] = dps },
--            rows = { { link, slot, delta, percent, ci, sets } } }

local floor = math.floor
local format = string.format
local ipairs = ipairs
local max = math.max
local pairs = pairs
local type = type
local unpack = unpack

local WINDOW_NAME = "EZSimWindow"
local WIDTH, HEIGHT = 936, 514
local PAD, TITLE_BAR = 12, 30
local COLUMN, FIELD = 448, 94
local CONTROL = COLUMN-FIELD
local ROW = {loadout=46,model=86,rotation=126,buffs=166,compare=206,speed=246}

local reports={
    {"damage","Damage","damage"}, {"buffs","Buff gains","buffs"},
    {"bags","Bag upgrades","bag"}, {"consumes","Consumable gains","potion"},
}
local PRESETS = { "raid", "party", "self" }
local PRESET_LABELS = { raid = "Raid", party = "Party", self = "Self" }

local PRESET_TIPS = {
    raid = "Blessings, stat buffs and class-specific raid effects.\nTarget has reduced armor and takes 10% more magic damage.",
    party = "+185 attack power and 17 mana/sec.\nTarget loses 2,250 armor. No Windfury.",
    self = "Uses your own abilities without group buffs or external debuffs.",
}

-- Theme -----------------------------------------------------------------------

local Theme = ns.Theme
local ACCENT_HEX = Theme.Hex(Theme.accent)
local MEDIA = "Interface\\AddOns\\EZSim\\Media\\"
local fonts, buttons, accents = {}, {}, {}

local function glyph(parent, name, size, color)
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetTexture(MEDIA..name)
    tex:SetSize(size,size)
    tex:SetVertexColor(unpack(color or Theme.text))
    if color == Theme.accent then accents[#accents+1] = tex end
    return tex
end

local GOOD_HEX = "|cff4ddb6b"
local BAD_HEX = "|cffeb6159"
local MUTED_HEX = "|cff9d9d9d"

local function loadoutLabel()
    return (ns.draft and "Edited · " or "")..ns.ProfileLabel(ns.db.activeProfile)
end

local function gearLabel(g)
    if not g then return "Empty" end
    if g.link:find("|Hitem:",1,true) then return g.link end
    local name,quality=ns.CatalogDisplay(g)
    if name then return Theme.Hex(ns.GearColor(quality)).."["..name.."]|r" end
    local get=C_Item and C_Item.GetItemInfo or GetItemInfo
    if get then
        local name,link=get(g.link)
        if name then return link or name end
    end
    return "Item "..g.id
end

local function describeEdits(c)
    local split=ns.TalentTotals(c.class,c.talents)
    local lines={}
    local base=c.options and c.options.name
    if base then lines[#lines+1]="Starting build · "..base end
    if c.gearPreset and c.gearPreset~=base then lines[#lines+1]="Gear set · "..c.gearPreset end
    if c.talentPreset and c.talentPreset~=base then lines[#lines+1]="Talent preset · "..c.talentPreset end
    lines[#lines+1]="Sim talents   "..table.concat(split," / ")
    if c.changedTalents then
        local changes={}
        for _,tree in ipairs(ns.TalentLayout[c.class]) do
            for _,node in ipairs(tree.nodes) do
                local name=ns.Classes[c.class].names[node.id]
                local old,new=c.original.talents[name] or 0,c.talents[name] or 0
                if old~=new then changes[#changes+1]=name.." "..old.." → "..new end
            end
        end
        lines[#lines+1]=#changes>6 and (#changes.." talents changed") or table.concat(changes,", ")
    end
    for slot=1,18 do
        if c.changedSlots[slot] then
            lines[#lines+1]=ns.SlotNames[slot].."   "..gearLabel(c.gear[slot])
        end
    end
    return table.concat(lines,"\n")
end

-- Shared formatting for UI/Tooltip.lua.
local function formatDelta(delta, percent, ci, profile)
    delta = delta or 0
    local hex = math.abs(delta)<=(ci or 0) and ACCENT_HEX or delta >= 0 and GOOD_HEX or BAD_HEX
    local text = format("%s%+.1f DPS (%+.2f%%)|r", hex, delta, percent or 0)
    if ci and ci > 0 then
        text = text .. format(" %s±%.1f|r", MUTED_HEX, ci)
    end
    if profile==nil and (ns.db.activeProfile or ns.draft) then profile=loadoutLabel() end
    if profile then text=text.."  "..MUTED_HEX..profile.."|r" end
    return text
end

ns.UI = {
    ACCENT_HEX = ACCENT_HEX,
    GOOD_HEX = GOOD_HEX,
    BAD_HEX = BAD_HEX,
    MUTED_HEX = MUTED_HEX,
    FormatDelta = formatDelta,
}

-- State -----------------------------------------------------------------------

local ui -- widget refs, built lazily by createWindow()

local state = {
    general = true,
    running = false,
    pendingMode = nil, -- mode of the window-owned run (quick sims stay nil)
    result = nil,
    err = nil,
    done = 0,
    total = 0,
    paused = false,
    minimized = false,
}

local function currentConfig()
    local db = ns.db or {}
    return db.preset or "raid", db.consumables == true
end

local function extractItemLink(text)
    if type(text) ~= "string" then
        return nil
    end
    return text:match("|c%x+|Hitem:.-|h%[.-%]|h|r")
        or text:match("|Hitem:.-|h%[.-%]|h")
        or text:match("item:[%-:%d]*%d")
end

-- Widget helpers ---------------------------------------------------------------

local function setFont(fs, size)
    fonts[fs] = size
    fs:SetFont(Theme.font, size, Theme.fontFlags or "")
    if fs.SetShadowOffset then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.85)
    end
end

local function text(parent, size, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    setFont(fs, size or 11)
    fs:SetTextColor(unpack(color or Theme.text))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function solid(parent, color, layer, sublevel)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
    tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    tex:SetAllPoints()
    return tex
end

-- Flat panel: a border-colored sheet with the fill inset by one pixel.
local function boxed(parent, fill, border)
    local f = CreateFrame("Frame", nil, parent)
    f.edge = solid(f, border or Theme.border, "BACKGROUND", -8)
    f.bg = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    f.bg:SetPoint("TOPLEFT", 1, -1)
    f.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    local c = fill or Theme.bgRaised
    f.bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return f
end

local function paintButton(btn)
    local ink = btn.disabled and Theme.dim or (btn.selected or btn.primary) and Theme.accent or Theme.text
    if btn.edge and btn.bg then
        btn.bg:SetColorTexture(unpack(btn.hover and not btn.disabled and Theme.bgHover or Theme.bgRaised))
        btn.edge:SetColorTexture(unpack(btn.hover and Theme.muted or Theme.borderControl))
    end
    btn.label:SetTextColor(unpack(ink))
    if btn.icon then btn.icon:SetVertexColor(unpack(ink)) end
    local c = Theme.accent
    btn.wash:SetColorTexture(c[1],c[2],c[3],btn.primary and .13 or .08)
    btn.wash:SetShown(not btn.disabled and (btn.primary or btn.selected))
    btn.rule:SetColorTexture(unpack(c))
    btn.rule:SetShown(btn.selected and not btn.primary)
end

local function performanceText(m)
    return format("%s  ·  %.0f ms work over %d frames\n%.2f ms average  ·  %.2f ms peak per frame",
        m.speed,m.total,m.frames,m.total/m.frames,m.peak)
end

local function showButtonTip(btn)
    if not btn.tip then return end
    GameTooltip:SetOwner(btn,"ANCHOR_TOP")
    local suffix = btn.toggle and (btn.selected and "  ·  On" or "  ·  Off") or ""
    GameTooltip:SetText(btn.tip..suffix)
    if btn.reason then GameTooltip:AddLine(btn.reason,1,1,1,true) end
    if ui and btn==ui.monitor and ns.db.monitor then
        local m=ns.lastPerformance
        if m then GameTooltip:AddLine(performanceText(m),1,1,1,true) end
        -- Memory accounting touches all addons. Refresh only on explicit hover.
        local refresh=C_AddOns and C_AddOns.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
        local read=C_AddOns and C_AddOns.GetAddOnMemoryUsage or GetAddOnMemoryUsage
        if read then
            if refresh then refresh() end
            local kb=read(ns.ADDON)
            if kb then GameTooltip:AddLine(format("%.2f MiB addon memory",kb/1024),1,1,1) end
        end
    end
    local saved=ns.profiles[btn.profile]
    if saved then
        local spec=ns.ProfileSpec(saved)
        GameTooltip:AddLine(saved.character..(spec and "  ·  "..ns.SpecIcon(spec)..spec or ""),.8,.8,.8)
        if saved.links[16] then GameTooltip:AddLine(saved.links[16],1,1,1,true) end
        local items,points=0,0
        for _ in pairs(saved.links) do items=items+1 end
        for _,rank in pairs(saved.talents) do points=points+rank end
        GameTooltip:AddLine(format("%d items  ·  %d talent points",items,points),.8,.8,.8)
    end
    GameTooltip:Show()
end

local buttonArt = { "icon", "wash", "rule" }
local function button(parent, label, width, height, onClick, icon, tip)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    btn.primary = icon=="run"
    btn.tip=tip
    btn.toggle=label==""
    -- EllesmereUI captures the textures to keep when Button runs. A later
    -- loot-window refresh fades any unregistered art, including the roll owl.
    btn.wash = solid(btn,Theme.accent,"ARTWORK")
    btn.rule = btn:CreateTexture(nil,"ARTWORK",nil,2)
    btn.rule:SetHeight(2)
    btn.rule:SetPoint("BOTTOMLEFT")
    btn.rule:SetPoint("BOTTOMRIGHT")
    if icon then
        btn.icon=glyph(btn,icon,14)
    end
    local skin = Theme.skin
    if skin and skin.Button then
        skin.Button(btn,buttonArt)
    else
        btn.edge = solid(btn, Theme.borderControl, "BACKGROUND", -8)
        btn.bg = btn:CreateTexture(nil, "BACKGROUND", nil, -7)
        btn.bg:SetPoint("TOPLEFT", 1, -1)
        btn.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    btn.label = text(btn, 11, Theme.text, "CENTER")
    if btn.toggle then
        btn.icon:SetPoint("CENTER",0,1)
    elseif icon then
        btn.label:SetPoint("CENTER",10,0)
        btn.icon:SetPoint("RIGHT",btn.label,"LEFT",-6,0)
    else
        btn.label:SetPoint("LEFT",4,0)
        btn.label:SetPoint("RIGHT",-4,0)
    end
    btn.label:SetText(label)
    btn.hover, btn.selected, btn.disabled = false, false, false
    function btn:SetSelected(on)
        self.selected = on == true
        paintButton(self)
    end
    function btn:SetDisabled(on)
        self.disabled = on == true
        paintButton(self)
    end
    btn:SetScript("OnEnter", function(self)
        self.hover = true
        paintButton(self)
        showButtonTip(self)
    end)
    btn:SetScript("OnLeave", function(self)
        self.hover = false
        paintButton(self)
        if self.tip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    btn:SetScript("OnClick", function(self)
        if not self.disabled then
            onClick(self)
            if self.hover and self.toggle then showButtonTip(self) end
        end
    end)
    paintButton(btn)
    if Theme.daylight then buttons[#buttons+1] = btn end
    return btn
end

local function titleButton(bar, label, offsetX, onClick)
    if label=="×" and Theme.daylight and Theme.daylight.Close then
        local close = Theme.daylight.Close(bar, onClick, 20)
        close:SetPoint("RIGHT", offsetX, 0)
        return close
    end
    local btn = CreateFrame("Button", nil, bar)
    btn:SetSize(20, 20)
    btn:SetPoint("RIGHT", offsetX, 0)
    if label=="×" and Theme.skin and Theme.skin.CloseButton then
        Theme.skin.CloseButton(btn)
    else
        btn.icon=glyph(btn,label=="×" and "close" or "minus",14,Theme.muted)
        btn.icon:SetPoint("CENTER")
        btn:SetScript("OnEnter", function() btn.icon:SetVertexColor(unpack(Theme.text)) end)
        btn:SetScript("OnLeave", function() btn.icon:SetVertexColor(unpack(Theme.muted)) end)
    end
    btn:SetScript("OnClick", onClick)
    return btn
end

-- Rendering --------------------------------------------------------------------

-- IDs match Forever's MobType, CreatureFamily and AreaType enums.
local mobNames={"Beast","Demon","Dragonkin","Elemental","Giant","Humanoid","Mechanical","Undead"}
local families={"Naga","Satyr","Aquatic","Earth elem.","Fire elem.","Mtn. giant","Swine","Plant",
    "Troll","Orc","Ogre","Wolf","Worgen","Murloc","Furbolg","Dwarf","Dinosaur","Serpentine","Elf","Winged"}
local areas={"Forest / grass","Mountain","Snow",[5]="Swamp",[6]="Wasteland",[7]="Haunted",
    [8]="Cavernous",[9]="Volcanic",[10]="City / fort",[11]="Day",[12]="Night",[13]="In water",
    [14]="Spring",[15]="Summer",[16]="Autumn",[17]="Winter"}
local groups={
    {"Creature type","mob",mobNames,8},
    {"Family","family",families,#families},
    {"Environment","areas",areas,17},
    {"Target","mounted",{"Mounted"},1},
}

local function encounterSummary(updateChecks)
    local db=ns.db
    local active={}
    for _,group in ipairs(groups) do
        local key,names=group[2],group[3]
        for id=1,group[4] do
            if names[id] then
                local on=key=="areas" and db.areas[id] or db[key]==id
                if on then active[#active+1]=names[id] end
                if updateChecks then
                    local btn=ui.checks[key][id]
                    btn.mark:SetShown(on==true)
                    btn.mark:SetVertexColor(unpack(Theme.accent))
                    btn.label:SetTextColor(unpack(on and Theme.accent or Theme.text))
                end
            end
        end
    end
    return #active>0 and table.concat(active,", ") or nil
end

local function renderModels()
    local class,model=ns.CurrentModel()
    local choices=ns.Models[class] or {}
    local multiple=#choices>1
    ui.fixedModel:SetShown(not multiple)
    if not multiple then ui.fixedModel:SetText(ns.SpecIcon(model)..(model or "Unavailable")) end
    for i,btn in ipairs(ui.models) do
        local name=choices[i]
        btn:SetShown(multiple and name~=nil)
        if multiple and name then
            local width=(CONTROL+4)/#choices-4
            btn:SetPoint("TOPLEFT",PAD+FIELD+(i-1)*(width+4),-ROW.model)
            btn:SetWidth(width)
            btn.model,btn.tip=name,name
            btn.label:SetText(ns.SpecIcon(name)..name)
            btn.reason="Choose the damage model and available rotations. Gear and talent points stay as selected."
                ..(name=="Retribution" and "" or "\nExperimental DPS estimate. Accuracy unverified.")
            btn:SetSelected(model==name)
        end
    end
    local saved=ns.profiles[ns.db.activeProfile]
    local character=saved and saved.character or ns.character or UnitName("player")
    local className=LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
    ui.character:SetText(((character or ""):match("^[^-]+") or "Live").."    ·    "..(className or ""))
end

local function renderRotation()
    local c,main=ns.RotationPreview()
    local choices=ns.Rotations[c.model]
    local label,reason,description,seals=ns.RotationLabel(c,main)
    ui.rotation:SetShown(choices~=nil)
    ui.fixedRotation:SetShown(not choices)
    ui.imbue:SetShown(c.model=="Enhancement")
    if c.model=="Enhancement" then
        ui.imbue.label:SetText("Main-hand imbue · "..c.imbue)
        ui.imbue:SetDisabled(state.running)
    end
    if not choices then
        ui.fixedRotation:SetText(label)
        ui.rotationMenu:Hide()
        return
    end
    local function caption(name,id,pair)
        if not pair then return name end
        if id=="sorSof" then name="Unsealed Wrath" end
        return name.."  ·  "..pair
    end
    ui.rotation.label:SetText(c.loading and "Loading talents" or caption(label,reason and "auto" or c.rotation,seals))
    local warning=reason and ("Saved rotation requires "..reason..". Using Auto.\n") or ""
    ui.rotation.reason=c.loading and "Waiting for talent data." or warning..label.."\n"..description
    ui.rotation:SetDisabled(state.running or c.loading)
    if state.running or c.loading or state.picking or ui.rotationMenu.model~=c.model then ui.rotationMenu:Hide() end
    if not ui.rotationMenu:IsShown() then return end
    local warlock=c.model=="Warlock"
    ui.rotationMenu:SetHeight(8+24*(#choices+1)+(warlock and 54 or 0))
    ui.demons:SetShown(warlock)
    if warlock then
        local fixed=c.rotation=="destroPet" and not reason
        local pet,sac=ns.WarlockOptions(c,ns.CasterRotation(c))
        ui.demon.label:SetText("Demon · "..(fixed and pet or c.demon))
        ui.sacrifice.label:SetText("Sacrifice · "..((fixed or (c.talents["Demonic Sacrifice"] or 0)==0) and sac or c.sacrifice))
        ui.demon:SetDisabled(fixed)
        ui.sacrifice:SetDisabled(fixed or (c.talents["Demonic Sacrifice"] or 0)==0)
        ui.shards:SetText("Soul Shards · "..c.soulShards)
        ui.lessShards:SetDisabled(c.soulShards==0)
        ui.moreShards:SetDisabled(c.soulShards==32)
    end
    for i,row in ipairs(ui.rotationRows) do
        local option=i==1 and {"auto","Auto"} or choices[i-1]
        row:SetShown(option~=nil)
        if option then
            row.id,row.tip=option[1],option[2]
            local resolved,required,help,pair=ns.RotationLabel(c,main,row.id)
            local name=required and option[2] or caption(option[2],row.id,pair)
            if option.hint then name=name.."   "..Theme.Hex(Theme.muted).."·  "..option.hint.."|r" end
            row.label:SetText(name)
            row.reason=required and ("Requires "..required..". Use Presets to try a matching build.") or
                (row.id=="auto" and resolved.."\n" or "")..help
            row:SetDisabled(required~=nil)
            row:SetSelected(c.rotation==row.id)
        end
    end
end

local function renderOptions()
    ui.generalTab:SetSelected(state.general and not state.editing)
    ui.resultsTab:SetSelected(not state.general)
    ui.generalTab:SetDisabled(state.running)
    ui.resultsTab:SetDisabled(not state.result or state.running)
    local ready=ns.HasLoadout()
    ui.editTab:SetDisabled(not ready or state.running)
    ui.presets:SetDisabled(not ready or state.running)
    ui.editTab:SetSelected(state.editing==true)
    ui.editTab.label:SetText(ns.draft and "Gear & talents *" or "Gear & talents")
    ui.editTab.reason=ns.draft and describeEdits(ns.draft) or "Try different items and talent ranks for the sim."
    local preset,consumables=currentConfig()
    local general=state.general and not state.editing
    ui.settings:SetShown(general)
    ui.form:SetShown(ready)
    ui.noProfile:SetShown(not ready)
    ui.sources:ClearAllPoints()
    if ready then
        ui.sources:SetPoint("TOPLEFT",PAD+FIELD,-ROW.loadout)
    else
        ui.sources:SetPoint("TOP",0,-185)
    end
    if ready and general then
        renderModels()
        renderRotation()
        ui.target.reason=encounterSummary(true)
        ui.resetTarget:SetDisabled(not ui.target.reason)
    else
        ui.rotationMenu:Hide()
    end
    local result=not state.general and not state.running and not state.err and state.result or nil
    ui.compare:SetShown(ready and (general or result~=nil))
    ui.compare:ClearAllPoints()
    if general then
        ui.compare:SetPoint("TOPLEFT",PAD+FIELD,-ROW.compare)
        ui.compare:SetWidth(CONTROL)
    else
        ui.compare:SetPoint("BOTTOMLEFT",PAD,PAD)
        ui.compare:SetWidth(300)
    end
    local source=ready and loadoutLabel() or "Select level 60 profile"
    local draft=ns.draft
    local build=draft and draft.options and draft.options.name
    if build then
        source="From · "..build
    elseif draft and draft.talentPreset and not draft.gearPreset then
        source="Talents · "..draft.talentPreset
    elseif draft and draft.gearPreset and not draft.talentPreset then
        source="Gear · "..draft.gearPreset
    end
    local icon=draft and select(2,ns.CurrentModel()) or ns.ProfileSpec(ns.profiles[ns.db.activeProfile])
    ui.source.label:SetText(ns.SpecIcon(icon)..source)
    ui.source.profile=ns.db.activeProfile
    ui.source.reason=draft and ("Original · "..ns.ProfileLabel(ns.db.activeProfile).."\nSwitching profiles clears your simulation edits.") or nil
    ui.source:SetSelected(state.picking or ns.db.activeProfile~=nil or ns.draft~=nil)
    ui.source:SetDisabled(state.running)
    ui.save:SetShown(UnitLevel("player")==60)
    ui.source:SetWidth(ui.save:IsShown() and CONTROL-42 or CONTROL)
    ui.save:SetDisabled(state.running)
    ui.save.reason=ns.draft and "Save captures your actual live gear and talents. Switching profiles clears simulation edits." or nil
    for key,btn in pairs(ui.speeds) do
        btn:SetSelected(key==ns.db.speed)
        btn:SetDisabled(state.running)
    end
    ui.monitor:SetSelected(ns.db.monitor)
    ui.monitor:SetDisabled(state.running or not debugprofilestop)
    for key, btn in pairs(ui.presetBtns) do
        btn.reason=PRESET_TIPS[key].."\nConsumables are set separately."
        btn:SetSelected(key == preset)
        btn:SetDisabled(state.running)
    end
    ui.consumables:SetSelected(consumables)
    ui.consumables:SetDisabled(state.running)
    ui.options.buffs.reason=preset=="self" and "Select Raid or Party." or nil
    ui.options.consumes.reason=not consumables and "Enable Consumables." or nil
    local selected=false
    for _,report in ipairs(reports) do
        local key=report[1]
        local opt=ui.options[key]
        opt.disabled=opt.reason~=nil
        opt.selected=not opt.disabled and ns.db.reports[key]==true
        opt.mark:SetShown(opt.selected)
        opt.mark:SetVertexColor(unpack(Theme.accent))
        opt.label:SetTextColor(unpack(opt.disabled and Theme.dim or opt.selected and Theme.accent or Theme.text))
        selected=selected or opt.selected
    end
    ui.run:SetDisabled(not ready or not selected)
    ui.fights:SetText(selected and format("%d fights   ·   3 min each",ns.db.cap) or "Choose a report to run.")
    local mob=mobNames[ns.TargetMob(ns.db)]
    local context=PRESET_LABELS[preset]..(consumables and " + consumes" or "")
    local _,model=ns.CurrentModel()
    local nextSource=source.."   ·   "..(model or "")
    ui.results:Render(result,state.view,state.stale,nextSource,context..(mob and "  ·  "..mob or ""))
end

local function renderStatus()
    local busy = state.running
    ui.work:SetShown(busy or (not state.general and state.err~=nil))
    ui.progress:SetShown(busy)
    ui.cancel:SetShown(busy)
    ui.status:SetShown(not state.general and not busy and state.err~=nil)
    if busy then
        local done, total = state.done or 0, state.total or 0
        local frac = (total > 0) and (done / total) or 0
        if frac > 1 then
            frac = 1
        end
        local width = ui.progress:GetWidth()
        ui.progress.fill:SetWidth(max(1, floor((width - 2) * frac + 0.5)))
        if state.paused then
            ui.progress.fill:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.30)
            ui.progress.text:SetText("Paused in combat")
        else
            ui.progress.fill:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.75)
            local m=ns.livePerformance
            local extra=m and m.frames>0 and format("   ·   %.2f ms/frame",m.total/m.frames) or ""
            ui.progress.text:SetText(format("Simulating   %d%%",frac*100)..extra)
        end
    elseif state.err then
        ui.workTitle:SetText("Simulation stopped")
        ui.status:SetTextColor(unpack(Theme.bad))
        ui.status:SetText(tostring(state.err))
    end
end

local function renderTitle()
    if not ui then return end
    local suffix = ""
    ui.tabs:SetShown(not state.minimized)
    if state.minimized then
        if state.running then
            suffix = state.paused and "Paused" or format("%d%%",100*state.done/max(1,state.total))
        elseif state.err then suffix = "Stopped"
        elseif state.stale then suffix="Previous run"
        elseif state.result then
            local r=state.result
            if r.includesBags then suffix=format("%.1f DPS · %d upgrades",r.dps,#r.rows)
            elseif r.mode=="bags" then suffix=format("%d upgrades",#r.rows)
            elseif r.mode=="compare" and r.rows[1] then suffix=format("%+.1f DPS",r.rows[1].delta)
            else suffix=format("%.1f DPS",r.dps) end
        end
    end
    ui.title:SetText(ACCENT_HEX.."EZSim|r   "..MUTED_HEX..suffix.."|r")
end

-- Only the user's minimize button changes the outer frame. Fit the same
-- footprint to small screens, preserving any scale supplied by a skin.
local function fitWindow()
    local frame=ui.frame
    local current=frame:GetScale()
    if not ui.appliedScale or math.abs(current-ui.appliedScale)>.00001 then ui.baseScale=current end
    local scale=ui.baseScale
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    if not state.minimized and w>20 and h>20 then
        scale=math.min(ui.baseScale,(w-20)/WIDTH,(h-20)/HEIGHT)
    end
    -- WoW rounds the scale to a float. Avoid resizing again on every tab.
    if math.abs(current-scale)>.00001 then frame:SetScale(scale) end
    ui.appliedScale=frame:GetScale()
end

local function render()
    if not ui or not ui.frame:IsShown() then return end
    if not ns.HasLoadout() then state.editing=false end
    renderTitle()
    fitWindow()
    if state.minimized then return end
    ui.body:Show()
    if ui.picker then ui.picker:SetShown(state.picking==true) end
    renderOptions()
    renderStatus()
    if ui.editor then
        if state.editing then
            ui.editor.canRun=not ui.run.disabled
            ui.editor:Refresh()
            ui.editor:Show()
        elseif ui.editor:IsShown() then
            ui.editor:ClosePicker()
            ui.editor:Hide()
        end
    end
end

-- Actions ----------------------------------------------------------------------

local function startRun(mode, link, plan, replay)
    if not ns.Start or state.running or ns.quick then
        return
    end
    state.general,state.editing=false,false
    state.picking=false
    state.err = nil
    state.running = true
    state.pendingMode = mode
    state.done, state.total, state.paused = 0, 0, false
    state.replaying=replay~=nil
    local model=replay and replay.model or select(2,ns.CurrentModel())
    local slot=mode=="slot" and (replay or plan).slot
    local task=slot and ns.SlotNames[slot] or mode=="compare" and "Item comparison" or "Simulation"
    local source=replay and replay.source or loadoutLabel()
    ui.workTitle:SetText(task.."    ·    "..source.."    ·    "..(model or ""))
    if ns.Start(mode, link, plan, replay, replay and state.stale)==false then
        state.running, state.pendingMode = false, nil
    end
    render()
end

local function startPlan()
    local plan={}
    for key,opt in pairs(ui.options) do plan[key]=opt.selected end
    startRun("plan",nil,plan)
end

local function switchTab(general,edit)
    if edit and not ui.editor then
        local widgets={button=button,text=text,boxed=boxed,setFont=setFont,solid=solid,extract=extractItemLink,
            glyph=glyph}
        ui.editor=ns.CreateLoadoutEditor(ui.body,widgets,startPlan,
            function(slot,links) startRun("slot",nil,{slot=slot,links=links}) end,function() switchTab(true) end)
    end
    ui.compareBox:ClearFocus()
    state.general,state.editing=general,edit==true
    state.picking=false
    state.err=nil
    render()
end

function ns.EditingLoadout()
    return state.editing and not state.minimized and ui and ui.frame:IsShown()
end

local function insertItem(link)
    if ns.EditingLoadout() and ui.editor:Insert(link) then return end
    startRun("compare",link)
end

local function cancelRun()
    if ns.Cancel then
        ns.Cancel()
    end
    state.running = false
    state.pendingMode = nil
    state.paused = false
    render()
end

local function setConfig(preset, consumables)
    if state.running then return end
    if ns.Configure then
        ns.Configure(preset, consumables)
    end
    if ui then
        renderOptions()
    end
end

local function dropCursorItem()
    if not GetCursorInfo then
        return false
    end
    local kind, _, link = GetCursorInfo()
    if kind == "item" and link then
        ClearCursor()
        insertItem(link)
        return true
    end
    return false
end

local function submitCompare(box)
    local link = extractItemLink(box:GetText())
    box:SetText("")
    box:ClearFocus()
    if link then
        startRun("compare", link)
    end
end

-- Window construction ----------------------------------------------------------

local function setMinimized(on)
    state.picking=false
    if ui.picker then ui.picker:Hide() end
    state.minimized = on == true
    ui.body:SetShown(not state.minimized)
    ui.frame:SetSize(state.minimized and 236 or WIDTH,state.minimized and TITLE_BAR or HEIGHT)
    fitWindow()
    if Theme.daylight then Theme.daylight.Skin(ui.frame,{window=true}) end
    renderTitle()
    ui.minBtn.icon:SetTexture(MEDIA..(state.minimized and "plus" or "minus"))
    if not state.minimized then
        render()
    end
end

local function makeCheck(panel,label,x,y,width)
    local btn=CreateFrame("Button",nil,panel)
    btn:SetSize(width,22)
    btn:SetPoint("TOPLEFT",x,-y)
    local box=boxed(btn,Theme.input,Theme.borderControl)
    box:SetSize(14,14)
    box:SetPoint("LEFT")
    btn.mark=glyph(box,"check",12,Theme.accent)
    btn.mark:SetPoint("CENTER")
    btn.label=text(btn,11,Theme.text)
    btn.label:SetPoint("LEFT",box,"RIGHT",5,0)
    btn.label:SetText(label)
    btn:SetScript("OnEnter",function() box.edge:SetColorTexture(unpack(Theme.accent)) showButtonTip(btn) end)
    btn:SetScript("OnLeave",function() box.edge:SetColorTexture(unpack(Theme.borderControl)) if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end end)
    return btn
end

local function separator(parent,x,y,w,h)
    local line=parent:CreateTexture(nil,"ARTWORK")
    line:SetPoint("TOPLEFT",x,-y)
    line:SetSize(w,h)
    line:SetColorTexture(unpack(Theme.hairline))
end

local function createConditions(parent)
    local panel=CreateFrame("Frame",nil,parent)
    panel:SetPoint("TOPRIGHT",-PAD,-PAD)
    panel:SetSize(COLUMN,460)
    ui.checks={}
    local target=CreateFrame("Frame",nil,panel)
    target:SetPoint("TOPLEFT")
    target:SetSize(144,24)
    target.icon=glyph(target,"skull",15,Theme.accent)
    target.icon:SetPoint("LEFT")
    target.tip="Encounter"
    target:EnableMouse(true)
    target:SetScript("OnEnter",showButtonTip)
    target:SetScript("OnLeave",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    local label=text(target,13)
    label:SetPoint("LEFT",22,0)
    label:SetText("Encounter")
    ui.target=target
    ui.resetTarget=button(panel,"Reset",78,24,function() ns.ToggleCondition("reset") end,nil,"Clear encounter conditions")
    ui.resetTarget:SetPoint("TOPRIGHT")
    local y=42
    for i,group in ipairs(groups) do
        if i>1 then separator(panel,0,y-9,COLUMN,1) end
        local title=text(panel,12,Theme.muted)
        title:SetPoint("TOPLEFT",0,-y)
        title:SetText(group[1])
        y=y+20
        local key,names,count=group[2],group[3],0
        ui.checks[key]={}
        for id=1,group[4] do
            if names[id] then
                local width=COLUMN/4
                local b=makeCheck(panel,names[id],count%4*width,y+floor(count/4)*24,width)
                b:SetScript("OnClick",function() ns.ToggleCondition(key,id) end)
                ui.checks[key][id]=b
                count=count+1
            end
        end
        y=y+math.ceil(count/4)*24+14
    end
end

local function createWindow()
    Theme.Load()
    ACCENT_HEX=Theme.Hex(Theme.accent)
    ns.UI.ACCENT_HEX=ACCENT_HEX
    local frame = CreateFrame("Frame", WINDOW_NAME, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("TOP",UIParent,"CENTER",0,HEIGHT/2)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:Hide()
    if type(UISpecialFrames) == "table" then
        UISpecialFrames[#UISpecialFrames + 1] = WINDOW_NAME
    end
    if Theme.daylight then
        Theme.daylight.Skin(frame, {window=true})
    elseif Theme.skin and Theme.skin.Shell then
        Theme.skin.Shell(frame,{noTopBar=true})
    else
        frame.edge = solid(frame, Theme.border, "BACKGROUND", -8)
        frame.bg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        frame.bg:SetPoint("TOPLEFT", 1, -1)
        frame.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        frame.bg:SetColorTexture(Theme.bg[1], Theme.bg[2], Theme.bg[3], Theme.bg[4])
    end
    frame:SetScript("OnReceiveDrag", dropCursorItem)
    frame:SetScript("OnMouseDown", dropCursorItem)

    ui = { frame = frame, presetBtns = {} }

    -- Title bar
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(TITLE_BAR)
    bar:SetFrameLevel((frame:GetFrameLevel() or 0) + 10)
    solid(bar, Theme.barBg, "BACKGROUND", -6)
    local rule = bar:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(unpack(Theme.hairline))
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function()
        if not (InCombatLockdown and InCombatLockdown()) then
            frame:StartMoving()
        end
    end)
    bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
    end)

    ui.logo=bar:CreateTexture(nil,"ARTWORK")
    ui.logo:SetTexture(MEDIA.."mark")
    ui.logo:SetSize(30,30)
    ui.logo:SetPoint("LEFT",6,0)
    local title = text(bar, 13, Theme.accent)
    title:SetPoint("LEFT",ui.logo,"RIGHT",4,0)
    ui.title = title
    local tabs=CreateFrame("Frame",nil,bar)
    tabs:SetSize(358,24)
    tabs:SetPoint("CENTER")
    ui.tabs=tabs
    ui.generalTab=button(tabs,"General",104,24,function() switchTab(true) end)
    ui.generalTab:SetPoint("LEFT")
    ui.editTab=button(tabs,"Gear & talents",140,24,function() switchTab(true,not state.editing) end,nil,"Gear & talents")
    ui.editTab:SetPoint("CENTER")
    ui.resultsTab=button(tabs,"Results",104,24,function() switchTab(false) end)
    ui.resultsTab:SetPoint("RIGHT")

    titleButton(bar, "×", -4, function()
        frame:Hide()
    end)
    ui.minBtn = titleButton(bar, "–", -26, function()
        setMinimized(not state.minimized)
    end)

    -- Body (everything below the title bar; hidden when minimized)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 0, -TITLE_BAR)
    body:SetPoint("BOTTOMRIGHT")
    ui.body = body

    local settings=CreateFrame("Frame",nil,body)
    settings:SetAllPoints()
    ui.settings=settings
    local form=CreateFrame("Frame",nil,settings)
    form:SetAllPoints()
    ui.form=form
    local function field(label,y)
        local caption=text(form,11,Theme.muted)
        caption:SetPoint("TOPLEFT",PAD,-y-7)
        caption:SetWidth(FIELD-5)
        caption:SetText(label)
    end
    ui.noProfile=text(settings,13,Theme.text,"CENTER")
    ui.noProfile:SetPoint("TOP",0,-150)
    ui.noProfile:SetText("Choose a saved level 60 character to simulate.")
    separator(form,WIDTH/2,PAD,1,HEIGHT-TITLE_BAR-2*PAD)
    createConditions(form)
    glyph(form,"damage",15,Theme.accent):SetPoint("TOPLEFT",PAD,-16)
    local heading=text(form,13)
    heading:SetPoint("TOPLEFT",PAD+22,-16)
    heading:SetText("Simulation")
    ui.character=text(form,11,Theme.muted,"RIGHT")
    ui.character:SetPoint("TOPLEFT",PAD+116,-17)
    ui.character:SetWidth(COLUMN-220)
    ui.presets=button(form,"Presets",92,24,function()
        switchTab(true,true)
        ui.editor:OpenPresets()
    end,nil,"Presets")
    ui.presets.reason="Try a full build, talent preset or gear set in this simulation."
    ui.presets:SetPoint("TOPLEFT",PAD+COLUMN-92,-11)
    field("Loadout",ROW.loadout)
    field("Damage model",ROW.model)
    ui.fixedModel=text(form,11)
    ui.fixedModel:SetPoint("TOPLEFT",PAD+FIELD+8,-ROW.model-7)
    ui.models={}
    for i=1,3 do
        ui.models[i]=button(form,"Model",100,28,function(self)
            ui.rotationMenu:Hide()
            ns.SelectModel(self.model)
        end)
    end
    field("Buffs",ROW.buffs)
    field("Rotation",ROW.rotation)
    ui.fixedRotation=text(form,11,Theme.text)
    ui.fixedRotation:SetPoint("TOPLEFT",PAD+FIELD+8,-ROW.rotation-7)
    ui.imbue=button(form,"Main-hand imbue",226,28,ns.NextImbue,nil,"Main-hand imbue")
    ui.imbue:SetPoint("TOPLEFT",PAD+COLUMN-226,-ROW.rotation)
    ui.imbue.reason="Click to cycle Windfury, Flametongue, Frostbrand, Rockbiter and None."
    ui.rotation=button(form,"Auto",CONTROL,28,function()
        state.picking=false
        ui.rotationMenu.model=select(2,ns.CurrentModel())
        ui.rotationMenu:SetShown(not ui.rotationMenu:IsShown())
        render()
    end,nil,"Rotation")
    ui.rotation:SetPoint("TOPLEFT",PAD+FIELD,-ROW.rotation)
    ui.rotation.icon=glyph(ui.rotation,"down",12,Theme.muted)
    ui.rotation.icon:SetPoint("RIGHT",-6,0)
    ui.rotation.label:ClearAllPoints()
    ui.rotation.label:SetPoint("LEFT",8,0)
    ui.rotation.label:SetPoint("RIGHT",-22,0)
    ui.rotation.label:SetJustifyH("LEFT")
    ui.rotationMenu=boxed(ui.rotation,Theme.input,Theme.borderControl)
    ui.rotationMenu:SetPoint("TOPLEFT",ui.rotation,"BOTTOMLEFT",0,-2)
    ui.rotationMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    ui.rotationMenu:SetClampedToScreen(true)
    ui.rotationMenu:EnableMouse(true)
    ui.rotationMenu:SetWidth(ui.rotation:GetWidth())
    ui.rotationMenu:Hide()
    ui.rotationRows={}
    local count=0
    for _,choices in pairs(ns.Rotations) do count=max(count,#choices) end
    for i=1,count+1 do
        local row=button(ui.rotationMenu,"Auto",ui.rotation:GetWidth()-8,24,function(self)
            ui.rotationMenu:Hide()
            ns.SelectRotation(self.id)
            render()
        end)
        row:SetPoint("TOPLEFT",4,-4-(i-1)*24)
        row.label:SetJustifyH("LEFT")
        ui.rotationRows[i]=row
    end
    ui.demons=CreateFrame("Frame",nil,ui.rotationMenu)
    ui.demons:SetPoint("BOTTOMLEFT",4,4)
    ui.demons:SetSize(ui.rotation:GetWidth()-8,50)
    local half=(ui.demons:GetWidth()-4)/2
    for i,key in ipairs({"demon","sacrifice"}) do
        local b=button(ui.demons,"Auto",half,24,function()
            ns.ChangeWarlockOption(key)
            render()
        end,nil,"Click to cycle Auto, Imp, Succubus, Voidwalker, Felhunter and None")
        b:SetPoint("TOPLEFT",(i-1)*(half+4),0)
        ui[key]=b
    end
    local function shards(delta)
        ns.ChangeWarlockOption("soulShards",delta)
        render()
    end
    ui.shards=text(ui.demons,11,Theme.text)
    ui.shards:SetPoint("BOTTOM",0,6)
    ui.lessShards=button(ui.demons,"–",40,24,function() shards(-1) end)
    ui.moreShards=button(ui.demons,"+",40,24,function() shards(1) end)
    ui.lessShards:SetPoint("BOTTOMLEFT")
    ui.moreShards:SetPoint("BOTTOMRIGHT")
    field("Compare",ROW.compare)
    field("Speed",ROW.speed)
    ui.speeds={}
    local widthsBySpeed={eco=92,balanced=122,fast=92}
    local offset=PAD+FIELD
    for _,key in ipairs({"eco","balanced","fast"}) do
        local mode=ns.Speeds[key]
        local btn=button(form,mode.label,widthsBySpeed[key],28,function()
            ns.db.speed=key
            renderOptions()
        end,key,mode.label)
        btn.reason=format("Targets %g%% of frame time, up to %g ms.\nSame fight count and accuracy.",mode.percent,mode.cap)
        btn:SetPoint("TOPLEFT",offset,-ROW.speed)
        ui.speeds[key]=btn
        offset=offset+widthsBySpeed[key]+4
    end
    ui.monitor=button(form,"",36,28,function()
        ns.db.monitor=not ns.db.monitor
        renderOptions()
    end,"monitor","Performance monitor")
    ui.monitor:SetPoint("TOPLEFT",PAD+COLUMN-36,-ROW.speed)
    ui.monitor.reason=debugprofilestop and "Track simulation time per frame. Hover here after a run for details." or "Timing unavailable on this client."
    separator(form,PAD,294,COLUMN,1)
    local reportTitle=text(form,13)
    reportTitle:SetPoint("TOPLEFT",PAD,-310)
    reportTitle:SetText("Reports")
    ui.options={}
    for i,report in ipairs(reports) do
        local key,label=unpack(report)
        local opt=makeCheck(form,label,PAD+(i-1)%2*224,338+floor((i-1)/2)*29,215)
        opt.tip,opt.toggle=label,true
        opt:SetScript("OnClick",function(self)
            if self.disabled then return end
            ns.db.reports[key]=not self.selected
            renderOptions()
            if GameTooltip:IsOwned(self) then showButtonTip(self) end
        end)
        ui.options[key]=opt
    end
    separator(form,PAD,411,COLUMN,1)
    ui.run=button(form,"Run sim",172,42,startPlan,"run")
    ui.run:SetPoint("TOPLEFT",PAD+COLUMN-172,-427)
    ui.fights=text(form,12)
    ui.fights:SetPoint("TOPLEFT",PAD,-430)
    local duration=text(form,11,Theme.muted)
    duration:SetPoint("TOPLEFT",PAD,-452)
    duration:SetText("Single target   ·   Level 63")
    local sources=CreateFrame("Frame",nil,settings)
    sources:SetSize(CONTROL,28)
    ui.sources=sources
    local function closePicker()
        state.picking=false
        render()
    end
    local function openPicker(focus)
        if state.picking and not focus then closePicker() return end
        if not ui.picker then
            ui.picker=ns.CreateProfilePicker(ui.source,button,text,boxed,setFont,closePicker)
        end
        ui.compareBox:ClearFocus()
        state.picking=true
        ui.picker:Open(focus)
        render()
    end
    ui.source=button(sources,"Live",CONTROL-42,28,function() openPicker(false) end,nil,"Profiles")
    ui.source:SetPoint("LEFT")
    ui.source.label:ClearAllPoints()
    ui.source.label:SetPoint("LEFT",8,0)
    ui.source.label:SetPoint("RIGHT",-22,0)
    ui.source.label:SetJustifyH("LEFT")
    ui.source.icon=glyph(ui.source,"down",12,Theme.muted)
    ui.source.icon:SetPoint("RIGHT",-6,0)
    ui.save=button(sources,"",36,28,function() openPicker(true) end,"save","Save profile")
    ui.save.toggle=false
    ui.save:SetPoint("RIGHT")

    local anchor
    for _, key in ipairs(PRESETS) do
        local btn = button(form, PRESET_LABELS[key], 68, 28, function()
            local _, consumables = currentConfig()
            setConfig(key, consumables)
        end,nil,PRESET_LABELS[key])
        btn.reason=PRESET_TIPS[key].."\nConsumables are set separately."
        if anchor then btn:SetPoint("LEFT",anchor,"RIGHT",2,0)
        else btn:SetPoint("TOPLEFT",PAD+FIELD,-ROW.buffs) end
        ui.presetBtns[key] = btn
        anchor = btn
    end
    ui.consumables = button(form,"Consumables",138,28,function()
        local preset, consumables = currentConfig()
        setConfig(preset, not consumables)
    end,"flask","Consumables")
    ui.consumables.toggle=true
    ui.consumables:SetPoint("LEFT",anchor,"RIGHT",8,0)

    local compare = boxed(body, Theme.input, Theme.borderControl)
    ui.compare=compare
    compare:SetHeight(28)
    glyph(compare,"compare",14,Theme.muted):SetPoint("LEFT",9,0)

    compare:EnableMouse(true)
    compare:SetScript("OnReceiveDrag",dropCursorItem)
    compare:SetScript("OnMouseDown",dropCursorItem)
    local box = CreateFrame("EditBox", nil, compare)
    box:SetPoint("TOPLEFT", 30, 0)
    box:SetPoint("BOTTOMRIGHT", -6, 0)
    box:SetAutoFocus(false)
    setFont(box, 11)
    box:SetTextColor(unpack(Theme.text))
    local hint = text(compare, 11, Theme.muted)
    hint:SetPoint("LEFT", 30, 0)
    hint:SetPoint("RIGHT", -6, 0)
    hint:SetText("Drop or paste item")
    box:SetScript("OnEnterPressed", submitCompare)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    box:SetScript("OnTextChanged", function(self, userInput)
        hint:SetShown(self:GetText() == "")
        if userInput and self:GetText():find("|Hitem:", 1, true) then
            submitCompare(self)
        end
    end)
    box:SetScript("OnReceiveDrag", dropCursorItem)
    box:SetScript("OnMouseDown", dropCursorItem)
    ui.compareBox = box

    local work=CreateFrame("Frame",nil,body)
    ui.work=work
    work:SetSize(530,82)
    work:SetPoint("CENTER")
    ui.workTitle=text(work,16,Theme.text,"CENTER")
    ui.workTitle:SetPoint("TOP")
    ui.workTitle:SetWidth(530)
    ui.status=text(work,12,Theme.bad,"CENTER")
    ui.status:SetPoint("TOP",0,-36)
    ui.status:SetWidth(530)
    ui.status:SetWordWrap(true)
    ui.cancel=button(work,"Cancel",94,26,cancelRun,"stop")
    ui.cancel:SetPoint("TOPRIGHT",0,-36)
    local progress=boxed(work,Theme.input,Theme.borderControl)
    progress:SetSize(428,26)
    progress:SetPoint("TOPLEFT",0,-36)
    progress.fill=progress:CreateTexture(nil,"ARTWORK")
    progress.fill:SetPoint("TOPLEFT",1,-1)
    progress.fill:SetPoint("BOTTOMLEFT",1,1)
    progress.text=text(progress,11,Theme.text,"CENTER")
    progress.text:SetPoint("LEFT",4,0)
    progress.text:SetPoint("RIGHT",-4,0)
    ui.progress=progress

    local widgets={button=button,text=text,solid=solid,gearLabel=gearLabel,showTip=showButtonTip,performanceText=performanceText}
    ui.results=ns.CreateResults(body,widgets,reports,function(key)
        state.view=key
        render()
    end,function()
        local r=state.result
        if r and r.snapshot then startRun(r.plan and "plan" or r.mode,nil,r.plan,r) end
    end,function(row)
        local ok,err=ns.ChangeLoadout("item",row.index,row.link)
        if ok then switchTab(true,true) end
        if err then print("EZSim – "..err) end
    end)

    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:SetScript("OnEvent",function(self) if self:IsShown() then fitWindow() end end)
    frame:SetScript("OnHide",function() state.picking=false ui.rotationMenu:Hide() end)
    frame:SetScript("OnShow", render)
end

-- A loot roll can appear before the main window has ever been opened.
Theme.OnChange(function()
    ACCENT_HEX=Theme.Hex(Theme.accent)
    ns.UI.ACCENT_HEX=ACCENT_HEX
    for fs,size in pairs(fonts) do setFont(fs,size) end
    for _,btn in ipairs(buttons) do paintButton(btn) end
    for _,tex in ipairs(accents) do tex:SetVertexColor(unpack(Theme.accent)) end
    if ui then render() end
end)

-- Engine-facing API --------------------------------------------------------------

function ns.ResetView(keepLast)
    -- Keep the setup for Resim but discard paired samples.
    if keepLast and state.result then
        state.stale=true
        state.result.profile,state.result.baseline=nil,nil
    else
        state.result,state.stale,state.general=nil,false,true
    end
    state.err=nil
    render()
end

function ns.Toggle()
    if state.minimized and ui then
        setMinimized(false)
        ui.frame:Show()
        return
    end
    if not ui then
        createWindow()
    end
    if ui.frame:IsShown() then
        ui.frame:Hide()
        return
    end
    if state.minimized then
        setMinimized(false)
    end
    ui.frame:Show()
end

function ns.Progress(done, total, paused)
    if not state.pendingMode then
        return -- a quick sim from the tooltip; nothing to show here
    end
    state.running = true
    state.done, state.total = done or 0, total or 0
    state.paused = paused and true or false
    if ui and ui.frame:IsShown() then
        if state.minimized then renderTitle() else renderStatus() end
    end
end

function ns.Finish(result, err)
    -- Quick sims belong to UI/Tooltip.lua: by mode when a result exists, or by
    -- elimination when a run we never started comes back with only an error.
    local quick = (result and result.mode == "quick")
        or (not result and not state.pendingMode)
    if quick then
        if ns.QuickFinish then
            ns.QuickFinish(result, err)
        end
        return
    end
    state.running,state.pendingMode,state.paused=false,nil,false
    if err=="Cancelled" then err=nil end
    state.err=err and tostring(err):gsub("^.*[/\\]([^/\\]+%.lua:%d+: )","%1") or nil
    local previous=state.replaying and state.result
    state.replaying=nil
    if result and previous then
        state.general=false
        result.source,result.preset,result.setup,result.seals=previous.source,previous.preset,previous.setup,previous.seals
        result.encounter=previous.encounter
        state.result=result
    elseif result then
        state.general,state.stale=false,false
        state.view="damage"
        if result.plan then
            for _,report in ipairs(reports) do
                if result.plan[report[1]] then state.view=report[1] break end
            end
        end
        result.model=result.model or select(2,ns.CurrentModel())
        result.source=loadoutLabel()
        local preset,consumables=currentConfig()
        result.preset=PRESET_LABELS[preset]
        result.setup=result.preset.."  ·  "..(consumables and "Consumables on" or "Consumables off")
        if result.rotationLabel then
            result.setup=result.setup.."\nRotation · "..result.rotationLabel
            local c=result.snapshot
            if c and c.gear then
                local _,_,description,seals=ns.RotationLabel(c,c.gear[16] and ns.Items[c.gear[16].id])
                result.seals=seals
                if description then result.setup=result.setup.."\n"..description end
            end
        end
        local c=result.snapshot
        if c and c.original then
            result.setup=result.setup.."\n"..describeEdits(c)
            if ns.MissingWeapon(c.original) then result.setup=result.setup.."\nOriginal DPS unavailable. A required weapon is missing." end
            if result.change and result.change.sets~="" then result.setup=result.setup.."\n"..result.change.sets end
        end
        if c and c.model=="Enhancement" then
            result.setup=result.setup.."\nMain-hand imbue · "..(c.imbue or "Windfury")
        elseif c and c.model=="Hunter" and c.hunterPet~=nil then
            result.setup=result.setup.."\nHunter pet · "..(c.hunterPet and "Active" or "None")
        end
        local encounter=encounterSummary(false)
        result.encounter=encounter
        if encounter then result.setup=result.setup.."\n"..encounter end
        state.result=result
    elseif not state.err and not state.result then
        state.general=true
    end
    render()
end

-- Entry points -------------------------------------------------------------------

local function compareDrop(link)
    if state.running or ns.quick then
        print("EZSim – A simulation is already running.")
        return
    end
    if not ui then createWindow() end
    if state.minimized then setMinimized(false) end
    ui.frame:Show()
    startRun("compare",link)
end

SLASH_EZSIM1 = "/ezsim"
SLASH_EZSIM2 = "/ezs"
SlashCmdList.EZSIM = function(msg)
    local link=extractItemLink(msg)
    if link then compareDrop(link) else ns.Toggle() end
end

-- Blizzard reuses roll frames, including for queued drops. Keep the owl
-- outside the roll controls and resolve the full item link again on click.
local rollButtons,pendingLinks,cardRolls={},{},{}
local retryDelays={.1,.3,.6}
local function rollID(frame)
    return cardRolls[frame] or frame.rollID
end
local function rollLink(frame)
    local id=rollID(frame)
    if not frame:IsShown() or not id or not GetLootRollItemLink then return end
    local link=GetLootRollItemLink(id)
    if not link then return nil,id end
    local gear=ns.Parse(link)
    if gear and ns.Items[gear.id] then return link end
end

local function updateRoll(frame,attempt)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    local link,waiting=rollLink(frame)
    local owl=rollButtons[frame]
    if not link then
        if owl then owl:Hide() end
        -- The popup can beat its item link. Retry only that roll for up to
        -- one second, even if several loot events refresh the same frame.
        attempt=attempt or 1
        if waiting and pendingLinks[frame]~=waiting and retryDelays[attempt] then
            pendingLinks[frame]=waiting
            C_Timer.After(retryDelays[attempt],function()
                if pendingLinks[frame]~=waiting then return end
                pendingLinks[frame]=nil
                if rollID(frame)==waiting then updateRoll(frame,attempt+1) end
            end)
        end
        return
    end
    pendingLinks[frame]=nil
    if not owl then
        owl=button(frame,"",32,32,function()
            local link=rollLink(frame)
            if link then compareDrop(link) end
        end,"mark","EZSim – Sim drop")
        owl.toggle=false
        owl.icon:SetSize(28,28)
        owl:SetPoint("LEFT",frame,"RIGHT",4,0)
        rollButtons[frame]=owl
    end
    owl:Show()
end

-- Daylight's roll cards replace Blizzard's popups. Put the owl on an
-- attachment and keep roll IDs private so reused cards have no stale state.
local api=Theme.daylight
if api and api.On and api.Attach and (api.minor or 0)>=13 then
    local attachments={}
    local function showCard(kind,card,id,preview)
        if kind~="rollcard" or preview or (issecretvalue and issecretvalue(id)) or not id then return end
        local anchor=api.Attach(card)
        if not anchor then return end
        attachments[card]=anchor
        cardRolls[anchor]=id
        updateRoll(anchor)
    end
    api.On("FrameMade",showCard,ADDON)
    api.On("FrameUnitChanged",showCard,ADDON)
    api.On("FrameRemoved",function(kind,card,id,preview)
        if kind~="rollcard" or preview or (issecretvalue and issecretvalue(id)) then return end
        local anchor=attachments[card]
        if not anchor or cardRolls[anchor]~=id then return end
        attachments[card],cardRolls[anchor],pendingLinks[anchor]=nil,nil,nil
        if rollButtons[anchor] then rollButtons[anchor]:Hide() end
    end,ADDON)
end

local pendingRollUpdate=false
function ns.RefreshLootRolls()
    if pendingRollUpdate or not GetLootRollItemLink then return end
    pendingRollUpdate=true
    -- Wait until Blizzard has assigned roll IDs and finished its layout.
    C_Timer.After(0,function()
        pendingRollUpdate=false
        local container,seen=GroupLootContainer,{}
        if container and type(container.rollFrames)=="table" then
            for _,frame in pairs(container.rollFrames) do
                if frame.rollID then
                    seen[frame]=true
                    updateRoll(frame)
                end
            end
        end
        for i=1,max(4,container and container.maxIndex or 0) do
            local frame=_G["GroupLootFrame"..i]
            if not seen[frame] then updateRoll(frame) end
        end
    end)
end

if GroupLootContainer_AddFrame then
    hooksecurefunc("GroupLootContainer_AddFrame",ns.RefreshLootRolls)
end

BINDING_NAME_EZSIM_DROP="Compare hovered drop"
function EZSimDrop()
    local tip=GameTooltip
    if not tip:IsShown() then tip=ItemRefTooltip end
    if tip and tip:IsShown() then
        local _,link=tip:GetItem()
        if link then compareDrop(link) return end
    end
    print("EZSim – Hover an item or open its chat link.")
end

-- Chat links stay open and clickable. Re-read the link on click because
-- Blizzard reuses the same tooltip for subsequent items and non-item links.
local dropButton
local function offerDrop(tip)
    if not tip or tip~=ItemRefTooltip then return end
    local _,link=tip:GetItem()
    local gear=ns.Parse(link)
    if not ns.HasLoadout() or not gear or not ns.Items[gear.id] then
        if dropButton then dropButton:Hide() end
        return
    end
    if not dropButton then
        dropButton=button(tip,"Sim drop",98,24,function()
            local _,current=tip:GetItem()
            if current then compareDrop(current) end
        end,"run")
        dropButton:SetPoint("TOPLEFT",tip,"BOTTOMLEFT",0,-2)
        tip:HookScript("OnTooltipCleared",function() dropButton:Hide() end)
    end
    dropButton:Show()
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,offerDrop)
elseif ItemRefTooltip and ItemRefTooltip:HasScript("OnTooltipSetItem") then
    ItemRefTooltip:HookScript("OnTooltipSetItem",offerDrop)
end

-- AddonCompartmentFunc / minimap entry point.
function EZSimToggle()
    ns.Toggle()
end

function ns.RegisterMinimap()
    local broker=LibStub and LibStub("LibDataBroker-1.1",true)
    local icons=LibStub and LibStub("LibDBIcon-1.0",true)
    if not (broker and icons) then return end
    local launcher=broker:NewDataObject("EZSim",{
        type="launcher",
        text="EZSim",
        icon=MEDIA.."mark",
        OnClick=EZSimToggle,
        OnTooltipShow=function(tip)
            tip:AddLine("EZSim",1,1,1)
            tip:AddLine("Click to toggle the simulator",.8,.8,.8)
        end,
    })
    ns.db.minimap=ns.db.minimap or {hide=false}
    icons:Register("EZSim",launcher,ns.db.minimap)
end

-- With no chat edit box active, Shift-click fills an open slot picker.
-- Otherwise it starts the usual comparison.
if type(ChatEdit_InsertLink)=="function" then
    hooksecurefunc("ChatEdit_InsertLink",function(link)
        if ui and ui.frame:IsShown() and not state.minimized and IsShiftKeyDown()
            and not (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) then
            local item=extractItemLink(link)
            if item then insertItem(item) end
        end
    end)
end

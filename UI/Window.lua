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
local sort = table.sort
local type = type
local unpack = unpack

local WINDOW_NAME = "EZSimWindow"
local WIDTH, HEIGHT = 472, 434
local PAD = 12
local TITLE_BAR = 30
local ROW_HEIGHT = 24
local BAR_HEIGHT = 20
local BAR_GAP = 2
local SECTION_TITLE = 18
local MAX_ROWS = 10
local SCROLL_STEP = 3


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
local fonts = {}

local function glyph(parent, name, size, color)
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetTexture(MEDIA..name)
    tex:SetSize(size,size)
    tex:SetVertexColor(unpack(color or Theme.text))
    return tex
end

local GOOD_HEX = "|cff4ddb6b"
local BAD_HEX = "|cffeb6159"
local MUTED_HEX = "|cff9d9d9d"

-- Shared formatting for UI/Tooltip.lua.
local function formatDelta(delta, percent, ci, profile)
    delta = delta or 0
    local hex = math.abs(delta)<=(ci or 0) and ACCENT_HEX or delta >= 0 and GOOD_HEX or BAD_HEX
    local text = format("%s%+.1f DPS (%+.2f%%)|r", hex, delta, percent or 0)
    if ci and ci > 0 then
        text = text .. format(" %s±%.1f|r", MUTED_HEX, ci)
    end
    if profile==nil and ns.db.activeProfile then profile=ns.ProfileLabel(ns.db.activeProfile) end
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
    scroll = 0,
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
    return btn
end

local function titleButton(bar, label, offsetX, onClick)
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

local function renderConditions()
    ui.target.reason=encounterSummary(state.expanded)
    ui.target:SetSelected(state.expanded or ui.target.reason~=nil)
    if ui.panel then ui.panel:SetShown(state.expanded==true) end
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
            row.label:SetText(required and option[2] or caption(option[2],row.id,pair))
            row.reason=required and ("Requires "..required..".") or
                (row.id=="auto" and resolved.."\n" or "")..help
            row:SetDisabled(required~=nil)
            row:SetSelected(c.rotation==row.id)
        end
    end
end

local function renderOptions()
    ui.generalTab:SetSelected(state.general)
    ui.resultsTab:SetSelected(not state.general)
    ui.generalTab:SetDisabled(state.running)
    ui.resultsTab:SetDisabled(not state.result or state.running)
    local ready=ns.HasLoadout()
    local editing=state.expanded and ready
    local preset,consumables=currentConfig()
    ui.buffLabel:SetShown(ready)
    ui.divider:SetShown(ready or not state.general)
    ui.target:SetShown(ready)
    ui.consumables:SetShown(ready)
    local y=state.general and (editing and -78 or -174) or -82
    ui.divider:ClearAllPoints()
    ui.divider:SetPoint("TOPLEFT",PAD,y)
    ui.divider:SetPoint("TOPRIGHT",-PAD,y)
    ui.form:SetShown(ready and not editing)
    if ready and state.general and not editing then renderRotation() else ui.rotationMenu:Hide() end
    ui.run:SetShown(ready and not editing)
    ui.compare:SetShown(ready and not editing and not state.running)
    ui.compare:ClearAllPoints()
    ui.compare:SetPoint("TOPLEFT",state.general and PAD+72 or PAD+233,state.general and -108 or -48)
    ui.compare:SetPoint("TOPRIGHT",-PAD,state.general and -108 or -48)
    ui.settings:SetShown(state.general)
    ui.nextRun:SetShown(not state.general)
    local source=ns.ProfileLabel(ns.db.activeProfile)
    local mob=mobNames[ns.TargetMob(ns.db)]
    local context=PRESET_LABELS[preset]..(consumables and " + consumes" or "")
    ui.nextRun:SetText((state.stale and "Next  ·  " or "")..source.."  ·  "..context..(mob and "  ·  "..mob or ""))
    if not ready then source="Select level 60 profile" end
    ui.source.label:SetText(ns.SpecIcon(ns.ProfileSpec(ns.profiles[ns.db.activeProfile]))..source)
    ui.source.profile=ns.db.activeProfile
    ui.source:SetSelected(state.picking or ns.db.activeProfile~=nil)
    ui.source:SetDisabled(state.running)
    ui.save:SetShown(UnitLevel("player")==60)
    ui.save:SetDisabled(state.running)
    for key,btn in pairs(ui.speeds) do
        btn:SetSelected(key==ns.db.speed)
        btn:SetDisabled(state.running)
    end
    ui.monitor:SetSelected(ns.db.monitor)
    ui.monitor:SetDisabled(state.running or not debugprofilestop)
    for key, btn in pairs(ui.presetBtns) do
        btn:SetShown(ready)
        btn.reason=PRESET_TIPS[key].."\nConsumables are set separately."
        btn:SetSelected(key == preset)
        btn:SetDisabled(state.running)
    end
    renderConditions()
    ui.consumables:SetSelected(consumables)
    ui.target:SetDisabled(state.running)
    ui.consumables:SetDisabled(state.running)
    ui.options.buffs.reason=preset=="self" and "Select Raid or Party." or nil
    ui.options.consumes.reason=not consumables and "Enable Consumables." or nil
    local first,tabOffset=nil,0
    local result=not state.general and not state.running and not state.err and state.result
    for _,report in ipairs(reports) do
        local key=report[1]
        local opt=ui.options[key]
        opt.disabled=opt.reason~=nil
        opt.selected=not opt.disabled and ns.db.reports[key]==true
        opt.mark:SetShown(opt.selected)
        opt.mark:SetVertexColor(unpack(Theme.accent))
        opt.label:SetTextColor(unpack(opt.disabled and Theme.dim or opt.selected and Theme.accent or Theme.text))
        if opt.selected and not first then first=key end
        local tab=ui.views[key]
        local show=result and result.plan and result.plan[key]
        tab:SetShown(show==true)
        if show then
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT",PAD+tabOffset,-12)
            tabOffset=tabOffset+tab:GetWidth()+4
            tab:SetSelected(state.view==key)
        end
    end
    ui.run:SetDisabled(not ready or not first)
    ui.resim.reason="Repeat this setup with fresh rolls, including the original items."
    ui.resim:SetShown(result and result.snapshot~=nil or false)
    ui.heading:SetShown(not state.general and not (result and result.plan))
    ui.heading:SetText(state.running and "Simulation" or state.err and "Simulation stopped" or "Item comparison")
end

local function renderStatus()
    local busy = state.running
    ui.progress:SetShown(busy)
    ui.cancel:SetShown(busy)
    ui.status:SetShown(not state.general and not busy and state.err~=nil)
    if busy then
        local done, total = state.done or 0, state.total or 0
        local frac = (total > 0) and (done / total) or 0
        if frac > 1 then
            frac = 1
        end
        local width = ui.progress:GetWidth() or 0
        if width <= 0 then
            width = WIDTH - 2 * PAD - 72
        end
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
        ui.status:SetTextColor(unpack(Theme.bad))
        ui.status:SetText(tostring(state.err))
    elseif not state.result then
        ui.status:SetTextColor(unpack(Theme.muted))
        ui.status:SetText("")
    else
        ui.status:SetText("")
    end
end

local function placeTitle(fs, y)
    fs:SetPoint("TOPLEFT", ui.results, "TOPLEFT", 0, y)
    fs:Show()
end

local function resultsSize()
    local w = ui.results:GetWidth() or 0
    local h = ui.results:GetHeight() or 0
    if w <= 0 then
        w = WIDTH - 2 * PAD
    end
    if h <= 0 then
        h = ui.frame:GetHeight() - TITLE_BAR - 94 - PAD
    end
    return w, h
end

local function rowDeltaText(row)
    local delta = row.delta or 0
    local hex = math.abs(delta)<=(row.ci or 0) and ACCENT_HEX or delta >= 0 and GOOD_HEX or BAD_HEX
    return format("%s%+.1f|r  %s%+.2f%%|r", hex, delta, hex, row.percent or 0)
end

local spellIDs = {
    ["Force Reactive Disk"]=22600, ["Siphon Health"]=18652, ["Swift Judgement"]=1310994,
    ["Instant Poison"]=11337, ["Deadly Poison"]=11354, Garrote=11290,
    ["Hand of Justice"]=15600, Ironfoe=1301046, ["Hack and Slash"]=13960,
    ["Auto Shot"]=75, ["Off hand"]=6603, White=6603, Righteousness=20293, Command=20920, Fury=20423,
    Judgement=20271, ["Holy Strike"]=10333, Consecration=20924,
    ["Hammer of Wrath"]=24239, Exorcism=10314, ["Holy Shock"]=20930,
    ["Touch of the Grave"]=127802, Windfury=10610, ["Holy Hand Grenade"]=1317268,
}

local function abilityIcon(name, spell)
    local id = spell or spellIDs[name] or ns.DamageIcons[name]
    local texture = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    if id and texture then
        local icon=texture(id)
        if icon then return icon end
    end
    if name=="Gear procs" then return "Interface\\Icons\\INV_Jewelry_TrinketPVP_01" end
    return "Interface\\Icons\\INV_Sword_04"
end

local function rowIcon(row)
    local lookup=C_Item and C_Item.GetItemIconByID or GetItemIcon
    local id=row.gear and row.gear.id
    return id and lookup and lookup(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function thumbnail(parent,size)
    local icon=parent:CreateTexture(nil,"ARTWORK")
    icon:SetSize(size,size)
    icon:SetPoint("LEFT",2,0)
    icon:SetTexCoord(.07,.93,.07,.93)
    return icon
end

local function layoutRows(r, y, cap)
    local rows = r.rows
    local n = rows and #rows or 0
    if n == 0 then
        if r.mode == "bags" or state.view=="bags" then
            ui.rowsTitle:SetText(MUTED_HEX .. "No upgrades found in bags.|r")
            placeTitle(ui.rowsTitle, y)
            y = y - SECTION_TITLE
        end
        return y
    end
    local _, resultsH = resultsSize()
    local space = resultsH + y - SECTION_TITLE
    local visible = floor(space / ROW_HEIGHT)
    if visible > cap then
        visible = cap
    end
    if visible > n then
        visible = n
    end
    if visible > MAX_ROWS then
        visible = MAX_ROWS
    end
    if visible < 1 then
        return y
    end

    local maxScroll = n - visible
    if state.scroll > maxScroll then
        state.scroll = maxScroll
    end
    if state.scroll < 0 then
        state.scroll = 0
    end

    local title = (r.mode == "compare") and "Comparison" or format("Upgrades (%d)", n)
    if n > visible then
        title = format("Upgrades   %s%d–%d of %d|r",
            MUTED_HEX, state.scroll + 1, state.scroll + visible, n)
    end
    if r.mode=="compare" then
        local best=rows[1]
        local verdict=GOOD_HEX.."Upgrade"
        if best.delta<=best.ci then
            verdict=BAD_HEX.."Downgrade"
            for _,row in ipairs(rows) do
                if row.delta+row.ci>=0 then verdict=ACCENT_HEX.."Too close to call" break end
            end
        end
        if r.partial then verdict=ACCENT_HEX.."Partial estimate" end
        title=format("%s|r  ·  %s  ·  %+.1f DPS  ±%.1f",verdict,best.slot,best.delta,best.ci)
    end
    ui.rowsTitle:SetText(title)
    placeTitle(ui.rowsTitle, y)
    y = y - SECTION_TITLE

    for i = 1, visible do
        local data = rows[i + state.scroll]
        local line = ui.rows[i]
        line.icon:SetTexture(rowIcon(data))
        line.link = data.link
        line.sets = data.sets
        line.data = data
        line.name:SetText(data.link or "")
        local slotText = data.slot or ""
        if data.warning or (data.sets and data.sets ~= "") then
            slotText = ACCENT_HEX .. "•|r " .. slotText
        end
        line.slot:SetText(slotText)
        line.delta:SetText(rowDeltaText(data))
        line:SetPoint("TOPLEFT", ui.results, "TOPLEFT", 0, y)
        line:SetPoint("TOPRIGHT", ui.results, "TOPRIGHT", 0, y)
        line:Show()
        y = y - ROW_HEIGHT
    end
    return y - 8
end

-- The report height includes every source. Grow the pool to match, as
-- buff and consumable lists vary by model and can exceed fourteen rows.
local function createBar(results)
    local barRow = CreateFrame("Frame", nil, results)
    barRow:SetHeight(BAR_HEIGHT)
    barRow.icon=thumbnail(barRow,16)
    local track = barRow:CreateTexture(nil,"BACKGROUND")
    track:SetPoint("LEFT",192,0)
    track:SetPoint("RIGHT",-120,0)
    track:SetHeight(5)
    track:SetColorTexture(unpack(Theme.hairline))
    barRow.fill = barRow:CreateTexture(nil, "ARTWORK")
    barRow.fill:SetPoint("LEFT",192,0)
    barRow.fill:SetHeight(5)
    barRow.name = text(barRow, 11, Theme.text)
    barRow.name:SetPoint("LEFT", 25, 0)
    barRow.name:SetWidth(165)
    barRow.val = text(barRow, 11, Theme.text, "RIGHT")
    barRow.val:SetPoint("RIGHT", -60, 0)
    barRow.percent = text(barRow, 11, Theme.muted, "RIGHT")
    barRow.percent:SetPoint("RIGHT", -2, 0)
    barRow:Hide()
    return barRow
end

local function layoutBars(r, y)
    local tab = r[state.view]
    local entries = tab and tab.entries or {}
    if not tab then
        for name, dps in pairs(r.breakdown) do
            entries[#entries + 1] = { name = name, dps = dps }
        end
        sort(entries, function(a, b) return a.dps > b.dps end)
    end
    if tab then
        ui.barsTitle:SetText(format("%+.1f DPS  ±%.1f",tab.total,tab.ci))
        ui.barsTitle:Show()
        y=y-30
    end

    local resultsW, resultsH = resultsSize()
    local space = resultsH + y
    local visible = floor(space / (BAR_HEIGHT + BAR_GAP))
    if visible > #entries then
        visible = #entries
    end
    if visible < 1 then
        return y
    end

    local maxDps = max(math.abs(entries[1].dps), math.abs(entries[#entries].dps))
    local total = r.dps or 0
    local lookup=C_Item and C_Item.GetItemIconByID or GetItemIcon
    for i = 1, visible do
        local e = entries[i]
        if not ui.bars[i] then ui.bars[i]=createBar(ui.results) end
        local bar = ui.bars[i]
        local frac = maxDps > 0 and math.abs(e.dps) / maxDps or 0
        bar.icon:SetTexture(e.item and lookup and lookup(e.item) or abilityIcon(e.name,e.spell))
        bar.fill:SetShown(frac>0)
        bar.fill:SetWidth(max(1, floor((resultsW-312) * frac + 0.5)))
        bar.fill:SetColorTexture(Theme.accent[1],Theme.accent[2],Theme.accent[3],.85)
        bar.name:SetText(e.name)
        local pct = (total > 0) and (e.dps / total * 100) or 0
        bar.val:SetText(format(tab and "%+.1f" or "%.1f",e.dps))
        bar.percent:SetText(tab and format("±%.1f",e.ci) or format("%.1f%%",pct))
        bar:SetPoint("TOPLEFT", ui.results, "TOPLEFT", 0, y)
        bar:SetPoint("TOPRIGHT", ui.results, "TOPRIGHT", 0, y)
        bar:Show()
        y = y - (BAR_HEIGHT + BAR_GAP)
    end
    return y - 8
end

local function renderResults()
    for i = 1, #ui.bars do
        ui.bars[i]:Hide()
    end
    for i = 1, MAX_ROWS do
        ui.rows[i]:Hide()
    end
    ui.barsTitle:Hide()
    ui.rowsTitle:Hide()

    local r = not state.general and not state.running and not state.err and state.result or nil
    ui.hDps:SetShown(r ~= nil)
    ui.hCi:SetShown(r ~= nil)
    ui.hMode:SetShown(r ~= nil)
    ui.results:SetShown(r~=nil)
    if not r then
        return
    end

    local dps = r.dps or 0
    ui.hDps:SetText(format("%.1f %sDPS|r", dps, MUTED_HEX))
    if r.ci and r.ci > 0 then
        ui.hCi:SetText(format("±%.1f   95%% CI", r.ci))
    else
        ui.hCi:SetText("")
    end
    local label=(r.mode=="bags" or state.view=="bags") and "Bag scan" or r.mode=="compare" and "Comparison"
        or state.view=="buffs" and "Buff gains" or state.view=="consumes" and "Consumable gains" or "Damage"
    if r.model and r.model~="Retribution" then label=label.."  ·  Experimental" end
    if r.sliceUptime and state.view=="damage" and r.mode=="equipped" then label=format("Slice and Dice  ·  %.0f%%",r.sliceUptime) end
    local heading=label=="Damage" and r.seals or label
    ui.hMode:SetText(state.stale and ("Previous  ·  "..r.source.."  ·  "..r.preset) or heading)
    ui.resultInfo.tip=label.."  ·  "..r.source
    ui.resultInfo.reason=r.setup
    -- A resim retains the setup but samples fresh uptime and performance.
    if r.sliceUptime then
        ui.resultInfo.reason=ui.resultInfo.reason..format("\nSlice and Dice uptime %.1f%%. Haste is included in both swing totals.",r.sliceUptime)
    end
    if r.performance and ns.db.monitor then
        ui.resultInfo.reason=ui.resultInfo.reason.."\n"..performanceText(r.performance)
    end

    local y = -34
    if r.mode=="equipped" and state.view~="bags" then
        layoutBars(r, y)
    else
        layoutRows(r, y, MAX_ROWS)
    end
end

local function renderTitle()
    if not ui then return end
    local suffix = ""
    ui.model:SetShown(not state.minimized and (not state.general or ns.HasLoadout()))
    if not state.minimized then
        local class,choice,index=ns.CurrentModel()
        local model=not state.general and state.result and not state.running and state.result.model or choice
        local cycle=state.general and ns.Models[class] and #ns.Models[class]>1
        ui.model.label:SetText(ns.SpecIcon(model)..(model or "Select profile"))
        ui.model.cycle=cycle
        ui.model.arrow:SetShown(cycle==true)
        ui.model.reason=(cycle and ("Click to switch to "..ns.Models[class][index%#ns.Models[class]+1]..".\n") or "")..(model=="Retribution" and "DPS only." or "Experimental DPS estimate. Accuracy unverified.")
    end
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

local function render()
    renderTitle()
    if ui and not state.minimized then
        local h=82
        if state.general then
            h=ns.HasLoadout() and 242 or 48
            if state.expanded and ns.HasLoadout() then h=88+ui.panel:GetHeight()+PAD end
        elseif state.running or state.err then
            h=state.err and 142 or 122
        elseif state.result then
            local r=state.result
            local content=math.min(MAX_ROWS,#r.rows)*ROW_HEIGHT
            if r.mode=="equipped" and state.view~="bags" then
                local tab=r[state.view]
                local count=0
                if tab then count=#tab.entries
                else for _ in pairs(r.breakdown) do count=count+1 end end
                content=(tab and 30 or 0)-SECTION_TITLE+count*(BAR_HEIGHT+BAR_GAP)
            end
            h=94+34+SECTION_TITLE+content+PAD+2
        end
        ui.frame:SetHeight(TITLE_BAR+h)
    end
    if not ui or not ui.frame:IsShown() or state.minimized then
        return
    end
    ui.body:Show()
    if ui.picker then ui.picker:SetShown(state.picking==true) end
    renderOptions()
    renderStatus()
    renderResults()
end

-- Actions ----------------------------------------------------------------------

local function startRun(mode, link, plan, replay)
    if not ns.Start or state.running or ns.quick then
        return
    end
    state.general=false
    state.picking=false
    state.expanded=false
    state.err = nil
    state.running = true
    state.pendingMode = mode
    state.done, state.total, state.paused = 0, 0, false
    state.replaying=replay~=nil
    if ns.Start(mode, link, plan, replay, replay and state.stale)==false then
        state.running, state.pendingMode = false, nil
    end
    render()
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
        startRun("compare", link)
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

-- Row tooltips -----------------------------------------------------------------

local function rowOnEnter(self)
    if not self.link then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    ns.rowTooltip=true
    local shown = pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
    ns.rowTooltip=false
    if not shown then
        GameTooltip:SetText(self.link)
    end
    local v=self.data
    GameTooltip:AddLine(v.slot.."   "..formatDelta(v.delta,v.percent,v.ci,state.result and state.result.source or false),1,1,1)
    if self.sets and self.sets ~= "" then
        GameTooltip:AddLine(self.sets, Theme.accent[1], Theme.accent[2], Theme.accent[3], true)
    end
    if v.warning then GameTooltip:AddLine(v.warning,.94,.72,.28,true) end
    GameTooltip:Show()
end

local function rowOnLeave()
    GameTooltip:Hide()
end

-- Window construction ----------------------------------------------------------

local function setMinimized(on)
    state.picking=false
    if ui.picker then ui.picker:Hide() end
    state.minimized = on == true
    ui.body:SetShown(not state.minimized)
    ui.frame:SetWidth(state.minimized and 236 or WIDTH)
    ui.frame:SetHeight(state.minimized and TITLE_BAR or HEIGHT)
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

local function createConditions(body)
    local panel=CreateFrame("Frame",nil,body)
    panel:SetPoint("TOPLEFT",PAD,-88)
    panel:SetWidth(WIDTH-2*PAD)
    ui.panel,ui.checks=panel,{}
    local function checkbox(key,id,label,x,y)
        local btn=makeCheck(panel,label,x,y,112)
        btn:SetScript("OnClick",function() ns.ToggleCondition(key,id) end)
        ui.checks[key][id]=btn
    end
    local y=0
    for _,group in ipairs(groups) do
        local title=text(panel,11,Theme.muted)
        title:SetPoint("TOPLEFT",0,-y-3)
        title:SetText(group[1])
        y=y+22
        local key,names,count=group[2],group[3],0
        ui.checks[key]={}
        for id=1,group[4] do
            if names[id] then
                checkbox(key,id,names[id],count%4*112,y+floor(count/4)*22)
                count=count+1
            end
        end
        y=y+math.ceil(count/4)*22+8
    end
    panel:SetHeight(y-8)
    local reset=button(panel,"Reset",56,18,function() ns.ToggleCondition("reset") end)
    reset:SetPoint("TOPRIGHT")
    local done=button(panel,"Done",56,20,function() state.expanded=false render() end)
    done:SetPoint("BOTTOMRIGHT")
end

local function createWindow()
    Theme.Load()
    ACCENT_HEX=Theme.Hex(Theme.accent)
    local frame = CreateFrame("Frame", WINDOW_NAME, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("TOP",UIParent,"CENTER",0,210)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:Hide()
    if type(UISpecialFrames) == "table" then
        UISpecialFrames[#UISpecialFrames + 1] = WINDOW_NAME
    end
    if Theme.skin and Theme.skin.Shell then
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

    ui = { frame = frame, presetBtns = {}, rows = {}, bars = {} }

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
    ui.logo:SetPoint("LEFT",PAD,0)
    local title = text(bar, 13, Theme.accent)
    title:SetPoint("LEFT",ui.logo,"RIGHT",7,0)
    ui.title = title
    local model=CreateFrame("Button",nil,bar)
    model:SetPoint("LEFT",ui.logo,"RIGHT",54,0)
    model:SetSize(125,22)
    model.label=text(model,11,Theme.muted)
    model.label:SetPoint("LEFT")
    model.arrow=glyph(model,"down",11,Theme.muted)
    model.arrow:SetPoint("LEFT",model.label,"RIGHT",4,0)
    model.tip="Damage model"
    model:SetScript("OnEnter",showButtonTip)
    model:SetScript("OnLeave",rowOnLeave)
    model:SetScript("OnClick",function(self)
        if self.cycle and not state.running then ns.NextModel() end
        if GameTooltip:IsOwned(self) then showButtonTip(self) end
    end)
    ui.model=model

    local tabs=CreateFrame("Frame",nil,bar)
    tabs:SetSize(188,22)
    tabs:SetPoint("RIGHT",-56,0)
    ui.tabs=tabs
    local function switchTab(general)
        state.general=general
        state.picking,state.expanded=false,false
        state.err=nil
        render()
    end
    ui.generalTab=button(tabs,"General",92,22,function() switchTab(true) end)
    ui.generalTab:SetPoint("LEFT")
    ui.resultsTab=button(tabs,"Results",92,22,function() switchTab(false) end)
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
    form:SetPoint("TOPLEFT",0,-32)
    form:SetPoint("BOTTOMRIGHT")
    ui.form=form
    local function field(parent,label,y)
        local caption=text(parent,11,Theme.muted)
        caption:SetPoint("TOPLEFT",PAD,-y-5)
        caption:SetText(label)
        return caption
    end
    field(settings,"Loadout",12)
    ui.buffLabel=field(settings,"Buffs",44)
    field(form,"Rotation",44)
    ui.fixedRotation=text(form,11,Theme.text)
    ui.fixedRotation:SetPoint("TOPLEFT",PAD+80,-49)
    ui.imbue=button(form,"Main-hand imbue",226,24,ns.NextImbue,nil,"Main-hand imbue")
    ui.imbue:SetPoint("TOPRIGHT",-PAD,-44)
    ui.imbue.reason="Click to cycle Windfury, Flametongue, Frostbrand, Rockbiter and None."
    ui.rotation=button(form,"Auto",WIDTH-2*PAD-72,24,function()
        state.picking=false
        ui.rotationMenu.model=select(2,ns.CurrentModel())
        ui.rotationMenu:SetShown(not ui.rotationMenu:IsShown())
        render()
    end,nil,"Rotation")
    ui.rotation:SetPoint("TOPLEFT",PAD+72,-44)
    ui.rotation.icon=glyph(ui.rotation,"down",12,Theme.muted)
    ui.rotation.icon:SetPoint("RIGHT",-6,0)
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
    field(form,"Compare",76)
    field(form,"Speed",108)
    ui.speeds={}
    local widthsBySpeed={eco=98,balanced=136,fast=98}
    local offset=PAD+72
    for _,key in ipairs({"eco","balanced","fast"}) do
        local mode=ns.Speeds[key]
        local btn=button(form,mode.label,widthsBySpeed[key],24,function()
            ns.db.speed=key
            renderOptions()
        end,key,mode.label)
        btn.reason=format("Targets %g%% of frame time, up to %g ms.\nSame fight count and accuracy.",mode.percent,mode.cap)
        btn:SetPoint("TOPLEFT",offset,-108)
        ui.speeds[key]=btn
        offset=offset+widthsBySpeed[key]+2
    end
    ui.monitor=button(form,"",36,24,function()
        ns.db.monitor=not ns.db.monitor
        renderOptions()
    end,"monitor","Performance monitor")
    ui.monitor:SetPoint("TOPRIGHT",-PAD,-108)
    ui.monitor.reason=debugprofilestop and "Track simulation time per frame. Hover here after a run for details." or "Timing unavailable on this client."
    field(form,"Reports",152)
    ui.options,ui.views={},{}
    local widths={damage=88,buffs=94,bags=112,consumes=142}
    for i,report in ipairs(reports) do
        local key,label,icon=unpack(report)
        local opt=makeCheck(form,label,PAD+72+(i-1)%2*108,152+floor((i-1)/2)*24,i%2==1 and 108 or 148)
        opt.tip,opt.toggle=label,true
        opt:SetScript("OnClick",function(self)
            if self.disabled then return end
            ns.db.reports[key]=not self.selected
            renderOptions()
            if GameTooltip:IsOwned(self) then showButtonTip(self) end
        end)
        ui.options[key]=opt
        ui.views[key]=button(body,label,widths[key],26,function()
            state.view,state.scroll=key,0
            render()
        end,icon)
    end
    ui.run=button(settings,"Run sim",114,46,function()
        local plan={}
        for key,opt in pairs(ui.options) do plan[key]=opt.selected end
        startRun("plan",nil,plan)
    end,"run")
    ui.run:SetPoint("TOPRIGHT",-PAD,-184)
    ui.heading=text(body,13,Theme.text)
    ui.heading:SetPoint("TOPLEFT",PAD,-17)
    ui.resim=button(body,"Resim",78,24,function()
        local r=state.result
        if r and r.snapshot then startRun(r.plan and "plan" or r.mode,nil,r.plan,r) end
    end,"resim","Resim")
    ui.resim:SetPoint("TOPLEFT",PAD,-48)
    ui.nextRun=text(body,11,Theme.muted)
    ui.nextRun:SetPoint("TOPLEFT",PAD+86,-54)
    ui.nextRun:SetWidth(141)
    local sources=CreateFrame("Frame",nil,settings)
    sources:SetSize(248,24)
    sources:SetPoint("TOPLEFT",PAD+72,-12)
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
    ui.source=button(sources,"Live",210,24,function() openPicker(false) end,nil,"Profiles")
    ui.source:SetPoint("LEFT")
    ui.source.label:ClearAllPoints()
    ui.source.label:SetPoint("LEFT",8,0)
    ui.source.label:SetPoint("RIGHT",-22,0)
    ui.source.label:SetJustifyH("LEFT")
    ui.source.icon=glyph(ui.source,"down",12,Theme.muted)
    ui.source.icon:SetPoint("RIGHT",-6,0)
    ui.save=button(sources,"",32,24,function() openPicker(true) end,"save","Save profile")
    ui.save.toggle=false
    ui.save:SetPoint("RIGHT")

    local anchor
    for _, key in ipairs(PRESETS) do
        local btn = button(settings, PRESET_LABELS[key], 72, 24, function()
            local _, consumables = currentConfig()
            setConfig(key, consumables)
        end,nil,PRESET_LABELS[key])
        btn.reason=PRESET_TIPS[key].."\nConsumables are set separately."
        if anchor then btn:SetPoint("LEFT",anchor,"RIGHT",2,0)
        else btn:SetPoint("TOPLEFT",PAD+72,-44) end
        ui.presetBtns[key] = btn
        anchor = btn
    end
    ui.consumables = button(settings,"Consumables",148,24,function()
        local preset, consumables = currentConfig()
        setConfig(preset, not consumables)
    end,"flask","Consumables")
    ui.consumables.toggle=true
    ui.consumables:SetPoint("LEFT",anchor,"RIGHT",8,0)
    ui.target = button(settings,"Encounter",120,24,function()
        state.picking=false
        if not ui.panel then createConditions(settings) end
        state.expanded=not state.expanded
        render()
    end,"skull","Encounter")
    ui.target.toggle=false
    ui.target:SetPoint("TOPRIGHT",-PAD,-12)

    local compare = boxed(body, Theme.input, Theme.borderControl)
    ui.compare=compare
    compare:SetHeight(24)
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

    local divider = body:CreateTexture(nil, "ARTWORK")
    ui.divider=divider
    divider:SetColorTexture(unpack(Theme.hairline))
    divider:SetHeight(1)

    -- Status row: idle hint / error, or progress bar + cancel
    ui.status = text(body, 11, Theme.muted)
    ui.status:SetPoint("TOPLEFT", PAD, -94)
    ui.status:SetWidth(WIDTH-2*PAD)
    ui.status:SetWordWrap(true)

    ui.cancel = button(body, "Cancel", 78, 18, cancelRun, "stop")
    ui.cancel:SetPoint("TOPRIGHT", -PAD, -92)
    ui.cancel:Hide()

    local progress = boxed(body, Theme.input, Theme.borderControl)
    progress:SetPoint("TOPLEFT", PAD, -92)
    progress:SetPoint("TOPRIGHT", ui.cancel, "TOPLEFT", -8, 0)
    progress:SetHeight(18)
    progress.fill = progress:CreateTexture(nil, "ARTWORK")
    progress.fill:SetPoint("TOPLEFT", 1, -1)
    progress.fill:SetPoint("BOTTOMLEFT", 1, 1)
    progress.text = text(progress, 10, Theme.text, "CENTER")
    progress.text:SetPoint("LEFT", 4, 0)
    progress.text:SetPoint("RIGHT", -4, 0)
    progress:Hide()
    ui.progress = progress

    -- Results area
    local results = CreateFrame("Frame", nil, body)
    results:SetPoint("TOPLEFT", PAD, -94)
    results:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    results:EnableMouseWheel(true)
    results:SetScript("OnMouseWheel", function(_, delta)
        state.scroll = state.scroll - delta * SCROLL_STEP
        renderResults()
    end)
    ui.results = results
    results:Hide()

    ui.hDps = text(results, 20, Theme.text)
    ui.hDps:SetPoint("TOPLEFT", 0, 0)
    ui.hCi = text(results, 11, Theme.muted)
    ui.hCi:SetPoint("BOTTOMLEFT", ui.hDps, "BOTTOMRIGHT", 8, 2)
    ui.hMode = text(results, 11, Theme.muted, "RIGHT")
    ui.hMode:SetPoint("TOPRIGHT", 0, -4)
    ui.hMode:SetWidth(235)
    ui.resultInfo=CreateFrame("Frame",nil,results)
    ui.resultInfo:SetSize(235,22)
    ui.resultInfo:SetPoint("TOPRIGHT")
    ui.resultInfo:EnableMouse(true)
    ui.resultInfo:SetScript("OnEnter",showButtonTip)
    ui.resultInfo:SetScript("OnLeave",rowOnLeave)

    ui.barsTitle = text(results, 11, Theme.accent,"RIGHT")
    ui.barsTitle:SetPoint("TOPLEFT",0,-39)
    ui.rowsTitle = text(results, 11, Theme.muted)

    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, results)
        row:SetHeight(ROW_HEIGHT)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.06)
        row.delta = text(row, 11, Theme.text, "RIGHT")
        row.delta:SetPoint("RIGHT", -4, 0)
        row.delta:SetWidth(120)
        row.slot = text(row, 11, Theme.muted, "RIGHT")
        row.slot:SetPoint("RIGHT", -128, 0)
        row.slot:SetWidth(96)
        row.name = text(row, 11, Theme.text)
        row.icon=thumbnail(row,18)
        row.name:SetPoint("LEFT", 27, 0)
        row.name:SetPoint("RIGHT", -230, 0)
        row:SetScript("OnEnter", rowOnEnter)
        row:SetScript("OnLeave", rowOnLeave)
        row:Hide()
        ui.rows[i] = row
    end

    frame:SetScript("OnHide",function() state.picking=false ui.rotationMenu:Hide() end)
    frame:SetScript("OnShow", render)
    Theme.OnChange(function()
        ACCENT_HEX=Theme.Hex(Theme.accent)
        ns.UI.ACCENT_HEX=ACCENT_HEX
        for fs,size in pairs(fonts) do setFont(fs,size) end
        render()
    end)
end

-- Engine-facing API --------------------------------------------------------------

function ns.ResetView(keepLast)
    -- Keep the setup for Resim but discard paired samples.
    if keepLast and state.result then
        state.stale=true
        state.result.profile,state.result.baseline=nil,nil
    else
        state.result,state.stale,state.general=nil,false,true
    end
    state.err,state.scroll=nil,0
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
        state.result,state.scroll=result,0
    elseif result then
        state.general,state.stale=false,false
        state.view="damage"
        if result.plan then
            for _,report in ipairs(reports) do
                if result.plan[report[1]] then state.view=report[1] break end
            end
        end
        result.model=result.model or select(2,ns.CurrentModel())
        result.source=ns.ProfileLabel(ns.db.activeProfile)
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
        if c and c.model=="Enhancement" then
            result.setup=result.setup.."\nMain-hand imbue · "..(c.imbue or "Windfury")
        elseif c and c.model=="Hunter" and c.hunterPet~=nil then
            result.setup=result.setup.."\nHunter pet · "..(c.hunterPet and "Active" or "None")
        end
        local encounter=encounterSummary(false)
        if encounter then result.setup=result.setup.."\n"..encounter end
        state.result,state.scroll=result,0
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
local rollButtons,pendingLinks={},{}
local retryDelays={.1,.3,.6}
local function rollLink(frame)
    if not frame:IsShown() or not frame.rollID then return end
    local link=GetLootRollItemLink(frame.rollID)
    if not link then return nil,frame.rollID end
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
                if frame.rollID==waiting then updateRoll(frame,attempt+1) end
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

-- With the window open and no chat edit box active, shift-clicked item links
-- (bags, chat, AtlasLoot, loot) go straight into a compare run.
if type(ChatEdit_InsertLink)=="function" then
    hooksecurefunc("ChatEdit_InsertLink",function(link)
        if ui and ui.frame:IsShown() and not state.minimized and IsShiftKeyDown()
            and not (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) then
            local item=extractItemLink(link)
            if item then startRun("compare",item) end
        end
    end)
end

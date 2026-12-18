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
--   ns.Start(mode, link)   mode: "equipped" | "bags" | "compare" | "quick"
--   ns.Cancel()
--   ns.Cached(link)        best cached row for a link, or nil
--   ns.Configure(preset, undead)
--   ns.db.preset ("raid" | "party" | "self"), ns.db.undead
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
local PAD = 10
local TITLE_BAR = 26
local ROW_HEIGHT = 19
local BAR_HEIGHT = 15
local BAR_GAP = 2
local SECTION_TITLE = 18
local MAX_ROWS = 13
local MAX_BARS = 14
local SCROLL_STEP = 3


local PRESETS = { "raid", "party", "self" }
local PRESET_LABELS = { raid = "Raid", party = "Party", self = "Self" }
local MODE_LABELS = { equipped = "Equipped", bags = "Bag Scan", compare = "Compare" }

-- Theme -----------------------------------------------------------------------

-- Uses UI/Theme.lua when present (same keys as the DaddyPower family);
-- otherwise these built-in dark/gold defaults.
local Theme = ns.Theme or {
    bg = { 0.067, 0.067, 0.067, 0.97 },
    barBg = { 0, 0, 0, 0.50 },
    bgRaised = { 0.10, 0.10, 0.10, 0.95 },
    bgHover = { 0.16, 0.16, 0.16, 0.96 },
    input = { 0.02, 0.02, 0.02, 1 },
    border = { 0.20, 0.20, 0.20, 1 },
    borderControl = { 0.25, 0.25, 0.25, 1 },
    hairline = { 1, 1, 1, 0.08 },
    rowAlt = { 1, 1, 1, 0.04 },
    text = { 0.95, 0.95, 0.95, 1 },
    muted = { 1, 1, 1, 0.55 },
    dim = { 1, 1, 1, 0.32 },
    accent = { 0.94, 0.72, 0.27, 1 },
    good = { 0.30, 0.86, 0.42, 1 },
    bad = { 0.92, 0.38, 0.35, 1 },
}

local FONT = Theme.font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local ACCENT_HEX = "|cfff0b845"
local GOOD_HEX = "|cff4ddb6b"
local BAD_HEX = "|cffeb6159"
local MUTED_HEX = "|cff9d9d9d"

-- Shared formatting for UI/Tooltip.lua.
local function formatDelta(delta, percent, ci)
    delta = delta or 0
    local hex = math.abs(delta)<=(ci or 0) and ACCENT_HEX or delta >= 0 and GOOD_HEX or BAD_HEX
    local text = format("%s%+.1f DPS (%+.2f%%)|r", hex, delta, percent or 0)
    if ci and ci > 0 then
        text = text .. format(" %s±%.1f|r", MUTED_HEX, ci)
    end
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
    return db.preset or "raid", db.undead == true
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
    fs:SetFont(FONT, size, Theme.fontFlags or "")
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
    if btn.disabled then
        btn.bg:SetColorTexture(unpack(Theme.bgRaised))
        btn.edge:SetColorTexture(unpack(Theme.border))
        btn.label:SetTextColor(unpack(Theme.dim))
        return
    end
    btn.bg:SetColorTexture(unpack(btn.hover and Theme.bgHover or Theme.bgRaised))
    if btn.selected then
        btn.edge:SetColorTexture(unpack(Theme.accent))
        btn.label:SetTextColor(unpack(Theme.accent))
    else
        btn.edge:SetColorTexture(unpack(btn.hover and Theme.muted or Theme.borderControl))
        btn.label:SetTextColor(unpack(Theme.text))
    end
end

local function button(parent, label, width, height, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height or 22)
    btn.edge = solid(btn, Theme.borderControl, "BACKGROUND", -8)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND", nil, -7)
    btn.bg:SetPoint("TOPLEFT", 1, -1)
    btn.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    btn.label = text(btn, 11, Theme.text, "CENTER")
    btn.label:SetPoint("LEFT", 4, 0)
    btn.label:SetPoint("RIGHT", -4, 0)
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
    end)
    btn:SetScript("OnLeave", function(self)
        self.hover = false
        paintButton(self)
    end)
    btn:SetScript("OnClick", function(self)
        if not self.disabled then
            onClick(self)
        end
    end)
    paintButton(btn)
    return btn
end

-- Minimal flat checkbox.
local function check(parent, label, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(110, 18)
    local box = boxed(btn, Theme.input, Theme.borderControl)
    box:SetSize(13, 13)
    box:SetPoint("LEFT", 0, 0)
    local mark = box:CreateTexture(nil, "OVERLAY")
    mark:SetPoint("TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", -3, 3)
    mark:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)
    mark:Hide()
    local fs = text(btn, 11, Theme.text)
    fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
    fs:SetText(label)
    function btn:SetChecked(on)
        mark:SetShown(on == true)
    end
    btn:SetScript("OnEnter", function()
        box.edge:SetColorTexture(unpack(Theme.accent))
    end)
    btn:SetScript("OnLeave", function()
        box.edge:SetColorTexture(unpack(Theme.borderControl))
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

local function titleButton(bar, label, offsetX, onClick)
    local btn = CreateFrame("Button", nil, bar)
    btn:SetSize(20, 20)
    btn:SetPoint("RIGHT", offsetX, 0)
    btn.label = text(btn, 14, Theme.muted, "CENTER")
    btn.label:SetPoint("CENTER")
    btn.label:SetText(label)
    btn:SetScript("OnEnter", function(self)
        self.label:SetTextColor(unpack(Theme.text))
    end)
    btn:SetScript("OnLeave", function(self)
        self.label:SetTextColor(unpack(Theme.muted))
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- Rendering --------------------------------------------------------------------

local function renderOptions()
    local preset, undead = currentConfig()
    for key, btn in pairs(ui.presetBtns) do
        btn:SetSelected(key == preset)
    end
    ui.undead:SetChecked(undead)
end

local function renderStatus()
    local busy = state.running
    ui.progress:SetShown(busy)
    ui.cancel:SetShown(busy)
    ui.status:SetShown(not busy)
    ui.btnEquipped:SetDisabled(busy)
    ui.btnBags:SetDisabled(busy)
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
            ui.progress.text:SetText(format("Simulating   %d%%", frac*100))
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
        h = HEIGHT - TITLE_BAR - 96 - PAD
    end
    return w, h
end

local function rowDeltaText(row)
    local delta = row.delta or 0
    local hex = math.abs(delta)<=(row.ci or 0) and ACCENT_HEX or delta >= 0 and GOOD_HEX or BAD_HEX
    return format("%s%+.1f|r  %s%+.2f%%|r", hex, delta, hex, row.percent or 0)
end

local function layoutRows(r, y, cap)
    local rows = r.rows
    local n = rows and #rows or 0
    if n == 0 then
        if r.mode == "bags" then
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
        title = title .. format("  %s%d–%d of %d · mouse wheel|r",
            MUTED_HEX, state.scroll + 1, state.scroll + visible, n)
    end
    ui.rowsTitle:SetText(title)
    placeTitle(ui.rowsTitle, y)
    y = y - SECTION_TITLE

    for i = 1, visible do
        local data = rows[i + state.scroll]
        local line = ui.rows[i]
        line.link = data.link
        line.sets = data.sets
        line.data = data
        line.name:SetText(data.link or "")
        local slotText = data.slot or ""
        if data.sets and data.sets ~= "" then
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

local function layoutBars(r, y)
    local breakdown = r.breakdown
    if not breakdown then
        return y
    end
    local entries = {}
    for name, dps in pairs(breakdown) do
        entries[#entries + 1] = { name = name, dps = dps }
    end
    if #entries == 0 then
        return y
    end
    sort(entries, function(a, b)
        return a.dps > b.dps
    end)

    local resultsW, resultsH = resultsSize()
    local space = resultsH + y - SECTION_TITLE
    local visible = floor(space / (BAR_HEIGHT + BAR_GAP))
    if visible > #entries then
        visible = #entries
    end
    if visible > MAX_BARS then
        visible = MAX_BARS
    end
    if visible < 1 then
        return y
    end

    ui.barsTitle:SetText("Breakdown")
    placeTitle(ui.barsTitle, y)
    y = y - SECTION_TITLE

    local maxDps = entries[1].dps
    local total = r.dps or 0
    for i = 1, visible do
        local e = entries[i]
        local bar = ui.bars[i]
        local frac = (maxDps > 0) and (e.dps / maxDps) or 0
        bar.fill:SetWidth(max(1, floor(resultsW * frac + 0.5)))
        bar.name:SetText(e.name)
        local pct = (total > 0) and (e.dps / total * 100) or 0
        bar.val:SetText(format("%.1f  %s%.1f%%|r", e.dps, MUTED_HEX, pct))
        bar:SetPoint("TOPLEFT", ui.results, "TOPLEFT", 0, y)
        bar:SetPoint("TOPRIGHT", ui.results, "TOPRIGHT", 0, y)
        bar:Show()
        y = y - (BAR_HEIGHT + BAR_GAP)
    end
    return y - 8
end

local function renderResults()
    for i = 1, MAX_BARS do
        ui.bars[i]:Hide()
    end
    for i = 1, MAX_ROWS do
        ui.rows[i]:Hide()
    end
    ui.barsTitle:Hide()
    ui.rowsTitle:Hide()

    local r = state.result
    ui.hDps:SetShown(r ~= nil)
    ui.hCi:SetShown(r ~= nil)
    ui.hMode:SetShown(r ~= nil)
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
    local preset, undead = currentConfig()
    ui.hMode:SetText(format("%s · %s%s",
        MODE_LABELS[r.mode] or tostring(r.mode),
        PRESET_LABELS[preset] or tostring(preset),
        undead and " · vs Undead" or ""))

    local y = -34
    if r.mode=="equipped" then
        layoutBars(r, y)
    else
        layoutRows(r, y, MAX_ROWS)
    end
end

local function renderTitle()
    if not ui then return end
    local suffix = "Ret   /   Alpha"
    if state.minimized then
        if state.running then
            suffix = state.paused and "Paused" or format("%d%%",100*state.done/max(1,state.total))
        elseif state.err then suffix = "Stopped"
        elseif state.result then suffix = format("%.1f DPS",state.result.dps) end
    end
    ui.title:SetText(ACCENT_HEX.."EZSim|r   "..MUTED_HEX..suffix.."|r")
end

local function render()
    renderTitle()
    if ui and not state.minimized then
        ui.frame:SetHeight(state.result and HEIGHT or TITLE_BAR+118)
    end
    if not ui or not ui.frame:IsShown() or state.minimized then
        return
    end
    renderOptions()
    renderStatus()
    renderResults()
end

-- Actions ----------------------------------------------------------------------

local function startRun(mode, link)
    if not ns.Start or state.running or ns.quick then
        return
    end
    state.err = nil
    state.running = true
    state.pendingMode = mode
    state.done, state.total, state.paused = 0, 0, false
    if ns.Start(mode, link)==false then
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

local function setConfig(preset, undead)
    if state.running then return end
    if ns.Configure then
        ns.Configure(preset, undead)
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
    GameTooltip:AddLine(v.slot.."   "..formatDelta(v.delta,v.percent,v.ci),1,1,1)
    if self.sets and self.sets ~= "" then
        GameTooltip:AddLine(self.sets, Theme.accent[1], Theme.accent[2], Theme.accent[3], true)
    end
    GameTooltip:Show()
end

local function rowOnLeave()
    GameTooltip:Hide()
end

-- Window construction ----------------------------------------------------------

local function setMinimized(on)
    state.minimized = on == true
    ui.body:SetShown(not state.minimized)
    ui.frame:SetWidth(state.minimized and 206 or WIDTH)
    ui.frame:SetHeight(state.minimized and TITLE_BAR or HEIGHT)
    renderTitle()
    ui.minBtn.label:SetText(state.minimized and "+" or "–")
    if not state.minimized then
        render()
    end
end

local function createWindow()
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
    frame.edge = solid(frame, Theme.border, "BACKGROUND", -8)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    frame.bg:SetPoint("TOPLEFT", 1, -1)
    frame.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    frame.bg:SetColorTexture(Theme.bg[1], Theme.bg[2], Theme.bg[3], Theme.bg[4])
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

    local title = text(bar, 13, Theme.accent)
    title:SetPoint("LEFT", PAD, 0)
    ui.title = title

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

    -- Action row
    ui.btnEquipped = button(body, "Sim Equipped", 110, 22, function()
        startRun("equipped")
    end)
    ui.btnEquipped:SetPoint("TOPLEFT", PAD, -8)

    ui.btnBags = button(body, "Scan Bags", 96, 22, function()
        startRun("bags")
    end)
    ui.btnBags:SetPoint("LEFT", ui.btnEquipped, "RIGHT", 6, 0)

    local compare = boxed(body, Theme.input, Theme.borderControl)
    compare:SetPoint("TOPLEFT", ui.btnBags, "TOPRIGHT", 8, 0)
    compare:SetPoint("RIGHT", body, "RIGHT", -PAD, 0)
    compare:SetHeight(22)

    local box = CreateFrame("EditBox", nil, compare)
    box:SetPoint("TOPLEFT", 6, 0)
    box:SetPoint("BOTTOMRIGHT", -6, 0)
    box:SetAutoFocus(false)
    box:SetFont(FONT, 11, Theme.fontFlags or "")
    box:SetTextColor(unpack(Theme.text))
    local hint = text(compare, 11, Theme.dim)
    hint:SetPoint("LEFT", 6, 0)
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

    -- Options row
    local buffs = text(body, 11, Theme.muted)
    buffs:SetPoint("TOPLEFT", PAD, -42)
    buffs:SetText("Buffs")

    local anchor = buffs
    for _, key in ipairs(PRESETS) do
        local btn = button(body, PRESET_LABELS[key], 54, 18, function()
            local _, undead = currentConfig()
            setConfig(key, undead)
        end)
        btn:SetPoint("LEFT", anchor, "RIGHT", anchor == buffs and 10 or 4, 0)
        ui.presetBtns[key] = btn
        anchor = btn
    end

    ui.undead = check(body, "Undead / Demon", function()
        local preset, undead = currentConfig()
        setConfig(preset, not undead)
    end)
    ui.undead:SetPoint("RIGHT", body, "RIGHT", -PAD, 0)
    ui.undead:SetPoint("TOP", anchor, "TOP", 0, 0)

    local divider = body:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(unpack(Theme.hairline))
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", PAD, -68)
    divider:SetPoint("TOPRIGHT", -PAD, -68)

    -- Status row: idle hint / error, or progress bar + cancel
    ui.status = text(body, 11, Theme.muted)
    ui.status:SetPoint("TOPLEFT", PAD, -77)
    ui.status:SetPoint("RIGHT", body, "RIGHT", -PAD, 0)

    ui.cancel = button(body, "Cancel", 62, 18, cancelRun)
    ui.cancel:SetPoint("TOPRIGHT", -PAD, -76)
    ui.cancel:Hide()

    local progress = boxed(body, Theme.input, Theme.borderControl)
    progress:SetPoint("TOPLEFT", PAD, -76)
    progress:SetPoint("RIGHT", ui.cancel, "LEFT", -8, 0)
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
    results:SetPoint("TOPLEFT", PAD, -102)
    results:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    results:EnableMouseWheel(true)
    results:SetScript("OnMouseWheel", function(_, delta)
        state.scroll = state.scroll - delta * SCROLL_STEP
        renderResults()
    end)
    ui.results = results

    ui.hDps = text(results, 20, Theme.text)
    ui.hDps:SetPoint("TOPLEFT", 0, 0)
    ui.hCi = text(results, 11, Theme.muted)
    ui.hCi:SetPoint("BOTTOMLEFT", ui.hDps, "BOTTOMRIGHT", 8, 2)
    ui.hMode = text(results, 11, Theme.muted, "RIGHT")
    ui.hMode:SetPoint("TOPRIGHT", 0, -4)

    ui.barsTitle = text(results, 11, Theme.muted)
    ui.rowsTitle = text(results, 11, Theme.muted)

    for i = 1, MAX_BARS do
        local barRow = CreateFrame("Frame", nil, results)
        barRow:SetHeight(BAR_HEIGHT)
        local bg = solid(barRow, Theme.rowAlt, "BACKGROUND")
        bg:SetAllPoints()
        barRow.fill = barRow:CreateTexture(nil, "ARTWORK")
        barRow.fill:SetPoint("TOPLEFT")
        barRow.fill:SetPoint("BOTTOMLEFT")
        barRow.fill:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.20)
        barRow.name = text(barRow, 11, Theme.text)
        barRow.name:SetPoint("LEFT", 4, 0)
        barRow.name:SetPoint("RIGHT", -120, 0)
        barRow.val = text(barRow, 11, Theme.muted, "RIGHT")
        barRow.val:SetPoint("RIGHT", -4, 0)
        barRow:Hide()
        ui.bars[i] = barRow
    end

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
        row.name:SetPoint("LEFT", 4, 0)
        row.name:SetPoint("RIGHT", -230, 0)
        row:SetScript("OnEnter", rowOnEnter)
        row:SetScript("OnLeave", rowOnLeave)
        row:Hide()
        ui.rows[i] = row
    end

    frame:SetScript("OnShow", render)
end

-- Engine-facing API --------------------------------------------------------------

function ns.ResetView()
    state.result,state.err,state.scroll=nil,nil,0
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
    renderTitle()
    if ui and ui.frame:IsShown() and not state.minimized then
        renderStatus()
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
    state.running = false
    state.pendingMode = nil
    state.paused = false
    state.err = err and tostring(err):gsub("^.*[/\\]([^/\\]+%.lua:%d+: )","%1") or nil
    if result then
        state.result = result
        state.scroll = 0
    end
    render()
end

-- Entry points -------------------------------------------------------------------

SLASH_EZSIM1 = "/ezsim"
SlashCmdList["EZSIM"] = function(msg)
    local link = extractItemLink(msg)
    if link then
        if not ui then
            createWindow()
        end
        if state.minimized then setMinimized(false) end
        ui.frame:Show()
        startRun("compare", link)
        return
    end
    ns.Toggle()
end

-- AddonCompartmentFunc / minimap entry point.
function EZSimToggle()
    ns.Toggle()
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

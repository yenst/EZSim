local addon, ns = ...

-- Standalone colors, with optional DaylightUI and EllesmereUI styling.
local floor = math.floor
local format = string.format
local pcall = pcall
local type = type

local Theme = {
    bg = { 0.067, 0.067, 0.067, 0.97 },
    barBg = { 0, 0, 0, 0.50 },
    bgRaised = { 0.085, 0.085, 0.085, 0.92 },
    bgHover = { 0.13, 0.13, 0.13, 0.96 },
    inset = { 0.04, 0.04, 0.04, 0.85 },
    input = { 0.02, 0.02, 0.02, 1 },
    border = { 0.20, 0.20, 0.20, 1 },
    borderControl = { 0.25, 0.25, 0.25, 1 },
    hairline = { 1, 1, 1, 0.08 },
    hoverWash = { 1, 1, 1, 0.06 },
    rowAlt = { 1, 1, 1, 0.025 },
    text = { 0.95, 0.95, 0.95, 1 },
    muted = { 1, 1, 1, 0.55 },
    dim = { 1, 1, 1, 0.35 },
    accent = { 0.94, 0.72, 0.27, 1 }, -- warm gold matching icon when standalone
    good = { 0.24, 0.86, 0.48, 1 },
    bad = { 0.95, 0.38, 0.36, 1 },
    font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
    fontFlags = "",
    fontShadow = true,
    ellesmere = false,
    skin = nil,
}
ns.Theme = Theme

local listeners = {}
local skinRegistered = false

local function readColor(c)
    if type(c) ~= "table" then
        return nil
    end
    local r, g, b = c.r or c[1], c.g or c[2], c.b or c[3]
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return r, g, b
    end
end

local function notifyListeners()
    for i = 1, #listeners do
        pcall(listeners[i])
    end
end

-- Keep the tables used by the lazy report and loadout views stable. Daylight
-- provides colors as RGB triples and surface colors as RGBA tables.
local function tint(dst, src)
    local r, g, b = readColor(src)
    if r then dst[1], dst[2], dst[3], dst[4] = r, g, b, src[4] or 1 end
end

local function syncDaylight()
    local api = Theme.daylight
    local font = api.Font()
    if type(font) == "string" and font ~= "" then Theme.font = font end
    tint(Theme.accent, {api.Accent()})
    local ink = api.Colors and api.Colors() or {}
    tint(Theme.text, ink.TEXT)
    tint(Theme.muted, ink.LABEL)
    tint(Theme.dim, ink.OFF)
    tint(Theme.good, ink.GOOD)
    tint(Theme.bad, ink.BAD)
    local c = api.CardColors and api.CardColors() or {}
    tint(Theme.bg, c.window)
    tint(Theme.bgRaised, c.control)
    tint(Theme.bgHover, c.controlHover)
    tint(Theme.borderControl, c.cardEdge)
    tint(Theme.border, c.cardEdge)
    tint(Theme.input, c.stage)
    tint(Theme.inset, c.list)
end

local function daylightChanged()
    syncDaylight()
    notifyListeners()
end

local function syncFromSkin(S)
    if type(S) ~= "table" then
        return
    end
    Theme.ellesmere = true
    if type(S.GetAccentColor) == "function" then
        local ok, r, g, b = pcall(S.GetAccentColor)
        if ok and type(r) == "number" then
            Theme.accent = { r, g, b, 1 }
        end
    end
    if type(S.GetPanelColor) == "function" then
        local ok, r, g, b, a = pcall(S.GetPanelColor)
        if ok and type(r) == "number" then
            Theme.bgRaised = { r, g, b, a or 0.92 }
        end
    end
    if type(S.GetFont) == "function" then
        local ok, path, flags = pcall(S.GetFont)
        if ok and type(path) == "string" and path ~= "" then
            Theme.font = path
            Theme.fontFlags = type(flags) == "string" and flags or ""
            Theme.fontShadow = (Theme.fontFlags == "")
        end
    end
end

local function syncFromCore()
    local eui = _G.EllesmereUI
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUI")
    if not (loaded and type(eui) == "table") then
        return
    end
    Theme.ellesmere = true
    local r, g, b = readColor(eui.ELLESMERE_GREEN)
    if r then
        Theme.accent = { r, g, b, 1 }
    end
    if type(eui.GetFontPath) == "function" then
        local ok, path = pcall(eui.GetFontPath, "blizzardSkin")
        if ok and type(path) == "string" and path ~= "" then
            Theme.font = path
        end
    end
    if type(eui.GetFontOutlineFlag) == "function" then
        local ok, flags = pcall(eui.GetFontOutlineFlag, "blizzardSkin")
        if ok and type(flags) == "string" then
            Theme.fontFlags = flags
            Theme.fontShadow = (flags == "")
        end
    end
end

local function onSkinReady(S)
    Theme.skin = S
    syncFromSkin(S)
    if type(S.OnLooksChanged) == "function" then
        S.OnLooksChanged(function()
            syncFromSkin(S)
            notifyListeners()
        end)
    end
    notifyListeners()
end

function Theme.OnChange(fn)
    if type(fn) == "function" then
        listeners[#listeners + 1] = fn
    end
end

function Theme.RegisterSkin()
    if skinRegistered then
        return
    end
    local api = type(_G.DaylightUI) == "table" and _G.DaylightUI.API
    if type(api) == "table" and api.major == 1 and type(api.Skin) == "function" and
        type(api.Accent) == "function" and type(api.Font) == "function" then
        skinRegistered = true
        Theme.daylight = api
        if type(api.On) == "function" then
            api.On("Login", daylightChanged, addon)
            api.On("StyleChanged", daylightChanged, addon)
        end
        return
    end
    local eui = _G.EllesmereUI
    if type(eui) == "table" and type(eui.RegisterSkin) == "function" then
        skinRegistered = true
        eui.RegisterSkin("EZSim", onSkinReady)
    end
end

function Theme.Load()
    Theme.RegisterSkin()
    if Theme.daylight then
        syncDaylight()
    elseif Theme.skin then
        syncFromSkin(Theme.skin)
    else
        syncFromCore()
    end
    notifyListeners()
end

Theme.RegisterSkin()

function Theme.Hex(color)
    local c = color or Theme.text
    return format("|cff%02x%02x%02x",
        floor((c[1] or 1) * 255 + 0.5),
        floor((c[2] or 1) * 255 + 0.5),
        floor((c[3] or 1) * 255 + 0.5))
end

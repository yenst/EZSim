local _, ns = ...
ns = ns or {}

local assert = assert
local type = type
local coroutine_create = coroutine.create
local coroutine_resume = coroutine.resume
local coroutine_running = coroutine.running
local coroutine_status = coroutine.status
local coroutine_yield = coroutine.yield

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local debugprofilestop = debugprofilestop
local GetTime = GetTime

-- Budget is a target. An individual fight can finish past the deadline.
ns.Speeds={
    eco={label="Eco",percent=3,cap=.5},
    balanced={label="Balanced",percent=6.5,cap=.95},
    fast={label="Fast",percent=15,cap=2},
}
local speed,monitor

local getTimeMs
if debugprofilestop then
    getTimeMs = debugprofilestop
elseif GetTime then
    getTimeMs = function()
        return GetTime() * 1000
    end
else
    local os_clock = os and os.clock
    getTimeMs = function()
        return os_clock and (os_clock() * 1000) or 0
    end
end

local frame
local onUpdateAttached = false
local eventsRegistered = false

local activeCo
local activeComplete
local activePauseChanged
local isPaused = false

local inSlice = false
local sliceStart = 0
local sliceDeadline = 0

local onUpdate

local function attachOnUpdate()
    if frame and not onUpdateAttached then
        onUpdateAttached = true
        frame:SetScript("OnUpdate", onUpdate)
    end
end

local function detachOnUpdate()
    if frame and onUpdateAttached then
        onUpdateAttached = false
        frame:SetScript("OnUpdate", nil)
    end
end

local function registerEvents()
    if frame and not eventsRegistered then
        eventsRegistered = true
        frame:RegisterEvent("PLAYER_REGEN_DISABLED")
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end

local function unregisterEvents()
    if frame and eventsRegistered then
        eventsRegistered = false
        frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
        frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
end

local function clearJob()
    monitor,ns.livePerformance=nil,nil
    activeCo = nil
    activeComplete = nil
    activePauseChanged = nil
    isPaused = false
    inSlice = false
    sliceStart = 0
    sliceDeadline = 0
    detachOnUpdate()
    unregisterEvents()
end

local function pauseActive()
    if not activeCo or isPaused then
        return
    end
    isPaused = true
    detachOnUpdate()
    local cb = activePauseChanged
    if cb then
        cb(true)
    end
end

local function resumeActive()
    if not activeCo or not isPaused then
        return
    end
    isPaused = false
    attachOnUpdate()
    local cb = activePauseChanged
    if cb then
        cb(false)
    end
end

local function onEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        pauseActive()
    elseif event == "PLAYER_REGEN_ENABLED" then
        resumeActive()
    end
end

local function ensureFrame()
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", onEvent)
    end
    return frame
end

onUpdate = function(_, elapsed)
    local co = activeCo
    if not co then
        detachOnUpdate()
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        pauseActive()
        return
    end

    local budget = ns.SCHEDULER_BUDGET_MS
    if type(budget) ~= "number" or budget < 0 then
        budget=speed.cap
        if elapsed and elapsed>0 then
            budget=math.min(budget,elapsed*speed.percent*10)
        end
    end
    sliceStart = getTimeMs()
    sliceDeadline = sliceStart + budget
    inSlice = true

    local ok, res = coroutine_resume(co)

    inSlice = false

    if activeCo ~= co then
        return
    end

    if monitor then
        local ms=math.max(0,getTimeMs()-sliceStart)
        monitor.frames=monitor.frames+1
        monitor.total=monitor.total+ms
        monitor.peak=math.max(monitor.peak,ms)
    end
    if not ok then
        local complete = activeComplete
        clearJob()
        if complete then
            complete(nil, res)
        end
        return
    end

    if coroutine_status(co) == "dead" then
        if monitor then
            ns.lastPerformance=monitor
            if type(res)=="table" then res.performance=monitor end
        end
        local complete = activeComplete
        clearJob()
        if complete then
            complete(res, nil)
        end
    end
end

function ns.Schedule(work, complete, pauseChanged)
    assert(type(work) == "function", "EZSim Scheduler: work must be a function")
    assert(complete == nil or type(complete) == "function", "EZSim Scheduler: complete must be a function or nil")
    assert(pauseChanged == nil or type(pauseChanged) == "function", "EZSim Scheduler: pauseChanged must be a function or nil")

    if activeCo then
        clearJob()
    end

    ensureFrame()

    local db=ns.db or {}
    speed=ns.Speeds[db.speed] or ns.Speeds.balanced
    if db.monitor and debugprofilestop then
        monitor={speed=speed.label,frames=0,total=0,peak=0}
        ns.livePerformance=monitor
    end
    activeCo = coroutine_create(work)
    activeComplete = complete
    activePauseChanged = pauseChanged
    registerEvents()

    if InCombatLockdown and InCombatLockdown() then
        isPaused = true
        detachOnUpdate()
        if pauseChanged then
            pauseChanged(true)
        end
    else
        isPaused = false
        attachOnUpdate()
    end
end

function ns.Stop()
    if not activeCo then
        return
    end
    clearJob()
end

function ns.Checkpoint()
    if not inSlice or coroutine_running() ~= activeCo then
        return
    end
    local now = getTimeMs()
    if not debugprofilestop or now >= sliceDeadline or now < sliceStart then
        coroutine_yield()
    end
end

-- Unit tests for Scheduler.lua (run with: lua5.1 tests/test_scheduler.lua)

local passed = 0
local failed = 0

local function assert_eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "assert_eq", tostring(expected), tostring(actual)), 2)
    end
end

local function assert_true(cond, msg)
    if not cond then
        error(msg or "expected truthy value", 2)
    end
end

local function assert_false(cond, msg)
    if cond then
        error(msg or "expected falsy value", 2)
    end
end

local function newEnv()
    local env = {
        nowMs = 1000,
        inCombat = false,
        frames = {},
    }

    local function makeFrame()
        local f = {
            scripts = {},
            events = {},
        }
        function f:SetScript(name, fn)
            self.scripts[name] = fn
        end
        function f:GetScript(name)
            return self.scripts[name]
        end
        function f:RegisterEvent(ev)
            self.events[ev] = true
        end
        function f:UnregisterEvent(ev)
            self.events[ev] = nil
        end
        function f:HasEvent(ev)
            return self.events[ev] == true
        end
        function f:EventCount()
            local n = 0
            for _ in pairs(self.events) do
                n = n + 1
            end
            return n
        end
        env.frames[#env.frames + 1] = f
        return f
    end

    _G.CreateFrame = function()
        return makeFrame()
    end
    _G.debugprofilestop = function()
        return env.nowMs
    end
    _G.InCombatLockdown = function()
        return env.inCombat
    end

    local ns = {}
    local chunk, err = loadfile("Scheduler.lua")
    assert(chunk, err)
    chunk("EZSim", ns)

    env.ns = ns

    function env:frame()
        return self.frames[1]
    end

    function env:tick(dtMs)
        if dtMs then
            self.nowMs = self.nowMs + dtMs
        end
        local f = self:frame()
        if f and f.scripts.OnUpdate then
            f.scripts.OnUpdate(f, (dtMs or 16) / 1000)
            return true
        end
        return false
    end

    function env:fireEvent(event)
        local f = self:frame()
        if f and f.events[event] and f.scripts.OnEvent then
            f.scripts.OnEvent(f, event)
            return true
        end
        return false
    end

    function env:enterCombat()
        self.inCombat = true
        self:fireEvent("PLAYER_REGEN_DISABLED")
    end

    function env:leaveCombat()
        self.inCombat = false
        self:fireEvent("PLAYER_REGEN_ENABLED")
    end

    return env
end

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        io.write("PASS  " .. name .. "\n")
    else
        failed = failed + 1
        io.write("FAIL  " .. name .. "\n  " .. tostring(err) .. "\n")
    end
end

test("lazy frame creation and zero idle overhead", function()
    local env = newEnv()
    assert_eq(#env.frames, 0, "no frame created on load")

    -- Stop when idle is a no-op and does not allocate a frame
    env.ns.Stop()
    assert_eq(#env.frames, 0, "Stop when idle creates no frame")

    local gotResult, gotErr
    local ran = false
    env.ns.Schedule(function()
        ran = true
        return 42
    end, function(res, err)
        gotResult = res
        gotErr = err
    end)

    assert_eq(#env.frames, 1, "one frame created on first Schedule")
    assert_false(ran, "work does not run synchronously during Schedule")
    assert_true(env:frame():GetScript("OnUpdate") ~= nil, "OnUpdate attached while scheduled")
    assert_true(env:frame():HasEvent("PLAYER_REGEN_DISABLED"), "combat start event registered")
    assert_true(env:frame():HasEvent("PLAYER_REGEN_ENABLED"), "combat end event registered")

    assert_true(env:tick(16), "tick runs OnUpdate")
    assert_true(ran, "work ran on tick")
    assert_eq(gotResult, 42, "result passed to complete")
    assert_eq(gotErr, nil, "err is nil on success")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached when idle")
    assert_eq(env:frame():EventCount(), 0, "events unregistered when idle")
end)

test("speed budgets and optional frame measurements",function()
    for key,steps in pairs({eco=3,balanced=7,fast=15}) do
        local env=newEnv()
        local ns=env.ns
        ns.db={speed=key,monitor=true}
        local count=0
        ns.Schedule(function()
            for i=1,20 do
                env.nowMs=env.nowMs+.101
                count=i
                ns.Checkpoint()
            end
        end)
        env:tick(10)
        assert_eq(count,steps,key)
        assert_eq(ns.livePerformance.frames,1)
        while env:tick(10) do end
        assert_true(math.abs(ns.lastPerformance.total-2.02)<.00001)
        assert_eq(ns.livePerformance,nil)
        ns.Schedule(function() end)
        ns.Stop()
        assert_eq(ns.livePerformance,nil)
    end
end)

test("time-sliced execution yields on deadline via Checkpoint", function()
    local env = newEnv()
    env.ns.SCHEDULER_BUDGET_MS = 2.5

    local completedFights = 0
    local perFrameCounts = {}
    local finalRes, finalErr

    env.ns.Schedule(function()
        for i = 1, 10 do
            -- Each fight takes 1.0 ms
            env.nowMs = env.nowMs + 1.0
            completedFights = i
            env.ns.Checkpoint()
        end
        return { dps = 1234.5, fights = completedFights }
    end, function(res, err)
        finalRes = res
        finalErr = err
    end)

    local ticks = 0
    while env:frame():GetScript("OnUpdate") ~= nil do
        local before = completedFights
        ticks = ticks + 1
        env:tick(16)
        perFrameCounts[ticks] = completedFights - before
        assert_true(ticks <= 20, "prevent infinite loop")
    end

    -- Budget 2.5 ms, 1.0 ms per fight => 3 fights per slice (1,2,3 -> 3.0 >= 2.5 yield), then 3, 3, 1
    assert_eq(ticks, 4, "completed in 4 frames")
    assert_eq(perFrameCounts[1], 3, "frame 1 ran 3 fights")
    assert_eq(perFrameCounts[2], 3, "frame 2 ran 3 fights")
    assert_eq(perFrameCounts[3], 3, "frame 3 ran 3 fights")
    assert_eq(perFrameCounts[4], 1, "frame 4 ran 1 fight")
    assert_eq(finalErr, nil, "no error")
    assert_eq(finalRes.dps, 1234.5, "result table delivered")
    assert_eq(finalRes.fights, 10, "all fights completed")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached")
    assert_eq(env:frame():EventCount(), 0, "events unregistered")
end)

test("clock reset (backwards debugprofilestop) yields safely", function()
    local env = newEnv()
    env.ns.SCHEDULER_BUDGET_MS = 5.0

    local fights = 0
    local done = false

    env.ns.Schedule(function()
        for i = 1, 4 do
            fights = i
            if i == 2 then
                -- Simulate another addon calling debugprofilestart()
                env.nowMs = 0.1
            else
                env.nowMs = env.nowMs + 0.5
            end
            env.ns.Checkpoint()
        end
        return fights
    end, function(res, err)
        assert_eq(err, nil, "no error")
        assert_eq(res, 4, "completed all fights")
        done = true
    end)

    env:tick(0)
    assert_eq(fights, 2, "yielded immediately when clock jumped backwards")
    assert_false(done, "not done after first frame")

    env:tick(16)
    assert_true(done, "finished cleanly on next frame")
end)

test("error in work invokes complete(nil, err) and cleans up", function()
    local env = newEnv()
    local gotRes = "sentinel"
    local gotErr

    env.ns.Schedule(function()
        error("sim failure")
    end, function(res, err)
        gotRes = res
        gotErr = err
    end)

    env:tick(16)
    assert_eq(gotRes, nil, "result is nil on error")
    assert_true(type(gotErr) == "string" and gotErr:find("sim failure", 1, true) ~= nil, "err contains message")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached after error")
    assert_eq(env:frame():EventCount(), 0, "events unregistered after error")

    -- Scheduler remains usable after an error
    local nextRes
    env.ns.Schedule(function()
        return "recovered"
    end, function(res)
        nextRes = res
    end)
    env:tick(16)
    assert_eq(nextRes, "recovered", "subsequent job runs cleanly")
    assert_eq(#env.frames, 1, "reuses single frame")
end)

test("Stop cancels active job with no callbacks", function()
    local env = newEnv()
    env.ns.SCHEDULER_BUDGET_MS = 1.0

    local progress = 0
    local completeCalls = 0
    local pauseCalls = 0

    env.ns.Schedule(function()
        for i = 1, 10 do
            env.nowMs = env.nowMs + 1.0
            progress = i
            env.ns.Checkpoint()
        end
        return "done"
    end, function()
        completeCalls = completeCalls + 1
    end, function()
        pauseCalls = pauseCalls + 1
    end)

    env:tick(16)
    assert_eq(progress, 1, "ran 1 fight in first slice")

    env.ns.Stop()
    assert_eq(completeCalls, 0, "Stop does not call complete")
    assert_eq(pauseCalls, 0, "Stop does not call pauseChanged")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached on Stop")
    assert_eq(env:frame():EventCount(), 0, "events unregistered on Stop")

    assert_false(env:tick(16), "no OnUpdate runs after Stop")
    assert_eq(progress, 1, "work did not advance after Stop")
end)

test("Stop while paused in combat fires no callbacks", function()
    local env = newEnv()
    local completeCalls = 0
    local pauseEvents = {}

    env.ns.Schedule(function()
        env.nowMs = env.nowMs + 10
        env.ns.Checkpoint()
        return "ok"
    end, function()
        completeCalls = completeCalls + 1
    end, function(paused)
        pauseEvents[#pauseEvents + 1] = paused
    end)

    env:enterCombat()
    assert_eq(#pauseEvents, 1, "paused once on combat start")
    assert_eq(pauseEvents[1], true, "pauseChanged(true)")

    env.ns.Stop()
    assert_eq(completeCalls, 0, "no complete callback on Stop")
    assert_eq(#pauseEvents, 1, "no pauseChanged(false) callback on Stop")
    assert_eq(env:frame():EventCount(), 0, "events unregistered")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate nil")
end)

test("Stop called from inside work suppresses complete callback", function()
    local env = newEnv()
    local completeCalls = 0

    env.ns.Schedule(function()
        env.ns.Stop()
        return "ignored"
    end, function()
        completeCalls = completeCalls + 1
    end)

    env:tick(16)
    assert_eq(completeCalls, 0, "complete not called when work stops itself")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached")
    assert_eq(env:frame():EventCount(), 0, "events unregistered")
end)

test("combat pause detaches OnUpdate and resumes on combat end", function()
    local env = newEnv()
    env.ns.SCHEDULER_BUDGET_MS = 1.0

    local steps = 0
    local pauseLog = {}
    local result

    env.ns.Schedule(function()
        for i = 1, 3 do
            env.nowMs = env.nowMs + 1.0
            steps = i
            env.ns.Checkpoint()
        end
        return "finished"
    end, function(res, err)
        assert_eq(err, nil, "no error")
        result = res
    end, function(paused)
        pauseLog[#pauseLog + 1] = paused
    end)

    -- Frame 1: runs step 1 then yields
    env:tick(16)
    assert_eq(steps, 1, "step 1 done")
    assert_eq(#pauseLog, 0, "not paused yet")

    -- Enter combat -> pauses and detaches OnUpdate
    env:enterCombat()
    assert_eq(#pauseLog, 1, "pauseChanged called once")
    assert_eq(pauseLog[1], true, "paused = true")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached during combat")

    -- Duplicate combat event is ignored
    env:fireEvent("PLAYER_REGEN_DISABLED")
    assert_eq(#pauseLog, 1, "duplicate pause event ignored")

    -- Ticking during combat does nothing
    assert_false(env:tick(16), "no OnUpdate while paused")
    assert_eq(steps, 1, "no progress while in combat")

    -- Leave combat -> resumes
    env:leaveCombat()
    assert_eq(#pauseLog, 2, "pauseChanged called on resume")
    assert_eq(pauseLog[2], false, "paused = false")
    assert_true(env:frame():GetScript("OnUpdate") ~= nil, "OnUpdate re-attached")

    -- Duplicate leave-combat event is ignored
    env:fireEvent("PLAYER_REGEN_ENABLED")
    assert_eq(#pauseLog, 2, "duplicate resume event ignored")

    -- Finish remaining steps
    env:tick(16)
    assert_eq(steps, 2, "step 2 done")
    env:tick(16)
    assert_eq(steps, 3, "step 3 done")
    env:tick(16)
    assert_eq(result, "finished", "completed after combat resume")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached after completion")
    assert_eq(env:frame():EventCount(), 0, "events unregistered after completion")
end)

test("Schedule while already in combat starts paused until combat ends", function()
    local env = newEnv()
    -- WoW Classic APIs sometimes return 1 for true
    env.inCombat = 1

    local pauseLog = {}
    local ran = false
    local result

    env.ns.Schedule(function()
        ran = true
        return "after-combat"
    end, function(res)
        result = res
    end, function(paused)
        pauseLog[#pauseLog + 1] = paused
    end)

    assert_eq(#pauseLog, 1, "pauseChanged notified immediately")
    assert_eq(pauseLog[1], true, "strict boolean true passed")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate not attached in combat")
    assert_false(env:tick(16), "does not run while in combat")
    assert_false(ran, "work has not started")

    env:leaveCombat()
    assert_eq(#pauseLog, 2, "pauseChanged(false) on combat end")
    assert_eq(pauseLog[2], false, "strict boolean false passed")
    assert_true(env:frame():GetScript("OnUpdate") ~= nil, "OnUpdate attached after combat")

    env:tick(16)
    assert_true(ran, "work ran after combat")
    assert_eq(result, "after-combat", "result delivered")
end)

test("InCombatLockdown guard in OnUpdate pauses even if event missed", function()
    local env = newEnv()
    local ran = false
    local pauseLog = {}

    env.ns.Schedule(function()
        ran = true
        return 1
    end, nil, function(paused)
        pauseLog[#pauseLog + 1] = paused
    end)

    -- Simulate combat starting without PLAYER_REGEN_DISABLED delivered yet
    env.inCombat = true
    env:tick(16)
    assert_false(ran, "work did not execute under InCombatLockdown")
    assert_eq(#pauseLog, 1, "pauseChanged fired")
    assert_eq(pauseLog[1], true, "paused = true")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached")
end)

test("Schedule replaces previous job without calling old callbacks", function()
    local env = newEnv()
    env.ns.SCHEDULER_BUDGET_MS = 1.0

    local oldComplete = 0
    local newResult

    env.ns.Schedule(function()
        env.nowMs = env.nowMs + 2.0
        env.ns.Checkpoint()
        return "old"
    end, function()
        oldComplete = oldComplete + 1
    end)

    env:tick(16) -- yields mid-job

    env.ns.Schedule(function()
        return "new"
    end, function(res)
        newResult = res
    end)

    env:tick(16)
    assert_eq(oldComplete, 0, "replaced job callback not called")
    assert_eq(newResult, "new", "new job completed")
end)

test("chaining Schedule from inside complete callback works", function()
    local env = newEnv()
    local log = {}

    env.ns.Schedule(function()
        return "first"
    end, function(res)
        log[#log + 1] = res
        env.ns.Schedule(function()
            return "second"
        end, function(res2)
            log[#log + 1] = res2
        end)
    end)

    env:tick(16)
    assert_eq(#log, 1, "first job completed")
    assert_eq(log[1], "first", "first result")
    assert_true(env:frame():GetScript("OnUpdate") ~= nil, "OnUpdate stays attached for chained job")

    env:tick(16)
    assert_eq(#log, 2, "second job completed")
    assert_eq(log[2], "second", "second result")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached after second job")
end)

test("Stop called inside pauseChanged cleans up cleanly", function()
    local env = newEnv()
    local completeCalls = 0

    env.ns.Schedule(function()
        return "x"
    end, function()
        completeCalls = completeCalls + 1
    end, function(paused)
        if paused then
            env.ns.Stop()
        end
    end)

    env:enterCombat()
    assert_eq(completeCalls, 0, "no complete callback")
    assert_eq(env:frame():GetScript("OnUpdate"), nil, "OnUpdate detached")
    assert_eq(env:frame():EventCount(), 0, "events unregistered")
end)

test("Checkpoint outside active scheduled coroutine is a safe no-op", function()
    local env = newEnv()

    -- Main thread call
    env.ns.Checkpoint()

    -- Unrelated coroutine call
    local co = coroutine.create(function()
        env.ns.Checkpoint()
        return "ok"
    end)
    local ok, res = coroutine.resume(co)
    assert_true(ok, "unrelated coroutine succeeded")
    assert_eq(res, "ok", "unrelated coroutine did not yield")

    -- Nested coroutine inside a scheduled job
    local nestedResult
    env.ns.SCHEDULER_BUDGET_MS = 0
    env.ns.Schedule(function()
        local inner = coroutine.create(function()
            env.ns.Checkpoint()
            return "inner-done"
        end)
        local iok, ires = coroutine.resume(inner)
        assert_true(iok, "inner coroutine succeeded")
        return ires
    end, function(r)
        nestedResult = r
    end)

    env:tick(16)
    assert_eq(nestedResult, "inner-done", "inner coroutine was not yielded by Checkpoint")
end)

test("work returning false or nil delivers exact values", function()
    local env = newEnv()
    local seenRes, seenErr, called

    env.ns.Schedule(function()
        return false
    end, function(res, err)
        called = true
        seenRes = res
        seenErr = err
    end)
    env:tick(16)
    assert_true(called, "complete called for false")
    assert_eq(seenRes, false, "false result preserved")
    assert_eq(seenErr, nil, "err is nil")

    called = false
    seenRes = "not-nil"
    env.ns.Schedule(function()
        return nil
    end, function(res, err)
        called = true
        seenRes = res
        seenErr = err
    end)
    env:tick(16)
    assert_true(called, "complete called for nil")
    assert_eq(seenRes, nil, "nil result preserved")
    assert_eq(seenErr, nil, "err is nil")
end)

test("argument validation rejects non-function work", function()
    local env = newEnv()
    local ok = pcall(function()
        env.ns.Schedule("not a function")
    end)
    assert_false(ok, "non-function work raises error")
end)

io.write(string.format("\nSummary: %d passed, %d failed\n", passed, failed))
if failed > 0 then
    os.exit(1)
end

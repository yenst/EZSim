-- Real CPU time, synthetic 144 Hz frames. No sleep or client rendering.
local scheduler={}
function scheduler:SetScript(k,v) self[k]=v end
function scheduler:RegisterEvent() end
function scheduler:UnregisterEvent() end
function CreateFrame() return scheduler end
function debugprofilestop() return os.clock()*1000 end
local ns=dofile("tests/load.lua")
local profile=ns.Profile(false,"raid","Undead")
local items={}
for _,id in ipairs({11815,23041,13098,19384,11684,9449,12592,272435,13965,18879}) do
    for _,v in ipairs(ns.Candidates(profile,"item:"..id)) do items[#items+1]=v end
end
local result,times=nil,{}
ns.Schedule(function()
    return ns.Run(profile,"bags",items,500,function() end)
end,function(r,err) result=assert(r,err) end)
while scheduler.OnUpdate do
    local start=debugprofilestop()
    scheduler:OnUpdate(1/144)
    times[#times+1]=debugprofilestop()-start
end
assert(#result.rows==#items)
table.sort(times)
print(("%d swaps, %d slices at simulated 144 Hz, p95 %.3f ms, max %.3f ms"):format(
    #items,#times,times[math.ceil(#times*.95)],times[#times]))

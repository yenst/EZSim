local ns=dofile("tests/load.lua")
local c=ns.Profile(false,"raid","Undead")
c.gear[14]=ns.Parse("item:11815")
local s=ns.Build(c)
local fight=ns.Fight
fight(s,1)
collectgarbage("collect")
collectgarbage("stop")
for i=1,20 do fight(s,i*104729) end
local start=os.clock()
local heap=collectgarbage("count")
for i=1,2000 do fight(s,i*104729) end
local growth=collectgarbage("count")-heap
local ms=(os.clock()-start)*50
collectgarbage("restart")
print(("100 fights %.2f ms, %.2f KiB heap growth in 2000 fights"):format(ms,growth))
assert(growth<1,"hot loop allocations")
if arg[1]=="--strict" then assert(ms<=15,"timing above reference budget") end

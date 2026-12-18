# EZSim development

Keep the addon compatible with Lua 5.1 and WoW Forever interface 16001.
Use the private addon namespace. Keep Core and Specs independent of WoW frames.
Put manual data corrections in Data/CustomEffects.lua, outside the generated tables.
Keep work user-triggered, checkpoint between fights, and detach OnUpdate during combat and idle time.

Run the commands in README.md before packaging. Report parity and timing misses separately from the functional tests. Keep benchmark results distinct from client FPS.

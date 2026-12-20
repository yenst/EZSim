# EZSim development

Keep the addon compatible with Lua 5.1 and WoW Forever interface 16001.
Use the private addon namespace. Keep Core and Specs independent of WoW frames.
Put manual data corrections in Data/CustomEffects.lua, outside the generated tables.
Keep work user-triggered, checkpoint between fights, and detach OnUpdate during combat and idle time.

For rotation changes, check the live WoWSims Forever Rotation tab and the corresponding ui/specs presets and APL on GitHub. Compare the configurable defaults with the raw APL before choosing the addon default.

Run the commands in README.md before packaging. Report parity and timing misses separately from the functional tests. Keep benchmark results distinct from client FPS.

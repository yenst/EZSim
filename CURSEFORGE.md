<!-- Copy the summary into CurseForge’s Summary field and the text below Description into the Markdown editor. -->

## Summary

Sim your level 60 DPS in WoW Forever. Check drops before you loot them, scan your bags for upgrades, and see how much each buff and consumable adds.

## Description

**Would that trinket be an upgrade for your off-spec?** Open its link in chat and click **Sim drop** below the tooltip. EZSim compares it against both trinket slots and shows the estimated DPS change for each swap. You can do this before the item ever reaches your bags.

EZSim runs entirely in game on **WoW Forever**. No character export or external app required.

Live sims and profile saves require **level 60**. On a lower-level alt, select a saved level 60 profile from Loadout.

**Playing a Rogue?** Choose **General → Rotation → Subtlety Death Mark** or **Death Mark with Slice** to use your current gear and talents. If you haven’t learned Death Mark, try **Presets → Full builds → Subtlety Death Mark · BiS**. You can also load the 14/6/31 talent preset and keep your gear. Auto uses Slice and Dice with 3/3 Improved Slice and Dice.

### Run your first level 60 sim

Click the **owl icon** on the minimap or type `/ezs` or `/ezsim` to open or close EZSim. If you use a minimap button collector, look for the owl in its menu.

1. Choose **Live** on **General**. If your class has multiple roles, choose a **Damage model** above Rotation. This keeps your current gear and talent choices.
2. Pick **Raid**, **Party** or **Self**. Hover each preset to see what it includes. Toggle **Consumables** separately and choose a target under **Encounter** on the right.
3. Select one or more reports and press **Run sim**.

The window stays the same size across tabs and simulations. Scroll long reports with the mouse wheel or use **Prev** and **Next**. Click **–** to minimize the window and keep playing. The sim pauses during combat and resumes afterward. Choose **Eco** for lighter background work, **Balanced** for everyday use or **Fast** for a quicker result.

Resave older profiles on the original character to include profession bonuses. Some procs and summons use average damage estimates.

**Quick drop check** — Type `/ezs` followed by a space, Shift-click an item to insert its link, then press Enter. EZSim compares it against your selected loadout. The longer `/ezsim` command works the same way.

You can also click the owl beside a Blizzard **Need / Greed** popup to check a drop. You still choose your roll, and the timer keeps running while you compare.

### Try gear and talents

Choose **Presets** on **General** or **Gear & talents**. Click **Full builds** for gear, talents, rotation and supported class settings together, or use **Talents only** or **Gear only**. All 14 damage models have presets. EZSim includes 44 WoWSims builds, 40 talent presets and 60 gear sets, plus two EZSim combinations for Feral Cat. Buffs and encounter settings stay the same for the comparison.

Open **Gear & talents** to edit a temporary copy of Live or a saved profile. Click a slot and switch between **All gear** and **In bags** on the right. Your character stays visible on the left. Search by name, ID, type, boss or zone. **Phase 1** is the default. Choose **All phases** to include items with unknown availability.

Click an item to try it. For gear with random stats, choose a suffix. Compatible enchants carry over unless you turn off **Keep enchant**. Check several items and press **Sim selected** to compare them in that exact position. On **In bags**, press **Sim bags** to rank all eligible items in the slot with their own enchants and suffixes. You can also drop an item on a slot, Shift-click a link while the picker is open, or paste an item ID.

Left-click a talent to add a point and right-click to refund one. Click **Done** to return to General and keep your edits. **Run sim** compares the combined changes with the original setup. **Reset all** restores it. No items are equipped or talent points spent. Saving a profile still captures your actual live character.

### What’s giving you DPS?

- **Damage** breaks down your DPS by ability, auto-attack and proc.
- **Buff gains** shows how much you’d lose without each raid effect or party buff group.
- **Consumable gains** lets you compare the value of food, flasks, elixirs and other consumables for your build.
- **Bag upgrades** checks one swap at a time, including both ring and trinket slots. Hover a swap to see which crafted, dungeon, PvP or raid bonuses you gain or lose. Choose the matching creature type in Encounter for conditional damage.

Each gain is measured by removing one effect while keeping the others active. Buffs can amplify each other, so use the category total to see what the whole group adds.

On **Results**, press **Resim** to repeat the same setup with fresh rolls. If you’ve changed gear or picked up new items, use **Run sim** on General.

### Save a build for later

Playing Protection tonight but collecting Retribution gear? While geared and specced for Ret, click the save icon beside **Loadout** and give the profile a name. You can select it later on any character on the same account.

Profiles remember gear, enchants, talents, race and damage model. Bag scans always use the bags of the character you’re playing.

### Supported classes

EZSim includes **14 damage models** across all nine classes.

- **Druid** — Balance, Feral Cat, Feral Bear
- **Paladin** — Retribution, Protection
- **Shaman** — Elemental, Enhancement
- **Warrior** — DPS, Protection
- **Hunter, Mage, Priest, Rogue and Warlock** — one DPS model each

### How to read the numbers

EZSim is in **alpha**. It estimates single-target DPS over three-minute fights. Tank builds report damage only. Healing, threat and survivability aren’t simulated.

EZSim checks 40 distinct reference profiles, 258 tier builds and 2,464 gear swaps against WoWSims Forever. Additional checks cover 60 Warrior builds and 59 weapon and trinket cases. The profile checks include Wrack, Destruction and both Demonic Brand Warlock builds. The 5% target applies to total DPS. Small upgrade estimates can still point the wrong way. Resave older Warrior profiles to capture learned Heroic Strike and Revenge ranks.

**Too close to call** means random variation could explain the difference. The ± range measures that variation. Simplified rotations, pets, talents and item effects can also shift the result, even when the range is narrow. Double-check close or expensive upgrades before spending gold or loot priority.

Based on [WoWSims Forever](https://github.com/wowsims/forever). Found a missing effect or a surprising result? [Report it on GitHub](https://github.com/yenst/EZSim/issues) with your spec, item link and sim settings.

<p align="center"><img src="assets/ezsim-owl-side.png" width="128" alt="EZSim great horned owl"></p>

# EZSim

An experimental, on-demand DPS estimator for leveling characters and gear simulator at level 60 on WoW Forever (interface 16001). Runs locally in Lua 5.1.

**Level 60 accuracy** — The 5% target is tested on 34 individual WoWSims reference profiles. This covers one representative build per new model with and without raid buffs, plus eight Retribution cases. Gear swaps can exceed 5% even when the baseline passes. The 95% interval describes random sampling noise only. Model errors can be larger.

## Leveling

At levels 1–59 select **Live** and press **Run sim**. The leveling model estimates a 20-second pull against a same-level enemy. **Resim** reads your character again. Use the same buffs and form when comparing scores before and after equipping an item. Druids use their current form. Shamans can switch between Elemental and Enhancement in the header.

The score uses current weapon damage and speed, crit, available school bonuses, selected talents and trained ranks of a limited set of attacks. It assumes full starting mana, approximate resource use, hit chances and physical mitigation. Temporary stat buffs can affect the entire estimate. Pets, item procs and many rotational abilities are excluded. Each run samples 500 short fights. The confidence interval measures random variation. Leveling accuracy has not been validated against combat logs.

All leveling classes use the shared combat event loop. Rogues and Feral Cats use the same rotation functions as their level 60 models, and Hunter shares shot scaling. Other leveling priorities remain simplified. Backstab and Shred assume access to the target’s back.

### Rogue finishers

Click the Rogue label on General to switch between **SnD** and **Evis**. The first maintains Slice and Dice when trained. It spends available points when the buff has expired and more than six seconds remain. Remaining points can go to Eviscerate. The second saves all points for Eviscerate. Results show Slice and Dice uptime, with its haste included in both weapons’ damage. A short pull may end before a second finisher.

Leveling defaults to SnD. Level 60 defaults to Evis, matching the pinned test rotation. The two preferences are remembered separately per character. The 5% reference check covers only the default level 60 setting. Poisons are not modeled.

Use **Bag upgrades**, a linked drop or a saved profile at any level. A saved leveling profile freezes the level, form, gear, trained ranks and sheet stats, including temporary buffs. Save it again after leveling. Equipment comparisons estimate differences in weapon damage, static stats, supported enchants, suffixes and sets. Stat conversions and equip restrictions are approximate. Unknown equipped slots remain in the sheet baseline and cannot be replaced in a comparison.

**Self** uses the captured sheet. **Party** adds Battle Shout and Arcane Intellect. **Raid** adds Might and Mark of the Wild as well. **Consumables** uses selected level-appropriate elixirs or scrolls. Gains measure only the simulated additions. Recognized active effects are skipped when the aura API is available. Start unbuffed for the clearest comparison. Encounter settings apply supported conditional gear stats. Speed and monitoring work as at level 60.

## Level 60 damage models

EZSim covers the 14 Alpha simulations in [WoWSims Forever](https://github.com/wowsims/forever/tree/452df3a/ui/sim/player/specs). All report single-target DPS only. The four healer gear planners have no damage rotation to port.

- Paladin — Retribution, Protection
- Druid — Balance, Feral Cat, Feral Bear
- Shaman — Elemental, Enhancement
- Warrior — DPS Warrior, Prot Warrior
- Hunter, Mage, DPS Priest, Rogue and Warlock each have one model.

On **General**, click the spec name beside EZSim to cycle through the selected character’s damage models. The first listed model is the default. Choose manually when switching roles. Live and each saved loadout remember separate choices per character. Saving captures the Live model with the gear and talents. Older Paladin profiles default to Retribution.

The new models use simplified Lua rotations and selected talent and spell effects. They omit many upstream priorities, cooldowns and interactions. Each model has a fixed consumable list. Potion timing, proc uptime and pets are approximate. Hunters require a bow, gun or crossbow. Bear and Protection Warrior include estimated rage from boss attacks. No threat or survival metrics are simulated. Avoid using these experimental rankings to make loot decisions.

## In game

Click the owl on the minimap or in the addon compartment, or type **/ezs** or **/ezsim**. The **General** tab holds your loadout, buff preset, consumables and encounter settings. Choose **Raid**, **Party** or **Self** for buffs and target debuffs. Use the flask to toggle **Consumables** independently for the model’s food, flask and other effects listed in `Data/CustomEffects.lua`. For raid buffs alone, choose Raid and uncheck Consumables. For consumables alone, choose Self and check Consumables.

Settings are saved per character. On first load, Consumables starts on for Raid and off for Party or Self. Changing presets after that keeps your choice. Switching to **Results** reopens the last completed run without starting a simulation. Changing profiles or settings clears reusable comparisons and marks that last run **Previous**. **Next** shows the setup for your next action. Hover the result label beside the DPS to review the setup used. Only the latest result is kept during the session.

Choose one or more **Reports** and press **Run sim**. Damage starts selected. Each character remembers its choices. Unavailable reports are skipped and return when you restore their settings. The selected reports share one baseline of 500 fights of 180 seconds. Switch between completed reports on **Results** without rerunning anything.

- **Damage** shows DPS by source.
- **Buff gains** measures the model’s Raid effects or three groups for Party. Self has no external buffs.
- **Consumable gains** measures the selected model’s consumables when Consumables is enabled.
- Each row shows the DPS change from including one effect while keeping everything else active. The total above the gain rows compares the whole category on and off. Effects interact, so the rows and category totals can overlap. The ± values estimate 95% confidence intervals from paired fights.
- **Bag upgrades** tests single swaps, including both ring and trinket positions. Hover rows for set changes. Gold deltas overlap zero at the displayed confidence level.
- For an immediate comparison independent of the report selections, drop or paste an item, Shift-click it with the panel open, or use **/ezsim** followed by its link.
- Click **–** to keep a small status strip. Click **+** or use **/ezsim** to restore. Closing the window also leaves the job running. Combat pauses it. Gear and talent changes cancel stale Live work.
- Assign **Quick-sim hovered item** in Key Bindings for an explicit 100-fight comparison. Normal hover reads cached results only.

**Resim** on Results repeats the displayed loadout, encounter, buffs, reports and original item candidates with fresh rolls. The current report stays selected. For changed gear, settings or newly looted items, use **Run sim** on General.

### Speed and monitoring

On **General**, choose a speed for this character. All three use the same fight count and seeds. Each mode limits how much of the previous frame time the simulator aims to use.

| Speed | Frame budget | Maximum target |
| --- | ---: | ---: |
| Eco (leaf) | 3% | 0.50 ms |
| Balanced (gauge, default) | 6.5% | 0.95 ms |
| Fast (lightning) | 15% | 2.00 ms |

Click the **pulse** icon to enable timing for future runs. The progress bar shows average simulation milliseconds per active frame. Hover the pulse for the last measured run’s total, average and peak time, plus current addon memory when the client supports it. Hover the Results summary for that result’s timings. Measurements exclude paused frames and rendering. Memory is refreshed only on hover.

The scan runs in the game thread. The scheduler checks between fights and bag slots. One fight, garbage collection or UI work can overshoot. No simulation OnUpdate runs while idle or paused. Actual client FPS remains unverified.

## Profiles

Click the save icon beside the loadout on **General**, type a profile name (up to 24 characters) and press Enter or **Save**. Saving captures your currently equipped gear, enchants and talent ranks, even while a different profile is selected. Reusing an existing name requires **Replace** confirmation.

Open the **Loadout** dropdown on **General** to switch between **Live** and your named profiles. Select a profile and reopen the picker to rename or delete it. Hover a profile to check its weapon, item count and captured talent points. Saved profiles are shared across characters on the same WoW account. The picker lists your own profiles first and shows each character and realm. Profile names are unique per character. Each character keeps its own selection and settings. Renaming or deleting a profile affects the shared copy.

Log into each character once to import its existing profiles. An older single snapshot migrates to **Profile 1**. To add an alt without saved profiles, save its loadout while playing that alt. These are snapshots and stay unchanged until you replace them.

Use a profile for drop comparisons, bag scans, damage or gain simulations while playing another spec or character. The simulation uses the saved character’s race, equipment and talents. Bag scans check the logged-in character’s bags. Buffs, consumables and encounter settings stay adjustable.

## Encounter settings

Click **Encounter** on **General** to expand the checkboxes. Check a creature type and optionally a family. Click a checked option again to clear it. A family supplies its default type unless you explicitly choose one, so you can also simulate an Undead Troll. Old Undead / Demon settings migrate to Undead. Both targets enable Exorcism.

Combine terrain flags with water and either day or night. Only environment options with modeled effects are shown. Seasonal shield effects, zone-specific flasks, desert and cavern effects are outside the current model. A selection only changes DPS if a supported effect applies. **Done** collapses the panel and **Reset** clears all encounter choices. Hover the skull to review active settings.

## Check a drop

- Open an item link in chat and click **Sim drop** below the item tooltip.
- In Key Bindings under AddOns, bind **Compare hovered drop**. Hover loot or a roll item and press the key, even with EZSim closed. No key is assigned by default.
- The comparison uses the linked item as shown, including its enchant, against the selected live or saved gear. It tests both slots for rings and trinkets when eligible. **Too close to call** means the estimate cannot confidently distinguish an upgrade from no gain. Gear coverage and the model's accuracy limits still apply.

## Appearance

EZSim uses the EllesmereUI skin when enabled, including its font, window, buttons and accent. Standalone mode uses charcoal panels and gold highlights. The great horned owl icon and control glyphs can be rebuilt with `python3 tools/icons.py` using librsvg and ImageMagick 7. Ability and item thumbnails come from the game client.

## Install

Extract the packaged EZSim directory into the Forever Interface/AddOns directory. For local development, run `bash tools/install.sh "/path/to/Interface/AddOns"` to symlink this checkout. The installer will not replace an existing addon. Reload the interface after installation.

## Scope

Forever talents are matched by definition ID across client languages. The legacy fallback uses English talent names. The model assumes a stationary level 63 target and attacks from behind. Buff presets, mana regeneration, consumables, rotation, proc triggers and cooldowns are approximate. Holy Shock lacks the reference weapon-swap rotation. Special items, set bonuses, librams, racials and temporary imbues have partial coverage. Some database items contribute only base stats. Recognized link suffixes use the base item’s stat budget. Scaling variants and some equip restrictions remain unresolved. Unsupported bag items are skipped. The Argent Dawn Commission counts as a unique trinket with no combat stats. Unknown equipped items are reported in chat and excluded along with swaps that replace them. A supported main-hand weapon is required.

The [plan](PLAN.md) records design targets and earlier benchmark estimates. Run the tests below to measure this implementation.

## Development

From the repository root, use Lua 5.1 and Python 3.

```sh
python3 tools/harvest.py /path/to/wowsims/forever
lua5.1 tests/run_all.lua
lua5.1 tests/test_parity.lua
lua5.1 tests/model_comparison.lua
lua5.1 tests/test_perf.lua --strict
python3 tools/package.py
```

The general suite covers the engine, mocked client, scheduler and timing reports. The two comparison scripts check every reference independently. Add `--strict` to either comparison for the original 2% diagnostic. The separate throughput goal is 100 fights in 15 ms. Packaging checks Lua syntax, binding XML and ZIP contents.

### Independent gear comparison

The optional sweep needs Go and generated protobuf bindings in the pinned Forever checkout. The Go overlay collects the upstream test requests, damage by ability, cast counts and resources without changing upstream source files. Keep the output directory outside the addon.

```sh
root=/path/to/wowsims/forever
out=$(mktemp -d)
python3 tools/reference.py "$root" "$out"
lua5.1 tools/swaps.lua | python3 tools/swap_inputs.py "$out" > "$out/inputs"
runner="$PWD/tools/swaps.go"
(cd "$root" && go run -tags=with_db "$runner" < "$out/inputs" > "$out/swaps.tsv")
lua5.1 tools/swaps.lua "$out/swaps.tsv"
```

The sample uses 160 evenly spaced eligible item IDs per model, the first available slot and no new enchant. Each comparison uses the unbuffed profile. The Lua quick comparison runs 100 fights. WoWSims uses its test settings of 20 fights. The report separates absolute DPS error from the direction of changes of at least 5% in WoWSims. Most sampled items are downgrades, so upgrades are counted separately.

On the pinned revision, 2,103 of 2,240 swaps were within 5% absolute DPS. The worst miss was 9.6% for Protection Paladin replacing a shield with item 22319. All 619 reference changes of at least 5% had the same direction, including 31 upgrades. This sample excludes close calls from the direction score. The combat models were iterated using these examples, so this is a regression check and cannot establish accuracy for unseen builds.

Data and reference fixtures derive from [WoWSims Forever](https://github.com/wowsims/forever) under the [upstream MIT license](LICENSE-WoWSims). Data/Meta.lua pins the revision and hashes of custom effect sources. Review changes reported by the harvester against Data/CustomEffects.lua.

## Releases

Update the version in EZSim.toc and the release notes in CHANGELOG.md. Push the commit to main, then push a matching tag such as `v0.9.5`. The Release workflow runs the test workflow before BigWigs packages the addon for GitHub and CurseForge project 1884164. The repository secret `CF_API_KEY` is used only in the release job. Keep the upstream checkout revision in test.yml aligned with Data/Meta.lua.

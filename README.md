<p align="center"><img src="assets/ezsim-owl-side.png" width="128" alt="EZSim great horned owl"></p>

# EZSim

An experimental, on-demand level 60 DPS and gear simulator on WoW Forever (interface 16001). Runs locally in Lua 5.1.

**Level 60 accuracy** — The reference is [WoWSims Forever 46742a71](https://github.com/wowsims/forever/commit/46742a71b2bac3092d252ede0d7c838b494cc514). We check a 5% total DPS target against 392 long single-target cases across all 14 damage models, 258 tier builds and 2,464 single-item swaps. Focused comparisons cover 60 Warrior cases, 16 Mage cases, 93 item cases and 18 additional Paladin and Warlock setups. These checks overlap. Passing them does not establish accuracy on unseen builds or guarantee a small upgrade has the right sign. The 95% interval describes random sampling noise only.

Live sims and profile saves require level 60. On an alt, choose a saved level 60 profile to compare gear. Older low-level profiles remain in saved data and are hidden from the picker.

**Tier sets** — Drop and bag comparisons recalculate T0, T0.5 and T1 bonuses across all 36 Forever class sets. Hover a swap to see which bonuses it adds or removes. Choose the matching creature type in Encounter for conditional T1 damage. Some procs and cooldowns use average uptime. Bonuses to abilities outside the simulated rotation can show zero gain. Healing, threat and survival are outside the DPS score.

**Other gear** — Gear comparisons include Devilsaur hit, crafted and PvP sets, weapon damage enchants, scopes, extra attacks and selected summoned guardians. Live scans check known faction restrictions, off-hand eligibility and unique-equipped groups. Choose Demon in Encounter for Right Tusk of Umbrinoth and the extra melee power from Quel'Shalla. Matron's Call can summon a whelpling from eligible helpful casts. Tailoring, Leatherworking and Blacksmithing affect profession bonuses. Goblin Sapper Charge requires Engineering 205. Missing profession data disables those effects.

**Feral Cat** — Shifting Power uses mana alongside energy. Innervate, returning to Cat Form and melee Clearcasting are modeled. Adaptive Cat uses Claw when the build lacks Shredding Attacks.

**Book ranks** — Live scans check 14 learned upgrades. These cover Warrior Revenge, Heroic Strike and Battle Shout, Druid Ferocious Bite and Starfire, Rogue Backstab and Eviscerate, Hunter Serpent Sting and Aspect of the Hawk, Mage Frostbolt, Arcane Missiles and Fireball, and Shaman Flame Shock and Strength of Earth Totem. Replace older profiles on their original characters to capture these ranks, professions and Hunter pet state.

## Rotations and presets

In **/ezs → General**, choose your character and damage model. **Rotation** changes the priority used with your current gear and talents. Hover a disabled choice to see which talent or weapon it needs. If an item swap or talent change makes a selection unavailable, the simulator falls back to Auto.

Open **Presets** from **General** or **Gear & talents**. Click a row to apply it to a temporary copy of Live or your selected level 60 profile. You can still change individual slots and ranks before pressing **Run sim**.

| Picker | What changes |
|---|---|
| Full builds | Gear, enchants, talent ranks, rotation and supported class choices such as Hunter pets, Warlock demons, sacrifices and shards, or an Enhancement imbue |
| Talents only | The 51 talent points. Your gear and rotation selection stay in place. |
| Gear only | Combat items, random suffixes and enchants. Your talents and rotation selection stay in place. |

The [WoWSims Forever presets](https://github.com/wowsims/forever/tree/30d602ae319d20f5af5ba4a708874035738d548d/ui/specs) provide 44 full builds, 40 talent presets and 60 gear sets. EZSim also pairs the separate Feral Cat and Hybrid sets with their matching talents and Adaptive Cat priority. Both sides of a comparison use your character's race, professions, learned book ranks, buff and consumable settings, and encounter. WoWSims stat weights, custom action lists, mid-fight gear swaps and individual configurable switches are outside these presets.

While editing, changes to rotation, demon, shard and imbue settings apply to the simulation copy. **Reset all** restores the original setup. Switching profiles or changing your actual Live gear or talents clears the corresponding edits. The addon never equips a preset or spends talent points.

### Rogue example

**General → Rotation → Subtlety Death Mark** requires Death Mark and skips Slice and Dice. **Death Mark with Slice** maintains it. To try the spec without having the talent, load **Presets → Full builds → Subtlety Death Mark · Pre-raid** or **BiS**. Both use the 13/7/31 no-Slice build. To test 14/6/31 on your own gear, select **Talents only → Death Mark with Slice**, then choose **Auto** or **Death Mark with Slice** on General.

The [Rogue Rotation tab](https://www.wowsims.com/forever/rogue/dps/) has Configurable and Direct APL. EZSim adds named shortcuts for the [Rogue builds](https://github.com/wowsims/forever/blob/30d602ae319d20f5af5ba4a708874035738d548d/ui/specs/rogue/dps/presets.ts).

| Rotation | Builder or requirement | Slice and Dice |
|---|---|---|
| Auto, Configurable | Mutilate with the talent and two daggers, otherwise Hemorrhage if learned, then Sinister Strike | With 3/3 Improved Slice and Dice |
| Mutilate | Mutilate talent and two daggers | With 3/3 |
| Combat Venom, Combat Sinister Strike | Sinister Strike. Venom requires its talent. | With 3/3 |
| Combat Backstab | Backstab with a main-hand dagger | On |
| Subtlety Death Mark, Death Mark with Slice | Death Mark talent with Hemorrhage if learned | Off, on respectively |
| Hemo Seal Fate | Hemorrhage and Seal Fate talents | With 3/3 |
| Direct APL | Same builder selection as Configurable | Off |

These are single-target estimates of the [Rogue priority list](https://github.com/wowsims/forever/blob/30d602ae319d20f5af5ba4a708874035738d548d/ui/specs/rogue/dps/apls/default.apl.json). Death Mark estimates bleed overlap and counts extra white swings. Windfury hits are excluded. Energy pooling, stealth sequences, cooldowns and talent effects remain approximate. With consumables enabled, Combat Sinister Strike, Backstab and Death Mark builds use Deadly Poison on the main hand. Mutilate, Venom and Seal Fate use Instant Poison there. Both weapons receive Elemental Sharpening Stone. Consumables include Thistle Tea.

## Level 60 damage models

EZSim covers the 14 Alpha simulations in [WoWSims Forever](https://github.com/wowsims/forever/tree/master/ui/specs). All report single-target DPS only. The four healer gear planners have no damage rotation to port.

- Paladin — Retribution, Protection
- Druid — Balance, Feral Cat, Feral Bear
- Shaman — Elemental, Enhancement
- Warrior — DPS Warrior, Prot Warrior
- Hunter, Mage, DPS Priest, Rogue and Warlock each have one model.

### Rotation coverage

The [live Rotation tabs](https://www.wowsims.com/forever/) separate saved rotations from build configurations. The December 2026 check covered 34 named rotation entries, including the Configurable and Simple presets that use shared action lists. EZSim models their default priorities. Use **General → Rotation** to override Auto on the six models with multiple choices. Auto shows the priority selected for the equipped setup. It follows your talents and weapon, so it can pick a different rotation from the WoWSims Auto setting for Hunter, Mage, Warlock and DPS Warrior. Hover over the rotation or a menu option to see which abilities it uses. For Retribution, the menu and the Damage results show the seals for that loadout. Switching models preserves each selection. Outside a temporary edit, Live and saved profiles remember separate choices. An unavailable talent or weapon can disable a choice. If a saved choice becomes unavailable the panel shows the fallback. Other models display their single rotation.

| Model | WoWSims rotations | EZSim coverage |
|---|---|---|
| Balance, Feral Cat, Feral Bear | Default, Adaptive Cat, Adaptive Bear respectively | One simplified priority per form |
| Hunter | Simple, Melee Weave (Max and Normal), Clean Weave, Turret (base, Multi-Shot and Hawks), Melee | Auto and Simple use Max weave. All seven playstyles are selectable. Travel time and hawk swings are estimates. Multi-Shot takes priority when Raptor Strike is ready and shares a cooldown with Aimed Shot. |
| Mage | Arcane, Arcane Fire, FFB, Fire, Frost | Auto follows the dominant tree. Arcane Fire and Frostfire Bolt (FFB) are explicit options. Proc timing and mana use are approximate. |
| Retribution | Simple, Default, Unsealed Wrath SoR/SoF, Holy Shock | Auto and Simple follow talents. Without Seal of Command the sim keeps Righteousness up, and with Holy Shock it skips the seal twist. Select the Righteousness/Fury twist to use it. Both options require their respective talents. |
| Protection Paladin, Elemental, Enhancement | Default for each | One priority per model |
| [DPS Priest](https://www.wowsims.com/forever/priest/dps/) | Default | Shadow build, Standard talents. Smite appears under stat weights. |
| Rogue | Configurable, Direct APL | Includes the six named build priorities and Death Mark with Slice. |
| Warlock | Demo (Fire Brand), Demo (Shadow Brand), Destro, Aff (Wrack) | Auto follows talents. EZSim adds Destro (Pet) and the legacy SM/Ruin. Overrides also select the matching demon and weapon stone. |
| DPS Warrior | Simple, Fury, Arms | Simple defaults to Fury. Heroic Strike queues at 35 rage for Fury and 80 for Arms before Execute. Arms stays in Battle Stance, skips Whirlwind and prioritizes Improved Slam at 30 rage or more during Execute. EZSim retains the legacy Fury 2H choice with a 70-rage threshold. |
| Protection Warrior | Generic | One simplified priority |

**Warrior Auto** selects Arms with Mortal Strike and Fury with Bloodthirst. With neither talent, a two-handed weapon selects Arms. WoWSims Auto selects Arms for any two-hander. EZSim follows the [Simple Fury preset](https://github.com/wowsims/forever/blob/46742a71/ui/specs/warrior/dps/spec.ts) for Bloodthirst builds so a weapon comparison keeps the same Fury priority.

**Hunter and Enhancement** — Hunter scans save pet presence and family where available. A present pet is assumed to attack for the whole fight. The estimate covers its main attacks and uses the Cat and Raptor attack mix for unknown families. The Enhancement panel on General lets you choose Windfury, Flametongue, Frostbrand, Rockbiter or no main-hand imbue. Windfury is the preset default. Windfury Totem is a separate effect.

**Warlock settings** are at the bottom of **General → Rotation**. Click Demon or Sacrifice to cycle through Auto, Imp, Succubus, Voidwalker, Felhunter and None. Set the starting Soul Shards with – and + (0–32, default 32). Live and each saved profile remember these settings separately. Hover over the rotation for the resolved setup.

On Auto, Warlocks with Incinerate and no Wrack use Destruction with Major Firestone and a Soul Fire precast if a shard is available. Auto and Destro assume a Succubus sacrifice when Demonic Sacrifice is learned. Touch of Fire adds 15% Fire damage and removes Succubus attacks and Lash of Pain. Choose **Destro (Pet)** to lock in the Succubus without the buff. This is also the default without the talent.

Warlocks with Wrack channel between DoT refreshes. Wrack and legacy SM/Ruin assume an Imp sacrifice for 15% more Shadow damage when Demonic Sacrifice is learned. With Demonic Pact they keep a Succubus active as well. Without sacrifice they use a Succubus. The model uses a stationary target and averages Orc Blood Fury for Wrack. Drain channels and arbitrary custom rotations remain outside the model.

Auto infers the demon and sacrifice from the build and talents. EZSim does not read the summoned demon, sacrifice aura or bag shard count from the client. Without Demonic Pact, a sacrifice removes the active demon. With Pact, only a different demon can stay active. The last explicit choice wins a conflict. Soul Link, Master Demonologist and Demonic Knowledge require an active demon. Improved Sayaad boosts Lash of Pain whenever the Succubus is active.

For Demonic Brand builds without Wrack or Incinerate, Improved Imp selects Fire Brand with an Imp and Major Firestone. Otherwise Auto selects Shadow Brand with a Succubus and Major Spellstone. Pet specials consume mana and can benefit from Demonic Energies on Life Tap. Soul Fire and Shadowburn consume shards, with Decimation waivers and Shadow and Flame refunds. Pet movement and raid mana returns remain approximate.

Choose a **Damage model** on **General** to switch roles. Classes with one model show it as a label. The model determines which combat rules and rotations EZSim uses. Talent points alone cannot distinguish every role, such as Feral Cat and Feral Bear. Changing the model keeps your simulated gear and talent edits. Live and each saved loadout remember separate choices per character. Saving captures the Live model with the gear and talents. Older Paladin profiles default to Retribution.

The Lua rotations simplify upstream priorities, cooldowns and interactions. Potion timing, proc uptime and pets are approximate. Hunters require a bow, gun or crossbow. Tanks include estimated incoming attacks. The score covers damage alone. EZSim uses the equipped weapon throughout, including Holy Shock. Review small differences carefully before making loot decisions.

## In game

Click the owl on the minimap or in the addon compartment, or type **/ezs** or **/ezsim**. **General**, **Gear & talents**, and **Results** share one 936 × 514 window in UI units. EZSim scales it down on smaller screens. **General** shows simulation settings on the left and **Encounter** on the right. Choose **Raid**, **Party** or **Self** for buffs and target debuffs. Use the flask to toggle **Consumables** independently for the model’s food, flask and other effects listed in `Data/CustomEffects.lua`. For raid buffs alone, choose Raid and uncheck Consumables. For consumables alone, choose Self and check Consumables.

Settings are saved per character. On first load, Consumables starts on for Raid and off for Party or Self. Changing presets after that keeps your choice. Switching to **Results** reopens the last completed run without starting a simulation. Changing profiles or settings clears reusable comparisons and marks that last run **Previous**. **Run summary** shows the model and setup used for that result. Hover it for details. **Next comparison** shows the active loadout for new items. Scroll the report or press **Prev** and **Next** to see more than 14 rows. Only the latest result is kept during the session.

Choose one or more **Reports** and press **Run sim**. Damage starts selected. Each character remembers its choices. Unavailable reports are skipped and return when you restore their settings. The selected reports share one baseline of 500 fights of 180 seconds. Switch between completed reports on **Results** without rerunning anything.

- **Damage** shows DPS by source.
- **Buff gains** measures the model’s Raid effects or three groups for Party. Self has no external buffs.
- **Consumable gains** measures the selected model’s consumables when Consumables is enabled.
- Each row shows the DPS change from including one effect while keeping everything else active. The total above the gain rows compares the whole category on and off. Effects interact, so the rows and category totals can overlap. The ± values estimate 95% confidence intervals from paired fights.
- **Bag upgrades** tests single swaps, including both ring and trinket positions. Hover rows for set changes. Gold deltas overlap zero at the displayed confidence level.
- For an immediate comparison independent of the report selections, drop or paste an item, Shift-click it with the panel open, or use **/ezsim** followed by its link.
- Click **–** to keep a small status strip. Click **+** or use **/ezsim** to restore. Closing the window also leaves the job running. Combat pauses it. Gear and talent changes cancel stale Live work.
- Assign **Quick-sim hovered item** in Key Bindings for an explicit 100-fight comparison. Normal hover reads cached results only.

**Resim** on Results repeats the displayed loadout, encounter, buffs, reports and original item candidates with fresh rolls. The current report stays selected. For changed gear, settings or newly looted items, start a new comparison from **General** or **Gear & talents**.

### Try gear and talents

Select **Live** or a saved level 60 profile on **General**, then click **Gear & talents**. The left side shows the character-sheet slots, your selected damage model and your live appearance or a saved character’s class icon. The right side opens with all three talent trees. The slot icons show the gear used for DPS. Shirt and tabard are cosmetic.

- **Find gear you don’t own.** Click a slot such as **Ring 2**. The right side switches to the slot picker. **All gear** lists compatible items from the bundled WoWSims Forever database. Search by English item name, ID, type, boss, zone or profession. Click **Item** to sort by name or **iLvl** to return to highest item level first.
- **Filter the list.** Set a minimum item level or click **Any quality** to cycle rarities. The catalog contains 6,270 supported base items across all slots and classes. **Phase 1** includes 5,475 of them. Switch to **All phases** to include the 795 with unknown availability, marked **?**. These filters only affect the catalog.
- **Try or compare.** Click a row to put that item into the simulation. Items marked **>** open a list of random suffixes. **Keep enchant** carries the slot’s enchant over when compatible. To rank alternatives, check items across searches and pages, then press **Sim selected**. The top checkbox selects or clears the visible page. Hover **Sim selected** to review your picks. Switching slots or leaving the picker clears the checks.
- **Compare your bags.** Select **In bags** to see the logged-in character’s items with their actual enchants and suffixes. Each tab keeps its own search. Switching tabs preserves your catalog picks. **Sim bags** ranks all eligible bag items in this slot, even those hidden by your search. If an item fails to load, use **Retry bags**. The sim waits for a complete list. Both slot reports include downgrades and close calls and keep the rest of the simulation setup fixed. A two-hander displaces the off hand. Click a current result row to try the swap in the editor.
- **Build a loadout.** Click an item in the picker, drop it on a slot, or paste its link or item ID and press Enter. Shift-clicks fill the selected slot while the picker is open. Close the picker to resume instant comparisons. Links retain their enchants and supported suffixes. A bare ID uses the base item. Choose a one-handed weapon before placing an off hand. Use **Empty slot** to test removing an optional item.
- **Move talent points.** Close the picker with **Back to talents** or click the active slot again. Left-click to add a point and right-click to refund one. Refund dependent talents first. The editor checks rank caps, prerequisites, five points per earlier tier and the 51-point limit. **Clear points** starts an empty build. You can run with unspent points. Talent edits affect supported abilities and Auto rotation choices. The damage model stays selected until you change it.
- **Compare all edits.** **Run sim** uses the reports and settings on General. Results show the edited DPS and the difference from the original setup using the same fight seeds. The ± value on the difference measures paired sampling noise. If the original lacks a required weapon, only the edited DPS is available. Drop checks and bag reports compare items against the edited setup.
- **Keep or undo edits.** Teal marks indicate changes. **Done** returns to General and keeps the edits active. Right-click a changed slot to restore it, or use **Reset gear**, **Reset talents** or **Reset all**. Switching profiles, replacing the source, changing real Live gear or talents, and reloading the UI clear temporary edits.

EZSim never equips items or spends talent points. **Save profile** always captures the actual live character. Sim edits stay in memory and leave the original profile’s gear and talents intact.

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

On **General**, use the **Encounter** panel on the right. Check a creature type and optionally a family. Click a checked option again to clear it. A family supplies its default type unless you explicitly choose one, so you can also simulate an Undead Troll. Old Undead / Demon settings migrate to Undead. Both targets enable Exorcism. Check **Mounted** for a mounted target, which takes double damage from Spearing Strike.

Combine terrain flags with water, a season and either day or night. Winged is an available family. Cavernous terrain and seasonal choices affect supported effects such as Bulwark of Lost Seasons. Zone-specific flasks and desert movement or invisibility effects are outside the DPS model. **Reset** clears all encounter choices. Hover the skull to review active settings.

## Check a drop

- Click the owl beside a Blizzard **Need / Greed** popup to compare supported gear against your selected loadout. You still choose your roll yourself. The roll timer keeps running, even if combat pauses the simulation.
- Open an item link in chat and click **Sim drop** below the item tooltip.
- In Key Bindings under AddOns, bind **Compare hovered drop**. Hover loot or a roll item and press the key, even with EZSim closed. No key is assigned by default.
- The comparison uses the linked item as shown, including its enchant, against the selected live or saved gear. It tests both slots for rings and trinkets when eligible. **Too close to call** means the estimate cannot confidently distinguish an upgrade from no gain. Gear coverage and the model's accuracy limits still apply.

## Appearance

With DaylightUI enabled, EZSim follows its window style, controls, font and accent. Its owl also appears beside supported items on Daylight loot cards. Clicking the owl compares the drop without rolling. EZSim uses the EllesmereUI skin when Daylight is absent, and charcoal panels with gold highlights when running alone.

The great horned owl icon and control glyphs can be rebuilt with `python3 tools/icons.py` using librsvg and ImageMagick 7. Ability and item thumbnails come from the game client.

## Install

Extract the packaged EZSim directory into the Forever Interface/AddOns directory. For local development, run `bash tools/install.sh "/path/to/Interface/AddOns"` to symlink this checkout. The installer will not replace an existing addon. Reload the interface after installation.

## Scope

Forever talents are matched by definition ID across client languages. The legacy fallback uses English talent names. The model assumes a stationary level 63 target and attacks from behind. Buff presets, mana regeneration, consumables, rotation, proc triggers and cooldowns are approximate. Mage assumes Mage Armor and Warlock assumes Curse of the Elements. The raid preset follows the test suite. A fresh WoWSims page can use different party buffs and consumables. Holy Shock lacks the reference weapon-swap rotation. Special items, set bonuses, librams, racials and temporary imbues have partial coverage. Some database items contribute only base stats. Recognized link suffixes use the base item’s stat budget. Scaling variants and some equip restrictions remain unresolved. Unsupported bag items are skipped. The Argent Dawn Commission counts as a unique trinket with no combat stats. Unknown equipped items are reported in chat and excluded along with swaps that replace them. A supported main-hand weapon is required.

The [plan](PLAN.md) records design targets and earlier benchmark estimates. Run the tests below to measure this implementation.

## Development

From the repository root, use Lua 5.1 and Python 3.

Keep the reference checkout in the ignored `.upstream/forever` folder. Clone once with `git clone https://github.com/wowsims/forever.git .upstream/forever`. To reproduce this audit use `git -C .upstream/forever checkout --detach 46742a71b2bac3092d252ede0d7c838b494cc514` in a clean checkout. For an update, fetch the new revision and review the changed Go sources, live Rotation tabs, presets and raw APLs before refreshing the fixtures.

The preset importer reads the live UI revision directly from Git objects. This includes the two P1 Realistic Retribution sets added after the combat reference. If that commit is missing, run `git -C .upstream/forever fetch --no-tags origin 30d602ae319d20f5af5ba4a708874035738d548d`. Leave the engine checkout at the reference revision above.

```sh
python3 tools/harvest.py .upstream/forever
python3 tools/build_presets.py .upstream/forever
lua5.1 tools/coverage.lua
lua5.1 tests/run_all.lua
lua5.1 tests/test_parity.lua
lua5.1 tests/test_warrior_reference.lua
lua5.1 tests/test_item_reference.lua
lua5.1 tests/test_mage_reference.lua
lua5.1 tests/test_long_profiles.lua
lua5.1 tests/test_wrack.lua
lua5.1 tests/test_destruction.lua
lua5.1 tests/test_demonology.lua
lua5.1 tests/model_comparison.lua
lua5.1 tools/sets.lua
lua5.1 tools/swaps.lua tests/swaps.tsv --strict
lua5.1 tests/test_perf.lua --strict
python3 tools/package.py
```

The general suite covers the engine, mocked client, scheduler and timing reports. Add `--strict` to `tests/test_parity.lua` or `tests/model_comparison.lua` for the original 2% diagnostic. The standard DPS comparisons use 5%. The separate CPU throughput goal is 100 fights in 20 ms. Frame timing uses a simulated 144 Hz workload. Neither benchmark measures client FPS. Packaging checks Lua syntax, binding XML and ZIP contents.

### Independent gear comparison

Rebuilding the frozen swap reference needs Go and generated protobuf bindings in the pinned Forever checkout. The Go overlay collects the upstream test requests, damage by ability, cast counts and resources without changing upstream source files. Keep the output directory outside the addon.

```sh
root=/path/to/wowsims/forever
out=$(mktemp -d)
python3 tools/reference.py "$root" "$out"
python3 tools/extra_reference.py "$root" "$out"
python3 tools/warrior_reference.py "$root" "$out"
python3 tools/item_reference.py "$root" "$out"
python3 tools/mage_reference.py "$root" "$out"
EZSIM_ITERATIONS=500 python3 tools/reference.py "$root" "$out/all500"
python3 tools/profiles.py "$root" "$out/all500" --freeze
python3 tools/profiles.py "$root" "$out/all500" > "$out/profiles.tsv"
python3 tools/profile_variants.py "$root" "$out/all500" hunter
python3 tools/profile_variants.py "$root" "$out/all500" rogue
python3 tools/profile_variants.py "$root" "$out/all500" races
python3 tools/sources.py "$root" "$out" > "$out/sources.tsv"
lua5.1 tools/swaps.lua --inputs | python3 tools/swap_inputs.py "$out" > "$out/inputs"
runner="$PWD/tools/swaps.go"
(cd "$root" && EZSIM_ITERATIONS=200 go run -tags=with_db "$runner" < "$out/inputs" > "$out/swaps.tsv")
lua5.1 tools/swaps.lua "$out/swaps.tsv" --strict
```

The long-profile check compares 500 fights per engine for each 180-second single-target request. Run `lua5.1 tests/test_long_profiles.lua --all` for the individual results. It flags 28 option differences. EZSim stays in Battle Stance on 24 Arms cases where the two Go stance settings produce identical results. Four Holy Shock cases use a weapon swap only in Go. The extra references include fixed-weapon checks. The matching script reads the selected consumable IDs, talents, gear and supported class options from each request.

The optional variant runs use the same 500-fight request format. The Hunter run covers 88 combinations of shot priorities, melee weaving, talents, buffs and weapons. The Rogue run checks the 12 UI builds on two races with no buffs, with the Go test consumables, and with the UI consumables. It uses the same Go raid buffs in both buffed cases. The race run replays each distinct build, rotation and buff combination across its supported races for 1,559 cases. These are additional Go simulations derived from the upstream requests. They overlap the original cases. Each run writes a `comparison.tsv` beside its traces.

The source report compares 500 Lua fights per unbuffed model with the Go trace. It groups ranks by spell name, splits weapon hands, combines Swift Judgement with Judgement of Fury under spell 20414 and excludes self-damage. Check both models’ grouping before interpreting a zero. Several item procs share a row in Lua. The report is diagnostic and does not change addon behavior.

The frozen sample contains 176 swaps per model. The Wrack build uses a two-handed staff, so seven incompatible off-hand swaps were replaced with evenly spaced eligible items from the new sample. Each swaps one item into the first eligible slot of an unbuffed profile, with no new enchant. The strict check runs 500 Lua fights per item against 200 Go fights and also reports the first 100 Lua fights. Without `--strict`, the tool runs only 100 fights. Run without `--inputs` to draw a new sample of 160 per model. This historical sample includes 42 combinations that live faction checks now exclude. The addon package excludes these fixtures.

CI requires every 500-fight swap estimate to land within 5% of Go total DPS. Both sample sizes must agree with Go on the direction of every change of at least 2%. In the 2,464 swaps at revision `46742a71`, 630 changed DPS by at least 5%, including 37 upgrades. Near ties can still point the wrong way. These examples guided development, so passing the checks cannot establish accuracy for unseen builds. The Cat raid fixture uses the empty Go consumable list. The Protection Paladin raid fixture matches the Go Demonic Rune selection. The in-game consumable preset also includes flasks, food and elixirs.

The targeted item checks include weapon skills, conditional procs, dodge, parry and melee, ranged and casting speed. They use 1,000 fights in each engine with fixed gear and no raid buffs. Run `lua5.1 tests/test_item_reference.lua --all` for individual results. The generator refreshes `tests/item_reference.tsv` from the saved Go requests and records the source revision.

The set comparison uses 258 progressive gear changes across 36 sets. Run `lua5.1 tools/sets.lua tests/sets.tsv --all` for individual results. At 126 modeled thresholds, the isolated check keeps item stats fixed and removes just the newly reached bonus in each engine. It divides the difference between the two gains by Go DPS before the bonus. Small gains can still have the wrong sign. See tools/sets.lua for fixture regeneration instructions.

### Checking effect coverage

After switching upstream revisions, run `python3 tools/coverage.py "$root"` with the same Go prerequisites as the swap sweep. This records the Go revision and registered effects in tests/registry.tsv. Run `lua5.1 tools/coverage.lua --list` and review the differences against tests/unmapped.tsv before updating the inventory. CI checks the revision, generated source hashes and inventory. The inventory includes defensive and utility effects, filtered items and some effects handled directly in rotations. A matching table entry alone cannot establish DPS parity.

Use `lua5.1 tools/coverage.lua --pending` to exclude reviewed defensive and utility effects from the work list. Each exclusion in `tests/non_damage.tsv` records a source location and reason for the pinned revision.

Data and reference fixtures derive from [WoWSims Forever](https://github.com/wowsims/forever) under the [upstream MIT license](LICENSE-WoWSims). Data/Meta.lua pins the revision and hashes of custom effect sources. Review changes reported by the harvester against Data/CustomEffects.lua.

## Releases

Update the version in EZSim.toc and the release notes in CHANGELOG.md. Push the commit to main, then push a matching tag such as `v0.9.5`. The Release workflow runs the test workflow before BigWigs packages the addon for GitHub and CurseForge project 1884164. The repository secret `CF_API_KEY` is used only in the release job. Keep the upstream checkout revision in test.yml aligned with Data/Meta.lua.

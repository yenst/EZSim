# EZSim 0.9.21

- EZSim now uses DaylightUI’s fonts, colors and window controls when Daylight is active. EllesmereUI and standalone layouts remain available.
- Click the owl beside a supported item on a Daylight loot card to compare it with your gear. The comparison leaves your loot roll untouched.

# EZSim 0.9.20

- Choose **Presets** on **General** or **Gear & talents**. Try 44 WoWSims Forever builds, 40 talent presets and 60 gear sets across 14 damage models. EZSim also pairs Cat and Hybrid gear with the matching Feral talents.
- Rogues can pick **Subtlety Death Mark** or **Death Mark with Slice** directly under **Rotation**, alongside Mutilate, Combat Venom, Combat Sinister Strike, Combat Backstab and Hemo Seal Fate. Hover a disabled option for its requirements.
- **Full builds** applies gear, talents, rotation and supported class settings to the sim. Use **Talents only** or **Gear only** for a smaller change. **Reset all** restores the original setup. Rotation and class settings changed while editing stay on the simulation copy.
- Hunters, Retribution Paladins and DPS Warriors have a **Simple** rotation choice. DPS Priests can select the **Shadow** build with **Standard** talents and their single **Default** rotation.
- Subtlety pools energy for Garrote and counts extra white swings toward Death Mark. Protection Paladin now accounts for Conviction, Sanctified Judgement, Sacred Arbiter and extra attacks from Seal of Fury.

# EZSim 0.9.19

Type `/ezs` and open **Gear & talents** to try a new build on a temporary copy of your character or a saved level 60 profile. Your equipped gear, learned talents and saved profile stay unchanged.

- Click a slot to compare items in that exact position. Your character stays visible on the left while you switch between **All gear** and **In bags** on the right.
- **All gear** searches 6,270 supported WoWSims Forever items by name, ID, type or source. Choose **All phases** to include items with unknown availability. Pick a random suffix when available, keep a compatible enchant or try the item unenchanted. Check several items and press **Sim selected** to rank them.
- **Sim bags** compares every eligible item in your bags for that slot with its own enchant and suffix. Click a result to try the swap. You can also drop an item onto a slot or paste a link or item ID.
- Left-click a talent to add a point and right-click to refund one. **Run sim** compares all your edits with the original build and shows the estimated DPS change and its 95% confidence interval. **Reset all** clears your edits.
- The window stays the same size across tabs and simulations. **General** puts the damage model above Rotation and the encounter settings on the right. Switching roles keeps your edits.
- **Results** shows the settings used for the run beside the report. Scroll or use **Prev** and **Next** for longer lists. **Resim** repeats the comparison with fresh rolls.

# EZSim 0.9.16

**Resave older profiles on the original character** to capture learned spell ranks, professions and Hunter pet details. Live scans now check 14 book upgrades.

- Updated gear, effects and reference fights to [WoWSims Forever 46742a71](https://github.com/wowsims/forever/commit/46742a71b2bac3092d252ede0d7c838b494cc514). The comparison suite now covers 392 single-target profiles across all 14 damage models.
- Rogues now use the poisons and consumables from the matching build presets. Fixed Adrenaline Rush, Blade Flurry and Stormshroud energy returns.
- Hunters now account for the active pet’s family, melee weaving and shot timing. Enhancement Shamans can choose a main-hand imbue on the General tab.
- Corrected Mage channels, Warlock openers, Priest spells, Druid finishers, Warrior rage and Paladin seals and shield effects.
- Fixed weapon skills, caster weapon damage on random suffixes, dodge and parry, speed trinkets and set bonuses. Gear comparisons now filter faction restrictions and more invalid off-hand combinations.
- Added Winged, Cavernous and seasonal encounter options. Saved profiles retain rotation choices for each spec, and long reports show all rows.

# EZSim 0.9.15

- Fixed the owl beside Need / Greed rolls disappearing when EllesmereUI refreshes the loot window.
- If a roll opens before its item link is ready, EZSim checks again for up to one second so the owl can appear on supported gear without a hover.

# EZSim 0.9.14

- Updated gear, effects and reference builds to WoWSims Forever [v1.0.155](https://github.com/wowsims/forever/releases/tag/v1.0.155) (`98b4a38e`).
- Click the owl beside a Blizzard Need / Greed popup to compare a drop. The roll stays in your hands and the timer keeps running.
- Fury Warriors queue Heroic Strike at 35 rage before Execute and use the same priority with a two-handed weapon. The old Fury 2H option remains available. Fury can refresh Rend with 15 seconds left while in Battle Stance. Arms now accounts for the opening shout, Bloodrage ticks and the rage needed for Improved Slam during Execute.
- Hunters gain Improved Tracking against eligible targets. The Wildstalker three-piece bonus shortens trap cooldowns. Hunter pets, hawks and Warlock demons use the appropriate haste effects.
- Totem of the Maelstrom uses Lightning Bolt cast time for the chance to trigger Maelstrom Weapon. Instant casts use 1.5 seconds. Holy Shock accounts for mana waits, movement and seal refreshes with the equipped weapon.
- Shadow Priests keep damage from completed Mind Flay ticks when combat ends during the channel.
- Added Scarlet Judge's Mace, Matron's Call summons, Right Tusk of Umbrinoth damage against Demons and Quel'Shalla's extra melee power against Demons. Updated Teebu's Blazing Longsword proc rate.
- Gear comparisons exclude conflicting unique-equipped items, including the two Tusks of Umbrinoth.

# EZSim 0.9.13

- Updated gear, reference builds and Go benchmarks to WoWSims Forever `415a7577`.
- Encounter settings have a new **Mounted** target option. Spearing Strike deals double damage to mounted targets, as it does to Giants and Dragonkin.
- Arms Warriors stay in Battle Stance and skip Whirlwind on a single target. Mortal Strike deals its full 150% weapon damage. Earlier versions showed about 30% too little Arms DPS.
- All Warriors gain Two-Handed Weapon Specialization and Weaponmaster. Bloodthrill opens Overpower. Flurry charges, weapon procs, Mighty Rage strength and Orc Blood Fury now follow WoWSims more closely.
- Slam without Improved Slam now restarts the swing timer of both weapons.
- Retribution consumables use an Elemental Sharpening Stone and Holy Hand Grenades in place of Shadow Oil. Enhancement also uses the stone.
- Shadow Priests use two Major Spellblasting potions in raids and drink a mana potion at 25% mana or less. Against Elementals they drink Elemental Purging in place of Spellblasting.
- Retribution Auto keeps Seal of Righteousness up when Seal of Command isn’t learned, and no longer twists seals alongside Holy Shock. Select Unsealed Wrath SoR/SoF for the Righteousness and Fury twist. Rotations with a single seal refresh it before it expires.
- Rogues on Configurable only use Slice and Dice with 3/3 Improved Slice and Dice.
- Rotcleaver and Darkmoon Card: Maelstrom can trigger from special attacks such as Windfury and Stormstrike.
- Infernal Lasso restarts the opening swing. Eidolon Talisman does the same for tanks.
- Feral Bears lose a little swing time to each Barkskin, which restarts the swing.

# EZSim 0.9.12

- Fixed Destruction Warlocks getting Succubus and Lash of Pain damage while using Demonic Sacrifice. Auto now assumes a Succubus sacrifice for 15% more Fire damage when talented. Select Destro (Pet) to keep the Succubus active.
- Refreshed WoWSims Forever data, spell ranks, proc rates and Go benchmarks to `4286fefb`.
- Warlocks can choose a demon, sacrifice and starting Soul Shards per loadout in General → Rotation. Pet attacks and school bonuses follow those choices. Pet mana and shard costs now affect casts.
- Corrected talent effects across the nine classes, including Shadow Weaving stacks, Nature’s Grace timing, Mage spell bonuses, and melee ability modifiers.
- Updated Holy Shock priorities, mana regeneration and raid consumable effects. Shadow Oil and Dragonbreath Chili no longer scale with spell power.

# EZSim 0.9.11

- Updated gear, proc rates and reference builds to WoWSims Forever 262e1ca1. Buriza-Do Kyanon now uses 3 procs per minute. Searing Dagger triggers on landed damaging spell casts.
- Missile Barrage can trigger on a missed cast. Cat Familiar stacks with Arcane Intellect. Idol of Primal Attraction extends Rake when Shred deals damage.
- Improved Slam remains available during Execute. Protection Warriors account for Thunder Clap misses and its effect on incoming swings.
- Corrected Divine Favor and Hammer of Wrath mana costs. Wrack now includes the delay after channeling. SM/Ruin remains available as a legacy choice.

Item triggers and timing are estimates. Soulrip damage excludes mana transfer, and Rake shares a critical strike roll across the hit and ticks.

# EZSim 0.9.10

- Choose **Rotation** on General independently of the damage model. Auto shows the rotation selected for your loadout. Models with a single rotation display its name.
- Choose from 26 presets across Hunter, Mage, Warlock, Rogue, Retribution and DPS Warrior. Options include Hunter turret and melee playstyles, Arcane Fire, Frostfire Bolt and the Unsealed Wrath seal twist.
- Live and saved loadouts remember their choices. Rogue selections from 0.9.9 carry over. Changing rotations clears cached gear comparisons, and results show the rotation used.

These are single-target estimates. Movement, pets, spell triggers and cooldown timing can differ from WoWSims.

# EZSim 0.9.9

- On General, click the Rogue rotation name to cycle through Configurable, Combat Backstab and Direct APL. Existing profiles start on Configurable with Slice and Dice enabled. Each loadout remembers its selection.
- Rogue simulations now estimate Hemorrhage, Rupture, Seal Fate and Death Mark. Presets use your equipped weapons and learned talents. Backstab requires a main-hand dagger.
- Hunter weaving now considers Multi-Shot and Aimed Shot on their shared cooldown. Shadow Priests cast Shadow Word: Pain before Devouring Plague.
- Fury, two-handed Fury and Arms now queue Heroic Strike at different rage levels. Arms prioritizes Mortal Strike over Execute.

These are single-target estimates. Cooldown timing, energy pooling and Death Mark damage can differ from WoWSims.

# EZSim 0.9.8

**Resave older profiles** to capture professions and learned ranks of Ferocious Bite, Heroic Strike and Revenge.

- Gear comparisons now recalculate bonuses for all 36 Forever T0, T0.5 and T1 sets. Encounter settings affect creature-specific bonuses.
- Warlocks gain Wrack, Destruction and both Demonic Brand rotations, including pet attacks, Brand charges and execute-phase Soul Fire.
- Mage simulations track Ignite, Heating Up, Scorch and Combustion. Balance periodic spells can crit.
- Warriors gain updated Fury priorities, Sunder stacks, Deep Wounds and stance changes. Feral Cat now tracks shifting costs and Clearcasting. Shaman simulations track Maelstrom Weapon and Elemental Focus.
- Added more weapon, trinket, shield and relic effects, including Ravager, Fatal Wound, Dazzling Longsword and Defender's Grip Stabilizer.

EZSim estimates level 60 single-target damage. The reference checks cover 42 profiles, 258 tier builds and 2,464 item swaps. Small differences can still change upgrade rankings.

# EZSim 0.9.7

- Correct Chain Lightning timing, Eviscerate modifiers, Fireball burns and Gnome resource caps.
- Improve shield swaps for Protection Paladins and Warriors and reduce time spent processing swings and poisons.
- Model Rogue poisons, Thistle Tea, Garrote and Eviscerate ranks. Resave older Rogue profiles to pick up the book rank.
- Update caster hit and spell piercing, Retribution mana refunds and Feral energy refunds.
- Account for extra attacks, temporary stats and Grimstitch set bonuses.
- Sim level 60 loadouts from any character using saved profiles.
- Read random stat bonuses from Forever item links in gear comparisons.
- Toggle Slice and Dice from the Rogue header and see its uptime in Results.
- Give uncertain gear comparisons more samples and pause between setup steps.

# EZSim 0.9.6

- Click the owl minimap icon to open or close EZSim.
- Use `/ezs` as a shortcut for `/ezsim`, including item link comparisons.

# EZSim 0.9.5

First public release for level 60 characters on WoW Forever.

- Run single-target DPS simulations for 14 damage models across nine classes.
- Compare linked drops, scan bags and save named loadouts across characters.
- See how buffs and consumables affect your DPS.
- Minimize a running sim or repeat it from Results. Combat pauses the simulation automatically.

Open with `/ezsim`. Damage models are experimental. Treat close calls with caution.

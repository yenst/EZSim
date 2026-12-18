# EZSim — In-Game WoW Forever Simulator Plan

**Target Game:** World of Warcraft: Forever (`Interface: 16001`, Lua 5.1)<br>
**Initial Scope:** Max-level (60) **Retribution Paladin** (modular architecture so other Paladin specs and classes can plug in later)<br>
**Source of Truth:** [`wowsims/forever`](https://github.com/wowsims/forever)<br>
**Execution Model:** **Strictly On-Demand** — zero steady-state `OnUpdate`, zero background auto-simming, zero combat FPS impact.

---

## 1. Product Vision & On-Demand UX

Eliminate the `WoWSims Exporter → copy → browser → import → run` loop for quick gear decisions at level 60. EZSim doesn't need 25,000-iteration decimal perfection — it gives fast, trustworthy DPS and upgrade ballparks (`±0.7–1.2%`) directly inside WoW, with full support for **set bonuses**, **weapon procs**, **trinkets**, **enchants**, and **librams**.

### Clean On-Demand Triggers
1. **`/ezsim` Main Window (or Minimap / Addon Compartment button):**
   - **Sim Equipped:** Runs current character (live gear, enchants, talents, race, selected raid buff preset) and displays total DPS, 95% confidence band, and ability/proc breakdown (White, Seals, Judgement, Holy Strike, Consecration, Hammer of Wrath, Exorcism, Weapon/Trinket Procs, Racials).
   - **Scan Bags:** Scans all equippable items in bags for the current spec, runs an on-demand batch compare against equipped slots (automatically testing both ring/trinket slots and set-bonus breakpoints), and lists upgrades sorted by `+DPS` / `+%`.
   - **Compare Item / Loot Table Drop Target:** Click/drop or paste any item link (chat link, boss loot drop, AtlasLoot / Encounter Journal item) to immediately sim it in its slot against current gear — including showing which set bonuses are gained or broken.
   - **Profile / Buff Presets:** Clean toggle presets matching `wowsims/forever` (e.g., *Full Raid Buffs + Debuffs*, *Dungeon / Party*, *Self Buffed*, *Target Undead/Demon* toggle for Exorcism/versus-undead items).
2. **Optional On-Demand Tooltip Quick-Sim (Explicit Keybind Only — Never Auto):**
   - Hovering an item normally does **nothing** (unless a cached result for the exact current gear hash + item link already exists, in which case it prints the cached `+DPS` line in `<0.01 ms`).
   - Pressing an explicit modifier/keybind while hovering (e.g., **Hold Alt+Shift** or a dedicated **Keybind "Quick-Sim Hovered Item"**) queues a single 100-iteration sim (~0.08s) and updates the tooltip in place.

---

## 2. Performance Design & Lua 5.1 Benchmarks

Benchmarked on standalone **Lua 5.1.5** (the exact Lua version embedded in WoW) running a full 180s Level-60 Ret Paladin raid boss fight (Unsealed Wrath twisting, Holy Strike, Judgement, Consecration, Hammer of Wrath, Vengeance 5-stacks, Windfury Totem, HoJ, Crusader, weapon proc, on-use trinket, ICD proc trinket, Justice Battlegear 5pc, Libram of Law, Touch of the Grave):

| Iterations | Raw Lua 5.1.5 | Est. WoW Client (1.5×) | Frames @ 4 ms Budget | Wall Time @ 60 FPS | 95% DPS CI |
|---:|---:|---:|---:|---:|---:|
| **100** | **12.98 ms** | **~19.5 ms** | **~5 frames** | **~0.08 s** | **±1.20%** |
| **250** | 34.62 ms | ~51.9 ms | ~13 frames | ~0.22 s | ±0.70% |
| **500** | 63.33 ms | ~95.0 ms | ~24 frames | ~0.40 s | ±0.51% |
| **1,000** | 121.54 ms | ~182.3 ms | ~46 frames | ~0.76 s | ±0.38% |
| **10-item bag scan (100 ea)** | 123.4 ms | ~185 ms | ~46 frames | **~0.8 s** | ±1.20% |

### Hard Performance Rules
- **Zero steady-state `OnUpdate`:** Attach `OnUpdate` to the scheduler frame *only* when a user-triggered sim job is in the queue; `SetScript("OnUpdate", nil)` immediately when the queue empties.
- **Time-sliced coroutine execution:** Cap each frame's sim work to **`3–4 ms`** using `debugprofilestop()`. Never run a sim synchronously inside a single frame or tooltip handler.
- **Combat pause:** Automatically pause any running batch job on `PLAYER_REGEN_DISABLED` and resume on `PLAYER_REGEN_ENABLED` (or abort cleanly if requested).
- **Zero-churn hot loop:** No table or closure allocations inside the per-iteration combat loop; pre-flatten stats, active procs, and active set bonuses into numeric locals/flat arrays before starting the iteration loop. Use a pure-arithmetic Lehmer LCG PRNG (`(s * 48271) % 2147483647`) for speed and deterministic Common Random Numbers (CRN).
- **Adaptive stopping (Welford running variance):**
  - Every on-demand compare starts with **100 iterations** (~0.08s).
  - If the DPS delta between baseline and candidate already exceeds the 95% CI, stop immediately at 100.
  - Only when two items are within `< 1.5%` (overlapping CIs), automatically stream additional 100-iter chunks up to a configurable cap (default **400–500 iterations**) while updating the UI live.
- **LRU Result Cache:** Keyed by `(equippedGearHash, talentsHash, buffPresetID, candidateSlot, candidateItemKey)`. Cleared automatically when equipped gear, talents, or buff presets change.

---

## 3. Maintenance & Patch-Harvesting Pipeline (`wowsims/forever` → Lua)

Whenever a WoW Forever patch or hotfix updates `wowsims/forever`, a single script refreshes EZSim's entire dataset and validates parity automatically.

```text
wowsims/forever (git pull)
   │
   ▼
tools/harvest.py
   ├── Parses assets/database/db.json                         → Data/Items.lua, Data/Enchants.lua
   ├── Parses sim/core/spelldata/spells_auto_gen.go           → Data/Spells.lua
   ├── Parses sim/common/forever/stat_bonus_procs_auto_gen.go
   │        + tools/database/overrides/weapon_procs.go        → Data/Procs.lua
   ├── Parses sim/common/forever/stat_bonus_cds_auto_gen.go   → Data/OnUse.lua
   ├── Parses sim/common/forever/item_sets_auto_gen.go        → Data/Sets.lua
   ├── Parses sim/paladin/retribution/TestRetribution.results → tests/golden_presets.lua
   └── Emits drift report of hand-written items/sets changed in:
         sim/paladin/item_sets.go, sim/paladin/item_librams.go,
         sim/paladin/item_armor.go, sim/common/forever/items_*.go
   │
   ▼
Verification Gate:
   luac5.1 -p EZSim/*.lua Data/*.lua Core/*.lua Specs/*.lua UI/*.lua
   lua5.1 tests/run_all.lua   (checks Lua sim DPS & breakdown vs golden_presets.lua)
```

### Data Scope & Footprint (Audited from `wowsims/forever`)
- **Items (Paladin-usable, iLvl ≥ 45 + all Librams):** ~4,222 items → **~350 KB** compact Lua table (`id → {slot, stats, wMin, wMax, wSpeed, wType, hand, setId}`). Shipping this avoids all fragile tooltip stat scraping and makes AtlasLoot/chat-link/uncached loot-table simming work seamlessly.
- **Declarative Procs & On-Use Effects:** 141 procs and 143 on-use items for Paladin, driven by a single compact Lua descriptor schema: `{trigger, ppm|chance, icd, dur, school, minDmg, maxDmg, stats, extraAttack, isWeaponProc, versusMobTypes}`.
- **Set Bonuses:** 73 Paladin-accessible sets (most auto-parsed from `item_sets_auto_gen.go`), plus explicit Ret class sets from `sim/paladin/item_sets.go` (e.g., **Justice Battlegear** 2pc `+1%` attack/cast speed, 4pc `+24 AP` + `+36 AP vs Undead`, 5pc `-0.5s Judgement CD`; **Battlegear of Eternal Justice** 3pc mana proc).
- **Librams:** All 11 Paladin librams from `sim/paladin/item_librams.go` (`Libram of Fervor`, `Libram of Law`, `Libram of Invocation`, `Tenets of the Silver Hand`, `Sentinel's Libram`, `Libram of the Wild Sky`, `Libram of Infusion`, etc.) in `Data/CustomEffects.lua`.
- **Custom Hand-Written Gear:** Small explicit table in `Data/CustomEffects.lua` for iconic non-declarative Ret items (~10–15 items: `Hand of Justice`, `Ironfoe`, `Bonereaver's Edge`, `Manual Crowd Pummeler`, `Darkmoon Card: Maelstrom`, `Blackblade of Shahram`, PvP gloves `+20 JotC`, etc.).
- **Drift Detection:** `tools/harvest.py` records the source `wowsims/forever` commit SHA and hashes of the hand-written Go files (`item_sets.go`, `item_librams.go`, `items_weapons.go`, `items_trinkets.go`, `items_sets.go`). On future runs, it prints an exact diff checklist of any new or modified custom items/sets that need manual attention in `Data/CustomEffects.lua`.

---

## 4. Retribution Paladin (Level 60) Mechanics to Match `wowsims/forever`

Every mechanic below is verified directly against `wowsims/forever`'s source and evidence logs:

- **Combat Tables (Level 60 vs Level 63 Raid Boss):**
  - Melee behind: `8%` base miss (reduced by Hit + Weapon Skill), `6.5%` dodge, `40%` glancing (`65%` damage, modified by weapon skill), `4.8%` crit suppression (`3%` aura + `1.8%` level).
  - Spell: `17%` base miss (`1%` floor), `1.5×` crit multiplier, Holy / Holystorm spells take **no partial resists**.
  - Armor mitigation: `armor / (armor + 400 + 85 * 60)` (defaults to boss armor `3731` minus active raid debuffs: Sunder, Expose, Faerie Fire, Curse of Recklessness).
- **Seals & Judgements:**
  - **Judgement (`20271`)** does **not** consume the active seal (`10s` base CD, `-1/-2s` Improved Judgement, `-0.5s` Justice 5pc).
  - **Seal of Righteousness (Rank 8):** Fires on `100%` of landed white swings + Windfury hits; `OutcomeMeleeSpecialCritOnly` (cannot miss/dodge/parry, `2.0×` melee crit); formula `(value/100) * speed * 1.2 + 0.12 * (SP + JotC)` for 2H (`0.85` / `0.10` for 1H ≥ 2.0 speed, `EV-0059`). **Rolls weapon procs** (`seal_of_righteousness.go`), does **not** roll non-proc-from-procs auras (like Touch of the Grave).
  - **Judgement of Righteousness:** Ranged defense table (`OutcomeRangedHitAndCrit`, `0.429` SP coeff), does **not** roll weapon procs (`EV-0155`), suffers Forever's **Conviction crit bug** (`EV-0249` — Conviction crit misses JoR & Hammer of Wrath).
  - **Seal of Command (Rank 5):** `7 PPM` (`7 * speed / 60`, `1s` ICD); `OutcomeMeleeSpecialHitAndCrit`; damage `(weaponDmg + 0.29 * SP) * (0.70 * impSealsMult) + 0.29 * JotC` (`EV-0061`). Marked `Not a Proc` → rolls weapon procs **and** equip/racial procs.
  - **Judgement of Command:** Melee hit/crit with `NoActiveDefense` (cannot be dodged/parried/blocked), half base damage on unstunned boss + full `0.429 * (SP + JotC)`, **rolls main-hand weapon procs once** (`EV-0155`).
  - **Seal of Fury** (for fast weapons / MCP twisting if equipped).
- **Core Retribution Abilities & Talents:**
  - **Holy Strike (Rank 8):** `10s` CD, normalized weapon damage (`3.3` for 2H), `(normWeapon + flat + 0.429 * SP) * 0.50 * sacredArbiterMult + 0.429 * JotC`. Rolls weapon procs once (`EV-0155`).
  - **Unsealed Wrath (Ret Capstone):** Melee swings store up to 3 Echo stacks of active seal (15s dur); swinging with a different seal consumes all stored stacks and rolls each copy (ignoring SoC's 1s ICD). Default rotation: 3 SoC stacks → swap SoR (only if Judgement won't fire under SoR) → 1 SoR stack → swap SoC. Windfury hits do not store echoes.
  - **Vengeance:** `+1/2/3%` Physical & Holy damage per stack (up to 5 = `+15%`, 30s) on any non-periodic crit; stack applies *after* the triggering swing's seal proc (`EV-0224`).
  - **Two-Handed Weapon Specialization:** `+2/4/6%` all Physical & Holy damage (including magic/ranged Holy spells and Holystorm procs).
  - **Champion of the Light:** `+12/24/36/48/60%` of Intellect as Spell Damage; `-0.2..-1.0s` Hammer of Wrath cast time (instant at 5/5).
  - **Improved Seals:** `+3..15%` to SoR/SoF/JoR/JoC/JoF and scales SoC's weapon percent (`70% → 80.5%`).
  - **Conviction (`+2/4/6%` crit), Benediction (`-2..10%` instant mana cost), Sanctified Judgement (mana refund), Sacred Arbiter (`+20%` Holy Strike + refresh judgements), Consecration (+ Consecrated Ground), Exorcism (vs Undead/Demon), Hammer of Wrath (sub-20% execute).**
- **Racials:** Undead (**Touch of the Grave**: 20% chance on non-proc hits, 15s ICD, `4%` max HP Shadow damage), Human (`+5` Sword/Mace skill + Spirit), Dwarf, High Elf/etc. as shipped in `wowsims/forever`.

---

## 5. Proposed Addon & Repo Layout (`EZSim/`)

Follows the same conventions as `DaddyPower` (`Interface: 16001`, `local ADDON, ns = ...`, pure Lua 5.1, UI-free engine/data modules for headless testing under `lua5.1`):

```text
EZSim/
├── PLAN.md                      # This document
├── AGENTS.md                    # Coding conventions, Lua 5.1 rules, verification commands
├── EZSim.toc                    # Interface: 16001, load order, SavedVariablesPerCharacter: EZSimDB
├── Init.lua                     # Namespace bootstrap, constants, DB defaults
├── Data/                        # AUTO-GENERATED by tools/harvest.py (do not hand-edit)
│   ├── Meta.lua                 # Source wowsims/forever commit SHA, build date
│   ├── Items.lua                # Paladin-usable level-60 items (stats, weapon dmg/speed, setId)
│   ├── Enchants.lua             # Permanent enchants & temporary weapon imbues
│   ├── Spells.lua               # Top-rank Paladin spell constants & coefficients
│   ├── Procs.lua                # Declarative weapon/gear/trinket proc descriptors
│   ├── OnUse.lua                # Declarative on-use trinket/gear descriptors
│   ├── Sets.lua                 # Declarative item set bonuses
│   └── CustomEffects.lua        # Hand-maintained Ret librams, class sets, special items
├── Core/                        # Pure Lua 5.1 (ZERO WoW UI dependencies)
│   ├── PRNG.lua                 # Deterministic Park-Miller LCG (supports CRN comparisons)
│   ├── Combat.lua               # Level-60 attack tables, weapon skill, armor, spell hit/crit
│   ├── Stats.lua                # Gear/enchant/buff/set-bonus aggregator & delta swapper
│   ├── Procs.lua                # Generic PPM / fixed-chance / ICD / aura / extra-attack runtime
│   └── Runner.lua               # Adaptive 100→500 coroutine runner, Welford CI, LRU cache
├── Specs/                       # Pure Lua 5.1 modular spec runners
│   └── PaladinRet.lua           # Retribution Paladin rotation, seals, Unsealed Wrath, talents
├── Scanner.lua                  # WoW API character/gear/talent/bag/link reader (mockable)
├── Scheduler.lua                # On-demand OnUpdate frame slicer (3–4 ms budget, combat pause)
├── UI/
│   ├── Theme.lua                # Clean dark/gold styling
│   ├── Window.lua               # /ezsim panel: Equipped Sim, Bag Scan, Item Compare, Buff Presets
│   └── Tooltip.lua              # Cache-hit display + explicit on-demand keybind quick-sim
├── tools/
│   ├── harvest.py               # Extracts Data/*.lua + tests/golden_presets.lua from wowsims/forever
│   ├── install.sh               # Symlink into WoW Forever AddOns folder
│   └── package.py               # Build release zip
└── tests/
    ├── golden_presets.lua       # Auto-generated reference DPS from wowsims/forever TestRetribution.results
    ├── test_engine.lua          # Unit tests: combat tables, SoR/SoC formulas, Vengeance, procs, sets
    ├── test_parity.lua          # Runs EZSim Ret engine on WoWSims presets; asserts within ±2% DPS
    └── test_perf.lua            # Lua 5.1.5 timing & zero-alloc regression benchmark
```

---

## 6. Phased Implementation Roadmap

### Phase 1 — Data Harvesting Pipeline (`tools/harvest.py`)
- Clone/point at `wowsims/forever` and generate `Data/Meta.lua`, `Data/Items.lua`, `Data/Enchants.lua`, `Data/Spells.lua`, `Data/Procs.lua`, `Data/OnUse.lua`, `Data/Sets.lua`, and `tests/golden_presets.lua`.
- Add drift-reporting for hand-written Go files (`sim/paladin/item_*.go`, `sim/common/forever/items_*.go`).
- **Gate:** `luac5.1 -p Data/*.lua` passes with zero errors; file sizes stay compact (`< 600 KB` total generated Lua).

### Phase 2 — Headless Core Engine & Ret Paladin Spec (`Core/`, `Specs/PaladinRet.lua`, `Data/CustomEffects.lua`)
- Implement `PRNG`, `Combat`, `Stats` (including set-bonus counting and single-slot swap diffs), `Procs`, `Runner` (adaptive 100→500 Welford CI + CRN), and `Specs/PaladinRet.lua`.
- Implement all 11 Paladin librams, Justice Battlegear / Eternal Justice / shared Ret sets, and key custom Ret weapons/trinkets in `Data/CustomEffects.lua`.
- **Gate:**
  - `lua5.1 tests/test_engine.lua` verifies every individual mechanic (SoR hand factor, SoC SP share, weapon proc double-rolling, Conviction ranged bug, Unsealed Wrath echoes, Vengeance deferred stacking, set bonuses, librams).
  - `lua5.1 tests/test_parity.lua` matches `wowsims/forever`'s `TestRetribution.results` presets (FullBuffs & NoBuffs, Unsealed Wrath & Holy Shock builds) within **±2% DPS**.
  - `lua5.1 tests/test_perf.lua` confirms 100 iterations run in **≤ 15 ms** raw Lua 5.1 with near-zero GC churn.

### Phase 3 — On-Demand Scheduler & Character Scanner (`Scanner.lua`, `Scheduler.lua`)
- Build `Scanner.lua` to read live equipped gear (`GetInventoryItemLink`), enchants, talents (`GetTalentInfo`), race (`UnitRace`), and bag items (`C_Container`), with clean item-link parsing for chat/loot/AtlasLoot items.
- Build `Scheduler.lua` with strict on-demand `OnUpdate` attachment (`3–4 ms` frame budget via `debugprofilestop()`), `InCombatLockdown()` pause/resume, and LRU caching.
- **Gate:** Headless mocked-API test verifies scanner + scheduler + cache invalidation + zero `OnUpdate` when idle.

### Phase 4 — In-Game UI (`UI/Window.lua`, `UI/Tooltip.lua`)
- Build clean `/ezsim` window with:
  - **Equipped Sim** tab (total DPS ± CI, source breakdown bars, raid/party/self buff preset selector, Undead/Demon target toggle).
  - **Bag Upgrades** tab (one-click scan of all equippable bag items, sorted upgrade list, set-bonus change callouts).
  - **Compare Item** slot (drag item or Shift-click link from bags/chat/AtlasLoot/loot window to compare against equipped slot, handling ring1/ring2 and trinket1/trinket2 automatically).
- Add **on-demand Tooltip integration**: instant display on cache hit; explicit modifier/keybind to trigger a quick-sim on cache miss (never auto-runs on hover).
- **Gate:** `luac5.1 -p` across all files, full Lua 5.1 test suite green, and live in-game verification in WoW Forever (`Interface: 16001`) confirming smooth 60 FPS during scans and accurate live numbers.

### Phase 5 — Future Expansion Hooks (Post-MVP)
- Because `Data/` and `Core/` are class-agnostic, adding **Protection Paladin**, **Holy/Shockadin**, or another class (e.g., **Warlock**) only requires adding a single new file under `Specs/` and expanding the class filter in `tools/harvest.py`.

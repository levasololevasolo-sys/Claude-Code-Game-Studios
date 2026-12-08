# Balance pass 2026-11-29 — simulation-driven

Branch `wave3-balance`, built on `origin/claude/project-thread-4dhwzb` at be295f3
(waves 2 and 3, without `wave3-bosses`).

## What was already there

There was no headless run simulator. The only balance tools were
`tests/unit/enemies/boss_ttk_test.gd` and `MiniBoss.ttk_estimate`. Both use a
bare-blade model (strike_dmg × blade × 1.6 blows/s × 0.4 uptime) and count no
runes. `tests/integration/qa/qa_play_driver.gd` plays the game, but it is a QA
bot that hunts for anomalies. It is not a balance model.

## The model

- `tools/balance/balance_model.gd` (`BalanceModel`) holds pure static functions
  over the shipped tables:
  - hero dps per build: strike, burn, shock, steam, boom, dog, Flare, dash
    hits and wall-slam cuts, with curse, heat, edge, reaper, pact, Ярь and
    expose;
  - rune values with rarity modes;
  - the boss weakness clamp, with the trophy bonus;
  - boss and mini-boss hp at each difficulty and Пепел level;
  - the embers stack;
  - the full armor price;
  - income per location;
  - peddler prices.
- `tools/balance/run_sim.tscn` (`run_sim.gd`) is the Monte Carlo runner. It
  samples 400 builds per location (4 patrons, runes per location, rarity from
  `rune_rarity.json rarity_w`, raises, weapon quality, legends) and real
  `LevelGen` levels (8 seeds per tier for kills, chests and fight rooms). It
  then prints every table below.
  - Run it with `godot --headless --path . res://tools/balance/run_sim.tscn -- --json=<out>`.
  - It is a scene, not `-s`, because LevelGen needs the Tune autoload.
- `tools/balance/model_cfg.json` holds only the player-behaviour assumptions
  (blows a second, uptime, hit rate, career depth). The game never reads it.
- Tests are in `tests/unit/balance/balance_model_test.gd` (15 cases).

**Limits of the model.**
- Single-target dps only: there is no AOE, so room fights at tier 4–5 come
  out too long.
- Duos are not modelled.
- Damage taken is a crude index: it counts no heals, dodges or parries.
- The career is an assumed depth curve (first win from run 18).
- The sampled build medians move about ±0.03 between data edits.

Read the numbers as relative.

## Outliers and fixes

### 1. Embers multipliers stacked far past 3x — fixed

The game stacks embers multipliers like this:

- An ordinary kill pays `tuning embers_mult × difficulty embers × Пепел (1 + 0.1 × points) × combined run mods embers_mult`.
- The run mods are the Доля gift, the Доля M_fate, the Перекрёсток gift and
  the Гостинец, and they multiply together.
- `fates.json m_cap 1.3` bounds only M_fate of the one card kept. It never
  bounded the stack.

| Combination (×embers) | before | after |
|---|---|---|
| Былина, nothing | 1.00 | 1.00 |
| Навь | 1.20 | 1.20 |
| Былина + Сирота (Доля) | 1.38 | 1.38 |
| Былина + Сытая доля + Кошель Офени L3 | 1.82 | 1.44 |
| Былина + Сирота + Сытая доля + Кошель L3 | 2.52 | 1.50 (cap; raw 1.99) |
| Навь + all three | 3.02 | 1.80 |
| Навь + Пепел 12 + all three | 6.64 | 3.00 (cap) |
| Навь + Пепел 24 + all three | 10.56 | 3.00 (cap) |
| Былина + Пепел 24 | 3.50 | 3.00 (cap) |

Fixes:
- `Difficulty.cap_embers` with `difficulty.json embers_cap` 3.0. It applies in
  `Difficulty.embers_mult()` (chests, bosses, mini-boss share, vaults) and on
  the kill and Удаль sites in RunDirector.
- `CrossroadsRules.clamp_mods` with `crossroads.json mod_caps.embers_mult`
  [0, 1.5] on the combined run mods. The 0 keeps Голодная доля at 0.
- Сытая доля 1.35 → 1.2.
- Кошель Офени [1.1, 1.2, 1.35] → [1.06, 1.12, 1.2].

### 2. The Доли total burden had no cap — fixed

Mods from these sources multiply in `RunDirector._fate()`:
- Доля flaws,
- Перекрёсток curses,
- Пепел rule vows,
- the Гостинец.

Nothing bounded the result:
- nav_mult reached 2 × 2 × 2 = 8 (Погоня + Навье полчище + Купальская ночь),
  which means 7 twins.
- hurt_mult reached 1.25 × 1.35 = 1.69 (Без заступы + Тонкая нить). Пепел
  «Тяжёлая рука» adds ×1.45 to that through the difficulty path.

`crossroads.json mod_caps` now holds the combined mods:

| Mod | Range |
|---|---|
| hurt_mult | [0.6, 1.8] |
| nav_mult | [1, 3] |
| dash_cd_mult | [0.5, 2] |
| charge_mult | [0.4, 1.6] |
| light_base_mult | [0.25, 1.5] |
| glow_mult | ≤ 2.5 |
| c_cap_add | ≤ 80 |

Every single curse, flaw and gift still fits inside its range unchanged.

### 3. Single items above 1.35x the median build dps (tier 3, median over 400 builds)

| Item | before | after | change |
|---|---|---|---|
| legend Огненная купель (kupala_leg), on a Kupala build | **2.03** | 1.28 | steam_mult 2.0 → 0.75; desc «пар встаёт от каждого удара, хоть и пожиже». Wet on every strike already makes steam every steam_cd. |
| Тёмный путь (chernobog_d) Былинная | **1.44** | 1.34 | dash_dmg [3, 3.5, 4] → [2.5, 3, 3.5]; desc «ранит куда сильнее» (it said «втрое») |
| Удар Перуна (perun_s) Былинная | **1.38** | 1.34–1.37 | tuning shock_dmg 22 → 20. At the threshold, within model noise. |
| Круг Хорса (khors_s) Былинная | **1.37** | 1.31 | boom_k [0.6, 0.8, 0.8] → [0.5, 0.65, 0.65] |
| Громовая стрела (perun_leg) | 1.24 | 1.22 | — |
| any trophy (weakness bonus on its boss) | 1.14–1.15 | same | — |
| best Гостинец (Точило Потапа L3) | 1.05 | same | — |
| best Перекрёсток gift (Звонкий оберег) | 1.04 | same | — |
| best Доля card (Дурак) | 1.05 | same | — |

All other runes are at or below 1.33.

Crossroads gifts are no longer dominant on dps. Their only lever left was the
embers gift (Сытая доля), and item 1 covers it.

### 4. Full armor came too early — fixed

There are 5 slots × 4 tiers. Armor gives no stats in code: it is title and
looks only, and the slot "bonus" labels are not wired.

The model banks death_keep 0.7 on deaths, spends 35% of run embers at the
peddler, and uses the assumed depth curve.

| | before (cost_scale 1.0) | after (2.0) |
|---|---|---|
| full set | 11250 embers, 228 gears, 336 pearls, 336 bronze, 15 cores | 22500, 456, 672, 672, 15 cores |
| runs to full armor, Былина | **19** (embers bind; resources at 14) | 28 (resources at 18) |
| with every Капище purchase too | 21 | 30 |
| Навь / Сказка | 18 / 19 | 26 / 28 |

The target is 25–40.

### 5. Peddler prices fell behind income — fixed

Embers carried to the Привал grow from about 321 (location 1) to about 2543
(location 5). Prices grew only to ×2 (per_tier 0.25), so late visits cost
under 15% of the purse. per_tier is now 0.4 (×2.6 at location 5). Two goods a
location now take about a third of the run's embers, against the 30–50%
target.

| price at location | 1 | 3 | 5 |
|---|---|---|---|
| Точило, before → after | 60 → 60 | 90 → 108 | 120 → 156 |
| Ворожба, before → after | 70 → 70 | 105 → 126 | 140 → 182 |

## Reported only (owned by other agents, not edited)

### Lair boss TTK

The data is `bosses.json` hp (wave3-bosses). The table shows the median for
each build, with the p10–p90 range in brackets. The target is 60–120 s.

| Boss (tier) | Сказка | Былина | Навь | Былина + Пепел 6 | Былина + Пепел 12 |
|---|---|---|---|---|---|
| Кикимора (1) | 27 | **36** (27–44) | 45 | 51 | 72 |
| Лихо (2) | 40 | **53** (38–68) | 66 | 74 | 105 |
| Морена (3) | 35 | **45** (32–64) | 58 | 65 | 92 |
| Горыныч (4) | 48 | 65 (42–94) | 80 | 89 | 128 |
| Кощей (5) | 57 | 79 (51–112) | 96 | 107 | 153 |

Bosses 1–3 die too fast on Былина with a typical build. The existing
convention (bare blade, `boss_ttk_test`) puts them at 60–90 s, but a typical
build at tier 1 already does about 1.5× bare-blade dps. Median build dps only
grows from 35.6 to 48 from tier 1 to tier 5, which is about +8% per tier.
Boss hp grows +35% per tier (tier_hp).

Suggestion for wave3-bosses:
- hp ×1.9 for Кикимора, ×1.3 for Лихо, ×1.5 for Морена (for about 70 s);
- or count runes in the TTK test convention.

A trophy cuts TTK by about 13%. Пепел 12 pushes Горыныч and Кощей past 120 s.

### Mini-boss TTK

The data is `mini_bosses.json` hp. The values are Былина medians; the target
is 45–70 s.

| Mini-boss | Водяной (1) | Леший (2) | Метелица (3) | Соловей (4) | Вий (5) |
|---|---|---|---|---|---|
| TTK, s | **27** | **34** | **37** | **43** | 53 |

The cause is the same: `ttk.dps_growth` 0.35 assumes dps grows as fast as
tier_hp, but the measured growth is about 0.1. Changing hp would also break
`mini_boss_test` (its bare-blade 45–70 check), so I left both for the
mini-boss owner. Suggested hp: Водяной ×1.9, Леший ×1.5, Метелица ×1.4,
Соловей ×1.2.

### Room fights and damage taken (index, single target)

| Tier | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| mean pack (LevelGen) | 5.5 | 7.3 | 9.2 | 11.3 | 12.8 |
| kills a location | 42 | 65 | 79 | 93 | 117 |
| fight length, Былина, s | 7.5 | 15 | 22 | 22 | 43 |
| hp lost index (tier 1 = 1) | 1 | 4.3 | 7.5 | 9.4 | 38 |

Packs and enemy hp both grow (×2.3 pack size, ×2.4 hp), while dps grows
×1.35. Tier 5 fights are 6× longer than tier 1. Part of that is the missing
AOE in the model, but the trend is real. Worth a look by the level/encounter
owner: trail_budget_tier or pack size at tiers 4–5.

## Files changed

- `assets/data/difficulty.json`: embers_cap.
- `assets/data/crossroads.json`: mod_caps, Сытая доля.
- `assets/data/gifts.json`: Кошель Офени.
- `assets/data/runes.json`: kupala_leg, chernobog_d, khors_s, top-level balance note.
- `assets/data/tuning.json`: shock_dmg.
- `assets/data/armor.json`: cost_scale.
- `assets/data/peddler.json`: per_tier.
- `src/core/difficulty.gd`: cap_embers.
- `src/run/crossroads_rules.gd`: clamp_mods.
- `src/run/run_director.gd`: three one-line call sites.

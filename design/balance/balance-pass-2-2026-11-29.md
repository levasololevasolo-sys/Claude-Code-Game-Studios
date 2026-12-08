# Balance pass 2: the difficulty curve (2026-11-29)

Story: wave4-balance. Finding: game-designer scorecard 2026-11-29-r3, row B1 and fixes 1-3
("build damage +35% over five locations, enemy hp and packs x2.3-2.4; damage taken
1/4.3/7.5/9.4/38, tiers 4-5 a wall"). Model and runner: `tools/balance/balance_model.gd`,
`tools/balance/run_sim.tscn` (behaviour assumptions in `tools/balance/model_cfg.json`, not
changed). The first pass is `design/balance/balance-pass-2026-11-29.md`.

All numbers are on «Былина» at виток 0 and Пепел 0, with the sim's median build, unless a
row says otherwise. "Damage" is the sim's hp lost per location (no healing, no AOE), so use
it as a relative index, not as hp.

## 1. Baseline (before this pass)

| Location | Kills | Pack | Room fight (s) | Damage index | Step | Boss TTK (s) | Mini TTK (s) | Build dps (boss) |
|---|---|---|---|---|---|---|---|---|
| 1 | 42.2 | 5.5 | 7.6 | 76 | — | 39 | 32 | 35.6 |
| 2 | 64.5 | 7.3 | 14.9 | 330 | x4.3 | 53 | 41 | 38.8 |
| 3 | 79.0 | 9.2 | 22.1 | 576 | x1.7 | 53 | 45 | 42.1 |
| 4 | 93.1 | 11.3 | 22.1 | 712 | x1.2 | 65 | 43 | 46.9 |
| 5 | 117.0 | 12.8 | 44.5 | 3021 | x4.2 | 79 | 53 | 47.9 |

What the baseline shows:
- The build grows x1.35 from location 1 to 5 (35.6 to 47.9, about +8.6% a location).
  `mini_bosses.json ttk.dps_growth` assumed +35% a location. `tuning.json tier_hp` was +35%
  a location too. So enemy hp outgrew the build by about 25 points a location.
- Packs grew x2.3 (`level.trail_budget_tier` 2 on top of `RoomGen.pack_base`).
- The rosters of locations 4 and 5 are reskins that inherit base stats. Location 4
  (crawler, shishiga, balvan, thrower, bat, vodyanitsa bases) averages 25 hp and 8.8 hit,
  weaker than location 3 (34 hp, 9.7). Location 5 (sentry, rootling, thrower, bat, ringer,
  karachun bases) averages 39 hp and 12.9 hit. The flat 4 and the x4.2 jump into 5 come
  from those rosters. A uniform `tier_*` slope cannot fix them.
- Lair bosses were 39-53 s at locations 1-3, under the 60-120 s band. They only looked right
  in `boss_ttk_test` because that test measured the bare sword, about half the median
  build's dps.

## 2. Changes and why

Lever 1 (packs, enemy growth) closes the gap. Lever 2 (build growth: rune levels 2-3,
Сурица, forge) was **not used**. The model's build growth of +8.6% a location is
low by genre standards, but it is a design property (runes give statuses, not scaling).
Matching enemies to it is a data change. Raising it touches runes.json, door rules and
`svarog_per_run`, so it is left to a design decision (section 5).

| File | Key | Before | After | Why |
|---|---|---|---|---|
| tuning.json | `tier_hp` | 0.35 | 0.06 | Enemy hp slope near the build's real slope (+8.6%) |
| tuning.json | `tier_dmg` | 0.25 | 0.12 | Together with the pack growth, the old slope spread damage x40 |
| tuning.json | `level.trail_budget_tier` | 2 | 1 | Packs 5.5 to 10 instead of 12.8; kills 42 to 88 instead of 117 |
| enemies.json | location-4 reskins (polkan, anchutka, shulikun, zmeyonysh, letavets, ognevitsa) | inherit base | own `hp` x1.35 and every hit key (`contact`, `dmg`, `*_dmg`) x1.2 of the base | Location 4 is no longer weaker than location 3 |
| enemies.json | location-5 reskins (bone_warrior, kostnik, bone_archer, vran, kladovik, statue) | inherit base | own `hp` x0.85, hits x0.8 of the base | Removes the x4 jump into location 5 |
| bosses.json | `hp` kikimora / likho / morena / gorynych / koschei | 560/600/560/585/645 | 935/1030/1280/1355/1510 | Built TTK 65/72/80/88/96 s: a ramp inside 60-120 after `tier_hp` fell |
| bosses.json | `hp` yaga | 620 | 790 | Keeps her old effective hp (620 x 1.35) under the new `tier_hp`. She is not in the sim |
| mini_bosses.json | `hp` vodyanoy / leshy / metelitsa / solovey / viy | 456/468/444/390/420 | 684/760/829/936/996 | Built TTK 48-65 s, inside the 45-70 band, rising by location |
| mini_bosses.json | `ttk.dps_growth`, new `ttk.build_dps1` | 0.35, — | 0.086, 35.6 | The sim's measured median build (location-1 dps and its growth) |

Every changed value carries a `_<key>` / `_balance` / `_build` note that cites this file.
The reskin overrides are written on the reskin rows only. The base kinds of locations 1-3
are unchanged.

Tests changed because they pinned the bare-sword assumption that this pass replaces. Both
now read from data and none was skipped:
- `tests/unit/enemies/boss_ttk_test.gd`: before, it checked bare-sword TTK 60-90 s for
  bosses 1-3. Now it checks every location boss (`locations.json` t `.boss`) at 60-120 s
  against `mini_bosses.json ttk.build_dps1` / `dps_growth` / `uptime` and `tier_hp`, and
  checks that the TTK rises by location.
- `tests/unit/enemies/mini_boss_test.gd` `test_ttk_of_every_mini_boss_is_45_to_70_s`:
  same inputs, through `MiniBoss.ttk_estimate`.
`MiniBoss.ttk_of` (bare sword) is unchanged. It is no longer used by a test.

## 3. After (sim, Былина, median build)

| Location | Kills | Pack | Room fight (s) | x loc 1 | Damage index | Step | Boss TTK (s) | Mini TTK (s) |
|---|---|---|---|---|---|---|---|---|
| 1 | 42.2 | 5.5 | 7.6 | 1.0 | 76 | — | 66 | 48 |
| 2 | 59.0 | 6.8 | 11.0 | 1.45 | 200 | x2.6 | 72 | 52 |
| 3 | 66.0 | 8.0 | 12.7 | 1.67 | 229 | x1.15 | 79 | 55 |
| 4 | 74.2 | 9.0 | 13.6 | 1.79 | 323 | x1.41 | 87 | 59 |
| 5 | 87.5 | 10.0 | 15.2 | 2.0 | 455 | x1.41 | 96 | 65 |

The damage index from location 1 to 5 was x40. It is now x6. Locations 3 to 5 rise by an
even x1.41 step. A location-5 room fight is 2.0x a location-1 fight (before: 5.9x). Bosses
are 66-96 s (p10 50-62, p90 80-135) and mini-bosses 48-65 s, both rising by location.

Other levels, same build:

| | Room fight 1/2/3/4/5 (s) | Damage 1/2/3/4/5 | Boss TTK 1-5 (s) |
|---|---|---|---|
| Сказка before | 5.7/11.2/16.6/16.6/33.4 | 34/149/259/320/1359 | 30/40/40/49/59 |
| Сказка after | 5.7/8.3/9.5/10.2/11.4 | 34/90/103/146/205 | 49/54/60/65/72 |
| Навь before | 9.5/18.6/27.6/27.6/55.6 | 124/536/935/1157/4908 | 49/67/66/81/99 |
| Навь after | 9.5/13.8/15.9/17.0/19.1 | 124/325/372/526/740 | 82/90/99/109/120 |
| Былина Пепел 12 after | — | — | 132/144/159/174/192 |

## 4. Navi turns (витки) and the family tree

This pass is tuned for виток 0. `navi.json step` multiplies every location the same way:
enemy_hp +5%, enemy_dmg +4% and boss_hp +2.5% a turn. Turns therefore move the whole curve
up and keep its shape: the steps between locations stay as in section 3. At виток N, room
fights are about (1 + 0.05N) longer and the damage index about (1.05N)(1.04N) higher. Bosses
are about (1 + 0.025N) longer: the Былина koschei passes 120 s near виток 10. Turn laws
change behaviour, not numbers (feints, flanking, lead aim, the boss Навья стадия, new
kinds), so they add difficulty the sim does not measure. The legacy (family tree) gives the
hero power, which this model does not include either. Both should be checked in a live run
before витки are tuned.

## 5. Still off

- **Location 1 to 2 is x2.6** (target about x2.5) and **2 to 3 is only x1.15**. The step
  from the swamp (location 1) to the forest roster (more hp, harder hits, the first room's
  2-pack gone) is the cause. Locations 2 and 3 have about the same raw strength. Fixing this
  needs changes to the location 2-3 rosters (enemies.json base rows, shared with reskins),
  which is outside this pass's lever list. Next step: lower forest hit keys by about 10%, or
  raise frost hp by about 15%.
- **Build growth is still only +8.6% a location.** The curve is now flat enough for the
  build, so the run should not feel like a wall, but the build still does not "take off".
  Scorecard fix 2 (Сурица from run 1, rune level 2/3 +40/+80%, `svarog_per_run` 3) is a
  design decision. If it is taken, `tier_hp` and the boss and mini-boss hp rows must go back
  up together, and `ttk.build_dps1` / `dps_growth` must be re-measured from the sim.
- **Pepel 12+ bosses are 130-190 s** and Навь koschei is at 120 s. Both are opt-in, and
  bosses were already over 120 s at Pepel 12 before this pass. A Пепел boss_hp cap is a
  separate question.
- **Model limits.** There is no AOE, no healing and no live run. Engagements of the
  `encounters.json` waves still use `ThreatBudget` L = 1.35 at runtime. That cap does not
  bind at these pack sizes (the sim's packs come from LevelGen) but should be checked in a
  live location-5 run. Absolute damage values are not hp.
- Yaga's 790 hp is a carry-over, not a measurement.

# Balance pass 3: витки, caps, armor power, build growth (2026-11-29)

Story: thread «Исправить сложность и баланс игры». Findings: the three audits in
`design/balance/audit-2026-11-29/` (systems-designer, game-designer, economy-designer).
Developer decision 2026-11-29: raise build growth from +8.6% to about +15% a location.
Sim: `tools/balance/run_sim.tscn`; before `sim-baseline-2026-11-29.txt`, after
`sim-after-pass-3-2026-11-29.txt`. Tests: `tests/unit/balance/balance_pass3_test.gd`.

## 1. What was broken

| # | Problem | Evidence |
|---|---|---|
| 1 | Berry bushes and curios healed up to the bare 100 hp and past `Difficulty.heal`: a hero over 100 hp (Сок корня) lost hp on touch | `berry_bush.gd:40`, `curio_prop.gd:37` |
| 2 | Armor (22 500 embers, 15 hearts for the set) gave no stats; only looks | `meta.armor` read only by `ShopRules.dress`; `Legacy.max_hp` = player_hp + hero_hp |
| 3 | No ceiling on difficulty × Пепел × виток × NG+ | Навь + Пепел 12 + виток 20: Кощей ≈ 8 min, a mob hit 58 of 205 hp |
| 4 | Витки: hero power / threat fell to 0.85 at виток 12 and 0.72 at 20 (laws add threat the step leaves out) | systems-designer audit §2 |
| 5 | Bosses grew twice per clear (`navi step.boss_hp` and `boss_ng step.hp_*`) plus Навьи стадии | Кощей виток 19 ≈ 5400 hp, ≈ 280 s |
| 6 | Mob wind-ups had no floor: Навь × Пепел × виток 0.26-0.33 s | `Difficulty.scale_windups` |
| 7 | Boss punish window: rest / fast, phase 3 × Ярость × NG ≈ 0.3 s | `lair_boss.gd _rest` |
| 8 | Пепел «Ярость хозяина» +25% hp hit mini-bosses too | `enemy.gd setup`, MiniBoss sets boss = true |
| 9 | Жар-цвет ≈ 35% over the model (5 bosses a win, model 3), tree bought out by виток 8, ≈ 130 fern stranded | `navi_legacy.json earn`, `Legacy.bank_run` |
| 10 | Tree nodes at виток 19-20 open after the wall or after the ending | `navi_legacy.json rank_from` |
| 11 | Офеня catches took 15-20% of the whole purse (≈ 534 embers for a 91-ember charm at location 5) | `peddler.json embers_frac` |
| 12 | Хозяева мест 48-65 s, about 70% of a 2-phase lair fight | sim |
| 13 | Build grew +8.6% a location: the run never takes off | sim DPS 35.6 → 47.9 |

## 2. Changes

| File | Key | Before | After |
|---|---|---|---|
| code | `Legacy.heal_pct` used by berry bush and curio | clamp 100 | max hp, `Difficulty.heal` |
| armor.json + `Legacy.armor_effects` | slot `fx`/`step`, `t2a` | — | head −4/−8% dmg taken, torso +20/+40 hp (+20 «Стёганка»), arms +5/+10% strike, legs −5/−10% dash cd (−8% «Лёгкий шаг»), cloak +10/+20% embers (+15% «Запасливый»); merged into `Legacy.fx` at run start |
| difficulty.json | `enemy_hp_cap`, `boss_hp_cap`, `enemy_dmg_cap` | none | 2.2, 1.6 (NG+ inside, Навьи стадии outside), 2.4 |
| difficulty.json | `mob_wind_floor`, `wind_abs_floor` | none | 0.72 total factor, 0.35 s |
| tuning.json | `boss_rest_floor`, `boss_stage_rest_floor` | none | 0.8 s, 0.7 s (`LairBoss.rest_time`) |
| bosses.json | `phase_fast_3` kikimora/likho/morena | 1.45 | 1.3 |
| ash.json | `boss_rage.boss_rest` | −0.45 | −0.25; lair bosses only |
| navi.json | `step.enemy_hp` / `enemy_dmg` / `boss_hp` | 0.05 / 0.04 / 0.025 | 0.04 / 0.03 / 0.0 |
| navi.json | `reinforce.n` | 2 | 1 |
| navi.json | `mini_bosses.*.hp_per_level` | 0.04 | 0.015 |
| navi.json | koschei stage `hp_share` | 0.3 / 0.2 | 0.2 / 0.15 |
| boss_ng.json | `step.hp_cap` | 0.3 | 0.12 |
| tuning.json | `haven_heal`, `level.spring_heal` | 0.4, 0.3 | 0.35, 0.4 |
| navi_legacy.json | `earn.boss.per_levels` | 5 | 10 |
| navi_legacy.json | rank_from root_bark r2 / trunk_master / light_dark / crown_legend | 20 / 19 / 19 / 20 | 14 / 15 / 16 / 17 |
| code | `Legacy.bank_run` | fern in the bank stranded | banked as `overflow_embers` once the tree is full |
| peddler.json | `embers_frac` dead_water / cheap_charm | 0.15 / 0.2 | 0.05 / 0.07 |
| tuning.json | `rune_level_dmg` (new, `RunBuild.level_k`) | — | [1.0, 1.35, 1.7] on the slot's own hit (Удар, Рывок, Вспышка) |
| tuning.json | `surica_min_bosses` (new) | 1 (hard-coded) | 0 (Сурица from the first run). `svarog_per_run` 2 → 3 was reverted: the forge stands only in locations 2 and 4, one free upgrade a visit, so the 3rd was unreachable and blocked the paid third (rerate 2026-11-29) |
| tuning.json | `tier_hp` | 0.06 | 0.10 |
| bosses.json | hp kikimora/likho/morena/gorynych/koschei/yaga | 935/1030/1280/1355/1510/790 | 1010/1230/1520/1700/1945/1150 |
| mini_bosses.json | hp vodyanoy/leshy/metelitsa/solovey/viy | 684/760/829/936/996 | 610/730/830/945/1040 |
| mini_bosses.json | `ttk.build_dps1`, `dps_growth`, `lo`/`hi` | 35.6, 0.086, 45/70 | 38.1, 0.21, 35/55 |
| tools/balance | `level_k`, caps in `boss_hp`/`mini_hp`; model_cfg `raise_p` | — | modelled; raise_p [0.15, 0.45, 0.6, 0.72, 0.8] (Сурица from run 1) |

## 3. After (sim, Былина, виток 0, median build)

| Location | Build dps | Room fight (s) | Damage index | Boss TTK (s) | Mini TTK (s) |
|---|---|---|---|---|---|
| 1 | 38.1 (was 35.6) | 7.1 (7.6) | 72 (76) | 66 | 40 (48) |
| 2 | 46.7 (38.8) | 9.5 (11.0) | 172 (200) | 72 | 43 (52) |
| 3 | 54.3 (42.1) | 10.6 (12.7) | 192 (229) | 79 | 46 (55) |
| 4 | 62.8 (46.9) | 11.2 (13.6) | 266 (323) | 88 | 49 (59) |
| 5 | 69.9 (47.9) | 11.9 (15.2) | 356 (455) | 96 | 52 (65) |

The build grows ×1.83 over a run (was ×1.35). Bosses keep the 66-96 s ramp. Room
fights at location 5 are 1.7× location 1 (was 2.0×). Пепел 12 Кощей: 153 s (was 192 s).

Кощей by виток (Былина, the test's formula): виток 0 ≈ 96 s, 10 ≈ 108 s, 19 ≈ 145 s
(was ≈ 280 s). Kikimora on виток 19 ≈ 96 s.

## 4. Not done (needs design or bigger code)

- Laws that reward the right answer (feint parried → stun ×1.5, dodged enemy open 0.6 s,
  risen corpse → Вспышка charge). Today they only take.
- Dead/must-pick tree nodes → counters of laws 1, 13, 16, 20; root_second vs crown_heir exclusive.
- Per-boss damage uptime in the TTK model (Горыныч hit only lying, Кощей immune outside the window).
- The peddler before the lair, armor tier 2/4 behaviour choices (Крепкий лоб, Чешуя…, «под бога»).
- Бор (location 2) darkness and the 1→2 damage step (×2.4).
- The sim still has no виток parameter; витки numbers above are formula-checked by tests, not simulated.
- No live play-test of this pass yet.

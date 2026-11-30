# Balance pass 7 — live damage growth (2026-11-30)

Follows `balance-pass-6-2026-11-30.md` and the independent re-rate
`rerate-pass-6-2026-11-30.md` (6.1/10). Its top finding was that the late bosses fall
as fast as Кикимора in live play (bot/model fight-time ratio 0.49 at location 1 down
to 0.31 at location 5), so the difficulty ramp exists only in the model.

## Method

1. `tests/integration/qa/qa_play_driver.gd` now logs damage by source. Every
   `Enemy.damaged` is bucketed by `Hit.Kind`, with a strike split by weapon id. A
   `boss_end` event carries `dmg_src`, `boss_hp`, `weapon` (id, quality, affix,
   multipliers) and the rune slot levels. A death carries the killer's state and phase.
2. Series `bot7a`: 5 god runs (`--qa-god --qa-dodge --qa-nav`, seeds 1–5, 1500 s),
   build b6840821. The first fit pooled them with `bot6g`. That series ran an older
   build (96776f12), and the re-rate caught the mix (see "Revision"). The final fit uses
   only the current build: `bot7a`, `bot7b` and `bot7c`, run 1 of each seed, 13 fights
   for each boss.
3. Effective damage a fight-second = boss damage ÷ fight time, for both the bot and the
   model (the model's is `DPS med × uptime`, from `run_sim`).

## What the bot shows

First fit, on the mixed builds (kept for the record; superseded below). Median
effective damage a fight-second, and the share of it from weapon strikes:

| Boss (loc) | Bot dmg/s | Model dmg/s | Bot ÷ model | ÷ Кикимора's ratio | Strike share |
|---|---|---|---|---|---|
| Кикимора (1) | 23 | 12.8 | 1.8 | 1.00 | 0.34–0.81 |
| Лихо (2) | 55 | 23.7 | 2.3 | 1.28 | 0.35–0.71 |
| Морена (3) | 70 | 27.5 | 2.5 | 1.41 | 0.35–0.54 |
| Горыныч (4) | 52 | 20.1 | 2.6 | 1.44 | 0.41–0.58 |
| Кощей (5) | 85 | 28.6 | 3.0 | 1.66 | 0.33–0.47 |

Two causes:

- **Rune damage the model does not count.** From location 2 on, STATUS and TICK
  (rune statuses, burn and shock ticks) carry 20–35 % of the boss damage, and FLARE and
  DASH a further 25–35 %. `BalanceModel.dps` covers each of these only through the
  slot statuses it knows about, and only at the model's rune counts.
- **Uptime.** The bot spends 0.74–0.87 of the Лихо and Морена fights in strike reach,
  against the model's 0.455 and 0.44. The pass-6 anchor of 0.50 was a free parameter,
  as the re-rate noted.

The Кикимора ratio (1.8) is the bot's skill over the model's median player. That is
expected, and it is held fixed. The excess **over** that ratio is what made the late
bosses short.

## Changes

| Change | Before (pass 6) | After | Why |
|---|---|---|---|
| `bosses.json` new key `live_k` | — | Лихо 1.04, Яга 1.04, Морена 1.08, Горыныч 1.31, Кощей 1.32 | hp needed for the bot's fight to follow the Былина ramp, over the pass-6 hp (fit below) |
| Лихо hp | 1875 | 1950 | × live_k |
| Яга hp | 750 | 780 | takes Лихо's factor: her 4 current-build fights are all run 2, with meta upgrades |
| Морена hp | 2200 | 2370 | × live_k |
| Горыныч hp | 1580 | 2070 | × live_k |
| Кощей hp | 2230 | 2940 | × live_k |
| Кикимора `contact_mult` | 0.8 (14.4) | 0.5 (9) | 10 of 16 honest deaths in pass 6 were to Кикимора, most by contact |
| Кикимора touch in `dive`, `open`, `down` | contact | 0 (`KikimoraBoss.TOUCH_OFF`) | sinking is a 0.5 s fade with no wind-up, and open or down is her punish window |
| `run_sim.gd`, TTK tests | uptime | uptime × live_k | the model keeps its TTK (`balance_pass7_test`: hp ÷ live_k = pass-6 hp ±2 %) |
| `qa_play_driver.gd` | — | damage by source, per-fight `fight_assist`, `summary_matches_stats` read from `RunSummaryScreen.lines()`, boss record reset at lair entry | data the re-rate asked for |

Model TTKs are unchanged by construction (`sim-after-pass-7-2026-11-30.txt`, Былина
ash 0: 70 / 80 / 88 / 95 / 101 s).

## The fit

For each boss, take the bot's fight seconds per hp point (median of 13 fights on the
current build). Kikimora at the Былина 890 hp then takes 34.9 s. The target for each
later boss is 34.9 × its ramp step ÷ 70 (Лихо 39.9, Морена 43.9, Горыныч 47.4, Кощей
50.4 s). The hp that gives the target is target ÷ (s per hp), divided by the tier
multiplier for its home tier (1.1 / 1.2 / 1.3 / 1.4) to give the `bosses.json` value.

| Boss | Fights | hp (`bosses.json`) | Bootstrap 90 % | live_k |
|---|---|---|---|---|
| Лихо | 13 | 1936 → 1950 | 1544–2449 | 1.04 |
| Морена | 13 | 2366 → 2370 | 2148–3488 | 1.08 |
| Горыныч | 13 | 2071 → 2070 | 1744–2556 | 1.31 |
| Кощей | 13 | 2942 → 2940 | 2319–3680 | 1.32 |

Лихо's interval includes his pass-6 hp. His factor is within noise of 1.0. The two late
bosses are the ones whose live fight was clearly short: Горыныч's heads lie down
longer for a skilled dodger, and Кощей's needle stage doubles the damage taken.

## Live check

### `bot7c`: 4 god + 4 honest (honest at 2000 s), on the 9-fight fit

On the 9-fight fit (Лихо 2050, Горыныч 2045, Кощей 2680), god run 1, fight seconds:

| Boss | Fights | Median | Ramp target |
|---|---|---|---|
| Кикимора (668, novice) | 15 / 33 / 27 / 26 | 26 | — (34.9 at 890) |
| Лихо | 59 / 53 / 45 / 36 | 49 | 40 |
| Морена | 54 / 37 / 50 / 26 | 43 | 44 |
| Горыныч | 46 / 57 / 40 / 27 | 43 | 47 |
| Кощей | 33 / 46 / 46 / 29 | 40 | 50 |

No fight needed god help (`fight_assist` false in all 26 god boss fights). The
old run-level `assist` flag had marked most of them.

Лихо came out long and Кощей short. Both are inside the 4-fight spread. These 4 fights
were then added to the fit (13 fights), which moved Лихо to 1950 and Кощей to 2940. The
13-fight values are not re-measured in their own series: one more series would add only
4 fights to 13.

Honest, 4 × 2000 s:

- **30 deaths. 5 (17 %) are to Кикимора** (hang strands 4, surface 1), down from 63 %
  in pass 6 and 43 % in `bot7b`. The rest are room enemies at locations 1–2: lunge 3,
  swell 3, idle 3, charge 2, smash 2, pull 2.
- 20 boss wins: Кикимора 15, Лихо 2, Морена 2 and Яга 1. **Two runs reached location 4**
  (honest3 run 7, honest4 run 5).
- hp lost in a boss fight (hero max 100): Кикимора median about 50, Лихо 0 and 74,
  Морена 12 and 66, Яга 44.
- `summary_matches_stats`: the check read Labels, but the screen draws its text. It now
  reads `RunSummaryScreen.lines()` and returns true on a 400 s check run.
- 24 `ASSIST_NEEDED`, all navigation or bot targeting. 17 are nav to a shrine enemy or a
  shut-encounter enemy (водяной 3, knight 2, crawler 2, balvan 3 …) or to a shrine. 7 are
  "took no damage for 25 s" on rootling, crawler, bloat, thrower and водяница. None is a
  fight the hero lost. The levels are being rebuilt in another thread, and the bot
  follows them there.

### `bot7b`: the first fit (Лихо 2400 … Кощей 3700)

God medians were 26 / 48 / 58 / 52 / 64 s. That is over the ramp for Морена, Горыныч and
Кощей, as the re-rate found. In the honest series 10 of 23 deaths were to Кикимора (43 %);
the first version of this report said 8 (35 %). Its 4 honest `boss_end` rows after a lost
lair carried the previous fight's hp, before the reset fix.

## Revision after the re-rate (rerate-pass-7-2026-11-30.md, 6.2/10)

| Re-rate finding | Done |
|---|---|
| live_k fitted on two builds; Морена, Горыныч, Кощей over by 20–45 % | refit on one build, 13 fights each |
| interval ±30 %, not ±15 % | bootstrap 90 % intervals in the fit table |
| Кикимора deaths 10 of 23, 8 without a wind-up | touch is 0 in dive, open and down; 5 of 30 in `bot7c` |
| run-level `assist` on `boss_end` | per-fight `fight_assist` |
| `summary_matches_stats` empty | filled, true |
| tautological `balance_pass7_test` | checks hp ÷ live_k against the pass-6 hp, and Кикимора's touch states |
| honest data stops at location 2 | 2000 s honest runs: two reached location 4 |
| Яга "2 fights" | 7 across the series, all run 2 with meta upgrades. She keeps Лихо's factor |

## Limits

- The bot dodges on frame-perfect reaction. A human loses more uptime, so the absolute
  TTK stays on the model, and only the **ratios** between bosses come from the bot.
- `live_k` is a correction, not a model of rune damage. STATUS, TICK, FLARE and DASH
  carry 45–65 % of the late-boss damage. Modelling them in `BalanceModel.dps` is the
  clean fix, and `live_k` should then return to 1.0.
- PR #29 (removing the darkness) changes the Flare and Лихо's lights_out phase. Лихо's
  factor gets re-measured once it merges.
- The run is 18–21 minutes against the 35–50 minute target (re-rate R5). That is level
  length, which the levels thread owns.

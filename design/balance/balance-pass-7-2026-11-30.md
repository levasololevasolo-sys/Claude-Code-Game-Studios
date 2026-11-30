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

Final values. They went through two revisions after independent re-rates; the history
is below.

| Change | Before (pass 6) | After | Why |
|---|---|---|---|
| `bosses.json` new key `live_k` | — | Лихо 1.31, Яга 1.31, Морена 1.26, Горыныч 1.32, Кощей 1.49 | hp needed for the bot's fight to follow the Былина ramp, over the pass-6 hp (fit below) |
| Лихо hp | 1875 | 2450 | × live_k |
| Яга hp | 750 | 980 | takes Лихо's factor: all her current-build fights are run 2, with meta upgrades |
| Морена hp | 2200 | 2780 | × live_k |
| Горыныч hp | 1580 | 2090 | × live_k |
| Кощей hp | 2230 | 3330 | × live_k |
| Кикимора `contact_mult` | 0.8 (14.4) | 0.5 (9) | 10 of 16 honest deaths in pass 6 were to Кикимора, most by contact |
| Кикимора touch in `dive`, `open`, `down` | contact | 0 (`KikimoraBoss.TOUCH_OFF`) | sinking is a 0.5 s fade with no wind-up; open and down are her punish window |
| Death to a fire vent, pendulum or Smorodina fire | killer "неизвестно", `killer_id` "" | named (`RunDirector.hazard_killer`) | both honest runs that reached location 4 died to an unnamed fire vent |
| `Hit.tag` | — | STATUS hits say what made them (steam, shock, cuts, death_spread, gloom, curse_blast) | the re-rate saw an untagged STATUS spike |
| `run_sim.gd`, TTK tests | uptime | uptime × live_k | the model keeps its TTK (`balance_pass7_test`) |
| `qa_play_driver.gd` | — | damage by source and tag, per-fight `fight_assist`, `summary_matches_stats` from `RunSummaryScreen.lines()`, boss record reset at lair entry | data the re-rates asked for |

Model TTKs are unchanged by construction (`sim-after-pass-7-2026-11-30.txt`, Былина
ash 0: 70 / 80 / 88 / 95 / 101 s).

## The fit (final)

There is one value per **seed**, because a seed replays nearly the same run. Seeds 1–5
take the median of their `bot7a`/`bot7b`/`bot7c` fights, and seeds 6–13 come from
`bot7d`. Each value is the bot's fight seconds per hp point, from god run 1. Over the 13
seeds, Кикимора at the Былина 890 hp takes 37.7 s. The target for each later boss is
37.7 × its ramp step ÷ 70. The hp for that target is target ÷ (median s per hp) ÷ the
tier multiplier (1.1 / 1.2 / 1.3 / 1.4). The 90 % interval is a bootstrap over seeds.

| Boss | Seeds | hp (`bosses.json`) | 90 % | live_k |
|---|---|---|---|---|
| Лихо | 13 | 2454 → 2450 | 2074–2981 | 1.31 |
| Морена | 13 | 2780 | 2116–3595 | 1.26 |
| Горыныч | 13 | 2090 | 1897–2499 | 1.32 |
| Кощей | 13 | 3328 → 3330 | 2942–4166 | 1.49 |

No interval includes the pass-6 hp. All four late bosses fell short of the ramp in live
play.

Damage by tag over `bot7d` (8 seeds × 5 bosses): STATUS is almost all steam
(Купала wet + burn), 8–33 % of a boss's damage, and TICK (burn) 4–19 %. No fight had
the 80 %-STATUS spike the re-rate saw in `bot7c` honest3 run 7. That fight's tags were
not logged yet, so its source is unknown. The bot also picks steam builds on every seed,
so these shares are this bot's, not a player's.

## Live check of the final hp (`bot7e`)

Eight more new seeds (14–21), god, 1500 s each. These ran on 4dhwzb **after the darkness
was removed** (PR #29: Оберег богов, Лихо «уходит в Навь»).

| Boss | Fights (s) | Median | Target |
|---|---|---|---|
| Кикимора (668, novice) | 27 / 29 / 31 / 26 / 32 / 22 / 24 / 28 | 27.7 | (36.9 at 890) |
| Лихо | 40 / 41 / 55 / 57 / 48 / 45 / 57 / 40 | 46.5 | 42 |
| Морена | 46 / 49 / 38 / 46 / 71 / 30 / 69 / 32 | 45.6 | 46 |
| Горыныч | 42 / 59 / 47 / 57 / 42 / 39 / 73 / 59 | 51.6 | 50 |
| Кощей | 63 / 69 / 26 / 64 / 82 / 27 / 55 / 60 | 61.7 | 53 |

- The live order rises: 28 → 47 → 46 → 52 → 62 s. Before this pass it was flat at 30–39 s.
  Лихо and Морена tie. Лихо runs +11 % over target with the new «Навь» phase, and Кощей
  +16 %. Both are inside the seed spread, so no further change was made.
- 0 of 40 boss fights needed god help (`fight_assist`).
- `summary_matches_stats` true in all 8 runs.
- Runs last 17–24 min against the 35–50 min target. That is level length, which the
  levels thread owns.

## Honest series (`bot7c`, 4 × 2000 s, on the first revision)

- **30 deaths. 5 (17 %) are to Кикимора's own blows** (hang strands 4, surface 1). That
  is down from 63 % in pass 6 and 43 % in `bot7b`. 2 more are her `pend` projectile still
  in flight after she returned to idle: telegraphed, but logged with `killer_st` idle.
- 20 boss wins, and **two runs reached location 4**. Both died there in room 1 to an
  unnamed CONTACT 12, a fire vent (now named).
- hp lost in a boss fight (max 100): Кикимора median about 50, Лихо 0 and 74, Морена 12
  and 66.
- 24 `ASSIST_NEEDED`, all navigation or targeting (17 nav, 7 "no damage 25 s"). In
  honest mode an assist marks the run assisted and keeps going. Those runs are counted
  apart, not ended, so the series still collects deaths past them.

## Revision 1, after rerate-pass-7-2026-11-30.md (6.2/10)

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

## Revision 2, after rerate-pass-7b-2026-11-30.md (5.9/10)

| Re-rate finding | Done |
|---|---|
| "13 fights" were 5 seeds replayed; the Лихо interval was wider than claimed | one value per seed; 8 new seeds (`bot7d`), then 8 more to check (`bot7e`) |
| late fights flat (49 / 43 / 43 / 39 s); final hp never run | refit, then run on new seeds: 47 / 46 / 52 / 62 s |
| `summary_matches_stats` false in `bot7c` | that series ran before the fix; true in all 8 `bot7e` runs |
| unnamed CONTACT deaths at location 4 | fire vent; `hazard_killer` names it, with a test |
| untagged STATUS spike | STATUS hits tagged; no spike in 40 tagged fights; steam 8–33 % |
| Кикимора idle projectile deaths | her `pend` projectile in flight after the throw, telegraphed; logged as idle because her state moved on |
| `balance_pass7_test` hp ÷ live_k is a tautology | kept as a model-TTK guard (the sim reads `uptime × live_k`), with the touch and hazard tests beside it; bot logs are not read by unit tests (no file IO) |

## Limits

- The bot dodges on frame-perfect reaction. A human loses more uptime, so the absolute
  TTK stays on the model, and only the **ratios** between bosses come from the bot.
- `live_k` is a correction, not a model of rune damage. STATUS, TICK, FLARE and DASH
  carry 45–65 % of the late-boss damage. Modelling them in `BalanceModel.dps` is the
  clean fix, and `live_k` should then return to 1.0.
- PR #29 (removing the darkness) is merged, and `bot7e` ran on it. Лихо with his
  «Навь» phase came out at +11 % over target, inside the spread.
- The run is 18–21 minutes against the 35–50 minute target (re-rate R5). That is level
  length, which the levels thread owns.

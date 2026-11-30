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
2. Series `bot7a`: 5 god runs (`--qa-god --qa-dodge --qa-nav`, seeds 1–5, 1500 s).
   Pooled with `bot6g` (pass 6, same build), that gives 10 fights for each of the five
   location bosses.
3. Effective damage a fight-second = boss damage ÷ fight time, for both the bot and the
   model (the model's is `DPS med × uptime`, from `run_sim`).

## What the bot shows

Median effective damage a fight-second, and the share of it from weapon strikes:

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

| Change | Before | After | Why |
|---|---|---|---|
| `bosses.json` new key `live_k` | — | Лихо 1.28, Яга 1.28, Морена 1.41, Горыныч 1.44, Кощей 1.66 | the bot's dmg/s over the model's, relative to Кикимора (table above; Яга takes Лихо's value, with only 2 fights of her own) |
| Лихо hp | 1875 | 2400 | ×live_k: model TTK unchanged, live fight longer |
| Яга hp | 750 | 960 | same |
| Морена hp | 2200 | 3100 | same |
| Горыныч hp | 1580 | 2275 | same |
| Кощей hp | 2230 | 3700 | same |
| Кикимора `contact_mult` | 0.8 (14.4) | 0.5 (9) | 10 of 16 honest deaths in pass 6 were to Кикимора, most by contact |
| `run_sim.gd`, TTK tests | uptime | uptime × live_k | the model now predicts the live fight |

Model TTKs are unchanged by construction (`sim-after-pass-7-2026-11-30.txt`, Былина
ash 0: 70 / 80 / 88 / 95 / 101 s). The live fight lengthens instead.

## Live check after the change

Series `bot7b`: 4 god and 4 honest runs, seeds 1–4, 1500 s each, run on the changed
data. Evidence is in `production/qa/evidence/live-run-2026-11-30/bot7b/`.

God, first run of each seed, fight seconds:

| Boss | Pass 6 + 7a median (10 fights) | Pass 7 (4 fights) | Pass 7 median | Model ramp (Былина) |
|---|---|---|---|---|
| Кикимора (668 hp, novice) | 30 | 16 / 34 / 26 / 26 | 26 | 70 |
| Лихо | 37 | 81 / 47 / 32 / 50 | 48 | 80 |
| Морена | 37 | 61 / 56 / 38 / 60 | 58 | 88 |
| Горыныч | 39 | 49 / 57 / 52 / 53 | 52 | 95 |
| Кощей | 36 | 43 / 81 / 58 / 70 | 64 | 101 |

The live order now rises from location 1 to location 5. Before this pass it was flat,
at 30–39 s. The bot-to-model ratio is now 0.37 / 0.60 / 0.66 / 0.55 / 0.63. Кикимора's
0.37 is on her novice 668 hp, which is ×0.75 of the Былина 890 the ramp uses. At 890 the
ratio is about 0.50, so location 1 now sits slightly *below* locations 2–5, not above
them. Горыныч (52 s) falls just under Морена (58 s) where the ramp wants him above her.
That is inside the spread of 4 fights, so his `live_k` was left alone.

Honest (no god, `--qa-honest`):

- **23 deaths. 8 of them (35 %) are to Кикимора's states** (hang, dive, push, down),
  against 10 of 16 (63 %) in pass 6. The rest fall in the location 1–2 rooms.
- 10 boss wins: 9 Кикимора and 1 Морена at location 2 (33 s, 59 % hp left). No honest
  run reached location 3 inside 1500 s. The raised late hp is therefore checked by the
  god series only.
- 17 `ASSIST_NEEDED`, all of them navigation: water and flying enemies the bot cannot
  reach for a shrine (водяной 7, леший 2, bloat 2), the spring before the lair (4), and
  crawler 2. None is a fight the bot could not win. The levels are being rebuilt in
  another thread. These will be re-read on the new levels.

Logging fix found on the way: a fight the hero died in never reached `boss_end`, so its
`boss_hp` leaked into the next `boss_end` (an honest "Кикимора 2640 hp"). The record now
resets when the lair is entered.

## Limits

- 10 fights for each boss. The spread is wide (Лихо 24–87 s), so `live_k` is known to
  about ±15 %.
- The bot dodges on frame-perfect reaction. A human loses more uptime, so the absolute
  TTK stays on the model, and only the **ratios** come from the bot.
- `live_k` is a correction, not a model of rune damage. Modelling the rune statuses
  and ticks directly in `BalanceModel.dps` is the clean fix. Once that is done,
  `live_k` should move back to 1.0.

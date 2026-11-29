# Хозяева мест: why they exist and what they give (decision, 2026-11-29)

Synthesised from three design passes: systems, economy and narrative.

## Principle
- The door is optional, with a strong pull. It is never a mandatory key, because a key would kill the choice.
- If you skip it, the boss plays exactly as it does now.
- If you take it, you pay with the other fork reward and about 20–30% HP. You get a trophy that weakens THIS location's boss for the current run.
- Fiction: Кощей bought each Хозяин with stolen souls, to keep from the hero what can bring the location boss down. «Навь течёт обратно», so the trophy lasts one run only.

## Reward on a kill (every run)
1. **«Трофей хозяина»** (lasts the run; stored in RunState.trophies).
   - **«Слово против хозяина»** (common to all five), applied to the matching location boss:
     - the Надлом meter starts at 0.35;
     - the weakness label shows from phase 1;
     - matching weakness runes get +0.15 to the С-14 multiplier, still clamped to 0.7–1.3.
   - Its own run passive.
   - Its own boss mod.
2. **«Хозяйская доля»:** 35 embers + 6 res. Embers are multiplied by embers_mult; res is not.
   - The Голодная доля curse does not zero it (it pays flat, like a lair).
   - No heal and no cores.

## The five

| Хозяин | Trophy | Run passive | Boss mod |
|---|---|---|---|
| Водяной | «Ключ-родник» | water slow 0.6→0.85, water dps→0 | Кикимора: flood state rises less/ends sooner; p2 grab warning 0.8→1.1 s |
| Леший | «Лешачий мох» | first hit on an unaware enemy ×1.5 | Лихо: noise ×0.6; darkness 4.0→3.0 s (Яга, if she is the Бор boss: same Слово only) |
| Метелица | «Последний сноп» | cold build-up −30% | Морена: finisher cache ready from the start of the last phase; cold rate 0.16→0.10 |
| Соловей-разбойник | «Звено цепной башни» | Вспышка stuns ordinary enemies 0.5 s | Горыныч: off-screen warning 0.8→1.1 s; bite window 1.7→2.1 s |
| Вий | «Железное веко» | "light" lore signs visible in the dark | Кощей: needle cache shown (the note_needle trigger); «смертный» window 6→8 s |

Use the real keys where they exist in boss data. Where a mechanic does not exist, implement the nearest existing knob and note it.

## First kill on a save (meta)
- **«Печать хозяина»:** stored in MetaState.hosts as [ids]. It is saved at the kill, not when the run banks.
- +25 bonus embers.
- A Летопись page «Сказ о хозяине».
- The trophy goes on Баюн's shelf, with one былина line.
- Потап reacts to the chain link: «Наше. С башни.»
- **All five (story flag hosts_all):**
  - Кощей gets a line in the truth/ending scene: «Пятерых купил. Пятерых ты перекупил. Счёт не сходится.»
  - «Хозяйский выбор» unlocks: on later kills, choose the normal trophy or the «заветный» one (the boss mod at double strength, no run passive).

## Door rules
- At most one dangerous door per location.
- Never on the save's first run.
- Never in the same fork as the Перекрёсток door.
- Seals and trophy effects never scale with Пепел or Витки; only embers do.

## Lines

| Хозяин | Defeat line | Ждан picks up the trophy |
|---|---|---|
| Водяной | «Ключ мой забирай. Вода и без ключа найдёт, где течь.» | «Родник в горсти. Холодный, живой. Топь его слушается.» |
| Леший | «Иди, иди. Только тише. Мне тоже от тебя не спится.» | «Мох с его бороды. Нить в нём не звенит.» |
| Метелица | «Заметала, заметала… а весна всё равно придёт. Бери.» | «Сухой сноп. Под снегом лежал, а сухой.» |
| Соловей | «Свистеть не буду. Нечем. Звено твоё, забирай.» | «Звено от нашей цепи. Потап узнает.» |
| Вий | «Подняли мне веки… а смотреть пришлось на тебя.» | «Веко тяжёлое. Сквозь него видно, где спрятано.» |

## Pure functions (TrophyRules, unit-tested)
- break_start(has, cfg)
- weak_phase(has, last)
- weak_mult(base, bonus, lo, hi)
- apply_boss_mods(row, mods, mult): returns a copy; the input is unchanged
- door_allowed(runs, fork_has_cross, shown_tiers, tier)
- reward(first, cfg, embers_mult)
- trophy_for(boss_id, table)
- choice_open(hosts)

## Tuning (mini_bosses.json "reward")
mini_embers 35, mini_res 6, mini_first_bonus 25, break_start 0.35, weak_bonus 0.15.

## Telemetry targets
- The door is taken in 40–70% of the runs that offer it.
- The win-rate gap with and without the fight stays within 5 points.

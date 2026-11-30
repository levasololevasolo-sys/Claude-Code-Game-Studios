# Game Brief: Chur: Last Light of Nav

> Rewritten 2026-11-29 from the code, `assets/data/` and `git log` (game branch
> `claude/project-thread-4dhwzb` at 898d379). It describes what exists, not plans.
> Everything listed is merged into the game branch (wave 3 merge). The owner's original intake answers and after-play notes
> are in this file's git history (before this rewrite). System → file map:
> `design/systems-index.md`.

**Name.** «Chur: Last Light of Nav» everywhere: window, logo, prologue title card, exports, docs (owner's decision
2026-11-30; the working title was «Навь» / «Nav»). Not translated. «Навь» stays the name of the
world (the underworld), the hardest difficulty and the Навьи creatures; Чур is also an NPC and the
chur lamps, which keep their names.

**Pitch.** Ждан, a bogatyr who fell on the Калинов мост the night Кощей broke it, is held to
life by the red thread of Пряха Доля (Мокошь). Навь has flooded the living world. Each run he
cuts through five locations of the Slavic underworld, takes the gods' powers as runes, and every
blow charges his god's amulet until it bursts as a Вспышка that also lights the dark.

**Genre / platform.** 2D side-view action roguelite, PC (Windows export presets and a build
workflow exist). Godot 4.7, GDScript. All player text in Russian. Keyboard and mouse, gamepad
bindings, rebinding.

## Pillars
1. **Light is a rule.** The room is dark; the amulet's charge is how far you see. Навьи creatures
   only show in light, and the Вспышка is both an attack and a lamp.
2. **Fight with the tale.** Folk weaknesses decide fights: «Закон нечисти» rules per enemy family,
   a boss weakness to build toward, folk-weapon finishers, environment executions.
3. **A build that can break the game.** Fourteen gods, rune rarity, duos and legends, weapon
   affixes and forge upgrades; every run draws different patrons.
4. **Death moves you forward.** Embers, armor, vows, seals and story all advance on a lost run.

## Core loop: run → base
1. At the gate of the base «Застава»: draw a Доля start card, take a start rune.
2. Each location is a generated graph level (or chained rooms) of fights; a fork of 2-3 doors shows
   what lies behind each (god rune, forge, resource, heal, weapon, Перекрёсток, dangerous door, Встреча).
3. The location ends at its lair boss and a Привал (heal, save, the Коробейник, next location or home).
4. Death or win: run summary (embroidered towel, Баюн's былина), back at the base spend
   embers and resources, then a new run.

## Systems that exist now
- **Combat.** Run, double jump, dash, combo strikes, up/down strikes with pogo, hit stop and knockback.
  Parry (`parry_rules.gd`). Надлом break meter on elites and bosses. Crit by condition per weapon body.
  Severing: limb zones cut arms and heads, a cut head flies into other enemies. Казнь средой
  (environment executions of broken enemies). Удаль kill streaks. Two hands: a spare main weapon and
  Перехват, a swap strike inside the finisher window. 22 main weapons + the stick, 12 secondary weapons
  with aiming, quality 1-3, rarity and affixes.
- **Amulet and Вспышка.** Four amulets (Коло, Луч, Волна, Узел) give the Flare's shape, the
  Flare-slot god gives its element. The darkness layer, nav light reveal and dark audio filter.
- **Gods and runes.** 14 gods, 89 runes (strike, dash, flare, passive, aura «Сияние», 23 duos,
  2 legends, Передышка). Rarity simple / light / gold / epic. Run patrons with a duo pity counter.
  Горн Сварога forge: weapon reforges, a guaranteed forge door. The Пророк calls or bans gods after
  the first win. Boss weakness as a build target (С-14).
- **Route doors.** God doors, the forge, Род, resource, heal, arms; Перекрёсток (a deal with Недоля:
  a curse that turns into a gift, gifts last to the end of the location); the dangerous door of the
  mini-boss; «Встреча» with 11 trail events and barks. Encounter kinds
  (ambush, defend, bombard, nest; locked rooms) and a per-room threat budget. «До третьих петухов» hut timer before a lair.
- **Locations and bosses.** 1 Топь Кикиморы (Кикимора), 2 Тёмный бор (Лихо Одноглазое, or Баба Яга),
  3 Царство Морены (Морена), 4 Калинов мост (Змей Горыныч, a giant boss beyond the frame),
  5 Кощеево царство (Кощей Бессмертный). Each boss has three phases, extra moves per full clear,
  and a kneel-and-finish with a folk weapon. 31 ordinary enemy kinds with elite marks and pack recipes;
  the Навий витязь elite gives a rune, weapon or chest.
- **Mini-bosses and trophies.** Five Хозяева мест (Водяной, Леший, Метелица,
  Соловей-разбойник, Вий), one optional dangerous door per location. A kill gives «Трофей хозяина» for
  the run (a passive plus a weaker matching location boss: Надлом starts at 0.35, weakness shown from
  phase 1) and «Хозяйская доля» (35 embers, 6 res). The first kill on a save gives a «Печать хозяина»,
  a Летопись page and +25 embers; all five open «Хозяйский выбор». Rules: `design/gdd/mini-boss-rewards.md`.
- **Meta.** Five armor slots with tiers (embers, resources, hearts). Пепел 2.0: 15 vows kept by the
  Пророк, opened by boss kills and wins. Доли: 12 start cards. Перекрёсток gifts. 11 artifacts from the
  first full clear open 11 seal kinds in seal rooms. «Летопись Нави» codex at Ведунья Сова. Узел гибели:
  the knot keeps part of the lost embers, guarded next run by the killer (blood grudge). Shop, Мокошь's
  offer of a gentler level after many deaths, onboarding that opens mechanics run by run.
- **Story and ending.** Playable prologue «Ночь на мосту»; first win «На нитке»; Кощей's truth on a
  needle win; base NPCs (Доля, Сова, Потап, Офеня, Пророк, Чур, Баюн) with an event-picked dialogue
  bank; death as a thread pulling the hero up. the main line to the true
  end «Мост цел» (a needle win after 4 wins: walk the bridge, cross or stay) and the былина.
- **Difficulty and accessibility.** Сказка / Былина / Навь levels. Settings tabs: rebinding, volumes,
  shake, flash, darkness filter, particles, threat colours and colourblind profiles, damage numbers
  (off by default), game speed 60-100%, reduce motion, high-contrast wind-ups, low VFX, fullscreen,
  vsync, FPS cap. Perf budgets with a gate script.

## Still placeholder art
- **Mini-bosses**: procedural shapes in the moonlit palette with ink outline (`sheet` empty in
  `mini_bosses.json`) until the image service is back.
- **Баба Яга**: no drawn sheet under `assets/art/`; drawn in code.
- Finale figures (Мирон, Морена on the bridge, the souls) are ink shapes in code.
- UI screens (main menu, pause, settings, difficulty, god choice), the amulet HUD ring, doors, reward
  orbs, chests, seals, artifact icons, cut limbs and hero shots use code-drawn placeholder looks.
- Drawn art exists for the hero (7 tiers), all 31 ordinary enemy kinds, five lair bosses, base NPCs,
  boss posters, backdrops and props.

## Kill condition and audience
- **Kill condition:** if the Вспышка still feels like a button you press, not a moment you build toward.
- **For** players of fast action roguelites who want to feel clever and strong as a build comes together.
- **Avoid:** pixel art; Dead Cells' and Hades' names, art and story; an insect or bug-kingdom look.

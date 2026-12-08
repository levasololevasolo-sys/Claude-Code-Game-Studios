# Заказ: анимации всех мобов и героя (2026-11-30)

Просьба пользователя: «анимации нужны у всех мобов и героя». Болото (balvan, crawler, thrower, bloat, shishiga, bognitsa, vodyanitsa, kikimora), Яга, Горыныч-головы, слепое Лихо и рывок Кощея уже сделаны цельными кадрами из w4. Ниже всё остальное.

Правила как в w4: эталон STYLE_MASTER_ref.png, фон #FF00FF, фигура смотрит ВЛЕВО, кадры в ряд, одна линия земли, зазор ≥ 40 px, масштаб ±10% к idle того же персонажа, внутренний пурпур < 0.1%. Имена `enf_<kind>_<anim>.png`, push в `assets/art/incoming/w4/enemies/`. Дизайн каждого моба — как его нынешний спрайт в игре (`assets/art/sprites/enemies_drawn/<kind>/<kind>_idle.png`, перерисовать в мастер-стиле, не менять образ). Анимация `_w` — замах (кадры заканчиваются в позе перед ударом), без `_w` — сам удар.

Сначала проверь очередь (406–428, 461–557): что из этого уже в ней, не дублируй.

## Мобы

| kind | локация | анимации (кадров) |
|---|---|---|
| likho | bosses | idle 6, move 8, leap_w 5, leap 5, land 4, gaze_w 6, gaze 4, lunge_w 5, lunge 4, woe_w 6, woe 4, summon_w 6, summon 3, roar 8, hurt 3, intro 10, death 12, blind_idle 4, blind_charge 6, blind_smash 4, blind_stun 4 |
| morena | bosses | idle 6, move 6, breath_w 6, breath 4, spears_w 5, spears 4, scythe_w 6, scythe 4, dive_w 6, dive 3, stuck 4, unstick 4, mirror_w 6, summon_w 6, summon 3, roar 8, hurt 3, intro 10, death 12 |
| zmeyonysh | bridge | idle 8, move 8, windup 5, throw 5, attack 5, hurt 3, death 8 |
| letavets | bridge | idle 6, move 6, windup 5, attack 4, dive 4, spit 5, hurt 3, death 8 |
| polkan | bridge | idle 8, move 8, windup 5, attack 5, charge 6, hurt 3, death 8 |
| ognevitsa | bridge | idle 8, move 8, song 8, windup 5, attack 5, hurt 3, death 8 |
| anchutka | bridge | idle 8, move 8, windup 5, attack 5, cling 6, hurt 3, death 8 |
| shulikun | bridge | idle 8, move 8, windup 5, attack 5, hurt 3, death 8 |
| ringer | forest | idle 8, move 8, call 6, vanish 6, appear 6, windup 4, attack 5, hurt 3, death 8 |
| rootling | forest | idle 6, move 8, burrow 6, under 4, windup 5, attack 5, hurt 3, death 8 |
| bat | forest | idle 6, move 6, windup 5, attack 4, dive 4, spit 5, hurt 3, death 8 |
| sentry | forest | idle 6, move 8, windup 5, attack 5, block 4, hurt 3, death 8 |
| suchkovik | forest | idle 6, windup 5, throw 5, attack 5, hurt 3, death 8 |
| lesavka | forest | idle 6, move 8, flee 8, whistle 6, windup 4, attack 4, hurt 3, death 8 |
| wolf | frost | idle 8, move 8, windup 5, attack 5, hop 5, hurt 3, death 8 |
| jelly | frost | idle 8, move 8, windup 5, attack 5, hurt 3, death 8 |
| karachun | frost | idle 8, move 8, windup 5, attack 5, slam_end 6, poke_wind 4, poke 4, hurt 3, death 8 |
| snezhnitsa | frost | idle 8, move 8, windup 5, attack 6, hurt 3, death 8 |
| sosulnik | frost | hang 6, shake 6, fall 2, land 8, idle 6, move 6, windup 5, attack 4, hurt 3, death 8 |
| mara | frost | idle 8, move 8, windup 5, attack 4, hurt 3, death 8, raise 6 |
| bone_warrior | koschei | idle 6, move 8, windup 5, attack 5, block 4, hurt 3, death 8 |
| bone_archer | koschei | idle 8, move 8, windup 5, throw 5, attack 5, hurt 3, death 8 |
| vran | koschei | idle 6, move 6, windup 5, attack 4, dive 4, spit 5, hurt 3, death 8 |
| kladovik | koschei | idle 8, move 8, call 6, vanish 6, appear 6, windup 4, attack 5, hurt 3, death 8 |
| statue | koschei | idle 8, move 8, windup 5, attack 5, slam_end 6, poke_wind 4, poke 4, hurt 3, death 8 |
| kostnik | koschei | idle 6, move 8, burrow 6, under 4, windup 5, attack 5, hurt 3, death 8 |
| koschei | koschei | idle 6, move 6, breath_w 6, breath 4, spears_w 5, spears 4, scythe_w 6, scythe 4, dive_w 6, dive 3, stuck 4, unstick 4, mirror_w 6, summon_w 6, summon 3, roar 8, hurt 3, intro 10, death 12, dash_w 4, dash 4 (без dash_w и dash: они уже есть) |

Всего листов мобов: 259. Боссы в списке (morena, likho, gorynych, koschei): только те анимации, которых ещё нет в w4.

## Герой (Ждан, облик t1)

Уже есть w4: idle, run. Нужны цельными кадрами в той же модели (самый удачный Ждан из w4, оружие в левой руке допустимо — пользователь согласен, но стоять ровно): dash, roll, jump, fall, hurt, death, flare (вспышка амулета), strike_1, strike_2, strike_3 (тройная связка мечом), strike_up, strike_down, parry_blade. Имена `hero_t1_<anim>.png`, push в `assets/art/incoming/w4/hero/`. Число кадров: 4–8 по смыслу, одинаковый масштаб с idle.

Парирования других видов оружия (hammer, spear, sickles, staff) и облики t2–t8 — после мобов.


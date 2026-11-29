# Заказ волны 2: Вий, Водяной и ассеты локаций 4–5 (VD-01 + LD-9), 2026-11-29

Источник: `status/tz/art-director.md` (VD-01) и `status/tz/level-designer.md` (LD-9).
Стиль для всего заказа: `art-requests/hero-frames/ref/STYLE_MASTER_ref.png` — толстый тёмный контур `#0e0a08`, плоская заливка, один холодный лунный блик сверху, русская лубочная графика, «сказка, а не хоррор». Фон плоский `#FF00FF` (или альфа), без текста, без тени на полу. Размер в листе — 2× от игрового.

Приоритет: **A (VD-01) первым** — без него визуал упирается в кэп 4.5. Потом B1–B9. B10–B12 — для волны 3, можно позже.

---

## A. VD-01 — мини-боссы Вий и Водяной (их нет в queue.json)

Готовые промпты и раскадровка уже есть: `art-requests/mini-bosses/PROMPTS.md`, разделы «1) vodyanoy» и «5) viy». Их нужно добавить в очередь генерации со следующими уточнениями VD-01:

- Анимации: `idle 6, move 6, attack1 6, attack2 6, attack3 6, hurt 2, death 6, kneel 4` (attack1–3 — это `mv.anim` из `assets/data/mini_bosses.json`: у Вия attack1 = взгляд «поднимите веки», attack2 = «железная рука»/трещина в земле, attack3 = «слуги»; у Водяного attack1 = водоворот/волна, attack2 = струя из земли, attack3 = утопленники).
- Все смотрят ВЛЕВО, одинаковый масштаб и линия земли во всех кадрах, 80+ px между фигурами.
- **Вий**: грузный земляной старик, железное лицо, веки до земли, рост 1.8–2.0 героя (в листе ~400 px при герое ~210). В фазе 2 (attack1 кадры 4–6 и отдельный кадр `idle_p2`) веки подняты, глаза `#FF8A3D`. Палитра: железо `#76707e`, ржавчина `#8e7f6e`, акцент `#d4bc8a`.
- **Водяной**: дед-лягух, борода из тины, мельничное колесо или коряга за спиной, мокрая кожа `#4D6A5A`, глаза `#c8f07a`, рост 1.5 героя (~315 px в листе).
- Имена файлов: `char_mb_viy_<anim>.png`, `char_mb_vodyanoy_<anim>.png`. Папка на ПК: `D:\NavArt\final\mini-bosses\viy\` и `...\vodyanoy\`.
- Приёмка: ревью по формату `incoming/w4/review.md`, ACCEPT по всем листам; после подключения переснять кадры `mb-viy-p1-gaze`, `mb-viy-kneel`, `mb-vodyanoy-p1-spout`, `mb-vodyanoy-kneel`.

## B. LD-9 — ассеты локаций 4–5 и Дубовой тропы

Игровые размеры указаны ниже, генерировать 2×. Готовые файлы класть в `assets/art/level/<loc>/` (`bridge`, `koschei`, `oak`). В игре сейчас стоят заглушки из текущих тайлов, код уже ждёт эти ключи.

| # | ассет | игровой размер | кадры | промпт (EN) |
|---|---|---|---|---|
| B1 | Рушащийся пролёт (`R`) | 40×20, лента из 4 тайлов | 3: целый / трещит / падает | Charred wooden bridge plank segment over a river of fire, iron nails, soot, three states in a row: intact, cracking with glowing ember cracks, breaking apart with falling splinters. Side view, tileable horizontally. |
| B2 | Огонь Смородины (`f`) | 640×60 | 8, петля | River of fire seen from the side, low rolling flames and molten surface, orange `#e0662e` to yellow core, dark red edges, seamless horizontal loop, 8 frames of flame cycle. |
| B3 | Жаровая отдушина (`j`) | 40×160 | 6: 2 телеграф + 4 столб | Cracked stone vent in a bridge deck; frames 1–2 glowing embers and smoke puffs (warning), frames 3–6 a tall pillar of fire 4 tiles high, then fading. |
| B4 | Сломанный щит героя (ориентир) | 120×120 | 1 | A huge broken round Slavic warrior shield stuck in the bridge ruins, split in half, faded red paint and iron boss, a broken spear beside it, soot and chains. Background prop. |
| B5 | Светец Кощея (`Y`) | 40×80 | 4: погашен + 3 горит | Tall iron torch-holder (svetets) made of bone and patinated bronze `#9FE0C8`, unlit; then lit with a cold pale-green flame, 3 flicker frames. |
| B6 | Решётка (`Q`) | 40×160 | 2: закрыта / поднята | Portcullis of bones bound with patinated bronze bars, vertical, closed; second frame raised showing only the bottom teeth. |
| B7 | Цепной маятник (`M`) | 60×200 | 1 спрайт + цепь-тайл 20×40 | Heavy swinging iron weight with spikes, shaped like a coffin lock, hanging on a thick chain; separate tileable chain link segment. |
| B8 | Дуб с цепями и сундуком | 320×400 | 2: сундук закрыт / открыт | Ancient oak tree bound with heavy chains, an iron-bound chest hanging from the chains in the crown; second state chest broken open and empty. Foreground prop, Koschei's realm, patina green accent. |
| B9 | Заяц, утка, яйцо, игла | 60×40 | заяц бег 6, утка полёт 6, яйцо 1, игла 1 | Slavic fairy-tale hare running (6 frames), wild duck flying (6 frames), a speckled egg, a long dark needle with a broken tip glowing faintly. Facing left. |
| B10 | Скрепа пролёта + сундук клада (LD-6) | 60×80 | 1+1 | — (волна 3) |
| B11 | Иконки миникарты: encounter, elite, lore, seal, meet, forge, oak, landmark (LD-7) | 16×16 | по 1 | Flat ink icons, readable at 16 px. **oak нужна в волне 2** (иконка Дубовой тропы) |
| B12 | Тайлы корни `r`, лёд `i`; ориентиры «изба Яги», «трон Морены» (LD-8) | 40×40; 320×320 | по 1 | — (волна 3) |

Палитры (из LD-5): мост — небо `#1a0e0c`, кромка/акцент `#e0662e`, `#ff9a5a`; Кощеево царство — `#120c1c`, акцент патина `#9fe0c8`, `#c8e8dc`. Золото врагам Кощея нельзя.

Приёмка: файлы лежат в `assets/art/level/<loc>/`, их проверил art-director.

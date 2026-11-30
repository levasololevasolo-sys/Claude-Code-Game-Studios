# Заказ: избы в разрезе (интерьеры) для входа в избу (тред «Переделка уровней», LR-9)

Дата: 2026-11-30. Владелец 2026-11-30: «внутри нету крыши в здании, которое ты заходишь, нужно перерисовывать, чтобы казалось, что ты заходишь именно в этот дом».
Исполнитель: облако (тред «Выжать максимум»), модель по ASSIGNMENT.md.

## Что нужно

Три картинки. Каждая показывает **ту же избу, что на фасаде**, в разрезе: передняя стена снята, видно горницу. Силуэт, крыша, брёвна, цвет, свесы, конёк, снег и сосульки остаются как на фасаде.

| Файл (положить рядом с фасадом) | Образец (передать картинкой-референсом) | Холст |
|---|---|---|
| `assets/art/rooms/swamp/izba_cutaway.png` | `assets/art/rooms/swamp/izba_facade.png` | 2816x1584 |
| `assets/art/rooms/forest/izba_cutaway.png` | `assets/art/rooms/forest/izba_facade.png` | 2464x1584 |
| `assets/art/rooms/morena/izba_cutaway.png` | `assets/art/rooms/morena/izba_facade.png` | 2464x1584 |

Мост берёт избу Бора, Кощеево царство берёт избу Топи. Отдельные картинки для них не нужны.

## Требования к каждой картинке

- **Тот же холст и то же место.** Изба стоит на холсте ровно там же и в том же размере, что на фасаде: та же ширина, тот же низ, тот же конёк. Игра кладёт разрез точно на место фасада, поэтому силуэт должен совпасть.
- **Крыша остаётся.** Двускатная крыша с той же кровлей видна в разрезе: стропила и обрешётка изнутри, конёк, свесы.
  - Морена: снег на крыше и сосульки по свесам, как на фасаде.
  - Бор: еловые лапы на скатах.
  - Топь: мох. Избу Топи рисовать **без свай**: в игре фасад Топи обрезан по помосту, низ избы — пол горницы.
- **Внутри.** Задняя стена из тех же брёвен, что снаружи.
  - Белёная русская печь с устьем и огнём.
  - Полати под потолком, широкая лавка, стол, красный угол с вышитым рушником.
  - Утварь: горшки и ухват, прялка, бочонок, связки трав под потолком.
  - 1–2 окна в задней стене с тёплым светом.
- **Свет и пол.** Тёплый свет от печи и окон (#FF9A3C, сердцевина #FFB060). Пол дощатый, на той же линии земли, что низ фасада.
- **Боковые стены.** Срезы брёвен видны торцами по краям, чтобы читалось «разрез дома».
- **Фон.** Сплошной `#FF00FF` (как у фасадов), без земли вокруг, без теней на фоне.
- **Стиль.** Как у фасадов (`izba_facade.png`) и эталона `art-requests/hero-frames/ref/STYLE_MASTER_ref.png`: чёрный контур, плоская заливка с мягкими тенями, тот же масштаб брёвен.

Промпт-основа (к префиксу `P` из `art-ai/prompts.py`, фасад как референс-картинка):
`"... Draw the SAME log house as the reference image, same size, same position on the canvas, same roof, same logs and colours, but as a CUTAWAY: the front wall removed so we see inside. Keep the full gable roof with its rafters and ridge visible from inside (keep snow and icicles / spruce branches / moss on the roof exactly as in the reference). Inside: a whitewashed Russian stove with fire in its mouth, sleeping shelf (polati) under the ceiling, a wide bench, a table, a red corner with an embroidered towel, clay pots and an oven fork, a spinning distaff, dried herbs hanging from beams, one or two back-wall windows with warm light. Warm firelight. Plank floor on the same ground line. Log ends visible at the cut side walls. Flat #FF00FF background, nothing outside the house."`

## Встраивание (тред «Переделка уровней»)

`tools/level-proto/izba_art.py` режет картинку ключом `#FF00FF`, обрезает так же, как фасад, и сохраняет `<loc>/izba_cutaway_cut.webp`. Потом записывает её в `izba_art.json` (`cutaway`).

`IzbaHouse` внутри рисует разрез ровно на месте фасада вместо коробки, сделанной кодом.

# «Свет — это правило»: доказательства волны 1 (29.11.2026)

ТЗ: /mnt/project-files/last-lumen/status/tz/creative-director.md (CD-1, CD-2, CD-3, CD-4, CD-5, CD-7),
systems-designer.md (SD-02). Снято проверкой `tests/integration/amulet/light_check_driver.gd`:

    godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility --resolution 1920x1080 -- \
      --light-check=<dir> --tier=<1..5> --fresh

Кадры уменьшены до 1280×720 JPEG. Логи: light-check-log-L1..L5.txt, lore-check-log.txt.

| Папка | Что на кадрах |
|---|---|
| darkness/ | CD-1: герой в центре, заряд 0 / 50 / 100 / 150% в каждой из 5 локаций |
| silhouettes/ | CD-3: обычный враг на 1.2 R вне света (контур цвета look.edge) и замах трясинника на 1.2 R |
| flare-moment/ | CD-2: одна Вспышка, t = −0.1 / 0.1 / 0.5 / 1.5 с; «-noflash» = с выключенными «Яркими вспышками» |
| depth/ | CD-7: «Глубина тьмы» Сумрак / Обычная / Кромешная при 0% |
| first-nav/ | CD-4: навий первого забега до Вспышки (держится на 1 hp) и после |
| chem-svetit/ | CD-5 + SD-02: знаки над Кикиморой в свете и их нет в темноте, окно света, карточки «раскрывает Кикимору», знаки элит |

## Замер яркости (кадр с тьмой / тот же кадр без неё)

Это наблюдения скрипта, а не вердикт. Ворота проверки: при 0% ядро лампы ≥ 0.80, за R ≤ 0.33.
Отличия от чисел ТЗ (0.95 / 0.30): ядро тонирует цвет главного бога (А-6 light_tint), а за R
в полосу попадают окна изб и светлячки, которые светятся сами по замыслу. Шейдер без них
даёт ≤ 0.30 (tests/unit/amulet/light_rules_test.gd).

    L1 0%: R 210 px (screen 315), dk 0.78; luma dark/plain in 0.3R 0.89, at 0.9R 0.40, past R 0.31
    L1 50%: R 375 px (screen 562), dk 0.78; luma dark/plain in 0.3R 0.92, at 0.9R 0.42, past R 0.39
    L1 100%: R 548 px (screen 822), dk 0.78; luma dark/plain in 0.3R 0.94, at 0.9R 0.43, past R 0.45
    L1 150%: R 600 px (screen 900), dk 0.78; luma dark/plain in 0.3R 0.94, at 0.9R 0.47, past R 0.41
    L2 0%: R 210 px (screen 315), dk 0.84; luma dark/plain in 0.3R 0.92, at 0.9R 0.39, past R 0.28
    L2 50%: R 375 px (screen 562), dk 0.84; luma dark/plain in 0.3R 0.96, at 0.9R 0.42, past R 0.46
    L2 100%: R 548 px (screen 822), dk 0.84; luma dark/plain in 0.3R 0.95, at 0.9R 0.57, past R 0.39
    L2 150%: R 601 px (screen 902), dk 0.84; luma dark/plain in 0.3R 0.96, at 0.9R 0.48, past R 0.38
    L3 0%: R 210 px (screen 315), dk 0.82; luma dark/plain in 0.3R 0.82, at 0.9R 0.38, past R 0.32
    L3 50%: R 375 px (screen 562), dk 0.82; luma dark/plain in 0.3R 0.85, at 0.9R 0.43, past R 0.43
    L3 100%: R 549 px (screen 823), dk 0.82; luma dark/plain in 0.3R 0.86, at 0.9R 0.49, past R 0.44
    L3 150%: R 600 px (screen 900), dk 0.82; luma dark/plain in 0.3R 0.87, at 0.9R 0.46, past R 0.45
    L4 0%: R 210 px (screen 315), dk 0.84; luma dark/plain in 0.3R 0.89, at 0.9R 0.38, past R 0.29
    L4 50%: R 375 px (screen 562), dk 0.84; luma dark/plain in 0.3R 0.92, at 0.9R 0.39, past R 0.37
    L4 100%: R 548 px (screen 822), dk 0.84; luma dark/plain in 0.3R 0.94, at 0.9R 0.42, past R 0.50
    L4 150%: R 600 px (screen 900), dk 0.84; luma dark/plain in 0.3R 0.94, at 0.9R 0.47, past R 0.44
    L5 0%: R 210 px (screen 315), dk 0.88; luma dark/plain in 0.3R 0.85, at 0.9R 0.33, past R 0.23
    L5 50%: R 375 px (screen 562), dk 0.88; luma dark/plain in 0.3R 0.88, at 0.9R 0.33, past R 0.32
    L5 100%: R 548 px (screen 822), dk 0.88; luma dark/plain in 0.3R 0.90, at 0.9R 0.36, past R 0.42
    L5 150%: R 600 px (screen 900), dk 0.88; luma dark/plain in 0.3R 0.91, at 0.9R 0.39, past R 0.38

При 50–150% полоса «за R» почти целиком уходит за край кадра по вертикали, поэтому эти
цифры шумные. Радиусы совпали с ТЗ: 210 / 375 / 540 / 600 (на кадре 100% виден пульс готовности ±6%).

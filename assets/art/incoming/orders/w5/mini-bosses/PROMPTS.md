# Заказ: Хозяева мест, мини-боссы (БС-1, 2026-11-29)

Стиль строго по STYLE_MASTER_ref.png (/mnt/project-files/last-lumen/art-requests/hero-frames/ref/):
- толстый тёмный контур #0e0a08, комикс, плоская заливка с одним холодным лунным бликом сверху;
- ночная сине-фиолетовая палитра, свой акцентный цвет у каждого;
- русская сказочная графика (лубок, резьба, вышивка), НЕ Hollow Knight: никаких масок-черепов, жуков и рогатых мелких рыцарей, никакой «готической» худобы.

Технические требования:
- цельные кадры персонажа, без частей тела по отдельности;
- фон плоский #FF00FF, без текста, без тени на полу;
- одна полоса кадров на анимацию, одинаковый масштаб и линия земли во всех кадрах, 80+ px между фигурами;
- все смотрят ВЛЕВО (на героя);
- рост фигуры примерно вдвое выше героя: idle-фигура около 420 px в листе при герое около 210.

Файлы: `D:\NavArt\final\mini-bosses\<id>\<id>_<anim>.png`. В игре лист ставится ключом `sheet` строки в `assets/data/mini_bosses.json` (BossSheets, форма = id).

Анимации у каждого:
- idle 6;
- attack1 6, attack2 6, attack3 6. Каждая атака — это замах (кадры 1–3, ясное «сейчас ударит») и удар (кадры 4–6);
- hurt 2;
- kneel 4 (на коленях, ждёт добивания).

---

## 1) vodyanoy — Водяной (Топь)

Prompt:
> Old bog-water lord from Slavic folklore, squat and wide like an overturned millpond barrel, frog-like belly, webbed hands and feet, a long beard of green river weed, reed crown, small glowing yellow-green eyes, wet blue-grey skin with mossy patches, a broken mill-wheel spoke tied on his back like a staff, water dripping from him. Thick dark comic ink outline, flat moonlit blue-violet palette, one cold rim light on top, Russian lubok feel, facing left, full figure, flat magenta background.

Анимации:
- attack1 «водоворот»: поднимает руки, вокруг закручивается вода, затем рывком тянет к себе;
- attack2 «струя»: бьёт ладонью вниз, из земли перед ним бьёт столб воды;
- attack3 «утопленники»: распахивает рот и бороду, зовёт, из тины поднимаются руки.

## 2) leshy — Леший (Бор)

Prompt:
> Forest master from Slavic folklore, tall and gaunt like a crooked pine, bark skin with cracks, antler branches with a few leaves, a moss beard, long arms ending in twig fingers, root-like legs, pale green glowing eyes deep under the brow, a bast-shoe on one foot, the other foot a root. Thick dark comic ink outline, flat moonlit palette of bark brown and cold moss green, one rim light on top, Russian lubok feel, facing left, full figure, flat magenta background.

Анимации:
- attack1 «подмена»: растворяется в листве и выходит из другого места, начинает и заканчивает силуэтом сосны;
- attack2 «корни»: бьёт кулаком в землю, от него по земле идёт борозда корней;
- attack3 «обманки»: разводит руки, рядом вырастают две сосны с его глазами.

## 3) metelitsa — Метелица (Морена)

Prompt:
> Blizzard maiden from Slavic folklore, a tall pale woman in a bell-shaped gown made of drifting snow with a ragged hem, very wide sleeves like snow wings, long white hair streaming sideways in the wind, a crown of icicles, calm cold face, ice-blue glowing eyes, she hovers a little above the ground, snowflakes around her. Thick dark comic ink outline, flat moonlit palette of cold blue and white, one rim light on top, Russian lubok feel, facing left, full figure, flat magenta background.

Анимации:
- attack1 «пелена»: разводит рукава, всё за ней заметает белым, остаются только глаза;
- attack2 «ледяные пики»: опускает ладонь к земле, перед ней прорастают ледяные шипы;
- attack3 «иглы»: взмах рукавом, веером летят ледяные иглы.

## 4) solovey — Соловей-разбойник (Калинов мост)

Prompt:
> Nightingale the Robber from Russian byliny, a burly hunched bandit with a bird-beak nose, small fierce golden eyes, a feathered cape like folded wings, a red kaftan with a brass belt, tall boots, a fur cap with one long feather, a flail (kisten) on a chain in his fist, sits on oak branches at times. Thick dark comic ink outline, flat moonlit palette of brown, rust red and brass, one rim light on top, Russian lubok feel, facing left, full figure, flat magenta background.

Анимации:
- attack1 «свист»: набирает грудью воздух, щёки и клюв раздуты, затем свистит, от рта расходятся кольца;
- attack2 «из гнезда»: подпрыгивает вверх, крылья-плащ раскрыты, затем падает вниз;
- attack3 «кистень»: заносит кистень за плечо, бросается вперёд с ударом.

## 5) viy — Вий (Кощеево царство)

Prompt:
> Viy from Gogol and Slavic folklore, a squat ancient iron-skinned giant, body like a stone and roots, long heavy arms reaching the ground, a huge head with enormous eyelids hanging down to the floor, two small hunched servants (imps) on his shoulders holding the lid edges, dull rust and iron colours, the eyes when open blaze red-orange. Thick dark comic ink outline, flat moonlit palette of iron grey and rust, one rim light on top, Russian lubok feel, facing left, full figure, flat magenta background.

Анимации:
- attack1 «поднимите веки»: слуги тянут веки вверх, кадр 4–6 — глаза открыты, из них взгляд-луч;
- attack2 «железная рука»: заносит кулак, бьёт в землю рядом с собой;
- attack3 «слуги»: хлопает ладонью, из-под земли лезет нечисть.

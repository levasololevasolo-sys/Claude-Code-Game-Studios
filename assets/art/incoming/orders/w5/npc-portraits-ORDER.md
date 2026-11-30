# Заказ: портреты NPC для окна диалога (21 шт.)

Заказчик: тред «Нарисовать новые портреты NPC». Генерация: облако Seedream (тред «Выжать максимум», с 2026-11-30 05:32 по ASSIGNMENT.md; ПК портреты не делает). Seedream: STYLE_MASTER_ref.png + ref/<id>_ref.png как картинки-образцы.
Код показа (src/base/npc_portrait.gd) делает тред интерфейса: берёт `res://assets/art/portraits/<id>.png`,
фон #FF00FF ключуется в прозрачность, кадрирование «голова и плечи» по центру рамки.

## Общие требования (для всех)

- Холст: генерировать 1024×1024, сдать **512×512** PNG, квадрат.
- Фон: сплошной плоский **#FF00FF**, без градиента, без виньетки, без пола и тени.
- Кадр: **бюст «голова и плечи»**, крупно. Макушка (или верх шапки/короны) на 6–10 % от верха,
  лицо по центру по горизонтали, глаза на ~38–42 % высоты, плечи обрезаны нижним краем.
  Персонаж заполняет кадр по ширине на 70–90 %. Никакой пустой половины кадра.
- **Важно про обрезку в игре.** Рамка диалога 220×280 (вертикальная). Загрузчик вырезает из квадрата
  окно ~63 % ширины × 80 % высоты, по центру головы и от макушки вниз. Поэтому всё главное (лицо,
  шапка/корона, детали у плеча) держать в **центральных 60 % ширины и верхних 80 % высоты**;
  по бокам только плечи, которые можно потерять. У Горыныча три головы держать тесной группой в центре.
- Ракурс: три четверти, **смотрит вправо** (портрет стоит слева от текста).
- Стиль строго STYLE_MASTER_ref.png: толстый тёмный контур (#120D12), комикс, плоская заливка
  с 1–2 ступенями тени, ночная палитра, лицо освещено тёплым светом очага.
- Без рамки, без медальона, без текста, без подписи, без второго персонажа, без оружия в кадре
  (кроме того, что видно у плеча: древко, веретено и т.п.).
- Узнаваемость: одежда, цвета и черты лица как на референсе `ref/<id>_ref.png` (где он есть).

Негатив (общий): frame, border, medallion, circle frame, text, watermark, signature, gradient background,
full body, legs, small figure, empty space, photo, 3d render, blurry, soft shading, multiple characters.

## Список

| id | Имя | Референс | Промпт (позитив, к общему префиксу стиля) |
|---|---|---|---|
| hero | Ждан | hero_ref.png | young Slavic bogatyr Zhdan, determined calm face, short dark hair, light stubble, outfit exactly as reference |
| dolya | Пряха (Недоля) | dolya_ref.png | young Slavic spinner woman, long brown braid, red embroidered headband, white embroidered shirt with red ornament, gentle sad eyes, a thin glowing golden thread near her shoulder |
| dolya_sister | Доля | dolya_ref.png (черты лица, но другая) | Dolya, sister of the spinner, radiant serene young woman, light golden-blond braid crowned with a wreath of white wheat ears and cornflowers, pure white embroidered shirt with gold ornament, warm sunny glow, soft smile |
| sova | Сова | sova_ref.png | old village wise woman, grey hair, purple hooded headscarf with owl feathers, wrinkled kind but sharp face, slightly clouded pale owl-like eyes, feather mantle on shoulders |
| potap | Потап | potap_ref.png | big brown bear blacksmith, bear head, friendly gruff expression, dark shirt, leather apron straps, soot on fur |
| ofenya | Офеня | ofenya_ref.png | cheerful Slavic peddler, red cap, brown beard, big grin, white embroidered shirt, dark green vest, backpack straps and the top of a wooden box behind his shoulder |
| chur | Чур | chur_ref.png | carved wooden idol spirit, blocky carved wooden face with glowing amber eyes, moss and two green sprouts on its head, spiral rune on the chest, red cloth on the shoulders |
| bayun | Кот Баюн | bayun_ref.png | huge grey striped fairy-tale cat, wise sly smile, golden eyes, iron chain collar with a round bronze amulet, fluffy chest |
| prorok | Пророк | prorok_ref.png | very old blind seer, long white hair and white beard, red embroidered cloth band over his eyes, pale robe with red ornament, staff top with small amber lantern beside his shoulder |
| morena | Морена | morena_ref.png | Morena, winter death goddess, pale blue skin, long white hair, ice crystal crown, cold blue eyes, white fur collar, dark blue gown with frost pattern, skull clasp |
| likho | Лихо | likho_ref.png | Likho One-Eyed, gaunt grey-violet ogre, single huge orange eye in the middle of the face, big ears, crooked teeth, ragged fur on shoulders, iron chain, rune amulet |
| koschei | Кощей | koschei_ref.png | Koschei the Deathless, skeletal gaunt old king, sunken cheeks, long thin white beard, tall dark gold spiked crown, dark purple robe with gold ornament, green glint in the eyes |
| gorynych | Змей Горыныч | gorynych_ref.png | Zmey Gorynych, three dragon heads close together on long necks, green scales, orange glowing eyes, cream belly scales; all three heads fit in the frame, centre head largest |
| kikimora | Кикимора | kikimora_ref.png | Kikimora of the bog, gaunt grey-green crone, long hooked beak-like nose, one glowing green eye, sly grin, long mossy green hair with twigs, red embroidered headband, strings of small bronze bells on the shoulders, ragged purple cloak |
| yaga | Баба Яга | yaga_ref.png | Baba Yaga, very old crone, long hooked nose, one tooth, wild grey hair, red patterned headscarf, dark blue dress, sly squint |
| miron | Мирон | — | Miron, a dry thin old peasant man going to die, kind tired face, grey beard, worn sheepskin coat (tulup) with fur collar, cloth bag strap over the shoulder |
| rs_gorazd | Горазд | — | Gorazd, young apprentice smith, broad shoulders, short reddish hair, soot on cheek, rusty chainmail over linen shirt, honest stubborn face |
| rs_milava | Милава | — | Milava, tall stern woman archer, dark braid, leather bracer, quiver strap across the chest, green-brown cloak, sharp steady eyes |
| rs_ratibor | Ратибор | — | Ratibor, old grizzled centurion, grey moustache and beard, scarred face, battered conical helmet with the top broken off, worn mail and red cloak, proud look |
| rs_budimir | Будимир | — | Budimir, thin young gusli player, long light hair with a leather headband, gentle listening expression, plain embroidered shirt, the wooden gusli neck visible at his shoulder |
| rs_nezhdan | Неждан | — | Nezhdan, young boy militiaman of about 14, freckles, tousled hair, oversized quilted gambeson, wary eyes |

Общий префикс стиля (позитив): `2D game dialogue portrait, head and shoulders bust, three-quarter view facing right,
comic book style, thick dark ink outline, flat colors, cel shading, Slavic folklore, dark fantasy night palette,
warm hearth light on the face, centered, flat magenta #FF00FF background`

## Сдача

- Файлы: `assets/art/incoming/npc-portraits/<id>.png` (512×512, исходник можно крупнее) в ветке исполнителя,
  плюс `assets/art/incoming/npc-portraits/index.json` в формате
  `{"model", "sheets": [{"name","file","tries","status":"ok|rejected","note"}]}`.
- Хеш коммита присылать треду «Нарисовать новые портреты NPC». Он проверяет агентами, раскладывает
  принятые в `assets/art/portraits/` и присылает список на переделку с причинами.

# Boss attack style

How a boss attack and its shot look in «Chur: Last Light of Nav». The rules
follow how hand-painted 2D action roguelites in the Rogue Legacy family keep
attacks readable over busy painted backgrounds. They are principles only;
no assets or designs are taken from those games.

Sources used to set the principles:
- "The Art of Rogue Legacy, or why less is more" (Game Developer, 2013):
  design over detail, enemies and rooms in one homogeneous look.
- "Crafting the visuals of 20XX for maximum comprehensibility" (Game
  Developer, 2017): foes and shots readable at a glance, no attack without a
  tell, rounded and colourful attack shapes.
- "How to reduce visual confusion in your game" (Game Developer, 2015):
  threats carry the highest value contrast, and the scene still reads in
  grey; too much contrast everywhere reads as none.

## Rules

1. **One danger language.** Every flying boss shot is drawn the same way
   (`BossFx.draw_shot`): a soft dark backing that lifts it off any
   background, a glow in the boss's colour, a hot pale centre, a short
   fading trail along its flight and a slight pulse. The painted frame sits
   on top. The player learns one look for "this hurts".
2. **Size from the hero.** A flying shot is never drawn under
   `vfx.json boss_shot.min_h` (80 px; the hero is about 100 px). Large
   strikes (breath, arcs, waves) are drawn at the size of their hitbox: what
   you see is what hits.
3. **Value first.** A shot is the brightest, most contrasted thing near it.
   Check a screenshot in grey: the shot must still pop. Decoration around a
   threat stays low in contrast.
4. **Life, not stickers.** A burst pops, settles and dissolves
   (`BossFx.envelope`, at least `boss_burst.min_life` 0.4 s). Fire, dust,
   water and light lose their dark ink rim and get soft edges. Solid props
   (spears, slabs, flasks in flight, crows) keep their ink.
5. **Impact under every hit.** A strike that lands gets a flash (only fire,
   ice and dark glow hard), light on the ground, sparks or grit as
   particles, a fading floor mark and a light shake (`BossFx.Impact`). The
   flash is never smaller than `boss_burst.min_flash`.
6. **Tell before the blow.** No attack without a wind-up: the boss's pose and
   a threat mark (zone, line or circle in the threat colour, white in the
   last `windup_blink` s). An attack that starts or travels beyond the
   frame gets an edge arrow (`OffscreenWarn`, for enemies and for their
   floor waves).
7. **Who hit you.** Every shot and wave carries its sender
   (`source_id`, `source_name`), so the death screen can name the killer.
8. **Colour per boss.** Each boss has one danger hue
   (`vfx.json boss_shot.hue`, or the strike's impact colour). It stays the
   same in every phase.

## Tuning

`assets/data/vfx.json`: `boss_shot` (shot look), `boss_burst` (burst
life and flash size). `assets/art/fx/bosses/boss_fx.json`: `impact` rows
(kind, colour, size) written by `tools/asset-pipeline/navart/boss_fx.py`.

# Hero move sounds: reference study and foley recipes «Chur: Last Light of Nav»

Fourth pass for the hero move ids in `sfx-coverage.md` (§ Hero): `swing_<family>`, `swing_heavy`,
`dash`, `dash_air`, `roll`, `jump`, `jump_air`, `land_light`, `land`. Replaces the synthesized
noise-plus-sine set the player rejected twice («атака и деш в воздухе почти одинаковые», «прыжок
просто не подходит», «все еще плохо»). Built from recorded CC0 foley, not synthesis.

Source note: the web search returned titles and links, not page text. Per-game notes in §1 are
listening observations of the shipped games plus common practice. Treat them as direction to check
by ear, not as quotes. Celeste is the one reference whose actual sound project can be opened (§5).

## 1. What the reference games do

| Game | Swing | Dash / roll | Jump / land |
|---|---|---|---|
| Hollow Knight | Very short, bright nail swish with a thin metal edge. The highest, sharpest hero sound | Dash is a dark, airy cape rush, lower and longer than the nail. Easy to tell apart | Jump is near silent (soft cloth). Double jump is a wing flap. Hard landing after a long fall is a heavy thud with screen shake |
| Dead Cells | A different swing per weapon family: blades whistle, hammers swell low. Punchy, readable at high speed | Roll is body and cloth tumbling, no "magic" whoosh | Movement sits low in the mix. Combat is always on top |
| Blasphemous | Heavy, gritty sword with metal weight. The finisher is longer and darker | Slide/dodge is cloth and dirt friction | Landings carry metal and armour rattle. Grounded, physical |
| Celeste | (no weapon) | Dash is the loudest and most distinct move. Short burst with a tonal "pop" | Jump is tiny and quiet, with many variants. Landings depend on the surface |
| Ori | Spirit edge is bright and magical | Dash is an airy burst with a sparkle tail | Many footstep and landing variants per surface |

Shared rules in all five:
1. **Every move has its own spectral band and material.** The weapon owns the top (2-8 kHz:
   edge, ring, whistle). The body owns the middle and bottom (100 Hz-2 kHz: cloth, feet, thumps).
   Our air dash and swing were both mid-band filtered noise, so they collapsed into one sound.
2. **Envelope tells the move.** Swing: fast attack, short peak, 80-200 ms. Dash: push transient
   then a 200-300 ms rush. Jump: one tiny transient, under 150 ms. Landing: transient first, then
   a settle tail.
3. **Frequent moves stay quiet.** Jump and light land fire constantly, so they sit 8-12 dB under the
   swing. Hits and finishers are loudest (game-feel hierarchy: what the player must read wins).
4. **Variation.** 3-5 recorded takes per id, random pick without repeating the last one, pitch
   ±3-5 %, volume ±1 dB. Combo steps differ by take and pitch, not only by pitch.

## 2. Why the procedural whooshes sounded cheap

- **Static, smooth spectrum.** Filtered white/pink noise is too even. Real air around a moving
  stick or cloth has turbulence: uneven flutter, amplitude ripples, short tonal whistles.
- **No transient.** Real moves start with a contact click (foot on ground, cloth snap, grip creak).
  A swept noise fades in, so the ear hears "wind", not "action".
- **No material.** Noise has no wood resonance, steel shimmer or bast weave, so all weapons and
  moves sound alike. Sine thumps read as UI blips or 808 drums, not as a body.
- **Same every time.** Pitch shift on one synthesized file is easy to hear through.
- **How recorded foley fixes it.** Every take has a real transient, irregular texture and a
  material, and several takes give real variation. Synthesis can stay as a thin sweetener
  (sub under the hammer, at -12 dB or lower) but never as the main layer.

## 3. Sources to collect (Freesound with the "Creative Commons 0" license filter)

| Tag | Search terms | Use |
|---|---|---|
| CLOTH_FLICK | "cloth flick", "shirt whoosh", "fabric snap short", "sleeve swish" | swings, jump |
| CLOTH_FLAP | "cloth flap", "flag flap", "sheet shake", "coat whoosh" | air dash, double jump |
| CLOTH_RUSTLE | "clothing rustle", "body roll foley", "fabric movement" | roll, landings |
| WOOD_WHOOSH | "stick whoosh", "wooden stick swing", "branch swish", "bamboo swing" | stick, staff, spear |
| METAL_WHOOSH | "sword whoosh", "sword swing", "blade swish", "knife swish" | blade, sickles |
| METAL_SHING | "sword unsheathe" (tail only), "knife scrape short", "metal ring small" | blade sheen |
| HEAVY_WHOOSH | "heavy swing whoosh", "sledgehammer swing", "bat swing slow" | hammer, mace |
| CHAIN | "chain rattle short", "chain swing" | flail |
| ROPE_SPIN | "rope twirl", "stick twirl", "spinning whoosh" | staff |
| STEP_DIRT | "footstep dirt", "footstep gravel soft", "shoe scuff dirt", "barefoot dirt" | jump, dash, land |
| STEP_GRASS | "footstep grass", "grass rustle step" | grass variants |
| BODY_THUMP | "body fall dirt", "body thump ground", "punch bag low", "kick ground" | heavy land, roll |
| DIRT_DEBRIS | "dirt trickle", "sand pour short", "pebbles fall" | heavy land tail |
| BREATH | "male exhale short", "effort grunt light", "breath out quick" | finisher, heavy land |

Bast shoes (лапти) are soft woven bark: pick soft-sole or barefoot dirt steps, never hard heels.
Low-pass the steps at 5-6 kHz and add a faint straw rustle ("straw rustle", "hay step").
Sonniss GDC bundles and OpenGameArt packs are free but not always CC0: check each licence.

## 4. Recipes

Offsets are from the trigger frame (0 ms). "Rel" is the loudness relative to the light swing
(0 dB), applied through `audio.json` `db`. Files: mono, 48 kHz, trimmed to the first transient
(onset within 2 ms), 1-2 ms fade in, 10-40 ms exponential fade out, every file peak-normalized
to -3 dBFS so the mix lives only in `audio.json`. Make 3 variants per id from different takes.

### 4.1 Light swing, per family (`swing_<family>`) — Rel 0 dB, 90-220 ms
Common to all: CLOTH_FLICK at -14 dB, starting at -10 ms (sleeve leads the weapon), HPF 300 Hz,
LPF 4 kHz. No foot, no thump: the weapon owns this sound.

| Family | Main layer | Extra layer | EQ / pitch | Length |
|---|---|---|---|---|
| stick | WOOD_WHOOSH, mid take | none (the knock belongs to `hit`) | HPF 250 Hz, peak +2 dB at 1.2 kHz | 150-180 ms |
| blade (sword) | METAL_WHOOSH | METAL_SHING at -12 dB, +20 ms, HPF 4 kHz | HPF 400 Hz, air shelf +3 dB at 8 kHz | 130-160 ms |
| blade (knife) | METAL_WHOOSH, shortest take, +2-3 st | METAL_SHING at -16 dB | HPF 600 Hz | 80-110 ms |
| spear | WOOD_WHOOSH reversed into a hard cut (thrust) | wood rattle/creak at -10 dB, +60 ms | HPF 300 Hz | 100-130 ms |
| staff | ROPE_SPIN or two WOOD_WHOOSH 70 ms apart | none | HPF 200 Hz, -1 st | 220-280 ms |
| sickles | two short METAL_WHOOSH, 0 and +45 ms, second +1 st | tiny metal tick at -14 dB, +10 ms | HPF 600 Hz | 130-150 ms |
| hammer / mace | HEAVY_WHOOSH, -2 to -3 st | synth sub sweetener 60-90 Hz at -12 dB | LPF 5 kHz, +2 dB at 120 Hz | 280-340 ms |
| flail | HEAVY_WHOOSH | CHAIN at -6 dB, -20 ms (rattle leads) | LPF 6 kHz | 260-320 ms |

Combo steps 1-3 use different takes. Step 3 = finisher below.

### 4.2 Finisher (`swing_heavy`, combo step 3) — Rel +2 dB, 1.3-1.5x the light swing
Same family main layer, a longer take, -2 st. Add: CLOTH_FLAP at -10 dB, -30 ms (wind-up);
BREATH exhale at -12 dB, -40 ms (very short "hh", not a shout); BODY_THUMP at -16 dB, LPF 200 Hz
at 0 ms for weight. Hammer, mace and flail add a stronger exhale (-8 dB).

### 4.3 Ground dash (`dash`) — Rel -3 dB, 220-280 ms
STEP_DIRT scuff (push-off), 0 ms, -2 dB, LPF 5 kHz. CLOTH_RUSTLE fast pass, +15 ms, -6 dB.
Body-size whoosh (low coat/cloth whoosh, not a weapon whoosh), +20 ms, 0 dB, band 150 Hz-2.5 kHz,
LPF 3 kHz. Must not contain anything above 4 kHz: that is the swing's band.

### 4.4 Air dash (`dash_air`) — Rel -4 dB, 200-260 ms
No foot. CLOTH_FLAP snap (sharp sheet snap) at 0 ms, 0 dB: this transient is the identity.
Low air rush (large slow whoosh, -2 st), +10 ms, -3 dB, LPF 2.5 kHz, HPF 120 Hz. Optional short
BREATH at -14 dB. Against the swing: lower band, longer, cloth transient instead of an edge.
A/B check: play `dash_air` then `swing_blade`. If they blur, low-pass the dash further.

### 4.5 Roll (`roll`) — Rel -4 dB, 320-420 ms
CLOTH_RUSTLE tumble, 0 ms, 0 dB. BODY_THUMP soft (shoulder on dirt), +60 ms, -8 dB, LPF 800 Hz.
STEP_DIRT scuff (feet come back down), +280 ms, -6 dB. DIRT_DEBRIS whisper at -16 dB.

### 4.6 Jump (`jump`) — Rel -9 dB, 90-140 ms
STEP_DIRT toe push / short scuff, 0 ms, 0 dB, LPF 5 kHz. CLOTH_FLICK (shirt lifts), +20 ms,
-8 dB. No whoosh, no tone, no breath. It should be felt more than heard.

### 4.7 Double jump (`jump_air`) — Rel -10 dB, 150-220 ms
No foot. CLOTH_FLAP (shirt billows), 0 ms, 0 dB, HPF 200 Hz. Soft air puff (small whoosh),
+10 ms, -6 dB. Optional sharp inhale at -16 dB. Option for the user: a faint Navi-spirit
shimmer at -18 dB if the double jump is magical in the lore.

### 4.8 Light landing (`land_light`) — Rel -10 dB, 120-180 ms
Two STEP_DIRT soft-sole steps, 0 and +25 ms (two feet), the second -3 dB. CLOTH_RUSTLE settle,
+30 ms, -12 dB. Grass rooms: swap in STEP_GRASS.

### 4.9 Heavy landing (`land`) — Rel -2 dB, 350-500 ms
BODY_THUMP, 0 ms, 0 dB, +3 dB at 80-100 Hz, LPF 3 kHz. Two STEP_DIRT stomps, 0 and +15 ms,
-4 dB. CLOTH_RUSTLE settle, +40 ms, -10 dB. DIRT_DEBRIS, +60 ms, -14 dB, 250 ms tail.
Optional BREATH grunt at -14 dB, +30 ms, for the falls that also shake the screen.

### 4.10 Loudness order (quietest to loudest)
`land_light` = `jump_air` (-10) < `jump` (-9) < `roll` = `dash_air` (-4) < `dash` (-3) <
`land` (-2) < swing (0) < `swing_heavy` (+2) < `hit` / `hit_heavy` (keep above everything).

## 5. Listening references and checks

- Celeste's FMOD project is public (FMOD docs, Celeste guide): open its jump, dash and land events
  to see the variant counts and levels. It is for study, not for shipping.
- Do an A/B reel of all ids in sequence: no two hero moves may be mistaken for each other with
  eyes closed. The swing/air-dash pair is the acceptance test the player already failed.

## Sources
- Team Cherry blog, composer and sound designers: https://www.teamcherry.com.au/blog/composers-sound-designers-hollow-knights-getting-aural
- Yoann Laulan, "Dead Cells' Sound Design" (Enjmin 2019): https://enjmin.cnam.fr/enjmin-game-conferences/programme-2019/yoann-laulan-music-producer-sound-designer-1129500.kjsp
- Designing each of the 50 weapons in Dead Cells: https://www.gamedeveloper.com/design/designing-each-of-the-50-weapons-in-i-dead-cells-i-to-feel-distinctive
- Interview with Celeste's audio designer: https://www.nintendolife.com/features/the-secrets-of-sounds-and-the-joy-of-door-noises-an-interview-with-celestes-audio-designer
- FMOD Celeste project guide: https://www.fmod.com/docs/studio/appendix-a-celeste.html
- Ori and the Blind Forest sound design: https://asoundeffect.com/ori-and-the-blind-forest-sound-design/
- Blasphemous II dev diary #8: https://gonintendo.com/contents/29073-blasphemous-ii-dev-diary-8-bugles-and-drums
- Krotos, how to create whoosh sound effects: https://www.krotosaudio.com/?p=1006981
- Footstep sound effects tutorial (A Sound Effect): https://www.asoundeffect.com/?p=723733
- The power of pitch shifting: https://gamedeveloper.com/audio/the-power-of-pitch-shifting
- What's the deal with procedural game audio: https://designingsound.org/2014/10/whats-the-deal-with-procedural-game-audio/
- Console vs mobile loudness ranges: https://designingsound.org/2013/02/different-loudness-ranges-for-console-and-mobile-games/

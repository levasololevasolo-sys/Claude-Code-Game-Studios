# Loot and chests (readability pass)

Owner request 2026-11-30: «непонятно, что вообще происходит с предметами;
подсвечивать, сундукам красивую анимацию, варианты того, что выпадает».
Data: `assets/data/loot.json`. Code: `src/loot/loot_fx.gd`, `src/loot/chest_loot.gd`,
`src/world/chest.gd`, `src/loot/weapon_drop.gd`, `RunDirector.open_chest`.

## 1. Overview

Every reward is now something you see: embers, resources and hearts burst out
of a kill or a chest as glowing motes, fall, bounce and fly to the hero, and a
«+N углей» line rises over the hero when they land. Weapons on the floor stand in
a light column of their rarity colour. Ordinary chests come in three grades that
show before opening, and opening is a short scene: shake, lid pop, flash with
rays, loot burst. The economy does not change: amounts are credited exactly as
before, and the chest grades are normalised to the old mean.

## 2. Player Fantasy

A dark cave, a soft gold glow ahead: a carved chest. It rattles, the lid
bangs open, light fans out and sparks spill toward you. You always know what you
got and where it came from, even underground.

## 3. Detailed Rules

### 3.1 Motes (LootFx)
- One `LootFx` node per World, drawn above the darkness (z = Darkness.Z + 2).
- `burst(at, kind, amount)` makes `ceil(amount / per_mote)` motes (capped by
  `max_motes`), the amount split over them. Kinds: embers (orange), res (colour
  of the resource), cores (red hearts).
- Physics: random speed and angle up, gravity, bounce on the floor; after
  `magnet_delay` s each mote homes on the hero (`home_step`: acceleration toward
  the hero, sideways speed damped) and is collected within `collect_r`.
- On arrival: a pickup sound (ember_pickup / res_pickup / heart_pickup, pitch
  rising along a chain) and the amount is added to a popup of its kind, merged
  while the popup is younger than `merge_t`.
- Visual only: RunDirector credits `run.embers` / `run.add_res` at once, as
  before. Sources: every kill (embers + the res_drop resource), every chest,
  the seal vault, the knight's rich chest, the lair boss (embers, resource,
  hearts). The Audio embers poll stays quiet for 0.6 s after a burst so the
  motes ring instead.

### 3.2 Chest opening
- `open()`: `is_open` is true at once; the chest shakes for `shake_t`
  (rattle sound), then the lid pops: the director gives the loot (`open_chest`),
  `opened` is emitted (chest_open sound; chest_burst too for a better chest), a
  squash-stretch, a screen shake, a flash with `rays` light rays and a bright
  darkness spot of `flash_light_r` fading over `flash_t`.
- Closed chests glow in their grade colour (halo, floor ellipse, rising sparks)
  and light the darkness around them (`light_r`); they are drawn above the
  darkness. Near the chest the grade name shows above «E — открыть».

### 3.3 Chest grades and gifts
- Ordinary chests (not a cache, not a vault) get a grade: plain «Сундук»,
  sturdy «Окованный сундук» (iron bands, cold-blue glow), ornate «Узорчатый
  сундук» (gold art, gold glow). The grade is rolled from the run seed and the
  chest's spot (`ChestLoot.spot_u`), so it is fixed before opening and no game
  random stream is drawn.
- Weights by location tier (`w_by_tier`), Навь виток N moves `navi_shift × N`
  (≤ `navi_cap`) from plain to ornate.
- Embers and resource = base × `norm_mult(grade)`, rounded by a random draw
  (fraction = chance of +1), so the mean over grades equals `chest_embers` /
  `chest_res` at every tier and виток.
- Gifts (`extras`, in-run only): Сила света (amulet +25 charge), лечение (+15 hp),
  сердце (cores +1, ornate only). Ornate chests roll their weapon with the
  `cache` source (higher chance, quality bonus).
- Cache, vault and cursed chests keep their loot; they get the animation, the
  motes, and the cache / vault also the Сила света gift.

### 3.4 Weapons on the floor
- A rarity beam (`beam`): c none (a floor ring only), r 90 px, e 150 px,
  l 230 px, with rising sparks; the drop lights the darkness by rarity and is
  drawn above it, so its card reads in a cave.
- A drop pops in an arc (`pop_t`, `pop_h`, `pop_dx`) onto its spot.
- Sounds: loot_drop, loot_rare for e / l.
- Darkness: when the 64 light spots overflow, the vfx lights nearest the hero win.

### 3.5 Sounds
Synthesised by `tools/asset-pipeline/audio/build_loot_sfx.py`: loot_drop,
loot_rare, chest_rattle, chest_burst, res_pickup, heart_pickup (audio.json rows).

## 4. Formulas

- `weights(T, N)`: w = w_by_tier[T]; s = min(navi_shift × N, navi_cap, w.plain);
  w.plain −= s; w.ornate += s.
- `norm_mult(g, T, N) = mult[g] / (Σ_k w_k × mult[k] / Σ_k w_k)` ⇒ Σ w_g × norm_mult(g) / Σ w = 1.
- `scaled(base, m, u) = floor(base × m) + (u < frac(base × m) ? 1 : 0)` ⇒ E = base × m.
- Heart income from chests per ordinary chest = w_ornate / Σw × 0.2:
  1.2 % (t1) … 3.2 % (t5), about 0.1–0.3 hearts a run.
- `mote_count(a, kind) = clamp(ceil(a / per_mote[kind]), 1, max_motes[kind])`.

## 5. Edge Cases
- No director (legacy check rooms): the chest animates, no loot.
- Hero dead or absent: motes fall, rest, and fade after `life` s (the amount was
  already credited).
- A vault is never graded; a cursed chest is a cache (rich) and keeps its vow.
- Far chests and drops (> 1500 px from the hero) give no light spot.

## 6. Dependencies
RunDirector (credits), Darkness (vfx_lights, spot priority), Audio,
LootRoller / drop_from (weapons), Tune tables loot / tuning / audio.
Economy thread owns `heart_chance` (`extras.heart`), balance thread models it.

## 7. Tuning Knobs
All of `assets/data/loot.json`: grade weights and multipliers, navi shift,
gift chances and amounts, look colours and light radii, chest animation
timings, mote physics and caps, popup timing, beam sizes.

## 8. Acceptance Criteria
1. Mean grade multiplier is 1.0 at tiers 1–5 and витки 0–7 (`chest_loot_test`).
2. Better grades give more; later tiers and витки hold more ornate chests.
3. `scaled` keeps the mean exact.
4. Gifts follow the table (no heart from plain chests).
5. A chest shakes before giving loot; the loot comes at the lid pop (`loot` check).
6. A sturdy chest gives chest_embers × norm_mult ± 1.
7. Loot bursts as motes that reach the hero; a «+N» popup shows.
8. All four chest looks give loot.
9. Weapons of every rarity drop, light the darkness, l beam > r beam.
10. A kill bursts motes.
Evidence: `production/qa/evidence/loot/`.

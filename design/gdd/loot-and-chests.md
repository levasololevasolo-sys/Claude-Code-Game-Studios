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

A night swamp, a soft gold glow ahead: a carved chest. It rattles, the lid
bangs open, light fans out and sparks spill toward you. You always know what you
got and where it came from, even at night.

## 3. Detailed Rules

### 3.1 Motes (LootFx)
- One `LootFx` node per World, drawn over the room, enemies and hero (z 52).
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
  squash-stretch, a screen shake and a flash with `rays` light rays fading
  over `flash_t`.
- Closed chests glow in their grade colour (halo, floor ellipse, rising sparks).
  The chest, its glow and the flash draw behind the hero and enemies (z −1,
  owner 2026-11-30: the hero covers a chest, not the other way). Near the chest
  its grade name and the «[E] (A) открыть» prompt show over the hero's head
  (`card.label_y`, a tag node at z 53).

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
  l 230 px, with rising sparks. The drop and its beam draw behind the hero (z −1).
- Over the drop: its stars and ▲▼ (damage, speed against the weapon in hand).
  By the drop, «взять: название» shows over the hero's head instead.
- Comparison card (LootCard, owner 2026-11-30: the card over the item hid the
  enemies). It sits in the HUD at the left screen edge under the run line
  (`card.pos`), not over the fight.
  - Compact: name, stars, affix, what is in hand, damage / speed / reach
    «в руках → на полу ▲▼», the take prompt.
  - Full (crit, tip, lore): after `card.expand_t` s by the drop with no enemy
    within `card.calm_r`.
  - Hidden while an enemy is within `card.hide_r`. E still takes the weapon.
- A drop pops in an arc (`pop_t`, `pop_h`, `pop_dx`) onto its spot.
- Sounds: loot_drop, loot_rare for e / l.

### 3.5 Sounds
Synthesised by `tools/asset-pipeline/audio/build_loot_sfx.py`: loot_drop,
loot_rare, chest_rattle, chest_burst, res_pickup, heart_pickup (audio.json rows).

### 3.6 Challenge chests (owner 2026-11-30)
- At most one a level, `ChallengeChest.pick` from the level seed.
  - Chance `challenge.chance_by_tier`, plus `navi_chance_step` per виток (up to `navi_chance_cap`).
  - Only ordinary chests, not in a nook (the заклятый клад's place) or the entry room.
  - Kind by `kind_w`. The first run gets the guard chest only.
- Opened by holding E (`hold_open_t`, a ring fills over the mark). A chest
  that is not opened starts nothing. The rule shows on the HUD line (top centre)
  as the hero comes near.
- **Сторожевой ларь** (guard):
  - The chains hold. An elite of the location (ground kind of the tier roster,
    an elite mark plus the виток's second mark) stands up `guard_dx` px away, awake.
  - The lid opens when the guard dies. A guard that falls off the map counts as dead.
- **Ларец Мары** (trial):
  - Kill N = `trial_n_by_tier` (+`trial_n_navi_per2` per 2 витка, up to +`trial_n_cap`). No timer.
  - Any hp lost fails it: the hero dies (`Player.doom`; a revive token still saves).
    On Сказка it costs `trial_fail_easy_hp` of max hp instead.
  - Shield soaks, parries, dodges and i-frames lose no hp, so they never fail it.
  - The HUD line counts «Мара: k / N».
  - The trial goes with the level: entering the lair builds a new room, so no reward and no death.
- Rewards (`challenge.reward`), given at the lid pop like any chest:
  - **guard:** the cache embers and resource, Сила света by the cache chance, the
    `cache` weapon source, plus the elite's own drop.
  - **trial:** 1.5× the cache embers and resource, a `knight`-source weapon
    (always drops) of rarity by `rarity_w` (r / e / l), a heart by `heart_chance` 0.35.
- Looks: chains across the lid and a mark over it (a skull for the guard,
  Мара's sickle for the trial), glow `look.guard` / `look.trial`.
  Location art is ordered in `/mnt/project-files/last-lumen/art-requests/chests/ORDER.md`.

### 3.7 Where chests stand (owner 2026-11-30: «не в рандомных местах»)
ChestPlacement (called by LevelGen._fill, `loot.json placement`) makes a
chest's worth follow its room's risk:

| Room | Chest | Rule |
|---|---|---|
| secret | тайник (rich) | always (template C mark) |
| nook (dead end), yard (an izba house) | plain | always, an easy reward for looking |
| hall | any grade | the C mark only when the room holds a fight, chance `keep.hall` 0.25 |
| arena | sturdy or better | one a level, in the biggest fight (≥ `add.arena.min_pack` enemies). Placed by the exit farthest from the entry; opens only once the room is cleared («Сначала очисти комнату») |
| gauntlet | ornate | at its far end, one a level |
| corridors, shafts, forks, entry | none | — |

- The floor cell is flat 2 cells to each side, with air above, and
  `door_gap` cells from a door, so it is not on a slope spot (LevelRoom.find_ramps).
- IzbaHouse.clear_spot still moves a chest away from an izba door.
- Challenge chests (§3.6) are picked among the arena and gauntlet chests. A
  challenge chest is not locked by the clear rule.
- Grades: the spot's `grade_min` raises a lower rolled grade (Chest.at_least).
- Budget, measured over 50 levels, tiers 1–5: about 5 ordinary chests a level,
  as before.
  - Before: hall C × 0.5 ≈ 2.4, plus nook 2.0.
  - Now: hall 1.1, nook 2.0, arena 1.0, gauntlet 0.3. The arena and gauntlet
    chests are richer grades, so a level holds a bit more loot, earned in its
    hardest rooms.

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
- The заклятый клад lands on the challenge chest's spot (a level without a
  nook): the клад replaces it.
- The trial chest and the vow of a заклятый клад can run at once. A hit breaks
  both: the vow burns first, then the trial kills.
- Hero dead or absent: motes fall, rest, and fade after `life` s (the amount was
  already credited).
- A vault is never graded; a cursed chest is a cache (rich) and keeps its vow.

## 6. Dependencies
RunDirector (credits), Audio,
LootRoller / drop_from (weapons), Tune tables loot / tuning / audio.
Economy thread owns `heart_chance` (`extras.heart`), balance thread models it.

## 7. Tuning Knobs
All of `assets/data/loot.json`: grade weights and multipliers, navi shift,
gift chances and amounts, look colours, chest animation
timings, mote physics and caps, popup timing, beam sizes, the comparison card
(`card`: position, width, expand / hide distances, label height), challenge
chests (`challenge`: chances, kinds, trial size, rewards), placement
(`placement`: kept kinds and chances, added kinds, grade floors, clear-first).

## 8. Acceptance Criteria
1. Mean grade multiplier is 1.0 at tiers 1–5 and витки 0–7 (`chest_loot_test`).
2. Better grades give more; later tiers and витки hold more ornate chests.
3. `scaled` keeps the mean exact.
4. Gifts follow the table (no heart from plain chests).
5. A chest shakes before giving loot; the loot comes at the lid pop (`loot` check).
6. A sturdy chest gives chest_embers × norm_mult ± 1.
7. Loot bursts as motes that reach the hero; a «+N» popup shows.
8. All four chest looks give loot.
9. Weapons of every rarity drop; the l beam stands taller than the r beam.
10. A kill bursts motes.
11. The hero draws over chests and floor weapons; the name tags draw over the hero.
12. By a weapon, the HUD card shows at the left screen edge, compact first and
    full after `expand_t`; it hides when the hero walks off.
13. A guard chest raises an elite; it opens when the guard dies. A Ларец Мары
    opens after N kills with no hp lost; a hit during it kills the hero
    (`loot` check, `challenge_chest_test`).
14. Chests stand only by the §3.7 table. An arena chest is sturdy or better, is
    locked while an enemy of its room lives, and opens once the room is cleared
    (`chest_placement_test`, `loot` check).
Evidence: `production/qa/evidence/loot/`.

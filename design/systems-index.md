# Навь — systems index (code map)

> 2026-11-29, from the game branch at 898d379. A map from each system to where it lives.
> **[branch]** = on an unmerged branch (named). The design-side list with GDD status is
> `design/gdd/systems-index.md`; the brief is `design/game-brief.md`.
> Paths: code under `src/`, data under `assets/data/`, unit tests under `tests/unit/`.

| System | Main files | Data file | Test folder |
|---|---|---|---|
| Movement, strikes, damage | `player/player.gd`, `combat/hit.gd`, `combat/damage_rules.gd` | `tuning.json` | `player/`, `combat/` |
| Parry | `combat/parry_rules.gd` | `tuning.json` | `combat/` |
| Надлом break meter | `combat/break_meter.gd` | `tuning.json` | `combat/` |
| Crit by condition | `combat/crit_rules.gd` | `weapon_bodies.json` | `combat/` |
| Severing (limb zones) | `combat/limb_rules.gd`, `limb_part.gd`, `limb_mark.gd` | `limb_zones.json` | `combat/` |
| Казнь средой | `combat/env_execution.gd` | `executions.json` | `combat/` |
| Hand swap, Перехват | `combat/hand_swap.gd` | `weapon_bodies.json` | `combat/`, `player/` |
| Weapons, secondary weapons, loot | `combat/weapon.gd`, `combat/sub_weapons.gd`, `combat/aim_rules.gd`, `loot/loot_roller.gd` | `weapons.json`, `subweapons.json`, `affixes.json` | `loot/`, `combat/` |
| Statuses | `combat/status_set.gd` | `tuning.json` | `combat/` |
| Amulet and Вспышка | `amulet/amulet.gd`, `amulet_rules.gd`, `flare.gd`, `flare_element.gd` | `amulets.json` | `amulet/` |
| Darkness, nav light, dark audio | `amulet/darkness.gd`, `nav_light.gd`, `dark_audio.gd` | `tuning.json`, `dark_audio.json` | `amulet/` |
| Gods, runes, offers | `gods/run_build.gd`, `gods/rune_offer.gd`, `gods/god_powers.gd` | `gods.json`, `runes.json`, `rune_nums.json` | `gods/` |
| Rune rarity | `gods/rune_rarity.gd` | `rune_rarity.json` | `gods/` |
| Patrons, duo pity | `gods/patrons.gd` | `tuning.json` | `gods/` |
| Сияние aura | `gods/light_aura.gd` | `runes.json` | `gods/` |
| Горн Сварога forge | `run/run_director.gd`, `ui/rune_offer_screen.gd` | `svarog.json` | `gods/` |
| Doors and forks, pacing | `run/door_rules.gd`, `run/door.gd`, `run/level_flow.gd` | `doors.json` | `run/` |
| Перекрёсток, curses, gifts | `run/crossroads_rules.gd` | `crossroads.json` | `run/` |
| Dangerous door, mini-bosses, trophies **[branch `wave2-minibosses`]** | `enemies/mini_boss.gd`, `run/miniboss_rules.gd`, `run/trophy_rules.gd`, `run/trophy_pickup.gd` | `mini_bosses.json` | `enemies/`, `run/` |
| Встреча door, barks **[branch `wave3-path`]** | `run/meeting_rules.gd`, `ui/meeting_screen.gd`, `story/bark_rules.gd` | `meetings.json`, `barks.json` | `run/`, `story/` |
| Encounters, threat budget | `world/encounter_runner.gd`, `world/encounter_site.gd`, `run/threat_budget.gd` | `encounters.json`, `threat.json` | `world/`, `run/` |
| Удаль, boss weakness, Коробейник | `run/udal_rules.gd`, `run/boss_weak_rules.gd`, `run/peddler_rules.gd` | `tuning.json`, `boss_weak.json`, `peddler.json` | `run/` |
| Level generation | `world/level_gen.gd`, `world/room_gen.gd`, `world/level_mode.gd`, `world/rooster_hut.gd` | `locations.json`, `room_templates_*.json`, `chunks_*.json` | `level_gen/`, `room_gen/`, `world/` |
| Enemies, elites, packs, lore rules | `enemies/enemy.gd`, `elite_marks.gd`, `pack_recipes.gd`, `lore_rule.gd` | `enemies.json`, `packs.json`, `enemy_scale.json` | `enemies/` |
| Lair bosses, finishers | `enemies/lair_boss.gd`, `*_boss.gd`, `boss_finisher.gd` | `bosses.json`, `boss_ng.json`, `finishers.json` | `enemies/` |
| Run state, save | `meta/run_state.gd`, `meta/meta_state.gd`, `core/save_file.gd`, `core/save_slots.gd` | — | `run/`, `base/`, `meta/` |
| Base, shop, NPC dialogue | `base/base.gd`, `shop_rules.gd`, `dialogue_rules.gd`, `prophet_rules.gd`, `mokosh_offer.gd` | `base.json`, `dialogue.json` | `base/` |
| Armor | `base/shop_rules.gd` | `armor.json` | `base/` |
| Пепел vows | `core/ash.gd` | `ash.json` | `meta/` |
| Доли start cards | `run/fate_rules.gd`, `ui/fate_screen.gd` | `fates.json` | `run/` |
| Artifacts and seals | `meta/artifacts.gd`, `world/seal.gd` | `artifacts.json` | `level_gen/` |
| Летопись Нави | `ui/codex_screen.gd`, `world/lore_prop.gd` | `enemies.json` (`_lore`) | `story/` |
| Узел гибели, blood grudge, run towel | `meta/grudge_rules.gd`, `run/grudge_keeper.gd`, `world/soul_knot.gd`, `ui/run_towel.gd` | `grudge.json`, `run_towel.json` | `grudge/` |
| Onboarding, tutorial | `meta/unlock_flow.gd`, `ui/tutorial_rules.gd` | `unlock_flow.json`, `tutorial.json` | `meta/`, `ui/` |
| Story scenes, prologue | `story/story_rules.gd`, `story_scene.gd`, `prologue.gd`, `death_pull.gd` | `scenes.json`, `dialogue.json` | `story/` |
| True end, былина **[branch `wave2-story`]** | `story/finale.gd`, `story/bylina.gd` | `scenes.json`, `bayun.json` | `story/` |
| Difficulty | `core/difficulty.gd` | `difficulty.json` | `core/` |
| Settings, accessibility | `core/settings.gd`, `ui/settings_screen.gd` | `accessibility.json` | `core/` |
| HUD | `ui/run_hud.gd`, `ui/build_bar.gd`, `ui/amulet_hud.gd`, `ui/weapon_hud.gd`, `ui/minimap.gd` | `build_bar.json` | `ui/` |
| VFX, game feel | `vfx/vfx.gd`, `vfx_rules.gd`, `enemies/enemy_feel.gd` | `vfx.json` | `vfx/` |
| Backdrops, level art | `world/level_backdrop.gd`, `world/backdrop.gd`, `world/level_art.gd` | `level_backdrop.json`, `visuals.json` | `world/`, `level_gen/` |
| Audio (do not edit) | `core/audio.gd`, `core/music.gd` | `audio.json` | `core/` |
| Perf budgets | `tools/perf/perf_gate.sh` | `budgets.json` | `tests/integration/perf/` |

Scripted live checks (screenshots and logs) are `tests/integration/<system>/*_check_driver.gd`, run by
`tools/ci/run_checks.sh`.

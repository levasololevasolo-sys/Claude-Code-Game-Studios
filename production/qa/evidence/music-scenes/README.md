# Музыка сцен и слой Нави (audio-director AU-01, AU-02), 2026-11-30

- `prologue-fall.png` — пролог на такте `fall`: Змей поднимается, играет boss_gorynych
  (сценарная проверка `story`, tools/ci/run_checks.sh).
- `finale-souls.png` — финал на такте `souls`: души идут по мосту, играет finale,
  мотив моста в фа мажоре (проверка `finale`).
- `music-scenes-log.txt` — тема каждого такта в обеих проверках, обе зелёные:
  пролог watch/meet → story_bridge, pass → тишина, fall → boss_gorynych, after → title;
  финал chamber → story_chamber, walk → story_bridge, souls → finale, epilogue → base;
  ни одной темы koschei в финале; stg_run_win на итогах победы прижимает base, а не гасит.
- Громкость файлов (ffmpeg ebur128): mus_story_bridge −18,0 LUFS, mus_story_chamber −17,9,
  mus_finale −15,9, mus_navi_layer −24,0 (моно, 32 с). Всё в допусках ТЗ.
- Не прослушано ушами: в облаке нет звуковой карты (A-11). Узнаётся ли мотив в обоих
  ладах, нужно проверить на ПК.

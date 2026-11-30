# Sound finish (thread «Доделать звук игры», 2026-11-30)

What changed, observations only (the cloud box has no sound card: nothing here was heard on speakers).

- **Layers rebuilt** by `tools/asset-pipeline/audio/build_music_layers.py`: every fight / p2 stem follows its
  theme's chord bar by bar and its metre; own arrangement per location and boss. New stems:
  `mus_bridge_fight`, `mus_koschei_fight`, `mus_boss_gorynych_p2`, `mus_boss_koschei_p2`, `mus_boss_yaga_p2`
  (wired in `assets/data/audio.json` music.tracks). Stingers enriched, haven lullaby hummed «м-м».
- **Theme + stem loudness** (pyloudnorm, integrated): fight stems lift the sum by +2.8…+4.0 LU (target about
  +3.5), p2 stems by +1.9…+2.8 LU (target about +1.5). Stem lengths equal their theme to the sample.
- **Yaga seam**: 50 ms RMS difference at the loop point 7.96 dB → 0.60 dB (`seams.md`). Other stems' seams
  are no larger than their own bar lines (median / max column). `mus_haven`: a hummed A3 now holds over
  the loop point; the 50 ms metric still reads 7.4 dB (the gusli downbeat transient, its own bar lines reach
  7.4), while 0.4 s windows around the seam (-23.6 / -20.8 dB) match bar 1 (-23.5 / -20.1 dB).
- **Ambient**: `amb_bridge` -15.9 LUFS, `amb_koschei` -18.5 LUFS (file), the older beds -15.6…-18.7; all at
  db -17 on the Music bus. `audio.json ambient` bridge / koschei now point to them (were `amb_swamp`).
- **Theme db** re-measured with `loudness_report.py --music-db` (`lufs.md`): bridge -9.2, koschei -10.2,
  boss_gorynych -8.9, boss_koschei -10.3, boss_yaga -9.9.
- `reel-spectrum.png`, `reel-wave.png`: the listening reel (`reel-marks.txt` = timestamps), shipped to the
  project files as `last-lumen/audio/finish/sound-finish-reel.mp3`.

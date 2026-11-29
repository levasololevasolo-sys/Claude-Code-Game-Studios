# Evidence: audio-director TZ A-01, A-02 (2026-11-29)

Themes for tiers 4 and 5 (`bridge`, `koschei`) and the battle themes of Горыныч, Кощей
and Баба Яга. All seven files are procedural (`tools/asset-pipeline/audio/build_music.py`),
since no AI music service was available. They have not been listened to: the cloud
workspace has no sound card.

## `MusicPlayer.current` in a real run

`music-current-log.txt` comes from
`godot --headless -s res://tests/integration/audio/music_themes_check.gd`.
The run is a normal launch: main menu, new save, base, gate, run. The director then
enters the level and the lair of every tier 1-5, and the tier 2 lair once more with
the alt boss. Result: 15 checks, 0 failed.

- Tier 4 level: `bridge` (`mus_bridge` + cave stem). Lair: `boss_gorynych`.
- Tier 5 level: `koschei` (`mus_koschei` + cave stem). Lair: `boss_koschei`.
- Tier 2 lair with the alt boss: `boss_yaga`. Before this change it played `boss_likho`.

## Loop seams

`seams.md` comes from `tools/asset-pipeline/audio/measure_seams.py`, run on the shipped
Oggs. Each file's end is spliced onto its start. The script reports the RMS of the 50 ms
window on each side of the splice and their difference.

| track | seam diff dB | TZ ≤ 1.5 |
|---|---|---|
| mus_bridge | 1.40 | yes |
| mus_bridge_cave | 0.05 | yes |
| mus_koschei | 0.10 | yes |
| mus_koschei_cave | 0.94 | yes |
| mus_boss_gorynych | 0.72 | yes |
| mus_boss_koschei | 1.39 | yes |
| mus_boss_yaga | 7.96 | **no** |

Why Yaga is over: her loop starts on a downbeat, where the frame drum hits right after a
quiet off-beat. The script measures the same difference at every bar line inside her
track: median 8.33 dB, max 11.25 dB. So the seam is no louder than any of her other bar
lines. The gap comes from the drums, not from a cut: the reverb tail is folded into the
start, and the sample jump at the seam is 0.00 × the track's own p99.9 step (no click).
Still, by the letter of the TZ it fails, and it should be checked by ear (A-11).

Cave stems match their surface track to the sample: bridge 5 773 091 and 5 773 091,
koschei 5 953 500 and 5 953 500 (ffprobe `duration_ts`). All files are Vorbis, 44.1 kHz,
stereo, q6, 135-174 kbit/s.

## Tests

`tests/unit/audio/music_themes_test.gd`: 8 tests pass. Three of them were run against
data without `boss_yaga` and failed there, the Yaga lair falling back to `boss_likho`.

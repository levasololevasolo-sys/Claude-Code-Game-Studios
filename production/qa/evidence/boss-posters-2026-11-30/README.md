# Boss posters: Баба Яга and Змей Горыныч (Б12, Б5), 2026-11-30

Run: `NAVI_CHECKS_ALLOW_SLOTS=1 bash tools/ci/run_checks.sh boss-yaga boss-gorynych` (both GREEN).

- `yaga-poster.png`: Яга's poster as her fight opens (she had none before: a plaque with no one on it).
- `gorynych-poster.png`: Горыныч redrawn, three heads (green, bone, scorched).

Built by `tools/asset-pipeline/navart/posters.py` from the cloud figures in
`assets/art/incoming/w5-cloud/posters/` (f2600e2a). Wide figures are capped
at 500 px and kept 16 px off the left edge.

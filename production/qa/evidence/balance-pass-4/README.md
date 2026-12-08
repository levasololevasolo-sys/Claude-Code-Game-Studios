# Balance pass 4 evidence (2026-11-29)

`tools/ci/run_checks.sh` on the pass-4 build: settings, level, base, boss-kikimora, boss-likho,
boss-morena, vfx, seal — all green. boss-kikimora first went red on «she sleeps, hp 757»: the check
runs as a first run, and the novice first-boss discount (threat.json novice_boss 0.75) now applies
to it. The driver now expects hp × ThreatBudget.novice_boss, and the rerun is green
(`boss-check-kikimora-log.txt`, `boss-kikimora-intro.png`).

Unit suite: 1724 tests, 0 failures. Sim tables: `design/balance/sim-after-pass-4-2026-11-29.txt`.

Not captured by an existing check: the white ring under an enemy opened by law 10 (виток 10+), the
lighter Бор (location 2), and the «нельзя вместе с …» note in the Родовое древо menu. They need a
run on виток 10 and in location 2.

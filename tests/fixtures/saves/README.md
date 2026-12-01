Save fixtures for tests/unit/core/save_file_robustness_test.gd (QA-08, qa-lead ТЗ 29.11).
One file per case; the test copies a fixture to user://qa08_<case>/slot_1.json
(or .tmp / .bak.json) and reads it with SaveFile / SaveSlots.

- empty.json — 0 bytes (the game was killed while creating the file)
- truncated.json — JSON cut off mid-write
- wrong_types.json — fields of a foreign type (embers an array, runs a string, run a number)
- meta_not_object.json — meta is a string
- version_garbage.json — version is an array
- v1.json, v2.json, v3.json — old versions, migrate to 4
- v99.json — a file of a newer game (never written over)
- good_v4.json — a valid current file (backup / temp copies in the cut-write cases)
- pryakha_crash_v4.json — the save of the 2026-12-01 crash at the Пряха (4 runs, Кикимора and Лихо beaten, Кудель rewards claimed); read by tests/integration/base/pryakha_check_driver.gd

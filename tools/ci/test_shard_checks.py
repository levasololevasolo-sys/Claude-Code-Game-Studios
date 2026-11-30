"""python3 -m unittest tools/ci/test_shard_checks.py (ТЗ-DO-03)."""
import importlib.util
import unittest
from pathlib import Path

_spec = importlib.util.spec_from_file_location("shard_checks", Path(__file__).with_name("shard_checks.py"))
sc = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(sc)

# 53 times: a spread like the stand run (median ~80 s, a few long ones)
FIXTURE = {"c%02d" % i: t for i, t in enumerate(
    [494, 486, 300, 260, 240, 210, 190, 170, 150, 140, 130, 120, 115, 110, 105, 100, 95, 92, 90, 88,
     85, 82, 80, 79, 78, 76, 75, 72, 70, 68, 65, 62, 60, 58, 55, 52, 50, 48, 45, 42, 40, 38, 35, 33,
     30, 28, 25, 22, 20, 18, 15, 12, 10])}


class ShardTest(unittest.TestCase):
    def test_fixture_has_53_checks(self):
        self.assertEqual(len(FIXTURE), 53)

    def test_four_shards_within_budget_and_complete(self):
        shards = sc.split(sorted(FIXTURE), {n: float(t) for n, t in FIXTURE.items()}, 4, 2400.0)
        self.assertLessEqual(max(sum(FIXTURE[n] for n in s) for s in shards), 2400)
        self.assertEqual(sorted(n for s in shards for n in s), sorted(FIXTURE))

    def test_deterministic(self):
        est = {n: float(t) for n, t in FIXTURE.items()}
        a = sc.split(sorted(FIXTURE), est, 4, 2400.0)
        b = sc.split(sorted(FIXTURE, reverse=True), est, 4, 2400.0)
        self.assertEqual([sorted(x) for x in a], [sorted(x) for x in b])

    def test_equal_estimates_go_by_name_and_lowest_shard(self):
        est = {"b": 10.0, "a": 10.0, "c": 10.0}
        self.assertEqual(sc.split(["a", "b", "c"], est, 2, 100.0), [["a", "c"], ["b"]])

    def test_long_check_alone_in_its_shard(self):
        est = {n: 100.0 for n in ("a", "b", "c", "d", "e")}
        est["huge"] = 3000.0
        shards = sc.split(sorted(est), est, 4, 2400.0)
        self.assertIn(["huge"], shards)
        self.assertEqual(sorted(n for s in shards for n in s), sorted(est))

    def test_more_shards_than_checks_gives_empty_shards(self):
        shards = sc.split(["only"], {"only": 5.0}, 4, 100.0)
        self.assertEqual(shards, [["only"], [], [], []])

    def test_estimate_order_manifest_then_times_then_default(self):
        man = {"checks": {"a": {"est_s": 7}, "b": {}, "c": {}}}
        est = sc.estimates(man, {"b": 33}, ["a", "b", "c"])
        self.assertEqual(est, {"a": 7.0, "b": 33.0, "c": float(sc.DEFAULT_EST_S)})

    def test_real_manifest_shards_cover_every_check(self):
        import json
        m = json.loads((sc.ROOT / "tests/integration/checks.json").read_text(encoding="utf-8"))
        names = sc.load_names(m)
        est = sc.estimates(m, {}, names)
        shards = sc.split(names, est, 4, float(m["shard_budget_s"]))
        self.assertEqual(sorted(n for s in shards for n in s), sorted(names))
        self.assertIn("weapons", names)


if __name__ == "__main__":
    unittest.main()

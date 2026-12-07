import json
import tempfile
import unittest
import sys
from pathlib import Path

# Runnable from the repository root as well as from this directory.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import score  # noqa: E402


class ReadinessScoreTests(unittest.TestCase):
    def test_assessment_computes_declared_weights(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "assessment.json"
            path.write_text(json.dumps({
                "schema": "swiftdc-engineering-assessment/1",
                "capabilities": {"Objective-C behavioral reconstruction": 83},
                "overall": {
                    "components": {"binary": 94, "utility": 88, "swift": 73},
                    "weights": {"binary": .30, "utility": .35, "swift": .35},
                },
            }))
            result = score.validate_assessment(path)
            self.assertEqual(84.55, result["overall"]["computed_percent"])
            self.assertEqual(83, result["capabilities"]["Objective-C behavioral reconstruction"])

    def test_assessment_rejects_unbalanced_weights(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "assessment.json"
            path.write_text(json.dumps({
                "schema": "swiftdc-engineering-assessment/1",
                "capabilities": {},
                "overall": {"components": {"a": 80}, "weights": {"a": .8}},
            }))
            with self.assertRaises(ValueError):
                score.validate_assessment(path)

    def test_manifest_requires_pinned_inputs(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "RUN.tsv"
            path.write_text("revision\tabc\nswiftdc\tdef\n")
            with self.assertRaises(ValueError):
                score.run_manifest(path)
            # An input must carry a whole SHA-256, not a truncated one.
            path.write_text("revision\tabc\nswiftdc\tdef\ninput\ta.dylib\t" + "0" * 63 + "\n")
            with self.assertRaises(ValueError):
                score.run_manifest(path)
            path.write_text("revision\tabc\nswiftdc\tdef\ninput\ta.dylib\t" + "0" * 64 + "\n")
            self.assertEqual(score.run_manifest(path)["inputs"], {"a.dylib": "0" * 64})

    def test_trend_keeps_wrong_and_declined_separate(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            sample = {
                "schema": "swiftdc-reviewed-corpus/1", "score_date": "2026-12-05",
                "revision": "abc", "rows": 2,
                "grades": {
                    "swiftdc_interface": {"correct": 1, "partial": 0, "wrong": 0, "declined": 1},
                    "swiftdc_body": {"correct": 0, "partial": 0, "wrong": 1, "declined": 1},
                },
                "areas": {},
            }
            source, target = root / "snapshot.json", root / "trend.csv"
            source.write_text(json.dumps(sample))
            score.trend([source], target)
            self.assertIn("swiftdc_body,0,0,1,1", target.read_text())

    def test_assessment_trend_names_estimate(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            source, target = root / "assessment.json", root / "trend.csv"
            source.write_text(json.dumps({
                "schema": "swiftdc-engineering-assessment/1", "date": "2026-12-06",
                "evidence": "judgment", "capabilities": {"Objective-C behavior": 83},
                "overall": {"components": {"a": 85}, "weights": {"a": 1}},
            }))
            score.assessment_trend([source], target)
            self.assertIn("2026-12-06,Objective-C behavior,83,judgment", target.read_text())


if __name__ == "__main__":
    unittest.main()

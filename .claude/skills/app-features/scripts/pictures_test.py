import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("pictures.py")


class PicturesTest(unittest.TestCase):
    """On a platform without rules of its own, so that only the comparing is
    tested."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        (self.root / "docs/features").mkdir(parents=True)
        (self.root / "pubspec.yaml").write_text("version: 1.0.0+1\n")
        self.features = {"features": [
            {"id": id, "text": id, "platforms": {"toaster": answer},
             "history": [{"version": "1.0.0", "change": "First."}]}
            for id, answer in (("mute", "yes"), ("mix", "yes"), ("tv", "no"))]}
        self.save()
        self.draw("a.png", "one", ["mute"], "Mute it")
        self.draw("b.png", "one", ["mix"], "Mix it")
        self.run_ok("store")

    def save(self):
        (self.root / "docs/features/features.json").write_text(
            json.dumps(self.features))

    def draw(self, file, pixels, features, headline):
        folder = self.root / "build/pictures/toaster"
        (folder / ".notes").mkdir(parents=True, exist_ok=True)
        (folder / file).write_text("x")
        (folder / f".notes/{file}.json").write_text(json.dumps({
            "file": file, "scene": file[0], "features": features,
            "headline": headline, "pixels": pixels}))

    def run_script(self, *args):
        done = subprocess.run([sys.executable, str(SCRIPT), "--root",
                               str(self.root), "toaster", *args],
                              capture_output=True, text=True)
        return done.returncode, done.stdout + done.stderr

    def run_ok(self, *args):
        code, out = self.run_script(*args)
        self.assertEqual(code, 0, out)
        return out

    def run_refused(self, *args):
        code, out = self.run_script(*args)
        self.assertEqual(code, 1, out)
        return out

    def test_the_same_again(self):
        self.assertIn("0 new, 0 changed, 2 same, 0 gone", self.run_ok("report"))

    def test_only_what_looks_different_is_changed(self):
        self.draw("a.png", "two", ["mute"], "Mute it")
        out = self.run_ok("report")
        self.assertIn("1 changed, 1 same", out)
        self.assertIn("  a.png", out)
        self.assertNotIn("  b.png", out)

    def test_a_new_headline_needs_a_reason(self):
        self.draw("a.png", "two", ["mute"], "Silence!")
        self.assertIn('"Mute it" -> "Silence!"', self.run_ok("report"))
        self.assertIn("without a reason", self.run_refused("store"))
        self.run_ok("store", "--because", "a=It is called so now")
        stored = json.loads(
            (self.root / "docs/features/pictures/toaster.json").read_text())
        self.assertEqual([h["text"] for h in stored["headlines"]["a"]["history"]],
                         ["Mute it", "Silence!"])

    def test_a_feature_in_no_picture_has_to_be_decided(self):
        self.draw("b.png", "one", ["mute"], "Mix it")
        self.assertIn("mix", self.run_ok("report"))
        self.assertIn("mix", self.run_refused("store"))
        path = self.root / "docs/features/pictures/toaster.json"
        stored = json.loads(path.read_text())
        stored["no_picture"]["mix"] = "Nothing to see."
        path.write_text(json.dumps(stored))
        self.run_ok("store")

    def test_a_feature_the_platform_does_not_have(self):
        self.draw("b.png", "one", ["mix", "tv"], "Mix it")
        self.assertIn("tv is not a feature on toaster", self.run_refused("report"))

    def test_a_feature_that_changed_asks_about_its_headline(self):
        self.features["features"][0]["history"].append(
            {"version": "1.1.0", "change": "Also by voice."})
        self.save()
        self.assertIn("Also by voice.", self.run_ok("report"))


if __name__ == "__main__":
    unittest.main()

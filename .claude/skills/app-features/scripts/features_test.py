"""python3 -m unittest discover -s .claude/skills/app-features/scripts -p '*_test.py'"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("features.py")


class FeaturesTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.git("init", "-q")
        self.write("pubspec.yaml", "version: 1.0.0+1\n")
        self.write("CHANGELOG.md", "# Changelog\n\n## [1.0.0](x) (2026-01-01)\n")
        self.write("lib/mute.dart", "one")
        self.write("lib/mix.dart", "one")
        self.features = {
            "platforms": {"android": "Android", "linux": "Linux"},
            "features": [self.feature("mute"), self.feature("mix")],
        }
        self.save()
        self.commit()
        self.run_ok("start")
        self.run_ok("finish")
        self.commit()

    def feature(self, id, **more):
        return {
            "id": id, "area": "Listening", "name": id.title(),
            "text": f"You can {id}.",
            "platforms": {"android": "yes", "linux": "yes"},
            "sources": [f"lib/{id}.dart"],
            "history": [{"version": "1.0.0", "change": "First written down."}],
            **more,
        }

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t",
                        *args], cwd=self.root, check=True, capture_output=True)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "x")

    def write(self, path, text):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)

    def save(self):
        self.write("docs/features/features.json", json.dumps(self.features))

    def run_script(self, *args):
        done = subprocess.run([sys.executable, str(SCRIPT), "--root",
                               str(self.root), *args],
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

    def test_nothing_changed_leaves_nothing_to_decide(self):
        self.assertIn("0 to decide", self.run_ok("start"))
        self.assertIn("2 kept", self.run_ok("finish"))

    def test_only_the_feature_whose_code_changed_is_opened(self):
        self.write("lib/mute.dart", "two")
        out = self.run_ok("start")
        self.assertIn("1 to decide", out)
        self.assertIn("mute", out)
        self.assertNotIn("\n  mix", out)

    def test_finish_waits_for_a_decision(self):
        self.write("lib/mute.dart", "two")
        self.run_ok("start")
        self.assertIn("mute", self.run_refused("finish"))
        self.run_ok("keep", "mute")
        self.run_ok("finish")
        self.assertIn("0 to decide", self.run_ok("start"))

    def test_code_that_changes_after_start_reopens_the_feature(self):
        self.write("lib/mute.dart", "two")
        self.run_ok("start")
        self.run_ok("keep", "mute")
        self.write("lib/mute.dart", "three")
        self.assertIn("since", self.run_refused("finish"))

    def test_rewording_without_a_reason_is_refused(self):
        self.features["features"][1]["text"] = "Blend it all together."
        self.save()
        self.assertIn("mix", self.run_refused("check"))
        self.run_ok("start")
        self.assertIn("reworded", self.run_refused("finish"))

    def test_rewording_with_a_reason_is_recorded(self):
        self.write("lib/mix.dart", "two")
        self.run_ok("start")
        mix = self.features["features"][1]
        mix["text"] = "You can mix, also in stereo."
        mix["history"].append({"version": "1.1.0", "change": "Stereo."})
        self.save()
        self.assertIn("1 changed", self.run_ok("finish"))
        self.run_ok("check")

    def test_keep_refuses_a_feature_that_was_reworded(self):
        self.write("lib/mix.dart", "two")
        self.run_ok("start")
        self.features["features"][1]["name"] = "Blend"
        self.save()
        self.assertIn("reworded", self.run_refused("keep", "mix"))

    def test_full_run_opens_every_feature(self):
        self.assertIn("2 to decide", self.run_ok("start", "--full"))
        self.run_refused("finish")
        self.run_ok("keep", "mute", "mix")
        self.run_ok("finish")

    def test_code_no_feature_claims_is_listed(self):
        self.write("lib/new.dart", "x")
        self.assertIn("lib/new.dart", self.run_ok("start"))

    def test_a_feature_may_not_vanish(self):
        self.features["features"].pop()
        self.save()
        self.run_ok("start")
        self.assertIn("mix", self.run_refused("finish"))

    def test_a_retired_feature_stays_out_of_the_page(self):
        mix = self.features["features"][1]
        mix["retired"] = "1.1.0"
        mix["history"].append({"version": "1.1.0", "change": "Taken out."})
        self.save()
        (self.root / "lib/mix.dart").unlink()
        self.run_ok("start")
        self.assertIn("1 retired", self.run_ok("finish"))
        self.assertNotIn("Mix", (self.root / "docs/features/README.md").read_text())

    def test_a_source_that_matches_nothing_is_refused(self):
        self.features["features"][0]["sources"] = ["lib/gone.dart"]
        self.save()
        self.assertIn("lib/gone.dart", self.run_refused("check"))

    def test_every_platform_needs_an_answer(self):
        del self.features["features"][0]["platforms"]["linux"]
        self.save()
        self.assertIn("linux", self.run_refused("check"))

    def test_partly_needs_a_note(self):
        self.features["features"][0]["platforms"]["linux"] = "partly"
        self.save()
        self.assertIn("note", self.run_refused("check"))

    def test_diff_shows_what_changed_since_the_last_run(self):
        self.write("lib/mute.dart", "two")
        self.commit()
        out = self.run_ok("diff", "mute")
        self.assertIn("-one", out)
        self.assertIn("+two", out)

    def test_changelog_since_the_last_run(self):
        self.write("CHANGELOG.md", "# Changelog\n\n## [1.1.0](x) (2026-02-01)\n\n"
                   "* **mix:** stereo ([#9](x))\n\n## [1.0.0](x) (2026-01-01)\n\n* old\n")
        out = self.run_ok("start")
        self.assertIn("stereo", out)
        self.assertNotIn("* old", out)


if __name__ == "__main__":
    unittest.main()

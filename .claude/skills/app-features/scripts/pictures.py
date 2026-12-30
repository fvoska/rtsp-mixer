#!/usr/bin/env python3
"""What a run of pictures shows, compared with the one before.

  pictures.py android report              what is new, changed, wrong or missing
  pictures.py android store [--because SCENE=REASON ...]
                                          keep this run as the one to compare with

build/pictures/PLATFORM           the run, drawn by tool/screenshots
docs/features/pictures/PLATFORM.json  the last stored run. By hand: only
                                  "no_picture", features that need none, and why
"""
import argparse
import datetime
import json
import re
import struct
import subprocess
import sys
from pathlib import Path

# What Google Play takes, as far as it can be measured. Check it against
# https://support.google.com/googleplay/android-developer/answer/9866151
# when a store refuses a file, and change it here.
PLAY = {
    "phone": dict(count=(4, 8), sides=(1080, 3840), ratio=(9, 16)),
    "tablet-7": dict(count=(4, 8), sides=(1080, 3840), ratio=(9, 16)),
    "tablet-10": dict(count=(4, 8), sides=(1080, 3840), ratio=(9, 16)),
    "foldable": dict(count=(3, 8), sides=(960, 3840)),
}
MAX_BYTES = 8 * 1024 * 1024


class Refused(Exception):
    pass


def png(path):
    """Width, height, and whether it has transparency."""
    head = path.read_bytes()[:26]
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        raise Refused(f"{path.name}: not a PNG")
    width, height, _, colour = struct.unpack(">IIBB", head[16:26])
    return width, height, colour in (4, 6)


def play_problems(folder):
    found = []
    for shape, rule in PLAY.items():
        files = sorted((folder / "play" / shape).glob("*.png"))
        low, high = rule["count"]
        if not low <= len(files) <= high:
            found.append(f"play/{shape}: {len(files)} pictures, "
                         f"needs {low} to {high}")
        for f in files:
            name = f"play/{shape}/{f.name}"
            width, height, clear = png(f)
            short, long = sorted((width, height))
            if clear:
                found.append(f"{name}: has transparency")
            if short < rule["sides"][0] or long > rule["sides"][1]:
                found.append(f"{name}: {width}x{height} is too small or too big")
            if "ratio" in rule:
                a, b = rule["ratio"]
                if short * b != long * a:
                    found.append(f"{name}: {width}x{height} is not {a}:{b}")
            if f.stat().st_size > MAX_BYTES:
                found.append(f"{name}: over 8 MB")
    banner = folder / "play/feature-graphic.png"
    if not banner.exists():
        found.append("play/feature-graphic.png: missing")
    elif png(banner) != (1024, 500, False):
        found.append("play/feature-graphic.png: has to be 1024x500, "
                     "not transparent")
    video = folder / "play/video.mp4"
    if not video.exists():
        found.append("play/video.mp4: missing")
    else:
        seconds = float(subprocess.run(
            ["ffprobe", "-v", "error", "-show_entries", "format=duration",
             "-of", "csv=p=0", str(video)],
            capture_output=True, text=True, check=True).stdout)
        if not 25 <= seconds <= 60:
            found.append(f"play/video.mp4: {seconds:.0f} seconds, "
                         "should be about 30")
    return found


PROBLEMS = {"android": play_problems}


class Run:
    def __init__(self, root, platform):
        self.platform = platform
        self.folder = root / "build/pictures" / platform
        self.path = root / "docs/features/pictures" / f"{platform}.json"
        self.old = json.loads(self.path.read_text()) if self.path.exists() else {
            "no_picture": {}, "headlines": {}, "files": {}, "runs": []}
        data = json.loads((root / "docs/features/features.json").read_text())
        self.features = {f["id"]: f for f in data["features"]}
        notes = [json.loads(p.read_text())
                 for p in sorted((self.folder / ".notes").glob("*.json"))]
        if not notes:
            raise Refused(f"Nothing in {self.folder}: draw the pictures first")
        self.files = {n["file"]: n for n in notes}
        self.headlines = {n["scene"]: n["headline"] for n in notes
                          if n.get("headline")}
        self.version = re.search(
            r"^version: ([^+\s]+)", (root / "pubspec.yaml").read_text(),
            re.M).group(1)

    def groups(self):
        old, new = self.old["files"], self.files
        return {
            "new": [f for f in new if f not in old],
            "changed": [f for f in new if f in old
                        and new[f]["pixels"] != old[f]["pixels"]],
            "same": [f for f in new if f in old
                     and new[f]["pixels"] == old[f]["pixels"]],
            "gone": [f for f in old if f not in new],
        }

    def reworded(self):
        return {s: (self.old["headlines"][s]["text"], text)
                for s, text in self.headlines.items()
                if s in self.old["headlines"]
                and self.old["headlines"][s]["text"] != text}

    def here(self, id):
        f = self.features.get(id)
        return bool(f and not f.get("retired")
                    and f["platforms"].get(self.platform) in ("yes", "partly"))

    def problems(self):
        found = [f"{n['file']}: missing" for n in self.files.values()
                 if not (self.folder / n["file"]).exists()]
        used = {(n["scene"], id) for n in self.files.values()
                for id in n["features"]}
        found += [f"scene {scene}: {id} is not a feature on {self.platform}"
                  for scene, id in sorted(used) if not self.here(id)]
        found += [f"no_picture: {id} is not a feature on {self.platform}"
                  for id in self.old["no_picture"] if not self.here(id)]
        return found + PROBLEMS.get(self.platform, lambda _: [])(self.folder)

    def without_picture(self):
        shown = {id for n in self.files.values() for id in n["features"]}
        return [id for id in self.features if self.here(id)
                and id not in shown and id not in self.old["no_picture"]]

    def said_differently(self):
        """Scenes whose feature got another entry in its history since."""
        found = {}
        for n in self.files.values():
            seen = self.old["files"].get(n["file"], {}).get("history", {})
            for id in n["features"]:
                history = self.features.get(id, {}).get("history", [])
                if id in seen and len(history) > seen[id]:
                    found[(n["scene"], id)] = history[-1]["change"]
        return found


def report(run, args):
    groups = run.groups()
    print(", ".join(f"{len(files)} {word}" for word, files in groups.items()))
    for word in ("new", "changed", "gone"):
        if groups[word]:
            print(f"\n{word.capitalize()}:")
            print("\n".join(f"  {f}" for f in groups[word]))
    if run.reworded():
        print("\nReworded headlines (store wants a reason for each):")
        for scene, (old, new) in run.reworded().items():
            print(f"  {scene}: \"{old}\" -> \"{new}\"")
    if run.said_differently():
        print("\nThe feature changed. Is the headline still true, and does the "
              "scene show it?")
        for (scene, id), change in run.said_differently().items():
            print(f"  {scene}, {id}: {change}")
    if run.without_picture():
        print("\nIn no picture. Add a scene, or a reason to \"no_picture\" in "
              f"{run.path.name}:")
        for id in run.without_picture():
            print(f"  {id}: {run.features[id]['text']}")
    problems = run.problems()
    if problems:
        raise Refused("\nWrong:\n" + "\n".join(f"  {p}" for p in problems))


def store(run, args):
    reasons = dict(b.split("=", 1) for b in args.because)
    problems = run.problems()
    problems += [f"headline of {s} reworded without a reason: "
                 f"\"{old}\" -> \"{new}\". Put the old one back, or use "
                 f"--because {s}=..."
                 for s, (old, new) in run.reworded().items()
                 if not reasons.get(s, "").strip()]
    problems += [f"{id}: in no picture, and no reason in \"no_picture\""
                 for id in run.without_picture()]
    if problems:
        raise Refused("\n".join(problems))
    groups = run.groups()
    headlines = {s: dict(h) for s, h in run.old["headlines"].items()}
    for scene, text in run.headlines.items():
        entry = headlines.setdefault(scene, {"history": []})
        if entry.get("text") != text:
            entry["history"] = [*entry["history"], {
                "version": run.version, "text": text,
                "change": reasons.get(scene, "First written down.")}]
            entry["text"] = text
    files = {}
    for f, n in run.files.items():
        same = f in groups["same"]
        files[f] = {
            "scene": n["scene"], "features": n["features"],
            "pixels": n["pixels"],
            "since": run.old["files"][f]["since"] if same else run.version,
            "history": {id: len(run.features[id]["history"])
                        for id in n["features"]}}
    counts = {word: len(files) for word, files in groups.items()}
    result = {"no_picture": run.old["no_picture"], "headlines": headlines,
              "files": files, "runs": [*run.old["runs"], {
                  "date": datetime.date.today().isoformat(),
                  "version": run.version, **counts}]}
    run.path.parent.mkdir(parents=True, exist_ok=True)
    run.path.write_text(json.dumps(result, indent=1, ensure_ascii=False) + "\n")
    print("Stored: " + ", ".join(f"{n} {word}" for word, n in counts.items()))


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=None)
    parser.add_argument("platform")
    commands = parser.add_subparsers(required=True)
    commands.add_parser("report").set_defaults(run=report)
    p = commands.add_parser("store")
    p.add_argument("--because", action="append", default=[],
                   metavar="SCENE=REASON")
    p.set_defaults(run=store)
    args = parser.parse_args()
    root = args.root or Path(__file__).resolve().parents[4]
    try:
        args.run(Run(root, args.platform), args)
    except Refused as e:
        print(e, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()

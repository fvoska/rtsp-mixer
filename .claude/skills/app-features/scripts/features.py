#!/usr/bin/env python3
"""The stored feature list: what changed since the last run, and what may be
said differently because of it.

  features.py start [--full]   begin a run and list what has to be decided
  features.py diff ID          the code of a feature, then and now
  features.py keep ID...       still true: the wording stays as it is
  features.py finish           store the run and write the page
  features.py check            is the list in order? Changes nothing

docs/features/features.json  the list, edited by hand
docs/features/state.json     what the last run saw, written by this script
docs/features/README.md      the list to read, written by this script
"""
import argparse
import datetime
import fnmatch
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

ANSWERS = {"yes": "✓", "partly": "partly", "no": "–"}
WORDING = ("area", "name", "text", "platforms", "notes", "retired")
# What can change a feature. Anything else (tests, docs) cannot.
WATCHED = ("lib/**", "android/app/src/main/**", "linux/**", "macos/Runner/**",
           "windows/runner/**", "pubspec.yaml")


class Refused(Exception):
    pass


def digest(value):
    text = json.dumps(value, sort_keys=True, ensure_ascii=False)
    return hashlib.sha256(text.encode()).hexdigest()[:12]


def matches(path, globs):
    """`dir/**` is everything below dir; * may cross folders."""
    return any(fnmatch.fnmatchcase(path, g.replace("**", "*")) for g in globs)


class Store:
    def __init__(self, root):
        self.root = root
        self.dir = root / "docs/features"
        self.data = json.loads((self.dir / "features.json").read_text())
        path = self.dir / "state.json"
        self.state = json.loads(path.read_text()) if path.exists() else {
            "version": None, "files": {}, "features": {}, "runs": []}
        self.features = {f["id"]: f for f in self.data["features"]}

    def git(self, *args, check=True):
        done = subprocess.run(["git", *args], cwd=self.root,
                              capture_output=True, text=True)
        if check and done.returncode:
            raise Refused(done.stderr.strip())
        return done.stdout

    def save_state(self):
        (self.dir / "state.json").write_text(
            json.dumps(self.state, indent=1, ensure_ascii=False, sort_keys=True)
            + "\n")

    @property
    def version(self):
        text = (self.root / "pubspec.yaml").read_text()
        return re.search(r"^version: ([^+\s]+)", text, re.M).group(1)

    def files(self):
        """Every watched file and the hash git gives it, as it is on disk."""
        listed = self.git("ls-files", "-co", "--exclude-standard").splitlines()
        paths = sorted({p for p in listed if matches(p, WATCHED)
                        and (self.root / p).is_file()})
        hashes = self.git("hash-object", "--", *paths).split() if paths else []
        files = {p: h[:12] for p, h in zip(paths, hashes)}
        if "pubspec.yaml" in files:
            # The version of the app is in there and changes with every release.
            text = (self.root / "pubspec.yaml").read_text()
            files["pubspec.yaml"] = digest(re.sub(r"(?m)^version:.*$", "", text))
        return files

    def wording(self, feature):
        return digest({k: feature[k] for k in WORDING if k in feature})

    def reworded(self, id):
        """None, or whether a reason was written down for the new wording."""
        old = self.state["features"].get(id)
        if old is None or old["wording"] == self.wording(self.features[id]):
            return None
        return len(self.features[id]["history"]) > old["history"]

    def problems(self, files):
        found = []
        ids = [f.get("id") for f in self.data["features"]]
        found += [f"{i}: there twice" for i in {i for i in ids if ids.count(i) > 1}]
        platforms = self.data["platforms"]
        for id, f in self.features.items():
            missing = [k for k in ("area", "name", "text", "platforms",
                                   "sources", "history") if not f.get(k)]
            if missing:
                found.append(f"{id}: has no {', '.join(missing)}")
                continue
            for p in platforms:
                answer = f["platforms"].get(p)
                if answer not in ANSWERS:
                    found.append(f"{id}: {p} has to be one of "
                                 f"{', '.join(ANSWERS)}")
                elif answer == "partly" and not f.get("notes", {}).get(p):
                    found.append(f"{id}: partly on {p} needs a note")
            for p in {*f["platforms"], *f.get("notes", {})} - {*platforms}:
                found.append(f"{id}: unknown platform {p}")
            if not f.get("retired"):
                found += [f"{id}: source {g} matches no file"
                          for g in f["sources"]
                          if not any(matches(p, [g]) for p in files)]
            if self.reworded(id) is False:
                found.append(f"{id}: reworded without a reason. Put the old "
                             "wording back, or add to its history what changed "
                             "in the app")
        found += [f"{id}: gone from the list. Set \"retired\" instead, so that "
                  "its id and wording are kept"
                  for id in self.state["features"] if id not in self.features]
        return found

    def changed(self, files):
        old = self.state["files"]
        return sorted(p for p in {*old, *files} if old.get(p) != files.get(p))

    def of_feature(self, id, paths):
        return [p for p in paths if matches(p, self.features[id]["sources"])]

    def changelog(self):
        """What was released since the last run."""
        path = self.root / "CHANGELOG.md"
        if not path.exists() or not self.state["version"]:
            return []
        lines = []
        for line in path.read_text().splitlines():
            if line.startswith(f"## [{self.state['version']}]"):
                break
            if line.startswith("## [") or line.startswith("* "):
                line = re.sub(r"\(?\[([^\]]*)\]\([^)]*\)\)?", r"\1", line)
                lines.append(re.sub(r"\s+[0-9a-f]{7}\)?$", "", line))
        return lines

    def unreleased(self):
        subjects = self.git("log", "--format=%s", "-n", "100", check=False)
        found = []
        for s in subjects.splitlines():
            if re.match(r"chore\(main\): release ", s):
                break
            if re.match(r"(feat|fix|perf|revert)\b", s):
                found.append(s)
        return found

    def page(self):
        platforms = self.data["platforms"]
        live = [f for f in self.data["features"] if not f.get("retired")]
        out = ["# What Roomtone can do", "",
               "Written by the `app-features` skill from `features.json`. Do "
               "not edit this page.", "",
               f"Checked against the code of version {self.state['version']}. "
               "✓ means the code does it on that platform, – that it does not.",
               ""]
        if self.data.get("about"):
            out += [f"- **{platforms[p]}:** {text}"
                    for p, text in self.data["about"].items()] + [""]
        for area in dict.fromkeys(f["area"] for f in live):
            out += [f"## {area}", "",
                    "| Feature | " + " | ".join(platforms.values()) + " |",
                    "| :-- |" + " :-: |" * len(platforms)]
            notes = []
            for f in (f for f in live if f["area"] == area):
                cells = []
                for p in platforms:
                    note = f.get("notes", {}).get(p)
                    cells.append(ANSWERS[f["platforms"][p]] + ("*" if note else ""))
                    if note:
                        notes.append(f"- *{f['name']}, {platforms[p]}:* {note}")
                out.append(f"| **{f['name']}**<br>{f['text']} | "
                           + " | ".join(cells) + " |")
            out += ["", *notes] + ([""] if notes else [])
        return "\n".join(out).rstrip() + "\n"


def start(store, args):
    files = store.files()
    changed = store.changed(files)
    first = not store.state["features"]
    todo, lines = [], []
    for id, f in store.features.items():
        if id not in store.state["features"]:
            continue  # New ones are decided by being written.
        touched = store.of_feature(id, changed)
        if f.get("retired") or not (touched or args.full):
            continue
        todo.append(id)
        lines.append(f"  {id}: {f['name']}")
        lines += [f"      {p}{'' if p in files else ' (gone)'}" for p in touched]
    store.state["run"] = {
        "mode": "first" if first else "full" if args.full else "diff",
        "todo": todo, "kept": [], "files": files}
    store.save_state()

    print(f"{len(todo)} to decide, {len(store.features) - len(todo)} as they were.")
    print("\n".join(lines))
    everything = [g for f in store.features.values() for g in f["sources"]]
    free = [p for p in changed if p in files and not matches(p, everything)]
    if free and not first:
        print("\nChanged or new, and no feature names it:")
        print("\n".join(f"  {p}" for p in free))
    news = store.changelog() + [f"* {s} (not released yet)"
                                for s in store.unreleased()]
    if news and not first:
        print("\nSaid to have changed:")
        print("\n".join(f"  {line}" for line in news))


def diff(store, args):
    if args.id not in store.features:
        raise Refused(f"{args.id}: no such feature")
    files = store.files()
    for path in store.of_feature(args.id, store.changed(files)):
        old = store.state["files"].get(path)
        print(f"=== {path}")
        if old is None:
            print("New file: read it.")
        elif path not in files:
            print("The file is gone.")
        elif path == "pubspec.yaml" or not store.git(
                "cat-file", "-t", old, check=False).strip():
            print("The old version is not in this clone. Read the file and "
                  "compare it with the stored text.")
        else:
            blob = store.git("hash-object", "-w", "--", path).strip()
            print(store.git("diff", old, blob))


def open_run(store):
    run = store.state.get("run")
    if not run:
        raise Refused("No run is open: begin with start")
    return run


def keep(store, args):
    run = open_run(store)
    for id in args.ids:
        if id not in run["todo"]:
            raise Refused(f"{id}: not among those to decide")
        if store.reworded(id) is not None:
            raise Refused(f"{id}: was reworded, so it is not kept. Put the old "
                          "wording back, or write down the reason in its history")
        if id not in run["kept"]:
            run["kept"].append(id)
    store.save_state()
    left = undecided(store, run)
    print(f"{len(left)} left" + (f": {', '.join(left)}" if left else ""))


def undecided(store, run):
    return [id for id in run["todo"] if id in store.features
            and id not in run["kept"] and store.reworded(id) is not True]


def finish(store, args):
    run = open_run(store)
    files = store.files()
    problems = store.problems(files)
    problems += [f"{id}: not decided" for id in undecided(store, run)]
    if files != run["files"]:
        moved = [p for p in {*files, *run["files"]}
                 if files.get(p) != run["files"].get(p)]
        problems.append("The code changed since start, begin again: "
                        + ", ".join(sorted(moved)))
    if problems:
        raise Refused("\n".join(problems))
    known = store.state["features"]
    retired = [id for id, f in store.features.items()
               if f.get("retired") and store.reworded(id)]
    changed = [id for id in store.features
               if store.reworded(id) and id not in retired]
    added = [id for id in store.features if id not in known]
    result = {
        "date": datetime.date.today().isoformat(), "mode": run["mode"],
        "version": store.version, "checked": len(run["todo"]),
        "kept": len(store.features) - len(added) - len(changed) - len(retired),
        "added": added, "changed": changed, "retired": retired}
    store.state = {
        "version": store.version, "files": files,
        "features": {id: {"wording": store.wording(f),
                          "history": len(f["history"])}
                     for id, f in store.features.items()},
        "runs": [*store.state["runs"], result]}
    store.save_state()
    (store.dir / "README.md").write_text(store.page())
    print(f"{result['kept']} kept, {len(changed)} changed, {len(added)} added, "
          f"{len(retired)} retired.")
    for word, ids in (("changed", changed), ("added", added),
                      ("retired", retired)):
        if ids:
            print(f"  {word}: {', '.join(ids)}")


def check(store, args):
    problems = store.problems(store.files())
    page = store.dir / "README.md"
    if not store.state["features"]:
        problems.append("No run was finished yet")
    elif not problems and (not page.exists() or page.read_text() != store.page()):
        problems.append("README.md does not match features.json: do a run")
    if store.state.get("run"):
        problems.append("A run is open: finish it")
    if problems:
        raise Refused("\n".join(problems))
    stale = store.changed(store.files())
    print("The list is in order."
          + (f" {len(stale)} files changed since the last run." if stale else ""))


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=None)
    commands = parser.add_subparsers(required=True)
    p = commands.add_parser("start")
    p.add_argument("--full", action="store_true")
    p.set_defaults(run=start)
    p = commands.add_parser("diff")
    p.add_argument("id")
    p.set_defaults(run=diff)
    p = commands.add_parser("keep")
    p.add_argument("ids", nargs="+")
    p.set_defaults(run=keep)
    commands.add_parser("finish").set_defaults(run=finish)
    commands.add_parser("check").set_defaults(run=check)
    args = parser.parse_args()
    root = args.root or Path(__file__).resolve().parents[4]
    try:
        args.run(Store(root), args)
    except Refused as e:
        print(e, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()

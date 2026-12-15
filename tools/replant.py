#!/usr/bin/env python3
"""Replant known bugs and make sure ./check.sh catches every one.

    python3 -I tools/replant.py            # all bugs
    python3 -I tools/replant.py pause-adds  # one bug, by id

Each bug is a small edit that undoes a fix (real) or makes the mistake a
promise in proofs/PROMISES.md was written to forbid (would-be). The runner
applies one bug at a time in a throwaway git worktree, runs ./check.sh there,
and expects it to go red. Your own checkout is never touched.

- CAUGHT: check.sh failed, as it should.
- MISSED: check.sh passed with the bug in. A checker has gone blind. Exit 1.
- STALE: the code the bug edits has moved on. Delete that entry, don't repair it.
"""
import os, subprocess, sys, tempfile

BUGS = [
    # id, kind, file, find, replace, what
    ("curfew-start-equals-end", "real (fixed in fc26ea1)",
     "mac/Sources/LookoutCore/Curfew.swift",
     "return s < e ? (s <= t && t < e) : s > e ? (t >= s || t < e) : false",
     "return s < e ? (s <= t && t < e) : (t >= s || t < e)",
     "a curfew with start equal to end runs from start to midnight"),
    ("redirect-lookalike-site", "would-be (promise 4)",
     "mac/Sources/LookoutCore/Rules.swift",
     'host.hasSuffix("." + site)', "host.hasSuffix(site)",
     "evillinkedin.com matches a linkedin.com redirect"),
    ("redirect-longer-path", "would-be (promise 4)",
     "mac/Sources/LookoutCore/Rules.swift",
     'u.path.hasPrefix(path + "/")', "u.path.hasPrefix(path)",
     "/feedback matches a /feed redirect"),
    ("pause-adds-on", "would-be (promise 5)",
     "mac/Sources/LookoutCore/GuardState.swift",
     "pausedUntil = now.addingTimeInterval(minutes * 60)",
     "pausedUntil = max(pausedUntil, now).addingTimeInterval(minutes * 60)",
     "Pause 30 More Minutes adds on instead of starting a fresh 30"),
    ("future-pass-counts", "would-be (promise 2)",
     "mac/Sources/LookoutCore/Curfew.swift",
     "if let lastPass, date >= lastPass, ", "if let lastPass, ",
     "a working-late pass dated in the future counts"),
    ("strong-waits", "would-be (promise 7)",
     "mac/Sources/LookoutCore/Rules.swift",
     "guard strong || paired || exposedStreak >= needed", "guard paired || exposedStreak >= needed",
     "a strong explicit part waits for a second look"),
    ("bra-and-belly-wait", "would-be (promise 7)",
     "mac/Sources/LookoutCore/Rules.swift",
     "let paired = Set(revealing.map(\\.label)).count >= 2", "let paired = false",
     "two revealing parts in one look wait for a second look"),
    ("scene-vetoes-explicit", "would-be (promise 8)",
     "mac/Sources/LookoutCore/Scene.swift",
     "return parts.filter { !settings.revealingClasses.contains($0.label) || sceneShare >= settings.sceneBacking }",
     "return parts.filter { _ in sceneShare >= settings.sceneBacking }",
     "the scene model drops explicit parts it doesn't back"),
    ("backing-bar-off-by-one", "would-be (promise 8)",
     "mac/Sources/LookoutCore/Scene.swift",
     "|| sceneShare >= settings.sceneBacking }", "|| sceneShare > settings.sceneBacking }",
     "a scene share exactly at the backing bar doesn't back a part"),
]

repo = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                      cwd=os.path.dirname(os.path.abspath(__file__)), check=True).stdout.strip()
pick = sys.argv[1:]
bugs = [b for b in BUGS if not pick or b[0] in pick]
wt = tempfile.mkdtemp(prefix="lookout-replant-")
subprocess.run(["git", "-C", repo, "worktree", "add", "-q", "--detach", wt, "HEAD"], check=True)
results = []
try:
    print("== baseline: check.sh with no bug planted must pass", flush=True)
    base = subprocess.run(["./check.sh"], cwd=wt, capture_output=True, text=True)
    if base.returncode != 0:
        print(base.stdout[-2000:] + base.stderr[-2000:])
        sys.exit("baseline check.sh fails with no bug planted, so CAUGHT would mean nothing. Fix that first.")
    for bid, kind, path, find, repl, what in bugs:
        f = os.path.join(wt, path)
        src = open(f).read()
        if src.count(find) != 1:
            results.append((bid, "STALE", kind, what)); continue
        open(f, "w").write(src.replace(find, repl))
        print(f"== {bid}: {what}", flush=True)
        r = subprocess.run(["./check.sh"], cwd=wt, capture_output=True, text=True)
        open(f, "w").write(src)
        out = (r.stdout + r.stderr).splitlines()
        why = next((l.strip() for l in out if "error:" in l or "failed" in l.lower() or "XCTAssert" in l), out[-1] if out else "")
        if r.returncode != 0 and ("error: " in why and ".swift:" in why and "XCT" not in why and "Test" not in why):
            why = "BUILD ERROR, not a test: " + why
        results.append((bid, "CAUGHT" if r.returncode != 0 else "MISSED", kind, what + "\n        why: " + why[:200]))
finally:
    subprocess.run(["git", "-C", repo, "worktree", "remove", "--force", wt])
print()
for bid, verdict, kind, what in results:
    print(f"{verdict:7} {bid:26} {kind}: {what}")
missed = [r for r in results if r[1] == "MISSED"]
stale = [r for r in results if r[1] == "STALE"]
if stale: print(f"\n{len(stale)} stale: delete those entries from BUGS in tools/replant.py.")
sys.exit(1 if missed else 0)

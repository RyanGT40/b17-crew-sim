#!/usr/bin/env python3
"""Runs the project's checks and says which passed.

    python tools/check.py                  the quick checks: no display, a minute or two each
    python tools/check.py coop display     groups, or single checks by name, in any mix
    python tools/check.py --changed        what the files changed since HEAD call for
    python tools/check.py --list           every check, its group and what it covers

A check passes when Godot exits with 0, prints no ERROR or SCRIPT ERROR line, and prints its own
passing verdict, such as `NAV failures=0`. One that hangs is stopped at its time limit, and one
that hits a script error is stopped a few seconds later. Checks run one at a time, because the
co-op checks host on the game's port and must run alone and in real time.

Each run writes one log per check to _checks/ and the verdicts to _checks/results.json. The exit
code is 1 if any check failed, or if a check in tools/ isn't in the table below.

Godot is found from --godot, then the GODOT environment variable, then `godot` on the path.
With --copy, the tracked and untracked files are copied to a fresh folder, imported there and
checked there, so that editing the working tree during a long run can't change what is tested.
Standard library only.
"""

import argparse
import fnmatch
import json
import os
import queue
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

HEADLESS = "--headless --path ."
DISPLAY = "--path . --resolution 1280x720 --disable-vsync"
FIXED = "--fixed-fps 60"

# Lines that fail a check wherever they appear, in either output stream.
ERROR = re.compile(r"^(?:USER )?(?:SCRIPT )?ERROR\b")
# How long a check may keep running after a script error, to print what led to it.
AFTER_ERROR = 5.0
# A verdict's value that means it passed.
PASSED = {"0", "ok", "PASSED"}
# The lag test fails below this hit rate. Runs with lag compensation on have hit 37 to 46%, and
# one with it off hit 6% (docs/dev/testing.md).
LAG_FLOOR = 0.20


class Check:
    def __init__(self, name, group, args, verdict, about, timeout=300, kind="godot"):
        self.name = name
        self.group = group
        self.args = args
        self.verdict = re.compile(verdict, re.M) if verdict else None
        self.about = about
        self.timeout = timeout
        self.kind = kind

    @property
    def display(self):
        return "--headless" not in self.args


def failures(name):
    """The verdict `NAME failures=N` that most checks print."""
    return rf"^{name} failures=(?P<v>\d+)"


def ok(name):
    """The verdict `NAME ok` or `NAME failed` that the walk check and the routes print."""
    return rf"^{name} (?P<v>ok|failed)\b"


# The order is the order they run in. Groups: quick needs no display; display needs a GPU and a
# display; coop starts second players with simulated lag and takes longest.
CHECKS = [
    Check("load", "quick", f"{HEADLESS} --quit-after 90", None,
          "Do the scripts load?", timeout=120),
    Check("walk", "quick", f"{HEADLESS} -s res://tools/walk_check.gd", ok("WALK"),
          "Walk the whole aircraft, get in and out of every station, and try to take ones that are out of reach"),
    Check("items", "quick", f"{HEADLESS} -s res://tools/items_check.gd", failures("ITEMS"),
          "Nothing of the hull inside the top turret's dome; every loose item can be looked at and reached"),
    Check("flight", "quick", f"{HEADLESS} -s res://tools/flight_check.gd", failures("FLIGHT"),
          "Cruise, drag, turns, stall, a lost engine, prediction replay, and a remote pilot's late inputs"),
    Check("instrument", "quick", f"{HEADLESS} -s res://tools/instrument_check.gd",
          r"^INSTRUMENT CHECK (?P<v>PASSED|FAILED)", "The gauges"),
    Check("ground", "quick", f"{HEADLESS} -s res://tools/ground_check.gd", failures("GROUND"),
          "Take-off, climb and landing against the B-17G chart, and what goes wrong"),
    Check("airfield", "quick", f"{HEADLESS} {FIXED} -s res://tools/airfield_check.gd", failures("AIRFIELD"),
          "Take off, land, lose an engine, cold start and taxi, with a simulated joystick"),
    Check("pad", "quick", f"{HEADLESS} {FIXED} -s res://tools/pad_check.gd", failures("PAD"),
          "Every gamepad button at every seat, a label for each, and buttons held through menus and unplugging"),
    Check("storm", "quick", f"{HEADLESS} -s res://tools/storm_check.gd", failures("STORM"),
          "Wind, gusts, cloud, static, thunder, and whether two machines agree"),
    Check("cloud", "quick", f"{HEADLESS} -s res://tools/cloud_check.gd", failures("CLOUD"),
          "Where the banks are, drift, sight lines through them, the sun, shadows and the cloud flight"),
    Check("field", "quick", f"{HEADLESS} -s res://tools/field_check.gd", failures("FIELD"),
          "Sable against the Class A standard and the T2's published size"),
    Check("mission", "quick", f"{HEADLESS} {FIXED} -s res://tools/mission_check.gd", failures("MISSION"),
          "The whole storm mission alone, from the orders to the report", timeout=600),
    Check("sim", "quick", f"{HEADLESS} {FIXED} -s res://tools/sim_check.gd", failures("SIM"),
          "Click the switches, drag the throttles, fly two bomb runs"),
    Check("navigator", "quick", f"{HEADLESS} {FIXED} -s res://tools/navigator_check.gd", failures("NAV"),
          "Plot and fly the Gate Island and Fish Hook legs"),
    Check("nav_tutorial", "quick", f"{HEADLESS} {FIXED} -s res://tools/nav_tutorial_check.gd",
          failures("NAV TUTORIAL"), "The whole navigator tutorial, with real mouse and key input"),
    Check("wind", "quick", f"{HEADLESS} {FIXED} -s res://tools/wind_check.gd", failures("WIND"),
          "Set the compass, read the drift on two headings, find the wind and fly home by it"),
    Check("bearing", "quick", f"{HEADLESS} {FIXED} -s res://tools/bearing_check.gd", failures("BEARING"),
          "Tune the radio compass, cross three bearings over cloud, twice, and fly home by them; then the storm's static"),
    Check("star", "quick", f"{HEADLESS} {FIXED} -s res://tools/star_check.gd", failures("STAR"),
          "The night sky against the Naval Observatory, then three star sights, a fix in mid-ocean and the way home by it"),
    Check("radio", "quick", f"{HEADLESS} {FIXED} -s res://tools/radio_check.gd", failures("RADIO"),
          "Copy, log and pass a message, then shoot down the fighter"),
    Check("crew", "quick", f"{HEADLESS} -s res://tools/crew_check.gd", failures("CREW"),
          "A crewman at every station and aim: hands on the grips, seated, inside the hull; then his walk"),
    Check("pairs", "quick", f"{HEADLESS} -s res://tools/pairs_check.gd", failures("PAIRS"),
          "Where two files describe the same thing, such as field.gd and its shader, they agree"),

    Check("cloud_view", "display", f"{DISPLAY} -s res://tools/cloud_view_check.gd", failures("CLOUD VIEW"),
          "A target behind a bank is hidden on every graphics setting; smoke, the origin shift and the storm"),
    Check("sea", "display", f"{DISPLAY} -s res://tools/sea_check.gd", failures("SEA"),
          "The coast against the chart, waves, whitecaps and glitter, surf, wet sand, shallows and the dye"),
    Check("wind_sea", "display", f"{DISPLAY} {FIXED} -s res://tools/wind_check.gd -- sea", failures("WIND SEA"),
          "The foam, as drawn, passes the drift meter the way the ground does"),
    Check("star_view", "display", f"{DISPLAY} {FIXED} -s res://tools/star_check.gd", failures("STAR"),
          "The same with a display: each star is drawn where the sums put it, in the middle of the bubble"),
    Check("finish", "display", f"{DISPLAY} -s res://tools/finish_check.gd", failures("FINISH"),
          "Every marking where the records put it, an edge at 3 m, soot and oil, the gauges in sun and shade"),
    Check("crew_view", "display", f"{DISPLAY} -s res://tools/crew_check.gd -- --shots", failures("CREW"),
          "Pictures of a crewman at every station and on foot, in each jacket, and that he can be seen"),
    Check("ground_view", "display", "--path . --resolution 1280x720 -s res://tools/ground_view_check.gd",
          failures("GROUND VIEW"), "Does the runway or Sable shimmer, and is the paint where field.gd has it?"),
    Check("cloud_route", "display", f"{DISPLAY} -s res://tools/cloud_route.gd", ok("ROUTE"),
          "Fly the cloud flight, time the GPU in motion and save 19 pictures", timeout=600),
    Check("sea_route", "display", f"{DISPLAY} -s res://tools/sea_route.gd", ok("SEA ROUTE"),
          "Past Gate Island and Fish Hook, then in on the dinghy in the storm; times the GPU", timeout=600),
    Check("sable_route", "display", f"{DISPLAY} {FIXED} -s res://tools/sable_route.gd", ok("SABLE ROUTE"),
          "A cold start, a taxi past the hangars, landings in clear air and rain; times the GPU", timeout=900),
    Check("finish_route", "display", f"{DISPLAY} {FIXED} -s res://tools/finish_route.gd", ok("FINISH ROUTE"),
          "A 30 degree turn out of a bank's shadow into the sun; times the GPU", timeout=600),
    Check("crew_route", "display", f"{DISPLAY} {FIXED} -s res://tools/crew_route.gd", ok("CREW ROUTE"),
          "Walk nose to tail in flight past five men at work; times the GPU with and without them", timeout=600),
    Check("render", "display", "--path . --disable-vsync --resolution 1280x720 --audio-driver Dummy "
          "-s res://tools/render_check.gd", None,
          "GPU time for the fixed views, in fine weather and in the storm", kind="render"),
    Check("tour", "display", "--path . -- --tour", None,
          "The solo tour: every stop's picture must be written to _shots/", timeout=180, kind="tour"),

    Check("nav_crew", "coop", f"{HEADLESS} -s res://tools/nav_crew_check.gd", failures("NAV CREW"),
          "Navigator, bombardier and late-joining pilot, a handoff and a restart; then a guest's star sight by night"),
    Check("radio_crew", "coop", f"{HEADLESS} -s res://tools/radio_crew_check.gd", failures("RADIO CREW"),
          "Radio operator, late navigator, relief operator, remote hatch gun and a restart"),
    Check("landing_crew", "coop", f"{HEADLESS} -s res://tools/landing_crew_check.gd", failures("LANDING CREW"),
          "A guest with 100 ms of lag each way lands in a crosswind", timeout=600),
    Check("landing_crew_foul", "coop", f"{HEADLESS} -s res://tools/landing_crew_check.gd -- foul",
          failures("LANDING CREW"), "The same landing in the storm", timeout=600),
    Check("mission_crew", "coop", f"{HEADLESS} -s res://tools/mission_crew_check.gd", failures("MISSION CREW"),
          "The mission with a guest at the radio and a late guest pilot, both with 100 ms of lag", timeout=600),
    Check("coop", "coop", f"{HEADLESS} -s res://tools/coop_check.gd", failures("COOP"),
          "A late guest must have the host's clouds, then bombs and flies with 100 ms of lag"),
    Check("lag", "coop", "--path . -- --tour=laghost --lag=100|--path . -- --tour=lagclient --join=127.0.0.1 --lag=100",
          None, f"The lag test: a remote gunner's hit rate, which fails below {LAG_FLOOR:.0%}",
          timeout=180, kind="lag"),

    # Tools rather than checks: run only by name.
    Check("probe", "tools", f"{HEADLESS} -s res://tools/probe.gd", None, "Where did the guns and propellers end up?"),
    Check("parts", "tools", "--path . -s res://tools/parts_check.gd", None,
          "Gear, flaps and control surfaces: which way each moves, and close-ups"),
    Check("cabin_views", "tools", f"{DISPLAY} -s res://tools/cabin_views.gd", None,
          "Pictures of the cabin and top turret from fixed places, for comparing two builds"),
]
BY_NAME = {c.name: c for c in CHECKS}
GROUPS = ["quick", "display", "coop", "tools"]
# Scripts in tools/ that are neither checks nor tools run from here.
NOT_CHECKS = {"model_view.gd"}

# What a change calls for. After touching these, or the stations, run every co-op check, the
# landing in the storm and the lag test too.
NETWORKED = ["scripts/net.gd", "scripts/combat.gd", "scripts/bomber.gd", "scripts/weather.gd",
             "scripts/main.gd", "scripts/crew.gd", "scripts/layout.gd", "scripts/inputs.gd"]
# The crew's figures, and where they stand and sit. The co-op check watches the guest's.
FIGURES = ["scripts/figure.gd", "scripts/crewmates.gd", "scripts/layout.gd"]
# Files outside scripts/ and shaders/ that tools/pairs_check.gd compares with them.
PAIRED = ["scripts/layout.gd", "tools/blender/instruments.py", "tools/blender/props.py", "tools/blender/cabin.py",
          "tools/blender/hull.py", "tools/blender/stores.py", "tools/blender/airframe.py", "tools/clouds.py", "project.godot"]
# What puts a star in the eyepiece.
SKY = ["scripts/almanac.gd", "scripts/night.gd", "scripts/sextant.gd"]


def wanted_for(changed):
    """Names of the checks that the changed paths call for, with the reason for each group."""
    names, why = [], []
    def add(group_or_names, reason):
        new = [c.name for c in CHECKS if c.group == group_or_names] if isinstance(group_or_names, str) \
            else list(group_or_names)
        new = [n for n in new if n not in names]
        if new:
            names.extend(new)
            why.append(f"{reason}: {', '.join(new)}")
    code = [p for p in changed if p.startswith(("scripts/", "project.godot", "scenes/"))]
    look = [p for p in changed if p.startswith(("shaders/", "models/", "project.godot"))]
    net = [p for p in changed if p in NETWORKED]
    own = [c.name for c in CHECKS for p in changed
           if c.group != "tools" and re.search(rf"res://{re.escape(p)}\b", c.args)]
    if code or look:
        add("quick", f"changed {(code or look)[0]}")
    if look or [p for p in code if p.endswith(("main.gd", "views.gd", "tours.gd"))]:
        add("display", f"changed {(look or code)[0]}")
    sky = [p for p in changed if p in SKY]
    if sky:
        add(["star_view"], f"changed {sky[0]}")
    figures = [p for p in changed if p in FIGURES]
    if figures:
        add(["crew_view", "crew_route", "coop"], f"changed {figures[0]}")
    if net:
        add("coop", f"changed {net[0]}")
    paired = [p for p in changed if p in PAIRED]
    if paired:
        add(["pairs"], f"changed {paired[0]}")
    if own:
        add(own, "changed their own scripts")
    return names, why


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True,
                          encoding="utf-8").stdout


def changed_files(root, ref):
    tracked = git(root, "diff", "--name-only", ref).split()
    loose = git(root, "ls-files", "--others", "--exclude-standard").split()
    return sorted(set(tracked + loose))


def unregistered(root):
    """Check and route scripts in tools/ that this table doesn't run."""
    known = {m for c in CHECKS for m in re.findall(r"res://tools/(\w+\.gd)", c.args)}
    found = {p.name for p in (root / "tools").glob("*.gd")}
    return sorted(found - known - NOT_CHECKS)


def find_godot(given):
    for candidate in (given, os.environ.get("GODOT"), shutil.which("godot")):
        if candidate and Path(candidate).exists():
            return candidate
        if candidate and shutil.which(candidate):
            return shutil.which(candidate)
    sys.exit("check: no Godot found. Pass --godot PATH, set GODOT, or put godot on the path.")


def kill_tree(proc):
    """Stops a process and whatever it started. On Windows the console Godot starts another."""
    if proc.poll() is not None:
        return
    if os.name == "nt":
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(proc.pid)], capture_output=True)
    else:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass


def start(godot, root, args):
    extra = {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if os.name == "nt" else {"start_new_session": True}
    proc = subprocess.Popen([godot, *shlex.split(args)], cwd=root, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, text=True,
                            encoding="utf-8", errors="replace", bufsize=1, **extra)
    lines = queue.Queue()
    threading.Thread(target=lambda: [lines.put(l.rstrip("\r\n")) for l in proc.stdout] and None,
                     daemon=True).start()
    return proc, lines


def run_processes(godot, root, arg_sets, timeout, stagger=3.0):
    """Runs one or more Godot processes together. Returns, for each, its exit code and output,
    and whether the run was stopped for the time limit or a script error."""
    runs, began = [], time.monotonic()
    for i, args in enumerate(arg_sets):
        if i:
            time.sleep(stagger)
        runs.append({"proc": None, "out": [], "code": None, "args": args})
        runs[-1]["proc"], runs[-1]["queue"] = start(godot, root, args)
    timed_out, error_at = False, None
    while True:
        busy = False
        for r in runs:
            while True:
                try:
                    line = r["queue"].get_nowait()
                except queue.Empty:
                    break
                r["out"].append(line)
                if error_at is None and ERROR.match(line):
                    error_at = time.monotonic()
            if r["proc"].poll() is None:
                busy = True
        now = time.monotonic()
        if not busy:
            break
        if now - began > timeout:
            timed_out = True
        if timed_out or (error_at is not None and now - error_at > AFTER_ERROR):
            for r in runs:
                kill_tree(r["proc"])
            break
        time.sleep(0.2)
    for r in runs:
        try:
            r["proc"].wait(timeout=10)
        except subprocess.TimeoutExpired:
            kill_tree(r["proc"])
        time.sleep(0.3)
        while not r["queue"].empty():
            r["out"].append(r["queue"].get_nowait())
        r["code"] = r["proc"].returncode
    return runs, timed_out, error_at is not None


def judge(check, runs, timed_out, stopped, root, began_wall):
    """(passed, reason, verdict line) for one finished check."""
    out = [l for r in runs for l in r["out"]]
    errors = [l for l in out if ERROR.match(l)]
    if timed_out:
        return False, f"stopped after its {check.timeout} s limit", ""
    if errors:
        return False, errors[0][:200] + (" (stopped)" if stopped else ""), ""
    bad = [r for r in runs if r["code"] != 0]
    if bad and not check.verdict:
        return False, f"exit code {bad[0]['code']}", ""
    if check.verdict:
        found = [m for m in (check.verdict.match(l) for l in out) if m]
        if not found:
            return False, "no verdict printed" + (f", exit code {bad[0]['code']}" if bad else ""), ""
        last = found[-1]
        line = last.string
        value = last.group("v")
        if value not in PASSED:
            return False, f"verdict says it failed: {line}", line
        if bad:
            return False, f"exit code {bad[0]['code']} after a passing verdict", line
        return True, "", line
    if check.kind == "tour":
        return judge_tour(root, began_wall)
    if check.kind == "lag":
        return judge_lag(runs[0]["out"])
    if check.kind == "render":
        views = [l for l in out if l.startswith("RENDER ")]
        return (bool(views), "" if views else "no view was timed", f"{len(views)} views timed")
    return True, "", ""


def judge_tour(root, began_wall):
    source = (root / "scripts" / "tours.gd").read_text(encoding="utf-8")
    solo = source[source.index('"solo": ['):]
    solo = solo[:solo.index("\n\t],")]
    stops = re.findall(r'"shot", "(\w+)"', solo)
    missing = [s for s in stops
               if not (root / "_shots" / f"{s}.png").exists()
               or (root / "_shots" / f"{s}.png").stat().st_mtime < began_wall]
    if missing:
        return False, f"pictures not written: {', '.join(missing)}", ""
    return True, "", f"{len(stops)} pictures written"


def judge_lag(host_out):
    seen = [re.search(r"kills=(\d+).*remote_hits=(\d+)/(\d+)", l) for l in host_out]
    seen = [m for m in seen if m]
    if not seen:
        return False, "the host printed no hits", ""
    kills, hits, shots = (int(x) for x in seen[-1].groups())
    if shots == 0:
        return False, "the remote gunner fired no shots", ""
    rate = hits / shots
    line = f"{kills} kills, {hits} hits from {shots} remote shots ({rate:.0%})"
    if rate < LAG_FLOOR:
        return False, f"hit rate under {LAG_FLOOR:.0%}", line
    if not 0.37 <= rate <= 0.46:
        line += ", outside the 37 to 46% seen so far"
    return True, "", line


def export(root, godot):
    """Copies the tracked and untracked, non-ignored files to a new folder and imports them."""
    dest = Path(tempfile.mkdtemp(prefix="b17-checks-"))
    files = git(root, "ls-files", "-c", "--others", "--exclude-standard").splitlines()
    for f in files:
        src = root / f
        if src.is_file():
            (dest / f).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dest / f)
    print(f"check: copied {len(files)} files to {dest}; importing")
    subprocess.run([godot, "--headless", "--path", str(dest), "--import"], capture_output=True, timeout=1800)
    return dest


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("names", nargs="*", help="checks or groups (quick, display, coop, tools, all)")
    parser.add_argument("--list", action="store_true", help="list the checks and stop")
    parser.add_argument("--changed", nargs="?", const="HEAD", metavar="REF",
                        help="run what the files changed since REF (default HEAD) call for")
    parser.add_argument("--headless-only", action="store_true", help="skip checks that need a display")
    parser.add_argument("--copy", action="store_true", help="check a fresh copy of the working tree")
    parser.add_argument("--root", type=Path, default=ROOT, help="the project to check")
    parser.add_argument("--godot", help="the Godot 4.8 executable (console build on Windows)")
    opts = parser.parse_args()
    root = opts.root.resolve()
    missing_from_table = unregistered(root)

    if opts.list:
        for group in GROUPS:
            print(f"\n{group}:")
            for c in (c for c in CHECKS if c.group == group):
                print(f"  {c.name:<18} {'display' if c.display else 'no display':<10}  {c.about}")
        for name in missing_from_table:
            print(f"\nNOT IN THE TABLE: tools/{name}")
        return 1 if missing_from_table else 0

    names, why = [], []
    if opts.changed:
        changed = changed_files(root, opts.changed)
        names, why = wanted_for(changed)
        print(f"check: {len(changed)} files changed since {opts.changed}")
        for line in why:
            print(f"  {line}")
        if not names:
            print("check: nothing there calls for a check")
    for n in opts.names or ([] if opts.changed else ["quick"]):
        if n == "all":
            picked = [c.name for c in CHECKS if c.group != "tools"]
        elif n in GROUPS:
            picked = [c.name for c in CHECKS if c.group == n]
        elif n in BY_NAME:
            picked = [n]
        else:
            sys.exit(f"check: no check or group called {n!r}. Try --list.")
        names += [p for p in picked if p not in names]
    names = [c.name for c in CHECKS if c.name in names]  # the table's order

    godot = find_godot(opts.godot)
    if opts.copy:
        root = export(root, godot)
    logs = ROOT / "_checks"
    logs.mkdir(exist_ok=True)
    head = git(ROOT, "rev-parse", "--short", "HEAD").strip()
    dirty = bool(git(ROOT, "status", "--porcelain").strip())
    results = {"revision": head + ("+changes" if dirty else ""), "root": str(root),
               "started": time.strftime("%Y-%m-%d %H:%M:%S"), "checks": {}}
    failed = 0
    for name in names:
        check = BY_NAME[name]
        if check.display and opts.headless_only:
            results["checks"][name] = {"status": "skipped", "reason": "needs a display"}
            print(f"SKIP  {name:<18} needs a display")
            continue
        began_wall, began = time.time(), time.monotonic()
        runs, timed_out, stopped = run_processes(godot, root, check.args.split("|"), check.timeout)
        seconds = time.monotonic() - began
        passed, reason, line = judge(check, runs, timed_out, stopped, root, began_wall)
        log = logs / f"{name}.log"
        with log.open("w", encoding="utf-8") as f:
            for r in runs:
                f.write(f"$ godot {r['args']}\n(exit {r['code']})\n" + "\n".join(r["out"]) + "\n\n")
        results["checks"][name] = {"status": "pass" if passed else "fail", "reason": reason,
                                   "verdict": line, "seconds": round(seconds, 1), "log": str(log)}
        failed += not passed
        print(f"{'PASS' if passed else 'FAIL'}  {name:<18} {seconds:6.1f} s  {line if passed else reason}",
              flush=True)
    for name in missing_from_table:
        failed += 1
        print(f"FAIL  tools/{name} is not in tools/check.py's table")
    results["unregistered"] = missing_from_table
    (logs / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    if opts.copy:
        shutil.rmtree(root, ignore_errors=True)
    ran = [r for r in results["checks"].values() if r["status"] != "skipped"]
    print(f"\ncheck: {len(ran) - sum(r['status'] == 'fail' for r in ran)} of {len(ran)} passed"
          f" on {results['revision']}" + (f", {failed} failed" if failed else "") + f". Logs in {logs}")
    if any(r["status"] == "fail" and BY_NAME[n].group == "coop" for n, r in results["checks"].items()):
        print("check: the co-op checks pace two players in real time, so anything else that keeps this PC busy can "
              "fail them. Leave it alone and run them again before looking for a fault")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

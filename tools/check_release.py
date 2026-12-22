#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Run Aster Motion's procedural tests and check the public CLI example."""

import argparse
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from zipfile import BadZipFile, ZipFile

ROOT = Path(__file__).resolve().parents[1]
CORE = ("test_agent", "test_motion_retarget", "test_action_catalog", "test_fitted_patch")
PIXEL_TEST = "test_material_response"
WALK = "agent/examples/walk.json"


def check_addon(archive):
    """Compare the packaged add-on with the checkout without extracting files."""
    folder = "addons/aster_motion/"
    source = {p.relative_to(ROOT).as_posix(): p for p in (ROOT / folder).rglob("*")
              if p.is_file() and p.suffix not in {".uid", ".import", ".tmp", ".log"}}
    with ZipFile(archive) as bundle:
        # The demo has a top-level project directory. The add-on ZIP does not.
        files = [entry for entry in bundle.infolist() if not entry.is_dir()]
        configs = [entry.filename for entry in files
                   if ("/" + entry.filename).endswith("/" + folder + "plugin.cfg")]
        if len(configs) != 1:
            raise ValueError("Expected exactly one Aster Motion plugin.cfg")
        prefix = configs[0].removesuffix(folder + "plugin.cfg")
        members = {}
        for entry in files:
            if not entry.filename.startswith(prefix + folder):
                continue
            name = entry.filename.removeprefix(prefix)
            if name in members:
                raise ValueError(f"Duplicate file: {name}")
            members[name] = entry
        if source.keys() != members.keys():
            missing = sorted(source.keys() - members.keys())
            extra = sorted(members.keys() - source.keys())
            raise ValueError(f"Missing: {missing}. Unexpected: {extra}")
        for name, path in source.items():
            entry = members[name]
            if entry.file_size != path.stat().st_size or bundle.read(entry) != path.read_bytes():
                raise ValueError(f"File differs from checkout: {name}")
    return f"{len(source)} add-on files match the checkout"


def check_walk(output):
    """Verify the example through the same JSON interface used by a host."""
    reply = json.loads(output)
    if not isinstance(reply, dict) or reply.get("ok") is not True or reply.get("op") != "sample":
        raise ValueError("Expected a successful sample reply")
    samples = reply["samples"]
    frames = json.loads((ROOT / WALK).read_text(encoding="utf-8"))["frames"]
    if [row["frame"] for row in samples] != frames or reply["last_frame"] != 266:
        raise ValueError("Expected the requested frames and final frame 266")
    last = samples[-1]
    motor = last["motor"]
    if (last["frame"] != 266 or last["active"] is not False or motor["jumps"] != 1
            or not math.isclose(motor["yaw_rad"], -math.pi / 2, abs_tol=1e-5)):
        raise ValueError(f"Unexpected final sample: {last}")
    return f"frame {last['frame']}, jumps {motor['jumps']}, yaw {motor['yaw_rad']:.6f} rad"


def run(godot, args, env, timeout):
    proc = subprocess.run(
        [godot, *args], cwd=ROOT, env=env, timeout=timeout,
        capture_output=True, text=True, encoding="utf-8", errors="replace",
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    log = (proc.stdout + "\n" + proc.stderr).strip()
    # Godot can log a script error without returning a failing process status.
    if proc.returncode or "ERROR:" in log or not proc.stdout.strip():
        raise ValueError(f"Godot exited {proc.returncode}\n{log or 'No output'}")
    if proc.stderr.strip():
        print(proc.stderr.rstrip(), file=sys.stderr)
    return proc.stdout.strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot", help="Godot executable name or path")
    parser.add_argument("--all", action="store_true", help="Run all headless test scripts")
    parser.add_argument("--archive", type=Path, action="append", default=[], metavar="ZIP",
                        help="Compare add-on files with a local release ZIP (repeatable)")
    parser.add_argument("--timeout", type=int, default=90, help="Seconds per process (default 90)")
    opts = parser.parse_args()
    if opts.timeout < 1:
        parser.error("--timeout must be positive")
    exe = Path(opts.godot).expanduser()
    godot = str(exe.resolve()) if exe.is_file() else opts.godot
    names = list(CORE)
    if opts.all:
        names = sorted({p.stem for p in (ROOT / "tests").glob("test_*.gd")} - {PIXEL_TEST})
        missing = set(CORE) - set(names)
        if missing:
            parser.error("Missing core tests: " + ", ".join(sorted(missing)))
        print(f"Display test excluded: {PIXEL_TEST}.gd")
    jobs = [(name, [f"res://tests/{name}.gd"]) for name in names]
    jobs.append(("walk.json", ["res://agent/cli.gd", "--", "--request", WALK]))
    failures = []
    for archive in opts.archive:
        try:
            detail = check_addon(archive)
        except (OSError, BadZipFile, RuntimeError, ValueError) as exc:
            print(f"FAIL {archive}: {exc}", file=sys.stderr, flush=True)
            failures.append(str(archive))
        else:
            print(f"PASS {archive}: {detail}", flush=True)
    with tempfile.TemporaryDirectory(prefix="aster-check-") as tmp:
        env = dict(os.environ, APPDATA=tmp, XDG_DATA_HOME=tmp, XDG_CACHE_HOME=tmp,
                   XDG_CONFIG_HOME=tmp, HOME=tmp)
        try:
            print("Godot", run(godot, ["--version"], env, opts.timeout), flush=True)
        except (OSError, subprocess.TimeoutExpired, ValueError) as exc:
            print(f"Cannot start Godot: {exc}", file=sys.stderr)
            return 2
        for name, args in jobs:
            try:
                output = run(godot, ["--headless", "--no-header", "--script", *args],
                             env, opts.timeout)
                detail = check_walk(output) if name == "walk.json" else output.splitlines()[-1]
            except (OSError, subprocess.TimeoutExpired, ValueError, TypeError, KeyError,
                    IndexError, OverflowError) as exc:
                print(f"FAIL {name}: {exc}", file=sys.stderr, flush=True)
                failures.append(name)
            else:
                print(f"PASS {name}: {detail}", flush=True)
    total = len(jobs) + len(opts.archive)
    print(f"{total - len(failures)}/{total} checks passed")
    if failures:
        print("Failed: " + ", ".join(failures), file=sys.stderr)
    return int(bool(failures))


if __name__ == "__main__":
    sys.exit(main())

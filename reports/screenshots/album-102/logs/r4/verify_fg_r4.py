#!/usr/bin/env python3
"""Portable launcher replacing the historical r4 /tmp-dependent script.

The original r4 script imported a local /tmp/album102-r3-tools/driver.py and pointed at
hardcoded /tmp DerivedData and prior-round media paths. Those paths are machine-local and
no longer exist on a clean checkout. All verification now runs through the self-contained
tools/verify_album_native.py + tools/AxProbe.swift sources committed in this folder tree.

Usage:
  REBORN_ZUNE_APP_BIN=/path/to/Reborn\\ Zune python3 verify_fg_r4.py [--phase A|B|ALL] [--out-dir DIR]
or:
  python3 verify_fg_r4.py --app-bin /path/to/Reborn\\ Zune --phase A
"""
import os
import pathlib
import runpy
import sys

script = pathlib.Path(__file__).resolve().parents[2] / "tools" / "verify_album_native.py"
if not script.is_file():
    raise SystemExit(f"Portable native verifier not found at {script}")

argv = [str(script)] + sys.argv[1:]
if "--phase" not in argv and os.environ.get("R4_PHASE"):
    argv += ["--phase", os.environ["R4_PHASE"]]
sys.argv = argv
runpy.run_path(str(script), run_name="__main__")

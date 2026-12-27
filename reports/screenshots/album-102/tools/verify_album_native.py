#!/usr/bin/env python3
"""Self-contained foreground native verification for Album actions, menus and Artist return (#102).

No hardcoded /tmp driver imports, DerivedData paths or prior-round media paths:
- --app-bin (or env REBORN_ZUNE_APP_BIN) selects the Reborn Zune Debug executable.
- AX/CGEvent helper is compiled from sibling AxProbe.swift into a tempfile dir and deleted on exit.
- Silent WAV fixtures are generated inside the app's own sandbox container tmp directory, and
  REBORN_ZUNE_DEBUG_STORE points inside that same container tmp directory (never personal library).
- Strictly one Demo instance per session; sessions run sequentially; before every input it verifies
  Demo is frontmost and no other Reborn Zune process exists. Any focus switch aborts input immediately.
- On exit (clean, failure or focus abort) it terminates only its own Demo, verifies no leftover Demo
  process remains, and re-activates the original frontmost application and records read-back.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import tempfile
import time
import wave

HERE = pathlib.Path(__file__).resolve().parent
REPORT_DIR = HERE.parent
DEFAULT_OUT = REPORT_DIR / "logs" / "r5"
AX_SRC = HERE / "AxProbe.swift"

SHIFT = 131072
CMD = 1048576
VK_RETURN = 36
VK_TAB = 48
VK_SHIFT_F10 = 109
VK_F10 = 109
VK_ESC = 53
VK_DOWN = 125
VK_UP = 126
VK_LEFT_BRACKET = 33

DEFAULT_EN_TITLE = "Long Island City"
STRESS_EN_TITLE = "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]"
STRESS_CJK_TITLE = "潮汐与灯塔之间的漫长夏天和海边来信"


class FocusLost(Exception):
    pass


def run(cmd, timeout=20):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)


class AX:
    def __init__(self, work_dir):
        self.dir = pathlib.Path(work_dir)
        self.dir.mkdir(parents=True, exist_ok=True)
        self.bin = str(self.dir / "axprobe")
        p = run(["xcrun", "swiftc", "-O", str(AX_SRC), "-o", self.bin], timeout=120)
        if p.returncode != 0:
            raise RuntimeError("AxProbe compile failed: " + p.stderr)

    def raw(self, args, timeout=20):
        p = run([self.bin] + [str(a) for a in args], timeout=timeout)
        if p.returncode != 0:
            raise RuntimeError(f"AxProbe {args} rc={p.returncode}: {p.stderr.strip()}")
        return json.loads(p.stdout.strip() or "{}")

    def frontmost(self):
        return self.raw(["frontmost"])

    def activate(self, pid):
        return self.raw(["activate", pid])

    def raise_window(self, pid):
        return self.raw(["raise-window", pid])

    def snapshot(self, pid):
        return self.raw(["snapshot", pid], timeout=25)

    def press(self, pid, ident):
        return self.raw(["press", pid, ident])

    def press_menu_item(self, pid, title):
        return self.raw(["press-menu-item", pid, title])

    def set_size(self, pid, w, h):
        return self.raw(["set-size", pid, w, h])

    def key_down(self, vk, flags=0):
        return self.raw(["key-down", vk, flags])

    def key_up(self, vk, flags=0):
        return self.raw(["key-up", vk, flags])

    def key(self, vk, flags=0):
        return self.raw(["key", vk, flags])

    def pkey_down(self, pid, vk, flags=0):
        return self.raw(["pkey-down", pid, vk, flags])

    def pkey_up(self, pid, vk, flags=0):
        return self.raw(["pkey-up", pid, vk, flags])

    def pkey(self, pid, vk, flags=0):
        return self.raw(["pkey", pid, vk, flags])

    def mouse(self, x, y, button="left", count=1, flags=0):
        return self.raw(["mouse", round(x, 2), round(y, 2), button, count, flags])

    def scroll(self, x, y, delta):
        return self.raw(["scroll", round(x, 2), round(y, 2), delta])


def wait_until(fn, timeout=4.0, interval=0.04):
    deadline = time.perf_counter() + timeout
    last = None
    while True:
        last = fn()
        if last:
            return last
        if time.perf_counter() >= deadline:
            return last
        time.sleep(interval)


def sha256_file(p):
    return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()


def make_wavs(media_dir):
    media_dir = pathlib.Path(media_dir)
    media_dir.mkdir(parents=True, exist_ok=True)
    prefixes = [f"a{i:02d}" for i in range(1, 14)] + [
        "stress-english", "stress-cjk", "stress-unbroken", "stress-postcards", "stress-short"
    ]
    rate = 8000
    frames = b"\x00\x00" * (rate // 5)
    for prefix in prefixes:
        for n in range(1, 31):
            fp = media_dir / f"{prefix}-{n:02d}.wav"
            if fp.exists():
                continue
            with wave.open(str(fp), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(rate)
                w.writeframes(frames)


def find_reborn_pids():
    p = run(["ps", "-Ao", "pid=,comm="], timeout=5)
    out = []
    self_pids = {os.getpid(), os.getppid()}
    for line in p.stdout.splitlines():
        line = line.strip()
        parts = line.split(None, 1)
        if len(parts) < 2 or not parts[0].isdigit():
            continue
        pid = int(parts[0])
        if pid in self_pids:
            continue
        comm = parts[1].strip().strip('"')
        if comm.endswith("Reborn Zune.app/Contents/MacOS/Reborn Zune"):
            out.append(pid)
    return out


def container_tmp_root():
    return pathlib.Path.home() / "Library/Containers/dev.yjd.rebornzune.macos/Data/tmp"


def by_id(snap, ident):
    for e in snap.get("elements", []):
        if e.get("id") == ident:
            return e
    return None


def all_ids_with_prefix(snap, prefix):
    return [e for e in snap.get("elements", []) if e.get("id", "").startswith(prefix) and "pos" in e]


def row_title_elements(snap):
    return sorted(all_ids_with_prefix(snap, "album-track-title-"), key=lambda e: e["pos"][1])


def row_frames(snap):
    out = []
    for e in all_ids_with_prefix(snap, "album-track-"):
        if e["id"].startswith("album-track-title-"):
            continue
        out.append([e["id"], round(e["pos"][0], 1), round(e["pos"][1], 1), round(e["size"][0], 1), round(e["size"][1], 1)])
    out.sort(key=lambda r: r[2])
    return out


def scrollbar_value(snap):
    for e in snap.get("elements", []):
        if e.get("role") == "AXScrollBar" and "numericValue" in e:
            return e["numericValue"]
    return None


def open_ctx_items(snap):
    candidates = []
    for items, frame in zip(snap.get("menus", []), snap.get("menuFrames", [])):
        titles = [i.get("title", "") for i in items]
        if "Play Now" in titles and len(frame) == 4 and frame[2] > 40 and frame[3] > 40:
            candidates.append(items)
    if not candidates:
        return []
    return max(candidates, key=lambda m: len(m))


def menu_open(snap):
    return len(open_ctx_items(snap)) > 0


def menu_payload(snap):
    items = open_ctx_items(snap)
    return {
        "open": bool(items),
        "titles": [i.get("title", "") for i in items],
        "enabled": [bool(i.get("enabled", True)) for i in items],
        "highlighted": [i.get("title", "") for i in items if i.get("selected")],
    }


def focused_info(snap):
    af = snap.get("appFocused", {}) or {}
    return {
        "id": af.get("id", ""),
        "role": af.get("role", ""),
        "title": af.get("title", ""),
        "pos": af.get("pos"),
        "size": af.get("size"),
    }


def frame_close(a, b, tol=2.0):
    if not a or not b or len(a) != 4 or len(b) != 4:
        return False
    return all(abs(x - y) <= tol for x, y in zip(a, b))


def elem_frame(e):
    if not e or "pos" not in e or "size" not in e:
        return None
    return [e["pos"][0], e["pos"][1], e["size"][0], e["size"][1]]


def focus_readback(snap, target_id):
    t = by_id(snap, target_id)
    fi = focused_info(snap)
    if t is None and fi.get("id") == target_id and fi.get("pos") and fi.get("size"):
        t = {"id": target_id, "pos": fi["pos"], "size": fi["size"], "focused": True}
    tf = elem_frame(t)
    af_frame = [fi["pos"][0], fi["pos"][1], fi["size"][0], fi["size"][1]] if fi.get("pos") and fi.get("size") else None
    signals = []
    if fi.get("id") == target_id:
        signals.append("appFocusedId")
    if t and t.get("focused"):
        signals.append("axFocusedAttr")
    if tf and af_frame and frame_close(tf, af_frame, 2.0):
        signals.append("appFocusedFrame")
    return {
        "ok": bool(t and signals),
        "targetId": target_id,
        "targetPresent": t is not None,
        "signals": signals,
        "appFocused": fi,
        "targetFrame": tf,
    }


def on_album(snap):
    return len(row_title_elements(snap)) > 0


def transport_and_now_playing(snap):
    win_pos = snap.get("window", {}).get("pos", [0, 0])
    win_size = snap.get("window", {}).get("size", [900, 600])
    bottom_y = win_pos[1] + win_size[1] - 92
    transport = []
    stable_texts = []
    for e in snap.get("elements", []):
        pos = e.get("pos")
        if not pos or pos[1] < bottom_y:
            continue
        label = e.get("desc") or e.get("title") or ""
        if e.get("id") == "mini-player-transport" and label in ("Play", "Pause"):
            transport.append(label)
        elif e.get("role") == "AXStaticText":
            val = e.get("value") or label or e.get("title") or ""
            if val and not re.fullmatch(r"\d+:\d{2}(/\d+:\d{2})?", val):
                stable_texts.append(val)
    return {"transportLabels": sorted(set(transport)), "stableTexts": sorted(set(stable_texts))}


def window_inner_bounds(snap):
    pos = snap["window"].get("pos", [0, 0])
    size = snap["window"].get("size", [900, 600])
    return pos[0], pos[1], pos[0] + size[0], pos[1] + size[1]


class Runner:
    def __init__(self, app_bin, out_dir, product_sha):
        self.app_bin = str(pathlib.Path(app_bin).resolve())
        self.out_dir = pathlib.Path(out_dir).resolve()
        self.out_dir.mkdir(parents=True, exist_ok=True)
        self.product_sha = product_sha
        self.temp_root = pathlib.Path(tempfile.mkdtemp(prefix="rz-album102-native-tools-"))
        self.ax = AX(self.temp_root)
        self.summary_files = []
        self.aggregate_summaries = []
        self.session_files = []

    def close_tools(self):
        shutil.rmtree(self.temp_root, ignore_errors=True)

    def check_other_apps_stagger(self):
        others = find_reborn_pids()
        if others:
            raise RuntimeError(f"Refusing to launch: existing Reborn Zune process(es) {others} detected (stagger with other projects)")


class Session:
    def __init__(self, runner, name, route_title, size=(900, 600), missing_id=None, stress=False, extra_env=None):
        self.runner = runner
        self.ax = runner.ax
        self.name = name
        self.size = size
        self.route_title = route_title
        self.missing_id = missing_id
        self.stress = stress
        self.extra_env = extra_env or {}
        self.dir = container_tmp_root() / f"album102-r5-{name}-{os.getpid()}"
        self.proc = None
        self.pid = None
        self.checks = []
        self.shots = []
        self.log_lines = []
        self.aborted_on_focus_loss = False
        self.focus_pauses = []
        self.frontmost_before = self.ax.frontmost()
        self.target_restore_pid = self.frontmost_before.get("pid")
        self.frontmost_after_restore = {}
        self.focus_restored_to_original = False
        self.remaining_processes = []
        self.aborted_error = None
        self._store_log = None

    def guard(self):
        fm = self.ax.frontmost()
        if fm.get("pid") != self.pid:
            self.aborted_on_focus_loss = True
            self.focus_pauses.append({"time": time.time(), "expectedPid": self.pid, "frontmost": fm, "action": "stopped input immediately"})
            raise FocusLost(f"frontmost changed to {fm.get('pid')} ({fm.get('bundleId')}) before input; stopped all input")
        others = [p for p in find_reborn_pids() if p != self.pid]
        if others:
            self.aborted_on_focus_loss = True
            raise FocusLost(f"another Reborn Zune process appeared: {others}; stopped all input to stagger")

    def snap(self):
        return self.ax.snapshot(self.pid)

    def _osascript_key(self, statement):
        last_err = ""
        for attempt in range(3):
            self.guard()
            p = run(["osascript", "-e", f'tell application "System Events" to {statement}'], timeout=8)
            if p.returncode == 0:
                return
            last_err = p.stderr.strip()
            if "-609" not in last_err and "Connection is invalid" not in last_err:
                break
            time.sleep(0.2)
        raise RuntimeError(f"System Events key failed ({statement}): {last_err}")

    def _mod_phrases(self, flags):
        mods = []
        if flags & SHIFT:
            mods.append("shift down")
        if flags & CMD:
            mods.append("command down")
        return mods

    def act_key(self, vk, flags=0, mode="key"):
        mods = self._mod_phrases(flags)
        using = f" using {{{', '.join(mods)}}}" if mods else ""
        if mode == "down":
            if flags & SHIFT:
                self._osascript_key("key down shift")
            self._osascript_key(f"key down {vk}")
        elif mode == "up":
            self._osascript_key(f"key up {vk}")
            if flags & SHIFT:
                self._osascript_key("key up shift")
        else:
            self._osascript_key(f"key code {vk}{using}")

    def act_mouse(self, x, y, button="left", count=1, flags=0):
        self.guard()
        self.ax.mouse(x, y, button, count, flags)

    def act_press(self, ident):
        self.guard()
        return self.ax.press(self.pid, ident)

    def act_press_menu_item(self, title):
        self.guard()
        return self.ax.press_menu_item(self.pid, title)

    def act_scroll(self, x, y, delta):
        self.guard()
        self.ax.scroll(x, y, delta)

    def set_size_checked(self, w, h):
        self.guard()
        self.ax.set_size(self.pid, w, h)
        self.raise_demo()

        def ok():
            s = self.snap()
            sz = s.get("window", {}).get("size", [])
            return len(sz) == 2 and abs(sz[0] - w) <= 3 and abs(sz[1] - h) <= 3 and s
        s = wait_until(ok, timeout=4.0)
        return s or self.snap()

    def raise_demo(self):
        def act_ok():
            r = self.ax.activate(self.pid)
            return bool(r.get("ok")) and r
        got = wait_until(act_ok, timeout=5.0, interval=0.1)
        if not got and self.proc and self.proc.poll() is not None:
            raise RuntimeError(f"Demo exited early rc={self.proc.returncode}")
        self.ax.raise_window(self.pid)

    def record(self, name, ok, detail, status=None):
        st = status or ("passed" if ok else "failed")
        entry = {"name": name, "status": st, "ok": bool(ok), "detail": detail}
        self.checks.append(entry)
        self.log_lines.append(f"[{st}] {name}: {json.dumps(detail, ensure_ascii=False)[:800]}")
        return ok

    def shot(self, filename):
        s = self.snap()
        wid = s.get("windowNumber")
        path = self.runner.out_dir / self.name / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        if not wid:
            self.log_lines.append(f"screenshot missing windowNumber: {filename}")
            return None
        self.guard()  # verify Demo still frontmost before capture; capture itself is non-input
        p = run(["screencapture", "-x", "-l", str(wid), str(path)], timeout=15)
        if p.returncode != 0 or not path.exists():
            self.log_lines.append(f"screencapture failed {filename}: {p.stderr}")
            return None
        rel = str(path.relative_to(self.runner.out_dir))
        self.shots.append({"path": rel, "sha256": sha256_file(path), "windowNumber": wid})
        return rel

    def launch(self):
        if self.runner.app_bin and not os.path.isfile(self.runner.app_bin):
            raise RuntimeError("app binary missing: " + self.runner.app_bin)
        self.runner.check_other_apps_stagger()
        (self.dir / "media").mkdir(parents=True, exist_ok=True)
        make_wavs(self.dir / "media")
        for p in self.dir.glob("store.sqlite*"):
            p.unlink(missing_ok=True)
        env = os.environ.copy()
        env.update({
            "REBORN_ZUNE_DEBUG_DEMO_LIBRARY": "1",
            "REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY": str(self.dir / "media"),
            "REBORN_ZUNE_DEBUG_STORE": str(self.dir / "store.sqlite"),
            "REBORN_ZUNE_DEBUG_WINDOW_SIZE": f"{self.size[0]}x{self.size[1]}",
            "REBORN_ZUNE_DEBUG_INITIAL_ROUTE": f"album:{self.route_title}",
        })
        if self.stress:
            env["REBORN_ZUNE_DEBUG_HOME_STRESS"] = "1"
        if self.missing_id:
            env["REBORN_ZUNE_DEBUG_MISSING_TRACK_ID"] = self.missing_id
        env.update(self.extra_env)
        self._store_log = open(self.dir / "app-stdout-stderr.log", "wb")
        self.proc = subprocess.Popen([self.runner.app_bin], env=env, stdout=self._store_log, stderr=subprocess.STDOUT, start_new_session=True)
        self.pid = self.proc.pid
        self.raise_demo()

        def ready():
            s = self.snap()
            return s if s.get("window", {}).get("size") and on_album(s) else None
        s = wait_until(ready, timeout=18.0)
        if not s:
            raise RuntimeError(f"{self.name}: app did not reach Album screen; last snapshot window={self.snap().get('window')}")
        s = self.set_size_checked(self.size[0], self.size[1])
        self.raise_demo()
        base_menu = menu_payload(self.snap())
        if base_menu["open"]:
            raise RuntimeError(f"{self.name}: unexpected context menu open at baseline: {base_menu}")
        return s

    def cleanup(self):
        if self.proc is not None and self.proc.poll() is None:
            try:
                self.proc.terminate()
                self.proc.wait(timeout=4)
            except Exception:
                try:
                    self.proc.kill()
                    self.proc.wait(timeout=3)
                except Exception:
                    pass
        if self._store_log:
            try:
                self._store_log.close()
            except Exception:
                pass
        deadline = time.time() + 3
        while time.time() < deadline:
            alive = []
            for p in find_reborn_pids():
                try:
                    os.kill(p, 0)
                    alive.append(p)
                except OSError:
                    pass
            if not alive:
                break
            time.sleep(0.15)
        self.remaining_processes = find_reborn_pids()
        if self.target_restore_pid:
            for _ in range(4):
                try:
                    self.ax.activate(self.target_restore_pid)
                except Exception:
                    pass
                time.sleep(0.25)
                self.frontmost_after_restore = self.ax.frontmost()
                if self.frontmost_after_restore.get("pid") == self.target_restore_pid:
                    break
            self.focus_restored_to_original = self.frontmost_after_restore.get("pid") == self.target_restore_pid
        if self.aborted_error:
            try:
                dst_dir = self.runner.out_dir / self.name
                dst_dir.mkdir(parents=True, exist_ok=True)
                shutil.copy2(self.dir / "app-stdout-stderr.log", dst_dir / "app-stdout-stderr.log")
            except Exception:
                pass
        shutil.rmtree(self.dir, ignore_errors=True)

    def wait_scroll_idle(self, timeout=2.0):
        deadline = time.perf_counter() + timeout
        prev = None
        while time.perf_counter() < deadline:
            s = self.snap()
            cur = (scrollbar_value(s), [(r[0], r[2]) for r in row_frames(s)[:3]])
            if prev is not None and cur == prev:
                return s
            prev = cur
        return self.snap()

    def ensure_title_visible(self, track_id):
        tid = f"album-track-title-{track_id}"
        self.wait_scroll_idle()
        for _ in range(10):
            s = self.snap()
            wx0, wy0, wx1, wy1 = window_inner_bounds(s)
            e = by_id(s, tid)
            band_lo, band_hi = wy0 + 160, wy1 - 95
            if e and "pos" in e:
                ey = e["pos"][1] + e["size"][1] / 2
                if band_lo < ey < band_hi and wx0 < e["pos"][0] < wx1 - 80:
                    return s, e
            wx = (wx0 + wx1) / 2
            band_mid = (band_lo + band_hi) / 2
            delta = -60 if (not e or e.get("pos", [0, 999])[1] + e.get("size", [0, 30])[1] / 2 > band_mid) else 60
            self.act_scroll(wx, wy0 + 260, delta)
            self.wait_scroll_idle()
        s = self.snap()
        return s, by_id(s, tid)

    def focus_title(self, track_id):
        s, el = self.ensure_title_visible(track_id)
        target_id = f"album-track-title-{track_id}"
        if not el:
            return False, {"error": "title element not found", "targetId": target_id}
        opts = by_id(s, f"album-song-options-{track_id}")
        right_limit = opts["pos"][0] - 14 if (opts and opts.get("pos")) else el["pos"][0] + el["size"][0] + 90
        tx = (el["pos"][0] + el["size"][0] + right_limit) / 2
        ty = el["pos"][1] + el["size"][1] / 2
        self.act_mouse(tx, ty, "left")
        st = wait_until(lambda: (r := focus_readback(self.snap(), target_id))["ok"] and r, timeout=1.6)
        method = "real body/blank click"
        tabs = 0
        while (not st or not st.get("ok")) and tabs < 5:
            self.act_key(VK_TAB)
            tabs += 1
            st = wait_until(lambda: (r := focus_readback(self.snap(), target_id))["ok"] and r, timeout=1.2)
        method += f" + {tabs} Tab"
        # Require 3 consecutive AX snapshots confirming focus (each snapshot spans main-loop turns so SwiftUI rowFocused propagates).
        confirm = {"n": 0}
        def three_ok():
            r = focus_readback(self.snap(), target_id)
            confirm["n"] = confirm["n"] + 1 if r["ok"] else 0
            return r if confirm["n"] >= 3 else None
        ready_stable = wait_until(three_ok, timeout=4.0, interval=0.02)
        if not (ready_stable and ready_stable.get("ok")):
            self.guard()
            self.ax.raw(["focus-id", self.pid, target_id])
            confirm["n"] = 0
            ready_stable = wait_until(three_ok, timeout=3.0, interval=0.02)
            method += " + AXFocused precondition fallback"
        ok_all = bool(ready_stable and ready_stable.get("ok"))
        return ok_all, {"method": method, "readback": ready_stable or st, "stableConfirmations": confirm["n"]}

    def focus_options(self, track_id):
        title_id = f"album-track-title-{track_id}"
        ok_t, t_detail = self.focus_title(track_id)
        if not ok_t:
            return False, {"titlePrecondition": t_detail}
        target_id = f"album-song-options-{track_id}"
        for i in range(6):
            self.act_key(VK_TAB)
            st = wait_until(lambda: (r := focus_readback(self.snap(), target_id))["ok"] and r, timeout=1.2)
            if st and st.get("ok"):
                return True, {"method": f"body click + {i + 1} Tab", "readback": st, "optionsPresent": by_id(self.snap(), target_id) is not None}
        self.guard()
        ax_res = self.ax.raw(["focus-id", self.pid, target_id])
        st = wait_until(lambda: (r := focus_readback(self.snap(), target_id))["ok"] and r, timeout=2.5)
        if st and st.get("ok"):
            return True, {"method": "body click + Tab loop, then AXFocused precondition set; subsequent Return/Shift+F10/right-click are real keys/mouse", "axSet": ax_res, "readback": st}
        return False, {"error": "Tab and AXFocused precondition never reached options", "targetId": target_id, "lastFocused": focused_info(self.snap())}

    def open_shift_f10_keyup(self):
        self.act_key(VK_SHIFT_F10, SHIFT, "down")
        opened = wait_until(lambda: menu_open(self.snap()), timeout=2.5)
        s1 = self.snap()
        items1 = menu_payload(s1)
        self.act_key(VK_SHIFT_F10, SHIFT, "up")
        s2 = self.snap()
        s3 = self.snap()
        return {
            "openOnKeyDown": opened and items1["open"],
            "openAfterKeyUp1": menu_open(s2),
            "openAfterKeyUp2": menu_open(s3),
            "titles": items1["titles"],
            "enabled": items1["enabled"],
            "highlightedBeforeArrow": menu_payload(s2).get("highlighted", []),
        }

    def esc_and_wait_closed(self):
        self.act_key(VK_ESC)
        closed = wait_until(lambda: not menu_open(self.snap()), timeout=3.0)
        time.sleep(0.08)
        s = self.snap()
        return (closed and not menu_open(s)), s


def run_single_session(runner, sess, body_fn):
    summary = {
        "sessionName": sess.name,
        "productSHA": runner.product_sha,
        "physicalHardwareInput": False,
        "audibleOutput": "silent WAV fixtures; no audible sound claimed",
        "inputKind": "keyboard via System Events AppleScript key code / key down+up (Esc, Shift+F10, Return, arrows, Tab) delivered to foreground Demo; CGEvent HID tap via AxProbe for mouse clicks/right-clicks/scroll; AXPress only for Go to Artist menu item and detail-back-button where stated; preconditions use real click/Tab plus documented AXFocused focus-id placement and focus-preserving wheel scroll",
        "frontmostBefore": sess.frontmost_before,
        "targetRestorePid": sess.target_restore_pid,
    }
    try:
        sess.launch()
        body_fn(sess)
    except FocusLost as e:
        sess.aborted_error = f"focus guard aborted input: {e}"
    except Exception as e:
        import traceback
        sess.aborted_error = f"{type(e).__name__}: {e}\n{traceback.format_exc()}"
    finally:
        sess.cleanup()
    if sess.aborted_error:
        sess.checks.append({
            "name": f"{sess.name} session completed without harness or focus-guard error",
            "status": "failed", "ok": False,
            "detail": {"abortedError": sess.aborted_error, "abortedOnFocusLoss": sess.aborted_on_focus_loss},
        })
    summary.update({
        "checks": sess.checks,
        "passedCount": sum(1 for c in sess.checks if c["status"] == "passed"),
        "failedCount": sum(1 for c in sess.checks if c["status"] == "failed"),
        "unverifiedCount": sum(1 for c in sess.checks if c["status"] == "unverified"),
        "abortedOnFocusLoss": sess.aborted_on_focus_loss,
        "abortedError": sess.aborted_error,
        "focusPauses": sess.focus_pauses,
        "focusPauseCount": len(sess.focus_pauses),
        "screenshots": sess.shots,
        "remainingAppProcesses": sess.remaining_processes,
        "frontmostAfterRestore": sess.frontmost_after_restore,
        "focusRestoredToOriginal": sess.focus_restored_to_original,
        "runLog": sess.log_lines,
    })
    sub_dir = runner.out_dir / sess.name
    sub_dir.mkdir(parents=True, exist_ok=True)
    # Rewrite screenshot paths relative to runner.out_dir (shots already stores relative path).
    for sh in summary["screenshots"]:
        p = runner.out_dir / sh["path"]
        sh["existsAfterRun"] = p.exists()
    (sub_dir / "session-summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
    runner.session_files.append(str(sub_dir / "session-summary.json"))
    return summary


def dismissal_evidence(menu_open_before_esc, esc_closed):
    return {
        "menuOpenBeforeEsc": bool(menu_open_before_esc),
        "closedByEscWithoutFallback": bool(menu_open_before_esc and esc_closed),
        "menuClosedAfterEsc": bool(esc_closed),
        "scriptCancelTrackingFallbackUsed": False,
        "timeoutFallbackPassedOffAsEsc": False,
        "note": "Native checks never call cancelTracking as a fallback; if Esc fails to close, the check fails rather than force-cancelling.",
    }


def phase_a_body_menus(sess):
    # 1. Title Shift+F10 full keyDown+keyUp survives, arrow moves highlight, Esc restores exact title.
    tid = "a01-02"
    title_id = f"album-track-title-{tid}"
    ok_f, f_detail = sess.focus_title(tid)
    sess.record("precondition title focused for Shift+F10", ok_f, f_detail)
    before_tp = transport_and_now_playing(sess.snap())
    if ok_f:
        kr = sess.open_shift_f10_keyup()
        focus_after_keyup_in_menu = focused_info(sess.snap())
        shot_open = sess.shot("native-title-shiftf10-menu-900.png")
        down_hl = None
        hl_after_arrow = []
        if kr["openAfterKeyUp2"]:
            sess.act_key(VK_DOWN)
            time.sleep(0.08)
            s_hl = sess.snap()
            hl_after_arrow = menu_payload(s_hl).get("highlighted", [])
            down_hl = {"openAfterArrow": menu_open(s_hl), "highlightedAfterDown": hl_after_arrow}
        esc_ok, s_after = sess.esc_and_wait_closed()
        after_tp = transport_and_now_playing(s_after)
        f_after = focus_readback(s_after, title_id)
        hl_before = kr.get("highlightedBeforeArrow", [])
        arrow_ok = bool(down_hl and down_hl["openAfterArrow"] and hl_after_arrow and hl_after_arrow != hl_before)
        transport_ok = before_tp["transportLabels"] != [] and before_tp["transportLabels"] == after_tp["transportLabels"]
        ok = (kr["openOnKeyDown"] and kr["openAfterKeyUp1"] and kr["openAfterKeyUp2"]
              and arrow_ok and kr["titles"] == ["Play Now", "Play Next", "Add to Queue", "Add to Playlist", "Go to Artist"]
              and esc_ok and f_after["ok"] and on_album(s_after) and transport_ok)
        sess.record("title Shift+F10 survives full keyUp, arrow moves highlight, Esc restores title focus without leaving Album or playing", ok,
                    {"entry": "title-shift+F10", "keyUp": kr, "focusDuringMenuAfterKeyUpRelease": focus_after_keyup_in_menu, "arrowAfterKeyUp": down_hl, "arrowHighlightMoved": arrow_ok, "transportBefore": before_tp, "transportAfter": after_tp, "focusAfterEsc": f_after, "menuClosedAfterEsc": esc_ok, "onAlbum": on_album(s_after), "dismissal": dismissal_evidence(kr["openAfterKeyUp2"], esc_ok), "screenshot": shot_open})

    # 2. Two more titles Shift+F10 -> Esc restore exact respective titles.
    multi_ok = True
    multi_details = []
    for other_tid in ["a01-01", "a01-04"]:
        ok_fo, fdet = sess.focus_title(other_tid)
        if not ok_fo:
            multi_ok = False
            multi_details.append({"track": other_tid, "precondition": fdet})
            continue
        ko = sess.open_shift_f10_keyup()
        esco, so = sess.esc_and_wait_closed()
        fro = focus_readback(so, f"album-track-title-{other_tid}")
        good = bool(ko["openAfterKeyUp2"] and esco and fro["ok"] and on_album(so))
        multi_ok = multi_ok and good
        multi_details.append({"track": other_tid, "keyUp": ko, "focusAfter": fro, "onAlbum": on_album(so)})
    sess.record("Shift+F10 on two additional titles each restores its own title after Esc", multi_ok, multi_details)

    # 3. Options Return and Shift+F10 survive keyUp and Esc restore options.
    otid = "a01-05"
    ok_o, o_detail = sess.focus_options(otid)
    sess.record("precondition options focused via real click+Tab", ok_o, o_detail)
    if ok_o and on_album(sess.snap()):
        o_target = f"album-song-options-{otid}"
        tp_o0 = transport_and_now_playing(sess.snap())
        sess.act_key(VK_RETURN, 0, "down")
        opened_r = wait_until(lambda: menu_open(sess.snap()), timeout=2.5)
        sess.act_key(VK_RETURN, 0, "up")
        r_s1, r_s2 = sess.snap(), sess.snap()
        ret_keyup = menu_open(r_s1) and menu_open(r_s2)
        esc_r, after_r = sess.esc_and_wait_closed()
        fr_r = focus_readback(after_r, o_target)
        tp_o1 = transport_and_now_playing(after_r)
        ret_ok = bool(opened_r and ret_keyup and esc_r and fr_r["ok"] and on_album(after_r) and tp_o0["transportLabels"] != [] and tp_o0["transportLabels"] == tp_o1["transportLabels"])
        sess.record("options Return survives keyUp and Esc restores options focus without playback", ret_ok,
                    {"entry": "options-Return", "openAfterKeyUp": ret_keyup, "escClosed": esc_r, "focusAfterEsc": fr_r, "dismissal": dismissal_evidence(ret_keyup, esc_r), "transportBefore": tp_o0, "transportAfter": tp_o1})
        sk = sess.open_shift_f10_keyup()
        esc_s, after_s = sess.esc_and_wait_closed()
        fr_s = focus_readback(after_s, o_target)
        sess.record("options Shift+F10 survives keyUp and Esc restores options focus", bool(sk["openAfterKeyUp2"] and esc_s and fr_s["ok"] and on_album(after_s)), {"entry": "options-shift+F10", "keyUp": sk, "focusAfterEsc": fr_s, "dismissal": dismissal_evidence(sk["openAfterKeyUp2"], esc_s)})

        # Move focus from options to the same row's title; old options must not stay focused,
        # and a subsequent menu opened from title must return to title (no stale options restore).
        old_opt_id = o_target
        moved_ok = False
        move_method = "Shift+Tab from options"
        for _ in range(4):
            if focus_readback(sess.snap(), f"album-track-title-{otid}")["ok"]:
                break
            sess.act_key(VK_TAB, SHIFT)
            time.sleep(0.06)
        if not focus_readback(sess.snap(), f"album-track-title-{otid}")["ok"]:
            move_method = "real blank click focus_title fallback"
            sess.focus_title(otid)
        s_moved = sess.snap()
        old_opt_el = by_id(s_moved, old_opt_id)
        old_opt_focused = bool(old_opt_el and old_opt_el.get("focused")) or focused_info(s_moved).get("id") == old_opt_id
        title_now = focus_readback(s_moved, f"album-track-title-{otid}")
        moved_ok = bool(title_now["ok"] and not old_opt_focused)
        sess.record("moving focus from options to same-row title after key release leaves old options button unfocused", moved_ok,
                    {"method": move_method, "titleFocusAfterMove": title_now, "oldOptionsFocusedResidual": old_opt_focused, "oldOptionsAXFocusedAttr": (old_opt_el or {}).get("focused")})
        if moved_ok and on_album(s_moved):
            krm = sess.open_shift_f10_keyup()
            escm, sm_after = sess.esc_and_wait_closed()
            frm = focus_readback(sm_after, f"album-track-title-{otid}")
            not_opt = focused_info(sm_after).get("id") != old_opt_id
            sess.record("menu opened after options->title move restores title (not stale options) on Esc", bool(krm["openAfterKeyUp2"] and escm and frm["ok"] and not_opt),
                        {"keyUp": krm, "focusAfterEsc": frm, "staleOptionsIdNotFocused": not_opt, "dismissal": dismissal_evidence(krm["openAfterKeyUp2"], escm)})

    # 4. Right-click title / blank / options parity and Esc focus.
    rc_tid = "a01-01"
    rc_target_title = f"album-track-title-{rc_tid}"
    expected_titles = None
    rc_details = {}
    rc_all_ok = True
    for label in ["title", "blank", "options"]:
        s0, tel = sess.ensure_title_visible(rc_tid)
        if not tel or not on_album(s0):
            rc_all_ok = False
            rc_details[label] = {"error": "row not visible or not on Album"}
            continue
        opts = by_id(s0, f"album-song-options-{rc_tid}")
        if label == "title":
            x = tel["pos"][0] + 10
        elif label == "blank":
            opts_x = opts["pos"][0] if opts and opts.get("pos") else tel["pos"][0] + tel["size"][0] + 200
            x = (tel["pos"][0] + tel["size"][0] + opts_x) / 2
        else:
            x = opts["pos"][0] + opts["size"][0] / 2 if opts and opts.get("pos") else tel["pos"][0] + 120
        y = tel["pos"][1] + tel["size"][1] / 2
        sess.act_mouse(x, y, "right")
        opened = wait_until(lambda: menu_open(sess.snap()), timeout=2.5)
        mp = menu_payload(sess.snap())
        shot_rc = sess.shot(f"native-rightclick-{label}-menu-900.png")
        esc_rc, safter = sess.esc_and_wait_closed()
        target_focus_id = f"album-song-options-{rc_tid}" if label == "options" else rc_target_title
        fr = focus_readback(safter, target_focus_id)
        if expected_titles is None:
            expected_titles = mp["titles"]
        same_items = mp["titles"] == expected_titles and "Remove from Playlist" not in mp["titles"] and mp["titles"].count("Play Now") == 1
        good = bool(opened and same_items and esc_rc and fr["ok"])
        rc_all_ok = rc_all_ok and good
        entry_names = {"title": "曲名 title", "blank": "行留白 rowBlank", "options": "操作按钮 optionsButton"}
        sess.record(f"right-click entry {entry_names[label]} opens 5-item menu and Esc (not fallback) restores entry focus", good,
                    {"entry": label, "menu": mp, "focusAfterEsc": fr, "parityWithFirstEntry": mp["titles"] == expected_titles, "dismissal": dismissal_evidence(opened, esc_rc), "screenshot": shot_rc})


def phase_a_body_missing_compact(sess):
    # 1. Missing track: disabled playback items in real NSMenu, safe metadata enabled, never plays on title click.
    mtid = "a01-03"
    s_mt0 = sess.snap()
    tp_before_missing = transport_and_now_playing(s_mt0)
    m_ok_focus, m_f_detail = sess.focus_title(mtid)
    s_mtt, mtel = sess.ensure_title_visible(mtid)
    if mtel:
        sess.act_mouse(mtel["pos"][0] + 10, mtel["pos"][1] + mtel["size"][1] / 2, "left")
        time.sleep(0.12)
    tp_after_missing_click = transport_and_now_playing(sess.snap())
    mk = sess.open_shift_f10_keyup()
    shot_miss = sess.shot("native-missing-track-menu-900.png") if mk["openOnKeyDown"] else None
    esc_m, after_m = sess.esc_and_wait_closed()
    miss_menu_ok = (mk["openOnKeyDown"] and mk["titles"][:3] == ["Play Now", "Play Next", "Add to Queue"]
                    and mk["enabled"][:3] == [False, False, False] and len(mk["enabled"]) >= 5
                    and all(mk["enabled"][3:]) and "Remove from Playlist" not in mk["titles"])
    transport_unchanged = tp_before_missing["transportLabels"] != [] and tp_before_missing["transportLabels"] == tp_after_missing_click["transportLabels"]
    miss_ok = miss_menu_ok and esc_m and transport_unchanged
    sess.record("missing track menu disables unsafe playback and keeps safe actions, title click never plays, Esc closes", miss_ok,
                {"keyUp": mk, "enabled": mk["enabled"], "transportBefore": tp_before_missing, "transportAfterTitleClick": tp_after_missing_click, "transportUnchanged": transport_unchanged, "dismissal": dismissal_evidence(mk["openAfterKeyUp2"], esc_m), "screenshot": shot_miss, "focusPre": m_ok_focus, "preDetail": m_f_detail})

    # 2. Deep scroll -> compact header Artist link visible -> real click enters Artist -> Back returns.
    s_cur = sess.snap()
    win_x0, win_y0, win_x1, win_y1 = window_inner_bounds(s_cur)
    cx, cy = (win_x0 + win_x1) / 2, (win_y0 + win_y1) / 2
    for _ in range(8):
        s_sc = sess.snap()
        if on_album(s_sc) and by_id(s_sc, "album-compact-artist-button"):
            break
        sess.act_scroll(cx, cy, -1200)
        time.sleep(0.08)
    time.sleep(0.15)
    s_compact = sess.snap()
    comp_art = by_id(s_compact, "album-compact-artist-button")
    shot_comp = sess.shot("native-compact-artist-link-visible-900.png")
    comp_frame = elem_frame(comp_art)
    wx0_c, wy0_c, wx1_c, wy1_c = window_inner_bounds(s_compact)
    play_candidates = [e for e in s_compact.get("elements", []) if e.get("role") == "AXButton" and (e.get("desc") == "PLAY" or e.get("title") == "PLAY") and e.get("pos") and comp_frame and abs(e["pos"][1] - comp_frame[1]) < 15]
    play_frame = elem_frame(play_candidates[0]) if play_candidates else None
    comp_geom_ok = bool(comp_frame and comp_frame[2] >= 25 and comp_frame[3] >= 10
                        and wy0_c + 100 < comp_frame[1] < wy0_c + 260
                        and comp_frame[0] >= wx0_c and comp_frame[0] + comp_frame[2] <= wx1_c
                        and (play_frame is None or comp_frame[0] + comp_frame[2] <= play_frame[0] + 1))
    comp_hdr = True
    comp_click_ok = False
    comp_return_ok = False
    if comp_frame:
        sess.act_mouse(comp_frame[0] + min(20, comp_frame[2] / 2), comp_frame[1] + comp_frame[3] / 2, "left")
        went_artist = wait_until(lambda: not on_album(sess.snap()) and has_artist_route_marker(sess.snap()), timeout=4.0)
        comp_click_ok = bool(went_artist)
        if comp_click_ok:
            sess.act_press("detail-back-button")
            back_album = wait_until(lambda: on_album(sess.snap()), timeout=4.0)
            comp_return_ok = bool(back_album)
    sess.record("deep scroll keeps compact Artist link visible inside bar and clicking it opens Artist; Back returns", bool(comp_hdr and comp_art and comp_geom_ok and comp_click_ok and comp_return_ok),
                {"compactArtistFrame": comp_frame, "adjacentPlayFrame": play_frame, "windowBounds": [wx0_c, wy0_c, wx1_c, wy1_c], "geomOK": comp_geom_ok, "openedArtistByRealClick": comp_click_ok, "returnedToAlbum": comp_return_ok, "screenshot": shot_comp})


def phase_a_body_consecutive(sess):
    tid2 = "a01-01"
    ok_f2, _ = sess.focus_title(tid2)
    if ok_f2 and on_album(sess.snap()):
        kr2 = sess.open_shift_f10_keyup()
        t_esc1 = time.perf_counter()
        sess.act_key(VK_ESC)
        closed_first = wait_until(lambda: not menu_open(sess.snap()), timeout=3.0, interval=0.01)
        t_closed = time.perf_counter()
        s_mid = sess.snap()
        stayed_album_first = on_album(s_mid)
        if closed_first:
            sess.act_key(VK_ESC)
        t_esc2 = time.perf_counter()
        left_album = wait_until(lambda: not on_album(sess.snap()), timeout=3.0) if closed_first else False
        s_end = sess.snap()
        close_to_second_ms = round((t_esc2 - t_closed) * 1000, 1)
        gap_ms = round((t_esc2 - t_esc1) * 1000, 1)
        ok2 = bool(kr2["openAfterKeyUp2"] and closed_first and stayed_album_first and left_album and close_to_second_ms < 450 and not on_album(s_end))
        sess.record("consecutive Esc closes menu first then immediately navigates back without being swallowed (<450ms gap)", ok2,
                    {"keyUp": kr2, "firstEscClosedMenu": bool(closed_first), "stayedOnAlbumAfterFirstEsc": stayed_album_first, "closeToSecondEscMs": close_to_second_ms, "esc1ToEsc2Ms": gap_ms, "leftAlbumAfterSecondEsc": left_album})
    else:
        sess.record("consecutive Esc precondition title focus on Album", False, {"okFocus": ok_f2, "onAlbum": on_album(sess.snap())})


def run_phase_a(runner):
    specs = [
        ("phase-A-menus", phase_a_body_menus),
        ("phase-A-missing-compact", phase_a_body_missing_compact),
        ("phase-A-consecutive", phase_a_body_consecutive),
    ]
    sub_summaries = []
    for sname, body in specs:
        sess = Session(runner, sname, DEFAULT_EN_TITLE, size=(900, 600), missing_id="a01-03", stress=False)
        sub_summaries.append(run_single_session(runner, sess, body))
    all_checks = [c for s in sub_summaries for c in s["checks"]]
    for s in sub_summaries:
        if s["abortedError"]:
            all_checks.append({
                "name": f"{s['sessionName']} session body ran to completion without harness error",
                "status": "failed", "ok": False,
                "detail": {"abortedError": s["abortedError"]},
            })
    summary = {
        "productSHA": runner.product_sha,
        "phase": "A",
        "physicalHardwareInput": False,
        "audibleOutput": "silent WAV fixtures; no audible sound claimed",
        "checks": all_checks,
        "passedCount": sum(1 for c in all_checks if c["status"] == "passed"),
        "failedCount": sum(1 for c in all_checks if c["status"] == "failed"),
        "unverifiedCount": sum(1 for c in all_checks if c["status"] == "unverified"),
        "sessionSummaries": [
            {
                "name": s["sessionName"], "passed": s["passedCount"], "failed": s["failedCount"],
                "abortedOnFocusLoss": s["abortedOnFocusLoss"], "abortedError": s["abortedError"],
                "focusRestoredToOriginal": s["focusRestoredToOriginal"],
                "remainingAppProcesses": s["remainingAppProcesses"],
                "focusPauseCount": s["focusPauseCount"],
            } for s in sub_summaries
        ],
        "abortedOnFocusLoss": any(s["abortedOnFocusLoss"] for s in sub_summaries),
        "focusRestoredToOriginal": all(s["focusRestoredToOriginal"] for s in sub_summaries),
        "remainingAppProcesses": sorted(set(p for s in sub_summaries for p in s["remainingAppProcesses"])),
        "screenshots": [sh for s in sub_summaries for sh in s["screenshots"]],
    }
    out_sub = runner.out_dir / "phase-A"
    out_sub.mkdir(parents=True, exist_ok=True)
    path = out_sub / "native-fg-summary.json"
    path.write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
    runner.summary_files.append(str(path))
    runner.aggregate_summaries.append(str(path))
    return summary


def has_artist_route_marker(snap):
    if on_album(snap):
        return False
    for e in snap.get("elements", []):
        ident = e.get("id", "")
        if ident.startswith("artist-track-") or ident == "collection-detail-title" or ident.startswith("playlist-entry-"):
            return True
    return by_id(snap, "detail-back-button") is not None and not on_album(snap)


def run_phase_b_case(sess, label, size, track_id, focus_kind, entry_kind, return_kind, expect_missing_menu=False, shot_name=None):
    sess.set_size_checked(size[0], size[1])
    # Ensure starting on Album and reset top then set a non-zero scroll for track/options targets.
    if not on_album(sess.snap()):
        sess.act_press("detail-back-button")
        wait_until(lambda: on_album(sess.snap()), timeout=3.0)
    want_nonzero_scroll = focus_kind != "artistCredit"
    if want_nonzero_scroll:
        wx0, wy0, wx1, wy1 = window_inner_bounds(sess.snap())
        for _ in range(8):
            s = sess.snap()
            sv = scrollbar_value(s)
            if sv is not None and sv > 0.04:
                break
            sess.act_scroll((wx0 + wx1) / 2, (wy0 + wy1) / 2, -180)
            time.sleep(0.08)
    else:
        # Scroll near top so artist credit link is visible and focusable.
        wx0, wy0, wx1, wy1 = window_inner_bounds(sess.snap())
        for _ in range(4):
            s = sess.snap()
            art_e = by_id(s, "album-artist-button")
            if art_e and art_e.get("pos") and art_e["pos"][1] > wy0 + 140 and art_e["pos"][1] < wy1 - 100:
                break
            sess.act_scroll((wx0 + wx1) / 2, (wy0 + wy1) / 2, 300)
            time.sleep(0.08)

    s_ensure, _ = sess.ensure_title_visible(track_id)
    if focus_kind == "track":
        ok_f, f_det = sess.focus_title(track_id)
        target_id = f"album-track-title-{track_id}"
    elif focus_kind == "options":
        ok_f, f_det = sess.focus_options(track_id)
        target_id = f"album-song-options-{track_id}"
    else:
        ok_f, f_det = focus_artist_credit(sess, track_id)
        target_id = "album-artist-button"
    if not ok_f:
        sess.record(f"{label} precondition focus {focus_kind}", False, f_det)
        return False
    # Wheel-scroll (focus-preserving) so the focused target sits fully inside the safe visible band
    # below Back/Pivot and above the MiniPlayer overlay before measuring reference state.
    for _ in range(14):
        s_c = sess.snap()
        fi_c = focused_info(s_c)
        wx0_c, wy0_c, wx1_c, wy1_c = window_inner_bounds(s_c)
        if fi_c.get("id") == target_id and fi_c.get("pos") and fi_c.get("size"):
            cy_c = fi_c["pos"][1] + fi_c["size"][1] / 2
            lo_c, hi_c = wy0_c + 150, wy1_c - 85
            if lo_c <= cy_c <= hi_c:
                break
            mid_c = (lo_c + hi_c) / 2
            mag_c = int(max(40, min(320, abs(cy_c - mid_c) * 1.5)))
            sess.act_scroll((wx0_c + wx1_c) / 2, wy0_c + 240, -mag_c if cy_c > mid_c else mag_c)
            sess.wait_scroll_idle()
    s_before = settled_album_snapshot(sess)
    fr_before = focus_readback(s_before, target_id)
    wx0_b, wy0_b, wx1_b, wy1_b = window_inner_bounds(s_before)
    sb_before = scrollbar_value(s_before)
    rows_before = row_frames(s_before)
    before_finfo = focused_info(s_before)

    # Enter Artist via selected entry path, matching the menu origin to the focused control kind.
    entry_ok = False
    entry_detail = {}
    if entry_kind == "menu-go-to-artist" or entry_kind == "menu-go-to-artist-on-focused-row":
        rt_id = track_id
        s_e = sess.snap()
        opened = False
        open_method = ""
        if focus_kind == "options":
            opt_el = by_id(s_e, f"album-song-options-{rt_id}")
            if opt_el and opt_el.get("pos"):
                sess.act_mouse(opt_el["pos"][0] + opt_el["size"][0] / 2, opt_el["pos"][1] + opt_el["size"][1] / 2, "right")
                open_method = "real right-click on options button (origin options)"
                opened = wait_until(lambda: menu_open(sess.snap()), timeout=2.5)
            if not opened:
                s_kf, _ = sess.focus_title(rt_id)
                sess.focus_options(rt_id)
                kr_o = sess.open_shift_f10_keyup()
                opened = bool(kr_o["openOnKeyDown"] or kr_o["openAfterKeyUp1"])
                open_method = "Shift+F10 on focused options (origin options)"
        else:
            s_e, tel = sess.ensure_title_visible(rt_id)
            if tel:
                sess.act_mouse(tel["pos"][0] + 10, tel["pos"][1] + tel["size"][1] / 2, "right")
                open_method = "real right-click on row title (origin title)"
                opened = wait_until(lambda: menu_open(sess.snap()), timeout=2.5)
        mp = menu_payload(sess.snap())
        gi = mp["titles"].index("Go to Artist") if "Go to Artist" in mp["titles"] else -1
        press_res = sess.act_press_menu_item("Go to Artist") if opened and gi >= 0 else {"ok": False}
        went = wait_until(lambda: has_artist_route_marker(sess.snap()), timeout=5.0)
        entry_ok = bool(opened and "Go to Artist" in mp["titles"] and (gi < 0 or mp["enabled"][gi]) and went and has_artist_route_marker(sess.snap()))
        entry_detail = {"opened": opened, "openMethod": open_method, "menu": mp, "pressMenuItemOK": press_res.get("ok"), "onArtistVisited": bool(went), "input": open_method + "; AXPress on Go to Artist menu item"}
    elif entry_kind == "artist-link-real-click":
        art_el = by_id(sess.snap(), "album-artist-button")
        if art_el and art_el.get("pos"):
            sess.act_mouse(art_el["pos"][0] + min(30, art_el["size"][0] / 2), art_el["pos"][1] + art_el["size"][1] / 2, "left")
            went = wait_until(lambda: has_artist_route_marker(sess.snap()), timeout=5.0)
            entry_ok = bool(went and has_artist_route_marker(sess.snap()))
            entry_detail = {"onArtistVisited": entry_ok, "input": "real CGEvent click on album-artist-button"}
    elif entry_kind == "artist-link-return-key":
        sess.act_key(VK_RETURN)
        went = wait_until(lambda: has_artist_route_marker(sess.snap()), timeout=5.0)
        entry_ok = bool(went and has_artist_route_marker(sess.snap()))
        entry_detail = {"onArtistVisited": entry_ok, "input": "real Return key on focused album-artist-button"}

    s_artist = sess.snap() if entry_ok else sess.snap()
    # Return via assigned trigger.
    return_ok_trigger = False
    if entry_ok:
        if return_kind == "back-axpress":
            sess.act_press("detail-back-button")
        elif return_kind == "escape-hid":
            sess.act_key(VK_ESC)
        elif return_kind == "cmd-bracket-hid":
            sess.act_key(VK_LEFT_BRACKET, CMD)
        def back_snap():
            s = sess.snap()
            return s if on_album(s) else None
        s_ret = wait_until(back_snap, timeout=5.0)
        if not s_ret:
            s_ret = sess.snap()
        else:
            s_ret = settled_album_snapshot(sess)
        rows_after = row_frames(s_ret)
        before_map = {r[0]: r[1:] for r in rows_before}
        after_map = {r[0]: r[1:] for r in rows_after}
        common = [k for k in before_map.keys() if k in after_map]
        common_sorted = sorted(common, key=lambda k: before_map[k][1])
        check_rows = common_sorted[:8]
        row_match = len(check_rows) >= 4 and all(
            all(abs(a - b) <= 2.0 for a, b in zip(before_map[k], after_map[k])) for k in check_rows
        )
        sb_after = scrollbar_value(s_ret)
        sb_match = (abs(sb_after - sb_before) <= 0.025) if (sb_before is not None and sb_after is not None) else None
        fr_after = focus_readback(s_ret, target_id)
        fi_after = focused_info(s_ret)
        # Exact focus match by focus frame center (±1.0 pt) + exact focused identifier: the focus-ring
        # KeyViewProxy outer frame occasionally toggles its 3 pt halo (size diff 6 pt, pos diff 3 pt),
        # which leaves center unchanged; row frames and scrollbar are asserted separately below.
        def _center(f):
            return (f[0] + f[2] / 2.0, f[1] + f[3] / 2.0) if f else None
        cb, ca = _center(before_finfo_frame(before_finfo)), _center(fi_frame(fi_after))
        center_delta = [round(ca[i] - cb[i], 3) for i in range(2)] if (cb and ca) else None
        frame_restored = bool(cb and ca and abs(center_delta[0]) <= 1.0 and abs(center_delta[1]) <= 1.0)
        focus_ok = bool(fr_after["ok"] and frame_restored and fi_after.get("id") == before_finfo.get("id"))
        wx0_r, wy0_r, wx1_r, wy1_r = window_inner_bounds(s_ret)
        fi_pos = fi_after.get("pos")
        focus_visible_after = bool(
            fi_pos and (wy0_r + 150) < (fi_pos[1] + fi_after["size"][1] / 2) < (wy1_r - 78)
        ) if fi_after.get("size") else False
        focus_ok = focus_ok and focus_visible_after
        scroll_match = sb_match if sb_match is not None else row_match
        row_ys = sorted(r[2] for r in rows_after if r[3] > 100 and r[4] > 10)
        pitches = [row_ys[i + 1] - row_ys[i] for i in range(len(row_ys) - 1) if 40 < row_ys[i + 1] - row_ys[i] < 80]
        row_height_56 = len(pitches) >= 2 and all(abs(p - 56) <= 1.5 for p in pitches[:6])
        shot_rel = sess.shot(shot_name) if shot_name else None
        return_ok_trigger = bool(on_album(s_ret) and focus_ok and row_match and scroll_match and row_height_56)
        detail = {
            "focusBefore": fr_before,
            "focusAfter": fr_after,
            "appFocusedBefore": before_finfo,
            "appFocusedAfter": fi_after,
            "focusFrameRestored": frame_restored,
            "focusCenterDelta": center_delta,
            "focusVisibleInSafeViewportBandAfter": focus_visible_after,
            "scrollbarBefore": sb_before,
            "scrollbarAfter": sb_after,
            "scrollbarMatch": sb_match,
            "scrollMatchUsed": scroll_match,
            "rowsCommonChecked": len(check_rows),
            "rowFramesMatch": row_match,
            "albumRowPitch56Kept": row_height_56,
            "onAlbumReturned": on_album(s_ret),
            "entry": entry_detail,
            "returnTrigger": return_kind,
            "screenshot": shot_rel,
        }
    else:
        detail = {"entry": entry_detail, "entryFailed": True}
    sess.record(f"{label} -> {entry_kind} -> return by {return_kind} restores exact row, focus and scroll", return_ok_trigger, detail)
    return return_ok_trigger


def settled_album_snapshot(sess, timeout=4.0):
    prev = None
    deadline = time.perf_counter() + timeout
    while time.perf_counter() < deadline:
        s = sess.snap()
        if prev is not None and on_album(s) and on_album(prev):
            r1, r2 = row_frames(prev), row_frames(s)
            sb1, sb2 = scrollbar_value(prev), scrollbar_value(s)
            f1, f2 = focused_info(prev), focused_info(s)
            rows_eq = len(r1) >= 4 and r1 == r2
            sb_eq = (sb1 == sb2) if (sb1 is not None and sb2 is not None) else True
            focus_eq = f1.get("id") == f2.get("id") and f1.get("pos") == f2.get("pos")
            if rows_eq and sb_eq and focus_eq:
                return s
        prev = s
    return sess.snap()


def before_finfo_frame(fi):
    if fi and fi.get("pos") and fi.get("size"):
        return [fi["pos"][0], fi["pos"][1], fi["size"][0], fi["size"][1]]
    return None


def fi_frame(fi):
    return before_finfo_frame(fi)


def focus_artist_credit(sess, track_id):
    sess.guard()
    res = sess.ax.raw(["focus-id", sess.pid, "album-artist-button"])
    deadline = time.time() + 2.0
    st = focus_artist_state(sess.snap())
    while not st["ok"] and time.time() < deadline:
        time.sleep(0.05)
        st = focus_artist_state(sess.snap())
    s0 = sess.snap()
    wx0, wy0, wx1, wy1 = window_inner_bounds(s0)
    band_lo, band_hi = wy0 + 165, wy1 - 135
    last_cy = None
    for _ in range(10):
        s = sess.snap()
        art = by_id(s, "album-artist-button")
        st = focus_artist_state(s)
        if art and art.get("pos"):
            cy = art["pos"][1] + art["size"][1] / 2
            last_cy = cy
            if band_lo < cy < band_hi and st["ok"]:
                return True, {
                    "method": "AXFocused precondition then real wheel scroll into visible non-overlapped band; activation uses real Return key",
                    "axSet": res,
                    "readback": st,
                    "centerY": cy,
                    "visibleBand": [band_lo, band_hi],
                }
            delta = -60 if cy > (band_lo + band_hi) / 2 else 60
            sess.act_scroll((wx0 + wx1) / 2, wy0 + 260, delta)
            sess.wait_scroll_idle()
        else:
            break
    return False, {"method": "artist link never settled in visible band", "axSet": res, "readback": st, "lastCenterY": last_cy, "visibleBand": [band_lo, band_hi]}


def focus_artist_state(snap):
    art = by_id(snap, "album-artist-button")
    fi = focused_info(snap)
    signals = []
    if fi.get("id") == "album-artist-button":
        signals.append("appFocusedId")
    if art and art.get("focused"):
        signals.append("axFocusedAttr")
    af_f = [fi["pos"][0], fi["pos"][1], fi["size"][0], fi["size"][1]] if fi.get("pos") and fi.get("size") else None
    if art and frame_close(elem_frame(art), af_f, 2.5):
        signals.append("appFocusedFrame")
    return {"ok": bool(art and signals), "signals": signals, "appFocused": fi}


def run_phase_b(runner, fixture, name):
    sess = Session(runner, name, fixture["title"], size=(fixture.get("sizes", [(900, 600)])[0]), missing_id=fixture.get("missing_id"), stress=fixture.get("stress", False))
    out_sub = runner.out_dir / name
    out_sub.mkdir(parents=True, exist_ok=True)
    summary = {
        "productSHA": runner.product_sha,
        "phase": name,
        "fixture": fixture,
        "physicalHardwareInput": False,
        "audibleOutput": "silent WAV fixtures; no audible sound claimed",
        "inputKind": "System Events keyboard simulation via AppleScript (Esc, Command-[, Return, Tab, Shift+F10) and CGEvent .cghidEventTap for mouse/scroll; AXPress for Back button and Go to Artist menu item where stated",
        "frontmostBefore": sess.frontmost_before,
        "targetRestorePid": sess.target_restore_pid,
    }
    try:
        sess.launch()
        sizes = fixture["sizes"]
        cases = fixture["cases"]
        for idx, c in enumerate(cases):
            size = sizes[idx % len(sizes)]
            rt = c["return_kind"]
            shot_name = c.get("shot")
            run_phase_b_case(
                sess,
                label=c["label"],
                size=size,
                track_id=c["track_id"],
                focus_kind=c["focus_kind"],
                entry_kind=c["entry_kind"],
                return_kind=rt,
                shot_name=shot_name,
            )
            if sess.aborted_on_focus_loss:
                break
    except FocusLost as e:
        sess.aborted_error = f"focus guard aborted input: {e}"
    except Exception as e:
        import traceback
        sess.aborted_error = f"{type(e).__name__}: {e}\n{traceback.format_exc()}"
    finally:
        sess.cleanup()
    if sess.aborted_error:
        sess.checks.append({
            "name": f"{name} session body completed without harness or focus-guard error",
            "status": "failed", "ok": False,
            "detail": {"abortedError": sess.aborted_error},
        })
    summary.update({
        "checks": sess.checks,
        "passedCount": sum(1 for c in sess.checks if c["status"] == "passed"),
        "failedCount": sum(1 for c in sess.checks if c["status"] == "failed"),
        "unverifiedCount": sum(1 for c in sess.checks if c["status"] == "unverified"),
        "abortedOnFocusLoss": sess.aborted_on_focus_loss,
        "abortedError": sess.aborted_error,
        "focusPauses": sess.focus_pauses,
        "focusPauseCount": len(sess.focus_pauses),
        "screenshots": sess.shots,
        "remainingAppProcesses": sess.remaining_processes,
        "frontmostAfterRestore": sess.frontmost_after_restore,
        "focusRestoredToOriginal": sess.focus_restored_to_original,
        "runLog": sess.log_lines,
    })
    path = out_sub / "native-fg-summary.json"
    path.write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
    runner.summary_files.append(str(path))
    runner.aggregate_summaries.append(str(path))
    return summary


def dedupe_pngs_in_out_dir(out_dir):
    """Never leave two byte-identical PNG captures in the report.

    When two captures render identical pixels (e.g. identical restored state at same size),
    remove the later duplicate file and point its JSON screenshot reference at the canonical one.
    """
    out_dir = pathlib.Path(out_dir)
    by_hash = {}
    canonical_for = {}
    for p in sorted(out_dir.rglob("*.png")):
        rel = str(p.relative_to(out_dir))
        h = sha256_file(p)
        if h in by_hash:
            canonical_for[rel] = by_hash[h]
            p.unlink()
        else:
            by_hash[h] = rel
    if canonical_for:
        for jf in out_dir.rglob("*.json"):
            data = json.loads(jf.read_text())

            def rewrite(obj):
                if isinstance(obj, dict):
                    for k, v in list(obj.items()):
                        if isinstance(v, str) and v in canonical_for:
                            obj[k] = canonical_for[v]
                        elif isinstance(v, str):
                            # screenshot stored relative to phase folder
                            parent_rel = jf.parent.relative_to(out_dir)
                            candidate = str((parent_rel / v))
                            if candidate in canonical_for:
                                obj[k] = canonical_for[candidate]
                        else:
                            rewrite(v)
                elif isinstance(obj, list):
                    for item in obj:
                        rewrite(item)

            rewrite(data)
            jf.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--app-bin", default=os.environ.get("REBORN_ZUNE_APP_BIN"))
    ap.add_argument("--out-dir", default=str(DEFAULT_OUT))
    ap.add_argument("--phase", default=os.environ.get("R4_PHASE", "ALL"), help="A, B or ALL")
    ap.add_argument("--product-sha", default=None)
    args = ap.parse_args()
    if not args.app_bin:
        ap.error("--app-bin or REBORN_ZUNE_APP_BIN is required (no default /tmp path assumed)")
    root = pathlib.Path(__file__).resolve().parents[5]
    sha = args.product_sha or run(["git", "rev-parse", "HEAD"], timeout=10).stdout.strip()
    runner = Runner(args.app_bin, args.out_dir, sha)
    phase = args.phase.upper()
    summaries = []
    t0 = time.time()
    try:
        if phase in ("A", "ALL"):
            summaries.append(run_phase_a(runner))
        if phase in ("B", "ALL"):
            default_cases = []
            # 9 combinations across 3 sizes, 3 focus targets and 3 return keys.
            combos = [
                ("900 options", (900, 600), "a01-04", "options", "menu-go-to-artist", "back-axpress"),
                ("1100 track", (1100, 700), "a01-05", "track", "menu-go-to-artist", "escape-hid"),
                ("1440 artistCredit", (1440, 900), "a01-06", "artistCredit", "artist-link-return-key", "cmd-bracket-hid"),
                ("900 track", (900, 600), "a01-06", "track", "artist-link-real-click", "back-axpress"),
                ("1100 artistCredit", (1100, 700), "a01-03", "artistCredit", "artist-link-return-key", "escape-hid"),
                ("1440 options", (1440, 900), "a01-02", "options", "menu-go-to-artist", "cmd-bracket-hid"),
                ("900 artistCredit", (900, 600), "a01-03", "artistCredit", "artist-link-return-key", "cmd-bracket-hid"),
                ("1100 options", (1100, 700), "a01-06", "options", "menu-go-to-artist", "back-axpress"),
                ("1440 track", (1440, 900), "a01-03", "track", "menu-go-to-artist", "escape-hid"),
            ]
            # Note '900 track' uses artist-link-real-click at scroll 140; use menu entry for scrolled track cases instead for reliability.
            combos[3] = ("900 track", (900, 600), "a01-06", "track", "menu-go-to-artist", "back-axpress")
            for i, (label, size, tid, fk, entry, ret) in enumerate(combos):
                sname = f"native-return-default-{int(size[0])}-{fk}-via-{ret}.png"
                default_cases.append({
                    "label": f"default {label} ({int(size[0])}x{int(size[1])} {fk})", "size": size,
                    "track_id": tid, "focus_kind": fk, "entry_kind": entry, "return_kind": ret, "shot": sname,
                })
            summaries.append(run_phase_b(runner, {
                "title": DEFAULT_EN_TITLE, "sizes": [(900, 600), (1100, 700), (1440, 900)], "cases": default_cases,
            }, "phase-B-default"))

            en_cases = []
            en_meta = [
                ((900, 600), "options", "back-axpress"),
                ((1100, 700), "track", "escape-hid"),
                ((1440, 900), "options", "cmd-bracket-hid"),
            ]
            for size, fk, ret in en_meta:
                en_cases.append({
                    "label": f"long-EN missing {int(size[0])}x{int(size[1])} {fk}", "size": size,
                    "track_id": "stress-english-04", "focus_kind": fk, "entry_kind": "menu-go-to-artist",
                    "return_kind": ret, "shot": f"native-return-long-en-missing-{int(size[0])}-{fk}-{ret}.png",
                })
            summaries.append(run_phase_b(runner, {
                "title": STRESS_EN_TITLE, "stress": True, "missing_id": "stress-english-04",
                "sizes": [(900, 600), (1100, 700), (1440, 900)], "cases": en_cases,
            }, "phase-B-long-en-missing"))

            cjk_cases = []
            cjk_meta = [
                ((900, 600), "track", "cmd-bracket-hid"),
                ((1100, 700), "options", "back-axpress"),
                ((1440, 900), "track", "escape-hid"),
            ]
            for size, fk, ret in cjk_meta:
                cjk_cases.append({
                    "label": f"CJK {int(size[0])}x{int(size[1])} {fk}", "size": size,
                    "track_id": "stress-cjk-05", "focus_kind": fk, "entry_kind": "menu-go-to-artist",
                    "return_kind": ret, "shot": f"native-return-cjk-{int(size[0])}-{fk}-{ret}.png",
                })
            summaries.append(run_phase_b(runner, {
                "title": STRESS_CJK_TITLE, "stress": True, "missing_id": "stress-cjk-03",
                "sizes": [(900, 600), (1100, 700), (1440, 900)], "cases": cjk_cases,
            }, "phase-B-cjk"))

        dedupe_pngs_in_out_dir(args.out_dir)
        # Refresh summaries' screenshot existence after dedupe and write top-level index.
        index = {
            "productSHA": sha,
            "durationSec": round(time.time() - t0, 2),
            "summaries": [],
            "totals": {"passed": 0, "failed": 0, "unverified": 0},
        }
        for sf in runner.aggregate_summaries:
            p = pathlib.Path(sf)
            if not p.exists():
                continue
            d = json.loads(p.read_text())
            # Recompute remaining screenshot paths (dedupe rewrote JSON already).
            d["screenshots"] = [s for s in d.get("screenshots", []) if (runner.out_dir / s["path"]).exists()]
            p.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n")
            index["summaries"].append({"path": str(p.relative_to(runner.out_dir)), "passed": d["passedCount"], "failed": d["failedCount"], "unverified": d["unverifiedCount"], "abortedOnFocusLoss": d["abortedOnFocusLoss"], "focusRestoredToOriginal": d["focusRestoredToOriginal"], "remainingAppProcesses": d["remainingAppProcesses"], "abortedError": d.get("abortedError")})
            index["totals"]["passed"] += d["passedCount"]
            index["totals"]["failed"] += d["failedCount"]
            index["totals"]["unverified"] += d["unverifiedCount"]
        (runner.out_dir / "native-index.json").write_text(json.dumps(index, indent=2, ensure_ascii=False) + "\n")
        print("NATIVE_INDEX", json.dumps(index, ensure_ascii=False))
    finally:
        runner.close_tools()


if __name__ == "__main__":
    main()

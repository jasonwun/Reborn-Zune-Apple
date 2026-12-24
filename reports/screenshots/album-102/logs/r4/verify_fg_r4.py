import ctypes
import json
import os
import re
import subprocess
import sys
import time

sys.path.insert(0, "/tmp/album102-r3-tools")
import driver

ROOT = "/Users/yjd/orca/workspaces/Reborn-Zune-Apple/zune-album-102"
R4_LOGS = os.path.join(ROOT, "reports/screenshots/album-102/logs/r4")
PHASE = os.environ.get("R4_PHASE", "ALL")
if PHASE != "ALL":
    R4_LOGS_OUT = os.path.join(R4_LOGS, f"phase-{PHASE}")
    os.makedirs(R4_LOGS_OUT, exist_ok=True)
REPORTS = os.path.join(ROOT, "reports/screenshots/album-102")
os.makedirs(R4_LOGS, exist_ok=True)

APP_BIN = "/tmp/reborn-dd-album102-r4-v3/Build/Products/Debug/Reborn Zune.app/Contents/MacOS/Reborn Zune"
driver.APP_BIN = APP_BIN
assert os.path.isfile(APP_BIN), APP_BIN

PRODUCT_SHA = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
FONT_TTF = os.path.abspath(os.path.join(APP_BIN, "..", "..", "Resources", "RebornZuneCore_RebornZuneCore.bundle", "Contents", "Resources", "BarlowCondensed-Regular.ttf"))
assert os.path.isfile(FONT_TTF), FONT_TTF

CONTAINER_TMP = os.path.expanduser(f"~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/album102-r4-verify-{PHASE.lower()}")
MEDIA_DIR = os.path.expanduser("~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/album102-r3-verify/media")
assert os.path.isdir(MEDIA_DIR), MEDIA_DIR
os.makedirs(os.path.join(CONTAINER_TMP, "empty-lib"), exist_ok=True)
for name in os.listdir(CONTAINER_TMP):
    if name.startswith("store.sqlite"):
        os.remove(os.path.join(CONTAINER_TMP, name))

class CGPoint(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double)]
cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
cg.CGWarpMouseCursorPosition.argtypes = [CGPoint]
cg.CGEventGetLocation.restype = CGPoint
cg.CGEventCreate.restype = ctypes.c_void_p
cg.CGEventGetLocation.argtypes = [ctypes.c_void_p]
ev = cg.CGEventCreate(None)
cur = cg.CGEventGetLocation(ctypes.c_void_p(ev)) if ev else CGPoint(0, 0)
cursor_before = (cur.x, cur.y)
fm_before_info = driver.run_ax("frontmost", 0)
fm_before = fm_before_info.get("frontmostPid")

run_log = []
def note(msg):
    line = f"{time.strftime('%H:%M:%S')} {msg}"
    print(line, flush=True)
    run_log.append(line)

def inner(e):
    if not e: return None
    return {"x": round(e["x"] + 3, 2), "y": round(e["y"] + 3, 2),
            "w": round(e["w"] - 6, 2), "h": round(e["h"] - 6, 2),
            "bottom": round(e["y"] + e["h"] - 3, 2), "right": round(e["x"] + e["w"] - 3, 2)}

def rawf(e):
    if not e: return None
    return {"x": round(e["x"], 2), "y": round(e["y"], 2), "w": round(e["w"], 2), "h": round(e["h"], 2),
            "bottom": round(e["y"] + e["h"], 2), "right": round(e["x"] + e["w"], 2)}

KNOWN_MENU = ["Play Now", "Play Next", "Add to Queue", "Add to Playlist", "Go to Album", "Go to Artist", "Remove from Playlist"]

def menu_info(d):
    items = [e for e in d["elements"] if e.get("role") == "AXMenuItem" and e.get("text") in KNOWN_MENU]
    seen, ordered = set(), []
    for it in items:
        t = it["text"]
        if t not in seen:
            seen.add(t)
            ordered.append({"title": t, "enabled": it.get("enabled", True)})
    menus = [e for e in d["elements"] if e.get("role") == "AXMenu" and e.get("w", 0) > 0 and e.get("h", 0) > 0]
    highlighted = None
    for e in d["elements"]:
        if e.get("role") == "AXMenuItem" and (e.get("focused") or e.get("selected")) and e.get("text") in KNOWN_MENU:
            highlighted = e.get("text")
            break
    if not highlighted and (d.get("appFocused") or {}).get("role") == "AXMenuItem":
        highlighted = d["appFocused"].get("text")
    return {"menuRoles": len(menus), "open": len(items) > 0 or len(menus) > 0,
            "titles": [x["title"] for x in ordered], "enabled": [x["enabled"] for x in ordered],
            "highlighted": highlighted}

def transport_state(d):
    for e in d["elements"]:
        if e.get("identifier") == "mini-player-transport" and e.get("w", 0) > 0:
            t = e.get("text") or ""
            if t in ("Play", "Pause"):
                return t, e
    return None, None

def mini_title(d):
    h = d["window"]["h"]
    cands = [e for e in d["elements"] if e.get("role") == "AXButton" and not e.get("identifier")
             and 70 <= e.get("x", 0) <= 300 and h - 72 <= e.get("y", 0) <= h - 20]
    cands.sort(key=lambda e: e.get("x", 0))
    return cands[0].get("text") if cands else None

def album_rows(d):
    rows = [e for e in driver.row_elements(d) if e.get("w", 0) > 100 and e.get("h", 0) > 20]
    return sorted(rows, key=lambda r: r["y"])

def selected_album_ids(d):
    return [r["identifier"].replace("album-track-", "") for r in album_rows(d) if r.get("selected")]

def find_title_for_row(d, row_ident):
    tid = row_ident.replace("album-track-", "")
    return driver.find_el(d, f"album-track-title-{tid}")

def buttons_containing(d, x, y):
    out = []
    for e in d["elements"]:
        if e.get("role") == "AXButton" and e.get("w", 0) > 0:
            if e["x"] <= x <= e["x"] + e["w"] and e["y"] <= y <= e["y"] + e["h"]:
                out.append(e.get("identifier") or e.get("text") or "button")
    return out

def visible_album_rows(d):
    h = d["window"]["h"]
    return [r for r in album_rows(d) if inner(r)["y"] >= 0 and inner(r)["bottom"] <= h - 72 + 0.5 and abs(inner(r)["h"] - 56) < 1.0]

def focused_track_controls(d):
    ids = {e["identifier"] for e in d["elements"] if e.get("focused") and e.get("identifier", "").startswith(("album-track-title-", "album-song-options-"))}
    app_f = (d.get("appFocused") or {}).get("identifier")
    if app_f and app_f.startswith(("album-track-title-", "album-song-options-")):
        ids.add(app_f)
    return sorted(ids)

summary = {
    "productSHA": PRODUCT_SHA,
    "inputKind": "foreground synthetic HID via CGEvent to .cghidEventTap (simulated input, real AppKit/SwiftUI view & NSMenu tracking); AXPress only for menu item Go to Artist, Back button and Pivot navigation",
    "physicalHardwareInput": False,
    "audibleOutput": "silent WAV fixtures; playback transport and track title observed via AX, sound not claimed",
    "frontmostBefore": fm_before_info,
    "checks": [],
    "abortedOnFocusLoss": False,
}
details = {}
FOCUS_ABORT = []

def record(name, status, detail=None):
    if isinstance(status, bool): status = "passed" if status else "failed"
    summary["checks"].append({"name": name, "status": status, "ok": status == "passed", "detail": detail})
    note(f"{status.upper()} {name}" + (f" :: {json.dumps(detail, ensure_ascii=False)[:500]}" if detail is not None and status != "passed" else ""))

proc, logf, pid = None, None, None
start_wall = time.time()
lifecycle = []

def shot_window(name):
    d = driver.dump(pid)
    cg_id = d["window"].get("cgID")
    w, h = int(round(d["window"]["w"])), int(round(d["window"]["h"]))
    raw = f"/tmp/album102-r4-run/raw-{PHASE}.png"
    out = os.path.join(R4_LOGS, name) if PHASE == "ALL" else os.path.join(R4_LOGS_OUT, name)
    subprocess.run(["screencapture", "-x", "-o", "-l", str(cg_id), raw], check=True, capture_output=True)
    subprocess.run(["sips", "-z", str(h), str(w), raw, "--out", out], check=True, capture_output=True)
    return out

def ensure_ok():
    if FOCUS_ABORT: raise driver.FocusLostError("input aborted after prior focus loss")
    if time.time() - start_wall > 230: raise TimeoutError("foreground session budget exceeded; entering cleanup")

def resize_window(w, h):
    if driver.frontmost_pid() != pid:
        driver.activate_app(pid)
    driver.check_foreground(pid)
    driver.run_ax("set-size", pid, w, h)
    deadline = time.time() + 5
    while time.time() < deadline:
        inf = driver.run_ax("info", pid)
        if abs(inf["window"]["w"] - w) <= 1 and abs(inf["window"]["h"] - h) <= 1:
            break
        time.sleep(0.15)
    time.sleep(0.45)
    assert driver.frontmost_pid() == pid, f"frontmost lost during resize {w}x{h}"

def pause_player():
    d = driver.dump(pid)
    t, el = transport_state(d)
    if t == "Pause" and el:
        driver.click_fg(pid, el["x"] + el["w"] / 2, el["y"] + el["h"] / 2)
        time.sleep(0.35)
    d2 = driver.dump(pid)
    return transport_state(d2)[0]

def blank_point(d, row, ti):
    ri = inner(row)
    y = ti["y"] + ti["h"] / 2
    cands = [ti["right"] + 60, ti["right"] + 100, ri["x"] + ri["w"] * 0.55]
    for cand in cands:
        if cand < ri["right"] - 30 and buttons_containing(d, cand, y) == []:
            return cand
    raise AssertionError(f"no safe blank point on row {ri}")

def focus_title_real(d, row):
    ti = inner(find_title_for_row(d, row["identifier"]))
    driver.click_fg(pid, blank_point(d, row, ti), ti["y"] + ti["h"] / 2)
    time.sleep(0.3)
    tid = row["identifier"].replace("album-track-", "")
    expected = f"album-track-title-{tid}"
    for _ in range(4):
        d2 = driver.dump(pid)
        actual = (d2.get("appFocused") or {}).get("identifier")
        if actual == expected:
            return True, expected, d2
        driver.key_fg(pid, 48)
        time.sleep(0.2)
    return False, actual, driver.dump(pid)

def focus_options_real(d, row):
    ok_t, tid_f, d1 = focus_title_real(d, row)
    opt_id = "album-song-options-" + row["identifier"].replace("album-track-", "")
    actual = tid_f
    for _ in range(6):
        d2 = driver.dump(pid)
        actual = (d2.get("appFocused") or {}).get("identifier")
        if actual == opt_id:
            return True, opt_id, d2
        driver.key_fg(pid, 48)
        time.sleep(0.25)
    return False, actual, driver.dump(pid)

def esc_and_readback():
    driver.key_fg(pid, 53)
    time.sleep(0.55)
    d = driver.dump(pid)
    return d, menu_info(d)

try:
    pre = subprocess.run(["pgrep", "-f", "Reborn Zune.app/Contents/MacOS/Reborn Zune"], capture_output=True, text=True).stdout.split()
    assert not pre, f"leftover Reborn Zune process before launch: {pre}"

    env = dict(os.environ)
    env.update({
        "REBORN_ZUNE_DEBUG_DEMO_LIBRARY": "1",
        "REBORN_ZUNE_DEBUG_STORE": os.path.join(CONTAINER_TMP, "store.sqlite"),
        "REBORN_ZUNE_DEBUG_LIBRARY_FOLDER": os.path.join(CONTAINER_TMP, "empty-lib"),
        "REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY": MEDIA_DIR,
        "REBORN_ZUNE_DEBUG_PLAYLIST_FIXTURE": "1",
        "SWIFT_DETERMINISTIC_HASHING": "1",
        "REBORN_ZUNE_DEBUG_WINDOW_SIZE": "1440x900",
        "REBORN_ZUNE_DEBUG_INITIAL_ROUTE": "album:344fc12c7fdae46b8ba94ba7a59be6676432234672cc2ffcd7b92542efc2acd8",
    })
    logf = open(f"/tmp/album102-r4-run/app-stdout-{PHASE}.log", "ab")
    proc = subprocess.Popen([APP_BIN], env=env, stdout=logf, stderr=logf, start_new_session=True)
    pid = proc.pid
    deadline = time.time() + 20
    while time.time() < deadline:
        time.sleep(0.4)
        info = driver.run_ax("info", pid)
        if info.get("window", {}).get("w", 0) > 0 and "cgID" in info.get("window", {}):
            break
    time.sleep(1.2)
    driver.activate_app(pid)
    driver.check_foreground(pid)
    note(f"launched single isolated Demo pid={pid} frontmostBefore={fm_before} bundle={fm_before_info.get('frontmostBundle')}")
    resize_window(900, 600)

    if PHASE in ("A", "ALL"):
        # Block 1: Menu entry focus restoration via real menus and real Esc (no manual isOpen writes)
        try:
            ensure_ok()
            pause_player()
            d0 = driver.dump(pid)
            vrows = visible_album_rows(d0)
            assert len(vrows) >= 5, f"expected >=5 visible rows, got {len(vrows)}"
            row_t = vrows[2]
            t_id_short = row_t["identifier"].replace("album-track-", "")
            expected_title_id = f"album-track-title-{t_id_short}"
            ok_f, f_before, d1 = focus_title_real(d0, row_t)
            record("Menu focus precondition: row 3 title focused by real body click", ok_f, {"focusBefore": f_before, "expected": expected_title_id})
            driver.key_down_fg(pid, 109, "shift")
            time.sleep(0.45)
            dm = driver.dump(pid)
            mo = menu_info(dm)
            shot_path = shot_window("native-shiftf10-menu-open-900.png")
            t_menu = transport_state(dm)[0]
            dafter, mc = esc_and_readback()
            f_after = (dafter.get("appFocused") or {}).get("identifier")
            on_album_after = driver.find_el(dafter, "detail-back-button") is not None
            exp_titles = mo["titles"]
            exp_enabled = mo["enabled"]
            details["titleShiftF10"] = {"focusBefore": f_before, "menuOpen": mo["open"], "titles": exp_titles, "enabled": exp_enabled,
                                        "transportWithMenu": t_menu, "menuOpenAfterEsc": mc["open"], "menuRolesAfterEsc": mc["menuRoles"],
                                        "focusAfterEsc": f_after, "onAlbumAfterEsc": on_album_after, "screenshot": os.path.basename(shot_path)}
            record("Title Shift+F10 opens menu and Esc returns focus to the same title (not options)",
                   f_before == expected_title_id and mo["open"] and "Play Now" in exp_titles and "Remove from Playlist" not in exp_titles
                   and not mc["open"] and mc["menuRoles"] == 0 and f_after == expected_title_id and t_menu == "Play" and on_album_after,
                   details["titleShiftF10"])
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("Title Shift+F10 menu focus block", "failed", str(e))

        try:
            ensure_ok()
            pause_player()
            trials = []
            for idx in (0, 1, 3, 4):
                d = driver.dump(pid)
                vr = visible_album_rows(d)[idx]
                expected_tid = f"album-track-title-{vr['identifier'].replace('album-track-', '')}"
                okf, fb, _ = focus_title_real(d, vr)
                driver.key_down_fg(pid, 109, "shift")
                time.sleep(0.4)
                mo_t = menu_info(driver.dump(pid))
                dafter_t, mc_t = esc_and_readback()
                fa_t = (dafter_t.get("appFocused") or {}).get("identifier")
                trials.append({"rowIndex": idx, "expected": expected_tid, "focusBefore": fb, "menuOpened": mo_t["open"], "menuClosedAfterEsc": not mc_t["open"], "focusAfterEsc": fa_t, "ok": okf and mo_t["open"] and not mc_t["open"] and fa_t == expected_tid})
            details["shiftF10MultiRowTrials"] = trials
            record("Shift+F10 on 4 different titles each Esc-restores that exact title focus",
                   all(t["ok"] for t in trials), trials if not all(t["ok"] for t in trials) else {"count": len(trials), "focusIds": [t["focusAfterEsc"] for t in trials]})
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("Multi-row Shift+F10 block", "failed", str(e))

        try:
            ensure_ok()
            pause_player()
            d = driver.dump(pid)
            vrows = visible_album_rows(d)
            row_o = vrows[4]
            opt_id = "album-song-options-" + row_o["identifier"].replace("album-track-", "")
            ok_fo, fb_o, _ = focus_options_real(d, row_o)
            record("Options precondition: options focused via real click + Tab", ok_fo and fb_o == opt_id, {"focusBefore": fb_o, "expected": opt_id})

            driver.key_down_fg(pid, 36)
            time.sleep(0.45)
            m_ret = menu_info(driver.dump(pid))
            d_after_r, m_after_r = esc_and_readback()
            f_after_r = (d_after_r.get("appFocused") or {}).get("identifier")
            t_after_r = transport_state(d_after_r)[0]

            # options Shift+F10 on focused options -> Esc -> options
            ok_fo2, fb_o2, _ = focus_options_real(driver.dump(pid), row_o)
            driver.key_down_fg(pid, 109, "shift")
            time.sleep(0.45)
            m_sf_o = menu_info(driver.dump(pid))
            d_after_s, m_after_s = esc_and_readback()
            f_after_s = (d_after_s.get("appFocused") or {}).get("identifier")
            details["optionsFocusReturn"] = {
                "return": {"focusBefore": fb_o, "menuOpen": m_ret["open"], "titles": m_ret["titles"], "menuOpenAfterEsc": m_after_r["open"], "focusAfterEsc": f_after_r},
                "shiftF10": {"focusBefore": fb_o2, "menuOpen": m_sf_o["open"], "menuOpenAfterEsc": m_after_s["open"], "focusAfterEsc": f_after_s},
            }
            record("options Return and options Shift+F10 menus both restore focus to options itself on Esc",
                   ok_fo and m_ret["open"] and not m_after_r["open"] and f_after_r == opt_id and t_after_r == "Play"
                   and m_sf_o["open"] and not m_after_s["open"] and f_after_s == opt_id and ok_fo2,
                   details["optionsFocusReturn"])
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("Options Return/Shift+F10 focus block", "failed", str(e))

        try:
            ensure_ok()
            pause_player()
            d = driver.dump(pid)
            vrows = visible_album_rows(d)
            id0 = vrows[0]["identifier"].replace("album-track-", "")
            id1 = vrows[1]["identifier"].replace("album-track-", "")
            id2 = vrows[2]["identifier"].replace("album-track-", "")

            # Right-click row 2 title while row 1 title focused
            focus_title_real(d, vrows[0])
            d_pre = driver.dump(pid)
            fb_rc1 = (d_pre.get("appFocused") or {}).get("identifier")
            t1 = inner(find_title_for_row(d_pre, vrows[1]["identifier"]))
            driver.right_click_fg(pid, t1["x"] + 12, t1["y"] + t1["h"] / 2)
            time.sleep(0.45)
            mo1 = menu_info(driver.dump(pid))
            d_a1, ma1 = esc_and_readback()
            fa1 = (d_a1.get("appFocused") or {}).get("identifier")
            on_alb1 = driver.find_el(d_a1, "detail-back-button") is not None

            # Right-click row 3 blank while row 1 title focused
            d_b0 = driver.dump(pid)
            r0_b = [r for r in visible_album_rows(d_b0) if r["identifier"].endswith(id0)][0]
            focus_title_real(d_b0, r0_b)
            d_pre2 = driver.dump(pid)
            r2_b = [r for r in visible_album_rows(d_pre2) if r["identifier"].endswith(id2)][0]
            t2 = inner(find_title_for_row(d_pre2, r2_b["identifier"]))
            bp = blank_point(d_pre2, r2_b, t2)
            by = t2["y"] + t2["h"] / 2
            driver.right_click_fg(pid, bp, by)
            time.sleep(0.45)
            mo2 = menu_info(driver.dump(pid))
            d_a2, ma2 = esc_and_readback()
            fa2 = (d_a2.get("appFocused") or {}).get("identifier")

            # Right-click row 2 options button after selecting row 2 via blank click so options visible
            d_sel = driver.dump(pid)
            r1_sel = [r for r in visible_album_rows(d_sel) if r["identifier"].endswith(id1)][0]
            t1_sel = inner(find_title_for_row(d_sel, r1_sel["identifier"]))
            driver.click_fg(pid, blank_point(d_sel, r1_sel, t1_sel), t1_sel["y"] + 13)
            time.sleep(0.3)
            d_o3 = driver.dump(pid)
            opt_el = driver.find_el(d_o3, f"album-song-options-{id1}")
            oi = inner(opt_el)
            ox, oy = oi["x"] + oi["w"] / 2, oi["y"] + oi["h"] / 2
            driver.right_click_fg(pid, ox, oy)
            time.sleep(0.45)
            mo3 = menu_info(driver.dump(pid))
            shot_o3 = shot_window("native-rightclick-options-menu-900.png")
            d_a3, ma3 = esc_and_readback()
            fa3 = (d_a3.get("appFocused") or {}).get("identifier")
            expected_opt1 = f"album-song-options-{id1}"

            details["rightClickEntries"] = {
                "title": {"focusBefore": fb_rc1, "open": mo1["open"], "titles": mo1["titles"], "focusAfterEsc": fa1, "expected": f"album-track-title-{id1}"},
                "blank": {"point": [bp, by], "open": mo2["open"], "titles": mo2["titles"], "focusAfterEsc": fa2, "expected": f"album-track-title-{id2}"},
                "optionsButton": {"point": [ox, oy], "buttonsAtPoint": buttons_containing(d_o3, ox, oy), "open": mo3["open"], "titles": mo3["titles"], "focusAfterEsc": fa3, "expected": expected_opt1, "screenshot": os.path.basename(shot_o3)},
            }
            same_items = mo1["titles"] == exp_titles and mo2["titles"] == exp_titles and mo3["titles"] == exp_titles
            record("Right-click on title, row blank, and options button opens same menu and Esc restores entry focus",
                   mo1["open"] and not ma1["open"] and fa1 == f"album-track-title-{id1}" and on_alb1
                   and mo2["open"] and not ma2["open"] and fa2 == f"album-track-title-{id2}"
                   and mo3["open"] and not ma3["open"] and fa3 == expected_opt1 and same_items
                   and transport_state(d_a3)[0] == "Play",
                   details["rightClickEntries"])
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("Right-click entry focus block", "failed", str(e))


    if PHASE in ("C", "ALL"):
        # Arrows + Return and duration fixed
        try:
            ensure_ok()
            pause_player()
            d = driver.dump(pid)
            vrows = visible_album_rows(d)
            row_a = vrows[0]
            t_a = inner(find_title_for_row(d, row_a["identifier"]))
            title_id_a = "album-track-title-" + row_a["identifier"].replace("album-track-", "")
            focus_title_real(d, row_a)
            def dur_x(dd):
                ry = inner(find_title_for_row(dd, row_a["identifier"]))["y"]
                cands = [e for e in dd["elements"] if e.get("role") == "AXStaticText" and re.match(r"^\d+:\d\d$", e.get("value") or "") and ry - 4 <= e["y"] <= ry + 50 and e["x"] > 500]
                return round(cands[0]["x"], 2) if cands else None
            dur0 = dur_x(driver.dump(pid))
            driver.key_down_fg(pid, 109, "shift")
            time.sleep(0.45)
            m0 = menu_info(driver.dump(pid))
            dur_m = dur_x(driver.dump(pid))
            driver.key_fg(pid, 125)
            m1 = menu_info(driver.dump(pid))
            driver.key_fg(pid, 125)
            m2 = menu_info(driver.dump(pid))
            driver.key_fg(pid, 36)
            time.sleep(0.6)
            dafter = driver.dump(pid)
            mafter = menu_info(dafter)
            dur_after = dur_x(dafter)
            f_after = (dafter.get("appFocused") or {}).get("identifier")
            details["arrowsReturn"] = {"initialHighlight": m0["highlighted"], "afterDown1": m1["highlighted"], "afterDown2": m2["highlighted"],
                                       "menuOpenAfterReturn": mafter["open"], "transportAfter": transport_state(dafter)[0],
                                       "focusAfter": f_after, "expectedFocus": title_id_a, "durX": [dur0, dur_m, dur_after]}
            record("Menu arrows highlight items, Return on Add to Queue runs without playing and restores title focus; duration fixed",
                   m1["highlighted"] == "Play Next" and m2["highlighted"] == "Add to Queue" and not mafter["open"]
                   and transport_state(dafter)[0] == "Play" and f_after == title_id_a and dur0 is not None and dur0 == dur_m == dur_after,
                   details["arrowsReturn"])
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("Arrows/Return menu block", "failed", str(e))

        # AC3 affected hit-box spot re-verification
        try:
            ensure_ok()
            pause_player()
            d = driver.dump(pid)
            vrows = visible_album_rows(d)
            # choose row with shortest title advance among first 3
            cands = []
            for r in vrows[:3]:
                te = find_title_for_row(d, r["identifier"])
                txt = (te.get("text") or "").removeprefix("Play ") if te else ""
                ti = inner(te)
                fw = driver.run_ax("measure-text", pid, FONT_TTF, txt, 24).get("width", 9999)
                cands.append((fw, r, ti, txt))
            cands.sort(key=lambda z: z[0])
            fw, r_short, ti_s, txt_short = cands[0]
            rid_s = r_short["identifier"].replace("album-track-", "")
            hug_ok = ti_s["w"] <= fw + 2.0 and abs(ti_s["h"] - 26) < 1.0
            driver.click_fg(pid, ti_s["x"] + min(10, ti_s["w"] / 3), ti_s["y"] + ti_s["h"] / 2)
            time.sleep(0.45)
            dp = driver.dump(pid)
            played_ok = transport_state(dp)[0] == "Pause" and mini_title(dp) == txt_short and rid_s in selected_album_ids(dp)
            pause_player()
            row_blank_results = []
            for kind in ("rightBlank", "number", "gap"):
                dd = driver.dump(pid)
                rr = [r for r in visible_album_rows(dd) if r["identifier"] == r_short["identifier"]][0]
                tt = inner(find_title_for_row(dd, rr["identifier"]))
                y = tt["y"] + tt["h"] / 2
                x = blank_point(dd, rr, tt) if kind == "rightBlank" else (inner(rr)["x"] + 14 if kind == "number" else inner(rr)["x"] + 34)
                driver.click_fg(pid, x, y)
                time.sleep(0.3)
                da = driver.dump(pid)
                ok_c = transport_state(da)[0] == "Play" and selected_album_ids(da) == [rid_s] and not menu_info(da)["open"]
                row_blank_results.append({"kind": kind, "point": [x, y], "selected": selected_album_ids(da), "transport": transport_state(da)[0], "ok": ok_c})
            details["ac3Spot"] = {"shortTitle": txt_short, "advanceW": fw, "titleInnerW": ti_s["w"], "titleH": ti_s["h"], "hugOk": hug_ok, "insidePlayed": played_ok, "blanks": row_blank_results}
            record("AC3 short title hugs text rect, inside click plays, same-y blank/number/gap select with zero playback",
                   hug_ok and played_ok and all(x["ok"] for x in row_blank_results), details["ac3Spot"])
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("AC3 spot re-verification block", "failed", str(e))



    if PHASE in ("B", "ALL"):
        # AC2 7-size boundary set (re-verified on product SHA)
        try:
            ensure_ok()
            ac2_specs = [
                ("1000x800", 1000, 800, 19, 36, 100, False),
                ("1279x799", 1279, 799, 19, 36, 100, True),
                ("1279x800", 1279, 800, 19, 36, 100, False),
                ("1280x799", 1280, 799, 21, 36, 100, True),
                ("1280x800", 1280, 800, 21, 44, 110, False),
                ("1440x700", 1440, 700, 21, 36, 100, True),
                ("1440x800", 1440, 800, 21, 44, 110, False),
            ]
            expected_inner_w = {19: (45.0, 84.5), 21: (49.5, 93.5)}
            boundary_entries = []
            for label, w, h, exp_font, exp_h, exp_pw, exp_compact in ac2_specs:
                ensure_ok()
                resize_window(w, h)
                d = driver.dump(pid)
                assert driver.frontmost_pid() == pid
                ids = ["album-play-button", "album-shuffle-button", "album-add-queue-button", "album-add-to-playlist-button"]
                els = {k: driver.find_el(d, i) for k, i in zip(["play", "shuffle", "queue", "playlist"], ids)}
                act = {k: {"raw": rawf(e), "inner": (rawf(e) if k == "playlist" else inner(e))} for k, e in els.items()}
                rows = album_rows(d)
                r_inner = [inner(r) for r in rows]
                artist = inner(driver.find_el(d, "album-artist-button"))
                pl = act["playlist"]["inner"]
                sh_w, q_w = act["shuffle"]["inner"]["w"], act["queue"]["inner"]["w"]
                exp_sh, exp_q = expected_inner_w[exp_font]
                errors = []
                if pl["h"] != exp_h: errors.append(f"playlist h={pl['h']} expected {exp_h}")
                if pl["w"] != exp_pw: errors.append(f"playlist w={pl['w']} expected {exp_pw}")
                for k in ("play", "shuffle", "queue"):
                    if abs(act[k]["inner"]["h"] - exp_h) > 0.6: errors.append(f"{k} inner h={act[k]['inner']['h']} expected {exp_h}")
                if abs(sh_w - exp_sh) > 1.5: errors.append(f"shuffle w={sh_w} expected ~{exp_sh}")
                if abs(q_w - exp_q) > 1.5: errors.append(f"queue w={q_w} expected ~{exp_q}")
                order = [act["play"]["inner"], act["shuffle"]["inner"], act["queue"]["inner"], pl]
                for i in range(3):
                    if order[i]["right"] > order[i + 1]["x"] + 0.5: errors.append(f"overlap action {i}-{i+1}")
                first_top = r_inner[0]["y"] if r_inner else -1
                fifth_bottom = r_inner[4]["bottom"] if len(r_inner) >= 5 else -1
                if exp_compact:
                    if abs(first_top - (h - 352)) > 1.0: errors.append(f"first top {first_top} expected {h-352}")
                    if abs(fifth_bottom - (h - 72)) > 1.0: errors.append(f"fifth bottom {fifth_bottom} expected {h-72}")
                if pl["bottom"] > first_top + 0.5: errors.append("playlist overlaps first row")
                artist_x = artist["x"] if artist else -1
                expected_right_x = (56 if w >= 1280 else 40) + (144 if exp_compact else 288) + (24 if exp_compact else 32)
                if abs(artist_x - expected_right_x) > 1.0: errors.append(f"artist x {artist_x} expected {expected_right_x}")
                nav_i = inner(driver.find_el(d, "detail-back-button"))
                entry = {"label": label, "size": [w, h], "windowMeasured": {"w": d["window"]["w"], "h": d["window"]["h"]},
                         "isCompactExpected": exp_compact, "expectedSecondaryFont": exp_font, "measuredShuffleInnerW": sh_w,
                         "measuredQueueInnerW": q_w, "expectedActionHeight": exp_h, "expectedPlaylistWidth": exp_pw,
                         "actions": act, "artistInnerX": artist_x, "expectedRightColumnX": expected_right_x,
                         "firstRowInnerY": first_top, "fifthRowInnerBottom": fifth_bottom, "backInnerBottom": nav_i["bottom"],
                         "errors": errors, "ok": not errors}
                boundary_entries.append(entry)
                record(f"AC2 native boundary {label} ({exp_font}/{exp_h}/{exp_pw})", not errors, entry if errors else {"firstTop": first_top, "fifthBottom": fifth_bottom, "shuffleW": sh_w, "queueW": q_w})
                if label == "1440x700": shot_window(os.path.relpath(os.path.join(REPORTS, "album-compact-wide-1440x700.png"), R4_LOGS))
                if label == "1280x799": shot_window(os.path.relpath(os.path.join(REPORTS, "album-compact-wide-1280x799.png"), R4_LOGS))
                if label == "1000x800": shot_window(os.path.relpath(os.path.join(REPORTS, "album-actions-1000x800.png"), R4_LOGS))
            json.dump(boundary_entries, open(os.path.join(R4_LOGS_OUT if PHASE != "ALL" else R4_LOGS, "action-plan-boundaries.json"), "w"), indent=2, ensure_ascii=False)
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("AC2 boundary block", "failed", str(e))

        # Three-size return from Artist focus & scroll (foreground re-verification superseding f9eb050 reused logs)
        for w, h in [(900, 600), (1100, 700), (1440, 900)]:
            try:
                ensure_ok()
                resize_window(w, h)
                # ensure on Album page: back button may exist on Artist too; check album-play-button present
                dd = driver.dump(pid)
                if not driver.find_el(dd, "album-play-button"):
                    for _ in range(3):
                        driver.press_id(pid, "detail-back-button")
                        time.sleep(0.8)
                        if driver.find_el(driver.dump(pid), "album-play-button"): break
                # scroll down via scroll-visible-id on a later row
                d0 = driver.dump(pid)
                rows0 = sorted(album_rows(d0), key=lambda r: r["y"])
                later = rows0[min(7, len(rows0) - 1)]
                driver.check_foreground(pid)
                driver.run_ax("scroll-visible-id", pid, later["identifier"])
                time.sleep(0.6)
                ds = driver.dump(pid)
                sb_before = driver.scrollbar_value(ds)
                T = 120 if w < 1000 else 148
                vis = [r for r in sorted(album_rows(ds), key=lambda r: r["y"]) if inner(r)["y"] >= T - 1]
                trow = vis[1] if len(vis) > 1 else (vis[0] if vis else rows0[0])
                focus_title_real(ds, trow)
                ok_fo, f_before_opt, dm_focus = focus_options_real(driver.dump(pid), trow)
                opt_id = "album-song-options-" + trow["identifier"].replace("album-track-", "")
                focus_before_leave = focused_track_controls(dm_focus)
                sb_before = driver.scrollbar_value(dm_focus)
                sel_before = [e["identifier"] for e in driver.row_elements(dm_focus) if e.get("selected")]
                rows_before = [(r["identifier"], round(inner(r)["y"], 2)) for r in sorted(album_rows(dm_focus), key=lambda r: r["y"])]

                driver.key_down_fg(pid, 36)  # real Return on focused options opens menu
                time.sleep(0.45)
                dm_menu = driver.dump(pid)
                m_open = menu_info(dm_menu)
                menu_items_before = [{"text": t, "enabled": en} for t, en in zip(m_open["titles"], m_open["enabled"])]
                # Choose Go to Artist via AXPress menu item (documented input kind)
                driver.check_foreground(pid)
                pm = driver.run_ax("press-menu-item", pid, "Go to Artist")
                time.sleep(1.3)
                da = driver.dump(pid)
                on_artist = driver.find_el(da, "album-cover") is None and (driver.find_el(da, "detail-back-button") or {}).get("help", "").startswith("Back to album")
                driver.press_id(pid, "detail-back-button")
                time.sleep(1.4)
                dr = driver.dump(pid)
                back_on_album = driver.find_el(dr, "album-cover") is not None
                focus_after_return = focused_track_controls(dr)
                app_focus_after = (dr.get("appFocused") or {}).get("identifier")
                sb_after = driver.scrollbar_value(dr)
                rows_after = [(r["identifier"], round(inner(r)["y"], 2)) for r in sorted(album_rows(dr), key=lambda r: r["y"])]
                rows_match = len(rows_before) > 0 and rows_before[:6] == rows_after[:6]
                sb_match = sb_before is not None and sb_after is not None and abs(sb_before - sb_after) < 1e-6 and sb_before > 0
                common_focus = sorted(set(focus_before_leave) & set(focus_after_return))
                btns = [e for e in dr["elements"] if e.get("role") == "AXButton" and (e.get("text") or "").upper() == "DISMISS"]
                if btns:
                    driver.click_fg(pid, btns[0]["x"] + btns[0]["w"] / 2, btns[0]["y"] + btns[0]["h"] / 2)
                    time.sleep(0.5)
                dclean = driver.dump(pid)
                banner_gone = not any(e.get("role") == "AXButton" and (e.get("text") or "").upper() == "DISMISS" for e in dclean["elements"])
                sb_clean = driver.scrollbar_value(dclean)
                scroll_still_same = sb_clean is not None and sb_before is not None and abs(sb_clean - sb_before) < 1e-6
                ok = bool(back_on_album and rows_match and sb_match and len(common_focus) > 0 and banner_gone and scroll_still_same)
                before_bundle = {"window": dm_focus["window"], "size": [w, h], "targetRowIdentifier": trow["identifier"],
                                 "optionsElement": opt_id, "optionsFocusedBeforeOpen": f_before_opt, "appFocusedBeforeOpen": (dm_focus.get("appFocused") or {}).get("identifier"),
                                 "scrollBarValue": sb_before, "selectedIdentifiers": sel_before, "focusedTrackControlsBeforeLeave": focus_before_leave,
                                 "rowFrames": rows_before, "menuItemsSeen": menu_items_before, "menuOpenBeforeArtist": m_open["open"]}
                after_bundle = {"window": dr["window"], "size": [w, h], "onArtistVisited": on_artist, "pressMenuItemOK": pm.get("ok"),
                                "backOnAlbum": back_on_album, "appFocusedAfterReturnBeforeToastDismiss": app_focus_after,
                                "focusedTrackControlsAfterReturnBeforeToastDismiss": focus_after_return,
                                "commonRestoredFocusIdentifiers": common_focus, "scrollBarValueBefore": sb_before,
                                "scrollBarValueReturned": sb_after, "scrollBarValueAfterToastDismiss": sb_clean,
                                "rowFramesReturned": rows_after, "rowsMatch": rows_match, "scrollMatch": sb_match,
                                "focusMatch": len(common_focus) > 0, "bannerGoneInScreenshot": banner_gone, "ok": ok,
                                "inputNote": "Foreground isolated single instance: real body click + real Tab to options, real Return opens menu, AXPress on Go to Artist item, AXPress on Back button; focus and scroll read via AX after settle before any toast dismissal."}
                json.dump(before_bundle, open(os.path.join(R4_LOGS_OUT if PHASE != "ALL" else R4_LOGS, f"focus-{w}-before.json"), "w"), indent=2, sort_keys=True, ensure_ascii=False)
                json.dump(after_bundle, open(os.path.join(R4_LOGS_OUT if PHASE != "ALL" else R4_LOGS, f"focus-{w}-returned.json"), "w"), indent=2, sort_keys=True, ensure_ascii=False)
                # Fresh screenshot to logs/r4 (top-level PNG set preserved/reused; r4 path explicit)
                cg_id = dclean["window"].get("cgID")
                raw = f"/tmp/album102-r4-run/raw-{PHASE}.png"
                out_png = os.path.join(R4_LOGS_OUT if PHASE != "ALL" else R4_LOGS, f"scroll-focus-{w}.png")
                subprocess.run(["screencapture", "-x", "-o", "-l", str(cg_id), raw], check=True, capture_output=True)
                subprocess.run(["sips", "-z", str(int(round(dclean["window"]["h"]))), str(int(round(dclean["window"]["w"]))), raw, "--out", out_png], check=True, capture_output=True)
                record(f"Three-size Artist return restores row focus and scroll at {w}x{h} (new on {PRODUCT_SHA[:7]})", ok,
                       {"ok": ok, "focusBefore": focus_before_leave, "focusAfter": focus_after_return, "commonFocus": common_focus, "sb": [sb_before, sb_after, sb_clean], "rowsMatch": rows_match, "onArtistVisited": on_artist})
            except Exception as e:
                record(f"Three-size Artist return {w}x{h}", "failed", str(e))

        # Shared Artist and Playlist regression (multi-select, Artist title Shift+F10, Playlist Option+Down reorder; NO drag retries)
        try:
            ensure_ok()
            resize_window(1100, 700)
            dd = driver.dump(pid)
            if not driver.find_el(dd, "album-play-button"):
                driver.press_id(pid, "detail-back-button")
                time.sleep(0.9)
            dd = driver.dump(pid)
            ab = driver.find_el(dd, "album-artist-button")
            ai = inner(ab)
            driver.click_fg(pid, ai["x"] + 20, ai["y"] + ai["h"] / 2)
            time.sleep(1.2)
            d = driver.dump(pid)
            atitles = sorted([e for e in d["elements"] if e.get("identifier", "").startswith("artist-track-title-") and e.get("w", 0) > 0], key=lambda e: e["y"])
            assert len(atitles) >= 2, f"artist titles {len(atitles)}"
            pause_player()
            d = driver.dump(pid)
            atitles = sorted([e for e in d["elements"] if e.get("identifier", "").startswith("artist-track-title-") and e.get("w", 0) > 0], key=lambda e: e["y"])
            ta, tb = inner(atitles[0]), inner(atitles[1])
            p1, p2 = (ta["x"] - 8, ta["y"] + ta["h"] / 2), (tb["x"] - 8, tb["y"] + tb["h"] / 2)
            if buttons_containing(d, p1[0], p1[1]): p1 = (ta["x"] - 12, ta["y"] + ta["h"] / 2)
            if buttons_containing(d, p2[0], p2[1]): p2 = (tb["x"] - 12, tb["y"] + tb["h"] / 2)
            driver.click_fg(pid, p1[0], p1[1], flags="cmd")
            time.sleep(0.25)
            driver.click_fg(pid, p2[0], p2[1], flags="cmd")
            time.sleep(0.35)
            d2 = driver.dump(pid)
            sel_els = [e for e in d2["elements"] if e.get("selected") and e.get("w", 0) > 100 and 30 <= e.get("h", 0) <= 80]
            sel_cnt = len(sel_els)
            t_art = transport_state(d2)[0]
            # Artist title Shift+F10 regression (rowMenuHandler nil fallback -> options menu still opens)
            arow = [r for r in album_rows(d2)]
            # Focus first artist title via real click on non-title gap/number of first row then Shift+F10
            t0 = inner(atitles[0])
            artist_title_id = atitles[0]["identifier"]
            # Focus title by clicking left of title then Tab if needed
            driver.click_fg(pid, p1[0], p1[1])
            time.sleep(0.25)
            for _ in range(4):
                if (driver.dump(pid).get("appFocused") or {}).get("identifier") == artist_title_id: break
                driver.key_fg(pid, 48)
                time.sleep(0.2)
            f_before_ashift = (driver.dump(pid).get("appFocused") or {}).get("identifier")
            driver.key_down_fg(pid, 109, "shift")
            time.sleep(0.45)
            ma = menu_info(driver.dump(pid))
            da_after, maa = esc_and_readback()
            details["artistRegression"] = {"selectedCount": sel_cnt, "transportMulti": t_art, "focusBeforeShiftF10": f_before_ashift, "menuOpenOnShiftF10": ma["open"], "menuTitles": ma["titles"], "menuOpenAfterEsc": maa["open"]}
            record("Artist row modifier multi-select and Artist title Shift+F10 menu regression",
                   sel_cnt >= 2 and t_art == "Play" and ma["open"] and "Play Now" in ma["titles"] and not maa["open"],
                   details["artistRegression"])
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("Artist regression block", "failed", str(e))

        try:
            ensure_ok()
            driver.press_id(pid, "pivot-playlists")
            time.sleep(1.2)
            d = driver.dump(pid)
            fc = [e for e in d["elements"] if e.get("w", 0) > 0 and "four covers" in ((e.get("text") or "") + (e.get("label") or "")) and e.get("role") == "AXButton"]
            assert fc, "four covers playlist not found"
            driver.click_fg(pid, fc[0]["x"] + min(30, fc[0]["w"] / 2), fc[0]["y"] + min(15, fc[0]["h"] / 2))
            time.sleep(1.2)
            d = driver.dump(pid)
            pl_rows = sorted([e for e in d["elements"] if e.get("identifier", "").startswith("playlist-entry-") and e.get("w", 0) > 200], key=lambda r: r["y"])
            pl_titles = sorted([e for e in d["elements"] if e.get("identifier", "").startswith("playlist-track-title-") and e.get("w", 0) > 0], key=lambda z: z["y"])
            assert len(pl_rows) >= 3 and len(pl_titles) >= 3, f"playlist rows {len(pl_rows)} titles {len(pl_titles)}"
            pause_player()
            d = driver.dump(pid)
            pl_rows = sorted([e for e in d["elements"] if e.get("identifier", "").startswith("playlist-entry-") and e.get("w", 0) > 200], key=lambda r: r["y"])
            pl_titles = sorted([e for e in d["elements"] if e.get("identifier", "").startswith("playlist-track-title-") and e.get("w", 0) > 0], key=lambda z: z["y"])
            t0p, t1p = inner(pl_titles[0]), inner(pl_titles[1])
            r0, r1 = inner(pl_rows[0]), inner(pl_rows[1])
            q0 = (max(r0["x"] + 8, t0p["x"] - 8), t0p["y"] + 12)
            q1 = (max(r1["x"] + 8, t1p["x"] - 8), t1p["y"] + 12)
            driver.click_fg(pid, q0[0], q0[1])
            time.sleep(0.25)
            driver.click_fg(pid, q1[0], q1[1], flags="cmd")
            time.sleep(0.3)
            d2 = driver.dump(pid)
            sel_p = [e["identifier"] for e in d2["elements"] if e.get("identifier", "").startswith("playlist-entry-") and e.get("selected")]
            # Re-focus row 0 for Option+Down
            driver.click_fg(pid, q0[0], q0[1])
            time.sleep(0.25)
            f_before_opt = (driver.dump(pid).get("appFocused") or {}).get("identifier")
            titles_before_opt = [el.get("text") or el.get("label") for el in pl_titles]
            driver.key_fg(pid, 125, flags="opt")
            time.sleep(0.7)
            d3 = driver.dump(pid)
            titles_after_opt = [el.get("text") or el.get("label") for el in sorted([el for el in d3["elements"] if el.get("identifier", "").startswith("playlist-track-title-") and el.get("w", 0) > 0], key=lambda z: z["y"])]
            record("Playlist multi-select and Option+Down keyboard reorder regression (drag not retried)",
                   len(sel_p) >= 2 and titles_before_opt[:4] != titles_after_opt[:4],
                   {"selected": sel_p, "focusBeforeOptDown": f_before_opt, "before": titles_before_opt[:4], "after": titles_after_opt[:4]})
            record("Playlist native drag-to-reorder regression", "unverified",
                   {"reason": "Retained from prior rounds: two synthetic HID drag strategies already failed to trigger SwiftUI .draggable and stopped per standards; task explicitly forbids repeating ineffective drag strategies. Unit drop/move tests green and keyboard Option+Down verified above."})
        except driver.FocusLostError as e:
            FOCUS_ABORT.append(str(e))
            raise
        except Exception as e:
            record("Playlist regression block", "failed", str(e))


except driver.FocusLostError as e:
    summary["abortedOnFocusLoss"] = True
    summary["focusLossError"] = str(e)
    summary["checks"].append({"name": "Foreground focus-loss guard triggered; input stopped immediately", "status": "failed", "ok": False, "detail": str(e)})
    note(f"FOCUS LOSS ABORT: {e}")
except TimeoutError as e:
    summary["abortedOnTimeBudget"] = True
    summary["checks"].append({"name": "Foreground time budget guard triggered; cleanup entered", "status": "failed", "ok": False, "detail": str(e)})
    note(f"TIME BUDGET ABORT: {e}")
except Exception as e:
    import traceback
    summary["scriptError"] = str(e)
    summary["traceback"] = traceback.format_exc()
    record("Script exception before completion", "failed", {"error": str(e), "trace": traceback.format_exc()[-1500:]})
finally:
    if proc is not None:
        try:
            proc.terminate()
            proc.wait(timeout=8)
        except Exception:
            try: proc.kill(); proc.wait(timeout=5)
            except Exception: pass
    time.sleep(0.5)
    if logf is not None:
        try: logf.close()
        except Exception: pass
    rem = subprocess.run(["pgrep", "-f", "Reborn Zune.app/Contents/MacOS/Reborn Zune"], capture_output=True, text=True).stdout.split()
    summary["remainingAppProcesses"] = rem
    target_restore_pid = None
    b = fm_before_info.get("frontmostBundle") or ""
    if b:
        subprocess.run(["open", "-b", b], capture_output=True)
    # Find live PID of original bundle, or Orca if original was bundleless CLI
    live_pids = []
    if b:
        for pid_str in subprocess.run(["ps", "-axo", "pid,comm"], capture_output=True, text=True).stdout.splitlines()[1:]:
            parts = pid_str.strip().split(None, 1)
            if len(parts) == 2 and parts[0].isdigit() and parts[1].startswith("/") and b in parts[1]:
                live_pids.append(int(parts[0]))
    if not live_pids and fm_before and subprocess.run(["ps", "-p", str(fm_before)], capture_output=True).returncode == 0:
        target_restore_pid = fm_before
    elif live_pids:
        target_restore_pid = live_pids[0]
    # Prefer activating Orca window via axhelper activate if target has no window or failed
    res_act = driver.run_ax("activate", target_restore_pid) if target_restore_pid else {"ok": False}
    if not res_act.get("ok"):
        orca_pids = subprocess.run(["pgrep", "-f", "Orca.app/Contents/MacOS/Orca"], capture_output=True, text=True).stdout.split()
        if orca_pids:
            driver.run_ax("activate", int(orca_pids[0]))
            target_restore_pid = int(orca_pids[0])
    cg.CGWarpMouseCursorPosition(CGPoint(cursor_before[0], cursor_before[1]))
    time.sleep(0.6)
    summary["focusPauses"] = driver.focus_pauses
    summary["focusPauseCount"] = len(driver.focus_pauses)
    summary["frontmostAfterRestore"] = driver.run_ax("frontmost", 0)
    after_fm = summary["frontmostAfterRestore"].get("frontmostPid")
    summary["targetRestorePid"] = target_restore_pid
    summary["focusRestoredToOriginal"] = (after_fm == fm_before) or (after_fm == target_restore_pid and target_restore_pid is not None)
    if b:
        summary["focusRestoredToOriginalBundle"] = summary["frontmostAfterRestore"].get("frontmostBundle") == b

summary["durationSec"] = round(time.time() - start_wall, 2)
summary["passedCount"] = sum(1 for c in summary["checks"] if c["status"] == "passed")
summary["failedCount"] = sum(1 for c in summary["checks"] if c["status"] == "failed")
summary["unverifiedCount"] = sum(1 for c in summary["checks"] if c["status"] == "unverified")

json.dump(summary, open(os.path.join(R4_LOGS_OUT if PHASE != "ALL" else R4_LOGS, "native-fg-summary.json"), "w"), indent=2, ensure_ascii=False)
open(os.path.join(R4_LOGS_OUT if PHASE != "ALL" else R4_LOGS, "native-run.log"), "w").write("\n".join(run_log) + "\n")
print("R4 SUMMARY passed=", summary["passedCount"], "failed=", summary["failedCount"], "unverified=", summary["unverifiedCount"],
      "abortedOnFocusLoss=", summary["abortedOnFocusLoss"], "focusRestored=", summary["focusRestoredToOriginal"],
      "remaining=", summary["remainingAppProcesses"], "durationSec=", summary["durationSec"])

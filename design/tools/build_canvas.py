#!/usr/bin/env python3
"""Generate the Resonant design canvas (design/canvas/*.dc.html + canvas.json).

The artboards are static Design Component pages for the OpenDesign canvas
runtime (`_runtime/support.js`). Everything visual reads tokens from
`ds/resonant/tokens.css` (a copy of design/system/tokens.css) and the
reference component styles in `ds/resonant/components.css`.

Run from anywhere:  python3 design/tools/build_canvas.py
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
CANVAS = ROOT / "canvas"

# --------------------------------------------------------------------------
# page shell
# --------------------------------------------------------------------------

def page(title: str, w: int, h: int, body: str) -> str:
    assert "{{" not in body, "template braces are reserved by the DC runtime"
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./_runtime/react.js"></script>
<script src="./_runtime/react-dom.js"></script>
<script src="./_runtime/support.js"></script>
<link rel="stylesheet" href="ds/resonant/tokens.css">
<link rel="stylesheet" href="ds/resonant/components.css">
</head>
<body>
<x-dc>
<helmet>
<style>
body{{margin:0;background:#070706}}
</style>
</helmet>
<div class="board" style="width: {w}px; height: {h}px;">
{body}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{
  renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
"""


def board_head(title: str, meta: str) -> str:
    return f'<div class="board-head"><h1>{title}</h1><div class="meta">{meta}</div></div>'


def sec(n: str, title: str, desc: str, inner: str, style: str = "") -> str:
    return (f'<div class="sec" style="{style}"><div class="sec-h"><span class="n">{n}</span>'
            f'<h2>{title}</h2><span class="d">{desc}</span></div>{inner}</div>')

# --------------------------------------------------------------------------
# icons (24 grid, 1.5 stroke, square caps — Swiss, no rounded joins)
# --------------------------------------------------------------------------

_P = {
    "play": '<path d="M7 4.5v15l12-7.5z" fill="currentColor" stroke="none"/>',
    "pause": '<path d="M7 5h3.5v14H7zM13.5 5H17v14h-3.5z" fill="currentColor" stroke="none"/>',
    "prev": '<path d="M18 5v14L8 12z" fill="currentColor" stroke="none"/><path d="M6 5v14"/>',
    "next": '<path d="M6 5v14l10-7z" fill="currentColor" stroke="none"/><path d="M18 5v14"/>',
    "shuffle": '<path d="M3 7h4l10 10h4M3 17h4l3-3M14 10l3-3h4M18 4l3 3-3 3M18 14l3 3-3 3"/>',
    "repeat": '<path d="M4 11V8h15M16 5l3 3-3 3M20 13v3H5M8 19l-3-3 3-3"/>',
    "heart": '<path d="M12 20s-7.5-4.6-7.5-10A4.2 4.2 0 0 1 12 7.3 4.2 4.2 0 0 1 19.5 10C19.5 15.4 12 20 12 20z"/>',
    "heartf": '<path d="M12 20s-7.5-4.6-7.5-10A4.2 4.2 0 0 1 12 7.3 4.2 4.2 0 0 1 19.5 10C19.5 15.4 12 20 12 20z" fill="currentColor"/>',
    "queue": '<path d="M4 6h12M4 11h12M4 16h7M15 14v6l5-3z"/>',
    "back": '<path d="M15 5l-7 7 7 7"/>',
    "fwd": '<path d="M9 5l7 7-7 7"/>',
    "search": '<path d="M10.5 4a6.5 6.5 0 1 1 0 13 6.5 6.5 0 0 1 0-13zM15.5 15.5L20 20"/>',
    "plus": '<path d="M12 5v14M5 12h14"/>',
    "vol": '<path d="M4 9h4l5-4v14l-5-4H4z" fill="currentColor" stroke="none"/><path d="M16 9a4 4 0 0 1 0 6M18.5 6.5a7.5 7.5 0 0 1 0 11"/>',
    "close": '<path d="M6 6l12 12M18 6L6 18"/>',
    "grip": '<path d="M9 6h.01M15 6h.01M9 12h.01M15 12h.01M9 18h.01M15 18h.01" stroke-width="2.6"/>',
    "check": '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    "folder": '<path d="M3 6h6l2 2h10v11H3z"/>',
    "warn": '<path d="M12 4l9 16H3z"/><path d="M12 10v4M12 17h.01"/>',
    "gear": '<path d="M12 9a3 3 0 1 1 0 6 3 3 0 0 1 0-6z"/><path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1"/>',
}


def ic(name: str, size: int = 18) -> str:
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" '
            f'stroke-width="1.5" stroke-linecap="square" stroke-linejoin="miter">{_P[name]}</svg>')

# --------------------------------------------------------------------------
# sample library (fictional)
# --------------------------------------------------------------------------

ALBUMS = [
    ("Low Tide Atlas", "Marisol Vega", 2021, 1, "Ambient"),
    ("Signal & Static", "The Harbor Lines", 2019, 2, "Indie"),
    ("Paper Moons", "Ida Kessler", 2023, 3, "Folk"),
    ("Velvet Interstate", "Nightcoach", 2018, 4, "Synthwave"),
    ("Fernweh", "Otto Brandt Quartet", 2016, 5, "Jazz"),
    ("Lines in Brass", "Corvid Ensemble", 2020, 6, "Classical"),
    ("夜行列车", "林夕岚", 2022, 7, "Mandopop"),
    ("Northern Glass", "Aurelia Moss", 2017, 8, "Electronic"),
    ("Saint Ember", "Red Meridian", 2015, 9, "Rock"),
    ("Tricolor Summer", "Les Formes", 2024, 10, "Pop"),
    ("Rotor", "Kinetic Unit", 2019, 11, "Techno"),
    ("海の記憶", "青木 澄", 2021, 12, "City Pop"),
]
MORE_ALBUMS = [(9, "Ash Wednesday Radio", "RED MERIDIAN · 2017"), (6, "Études for Rain", "CORVID ENSEMBLE · 2018"), (12, "灯塔", "林夕岚 · 2024"),
               (2, "Breakwater", "THE HARBOR LINES · 2022"), (11, "Quiet Engines", "NIGHTCOACH · 2020"), (5, "Zugvögel", "OTTO BRANDT QUARTET · 2019")]
LONG = ("The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition)", "Marisol Vega & The Night Shift Orchestra")

TRACKS = [
    ("Undertow", "4:12"), ("Salt Lines", "3:48"), ("Atlas, Unfolded", "5:31"), ("Kelp Forest Choir", "4:05"),
    ("Neap", "2:57"), ("Harbour Lights at Dusk", "6:14"), ("Low Tide", "3:39"), ("Drift Map", "4:44"),
    ("Brine", "3:21"), ("Return Current", "7:02"),
]


def mono(title: str) -> str:
    t = title.strip()
    return t[:2].lower() if t.isascii() else t[:1]


def cover(i: int, size: int | None = None, label: str | None = None, extra: str = "") -> str:
    st = f'width:{size}px;height:{size}px;flex:none;' if size else ""
    m = f'<span class="mono" style="font-size:{max(12, int((size or 200) * 0.14))}px">{label}</span>' if label else ""
    return f'<div class="cover cv{((i - 1) % 12) + 1}" style="{st}{extra}">{m}</div>'

# --------------------------------------------------------------------------
# chrome: window, pivot bar, mini player
# --------------------------------------------------------------------------

PIVOTS = ["home", "albums", "playlists", "artists", "search"]


def win(w: int, h: int, inner: str, cls: str = "", style: str = "") -> str:
    """One app window on a macOS desktop, at 1:1 window points."""
    return desktop(w, h, window(w, h, inner, cls, style))


def window(w: int, h: int, inner: str, cls: str = "", style: str = "") -> str:
    """The bare app window. Its title bar is transparent: only the traffic lights are drawn."""
    return (f'<div class="win {cls}" style="width:{w}px;height:{h}px;{style}">'
            f'<div class="tl"><i></i><i></i><i></i></div><div class="win-body">{inner}</div></div>')


# desktop stage per window width: (stage width, stage height)
STAGE = {640: (864, 704), 1280: (1728, 1117), 1440: (1728, 1117), 900: (1124, 812)}


def menubar() -> str:
    menus = "".join(f"<span>{m}</span>" for m in ["File", "Edit", "View", "Controls", "Window", "Help"])
    return (f'<div class="menubar"><i class="mark"></i><b>Reborn Zune</b>{menus}'
            '<span class="clock">Sat 12 Dec&ensp;9:41</span></div>')


def dock() -> str:
    tiles = "".join(f'<i class="k{k}"></i>' for k in range(1, 6))
    return f'<div class="dock">{tiles}<i class="app">{ic("play", 22)}</i><u></u><i class="k6"></i></div>'


def desktop(w: int, h: int, window_html: str) -> str:
    sw, sh = STAGE[w]
    return (f'<div class="desk" style="width:{sw}px;height:{sh}px">{menubar()}'
            f'<div class="desk-win" style="left:{(sw - w) // 2}px;top:68px">{window_html}</div>{dock()}</div>')


def pivotbar(active: str, compact: bool = False, hover: str | None = None) -> str:
    """The pivots are the page title: the same place and size on every page, first letter on the gutter."""
    items = []
    for p in PIVOTS:
        c = "pivot"
        if p == active:
            c += " on"
        elif p == hover:
            c += " is-hover"
        items.append(f'<span class="{c}">{p}</span>')
    return (f'<div class="pivotbar"><div class="pivots">{"".join(items)}</div>'
            f'<div class="tools"><span class="ibtn s">{ic("gear", 16)}</span></div></div>')


def mini(compact: bool = False, playing: bool = True, elapsed: int = 96, regular: bool = False, show_next: bool = False,
         scrub_hover: bool = False, empty: bool = False, long_name: bool = False,
         interactive: bool = False) -> str:
    if empty:
        return ('<div class="mini">'
                '<div class="now"><div style="width:48px;height:48px;border:1px dashed var(--rz-ink-4);flex:none"></div>'
                '<div class="tx"><span class="t2 i3">nothing playing</span><span class="by i3 ell">pick a track, or press space to resume</span></div></div>'
                f'<div class="tp">{tp_buttons(False, disabled=True)}</div><div></div></div>')
    title = "The Unbearable Lightness of Being Awake at 4 A.M., Part Two (Live)" if long_name else "Undertow"
    byline = ('<span class="next-label">NEXT</span>Signal &amp; Static'
              if show_next else ALBUMS[0][1])
    stamp = f"{elapsed // 60}:{elapsed % 60:02d}"
    hover = " is-hover" if scrub_hover else ""
    progress = f"{elapsed / 252:.4%}"
    tip = '<output style="left:49.2%">2:04</output>' if scrub_hover else ""
    short = " short" if compact or regular else ""
    player_id = ' id="mp"' if interactive else ""
    title_id = ' id="bn"' if interactive else ""
    if interactive:
        tip = (f'<input type="range" min="0" max="252" value="{elapsed}" '
               'aria-label="Playback position"><output></output>')
    return (f'<div class="mini{short}"{player_id}>'
            f'<div class="now">{cover(1, 48)}<div class="tx"><span{title_id} class="t2">{title}</span>'
            f'<span class="by ell">{byline}</span></div></div>'
            f'<div class="centre"><div class="time"><span>{stamp}</span><div class="seek{hover}">'
            f'<div class="rail"><b style="width:{progress}"></b></div>{tip}</div><span>4:12</span></div>'
            f'<div class="tp">{tp_buttons(playing)}</div></div>'
            f'<div class="rt"><span class="vol"><span class="ibtn s">{ic("vol", 16)}</span>'
            f'<span class="bar"><b style="width:64%"></b></span></span><span class="ibtn s">{ic("queue", 18)}</span></div></div>')


def tp_buttons(playing: bool, disabled: bool = False, size: int = 36) -> str:
    d = " is-disabled" if disabled else ""
    disc_style = f"width:{size}px;height:{size}px;" + ("background:var(--rz-ink-4);color:var(--rz-ink-3);" if disabled else "")
    return (f'<span class="ibtn s{d}">{ic("shuffle", 16)}</span><span class="ibtn{d}">{ic("prev", 18)}</span>'
            f'<span class="disc" style="{disc_style}">{ic("pause" if playing else "play", 18)}</span>'
            f'<span class="ibtn{d}">{ic("next", 18)}</span><span class="ibtn s{d}">{ic("repeat", 16)}</span>')


def label(n: str, t: str, s: str) -> str:
    return f'<div class="frame-label"><span class="t"><i>{n}</i>{t}</span><span class="s">{s}</span></div>'


def btn(text: str, kind: str = "primary", size: str = "", state: str = "", glyph: str = "") -> str:
    g = f'<span class="g">{glyph}</span>' if glyph else ""
    return f'<span class="btn btn-{kind} {size} {state}">{g}{text}</span>'

# --------------------------------------------------------------------------
# rows
# --------------------------------------------------------------------------

def album_row(n: int, title: str, dur: str, state: str = "", playing: bool = False) -> str:
    idx = ('<span class="eq"><i></i><i></i><i></i></span>' if playing else
           f'<span class="idx-n">{n:02d}</span><span class="idx-play">{ic("play", 12)}</span>')
    cls = "row album " + state + (" playing" if playing else "")
    return (f'<div class="{cls}"><span class="idx">{idx}</span><span class="ttl ell">{title}</span>'
            f'<span class="sub ell">{"" if not playing else "NOW PLAYING"}</span>'
            f'<span class="more">options</span><span class="dur">{dur}</span></div>')


def playlist_row(n: int, title: str, artist: str, album: str, cv: int, dur: str, state: str = "", playing=False) -> str:
    idx = '<span class="eq"><i></i><i></i><i></i></span>' if playing else f'<span class="idx-n">{n:02d}</span><span class="idx-play">{ic("play", 12)}</span>'
    return (f'<div class="row playlist {state}{" playing" if playing else ""}"><span class="idx">{idx}</span>'
            f'{cover(cv, 40)}<span class="cell"><span class="ttl ell" style="display:block">{title}</span>'
            f'<span class="sub ell" style="display:block">{artist.upper()}</span></span>'
            f'<span class="sub ell">{album.upper()}</span><span class="more">options</span>'
            f'<span class="dur">{dur}</span></div>')


def search_row(title: str, sub: str, cv: int, dur: str, state: str = "") -> str:
    return (f'<div class="row search {state}">{cover(cv, 44)}<span class="cell"><span class="ttl ell" style="display:block">{title}</span>'
            f'<span class="sub ell" style="display:block">{sub}</span></span><span class="dur">{dur}</span>'
            f'<span class="more">options</span></div>')


def artist_row(n: int, title: str, album: str, cv: int, dur: str, state: str = "") -> str:
    return (f'<div class="row artist {state}"><span class="idx"><span class="idx-n">{n:02d}</span><span class="idx-play">{ic("play", 12)}</span></span>'
            f'{cover(cv, 40)}<span class="ttl ell">{title}</span><span class="sub ell">{album.upper()}</span>'
            f'<span class="more">options</span><span class="dur">{dur}</span></div>')


def upnext_row(title: str, artist: str, cv: int, dur: str, state: str = "", on_art=False) -> str:
    rm = f'<span style="color:var(--rz-ink-2)">{ic("close", 14)}</span>' if "is-hover" in state else ""
    return (f'<div class="row upnext {state}"><span class="grip">{ic("grip", 14)}</span>{cover(cv, 40)}'
            f'<span class="cell"><span class="ttl ell" style="display:block">{title}</span>'
            f'<span class="sub ell" style="display:block">{artist.upper()}</span></span>'
            f'<span class="dur">{dur}</span><span>{rm}</span></div>')


def media_card(i: int, title: str, sub: str, state: str = "", w: int | None = None, cjk=False) -> str:
    st = f'style="width:{w}px"' if w else ""
    tcls = "ttl ell" + (" cjk" if cjk else "")
    return (f'<div class="card {state}" {st}><div class="cv-wrap">{cover(i, None, mono(title))}'
            f'<span class="disc play">{ic("play", 16)}</span></div>'
            f'<div class="meta"><span class="{tcls}">{title}</span><span class="sub ell">{sub}</span></div></div>')


def page_head(meta: str, right: str = "", g: int = 56) -> str:
    """One quiet row under the pivots. The page name is never repeated."""
    return (f'<div style="padding:16px {g}px 0;display:flex;align-items:center;justify-content:space-between;gap:32px;flex:none;min-height:52px">'
            f'<div class="ls i2 ell">{meta}</div><div style="display:flex;gap:12px;align-items:center;flex:none">{right}</div></div>')



BACK = f'<span class="backlink">{ic("back", 20)}back</span>'


def back_row(g: int = 56, right: str = "") -> str:
    """First row of every detail page: the visible way back, same place everywhere, arrow ink on the gutter."""
    return (f'<div style="display:flex;justify-content:space-between;align-items:center;flex:none;height:28px;margin-top:{12 if g == 32 else 16}px;padding:0 {g}px">'
            f'{BACK}{right}</div>')

# ==========================================================================
# 01 · Foundations
# ==========================================================================

def foundations() -> str:
    W, H = 2200, 5240
    sw = [
        ("paper", "#0E0D0A", "--rz-paper", "window / page bg"),
        ("surfaceElevated", "#161512", "--rz-surface-elevated", "sheet · drawer · tile"),
        ("surfaceHover", "#1F1D19", "--rz-surface-hover", "row / tile hover"),
        ("ink", "#F4F1EC", "--rz-ink", "primary text"),
        ("ink2", "#8A847B", "--rz-ink-2", "secondary text, meta"),
        ("ink3", "#736D64", "--rz-ink-3", "placeholder, indexes"),
        ("ink4", "#2A2722", "--rz-ink-4", "hairline only — never text"),
        ("accent", "#FF0080", "--rz-accent", "single accent"),
    ]
    swatches = "".join(
        f'<div><div class="swatch" style="background:{hx}"></div><div style="padding-top:12px">'
        f'<div class="t2">{n}</div><div class="num i2" style="margin-top:4px">{hx}</div>'
        f'<div class="ls i2" style="margin-top:6px">{v}</div><div class="bd i2" style="margin-top:6px">{u}</div></div></div>'
        for n, hx, v, u in sw)
    color = f'<div style="display:grid;grid-template-columns:repeat(8,1fr);gap:20px">{swatches}</div>'

    contrast_rows = [
        ("ink", "paper", "17.25", "AAA", "all text"),
        ("ink", "surfaceElevated", "16.21", "AAA", "all text"),
        ("ink2", "paper", "5.24", "AA", "text ≥ 10pt"),
        ("ink2", "surfaceElevated", "4.93", "AA", "text ≥ 10pt"),
        ("ink3", "paper", "3.79", "AA Large / UI", "≥ 18pt display or non-text UI"),
        ("ink3 (old #4A463F)", "paper", "2.07", "FAIL", "removed"),
        ("ink4", "paper", "1.31", "decorative", "hairlines, skeleton only"),
        ("accent", "paper", "5.15", "AA", "hover title, links, now-playing"),
        ("onAccent (paper)", "accent", "5.15", "AA", "primary button label"),
        ("ink", "accent", "3.35", "AA Large only", "do not use for labels"),
    ]
    def verdict(v):
        c = "var(--rz-accent)" if v.startswith("FAIL") else ("var(--rz-ink-3)" if v in ("decorative",) else "var(--rz-ink)")
        return f'<span class="lm" style="color:{c}">{v}</span>'
    tbl = "".join(
        f'<div style="display:grid;grid-template-columns:240px 200px 100px 180px 1fr;padding:12px 0;border-bottom:var(--rz-stroke-hairline);align-items:center">'
        f'<span class="t3">{a}</span><span class="t3 i2">on {b}</span><span class="num">{r}:1</span>{verdict(v)}<span class="bd i2">{u}</span></div>'
        for a, b, r, v, u in contrast_rows)
    contrast = (f'<div style="display:grid;grid-template-columns:1.25fr 1fr;gap:56px">'
                f'<div><div class="rowhead" style="grid-template-columns:240px 200px 100px 180px 1fr;padding-left:0"><span>Foreground</span><span>Background</span><span>Ratio</span><span>WCAG 2.2</span><span>Allowed use</span></div>{tbl}</div>'
                f'<div class="panel" style="padding:0;position:relative;height:520px;overflow:hidden">'
                f'<div style="position:absolute;inset:0;background:linear-gradient(135deg,#C4502F,#3D2C5E 55%,#0E1A2B)"></div>'
                f'<div style="position:absolute;inset:0;background:var(--rz-scrim-art-bottom)"></div>'
                f'<div style="position:absolute;inset:0;background:var(--rz-scrim-art-top)"></div>'
                f'<div style="position:absolute;left:28px;top:24px" class="ls" ><span style="color:var(--rz-on-art-72)">SCRIM · ART TOP · CORNER 480 × 200</span></div>'
                f'<div style="position:absolute;left:28px;right:28px;bottom:28px;display:flex;flex-direction:column;gap:10px">'
                + "".join(f'<div style="display:flex;align-items:center;gap:16px"><span style="width:56px;height:20px;background:rgba(244,241,236,{o/100})"></span>'
                          f'<span class="lm" style="color:rgba(244,241,236,{max(o,55)/100})">onArt.{o:02d}</span><span class="bd" style="color:var(--rz-on-art-72)">{u}</span></div>'
                          for o, u in [(100, "title, play glyph"), (72, "artist / album meta"), (55, "timecodes, idle icons"),
                                       (40, "disabled icons"), (24, "scrubber track"), (12, "hairlines on art"), (5, "hover wash on art")])
                + '<div class="ls" style="color:var(--rz-on-art-55);margin-top:8px">REPLACES 14 HARDCODED Color(red:244/255…) / .white.opacity(x) CALLS IN NowPlayingScreen</div></div></div></div>')

    # type scale
    scale = [
        ("display-1", 128, 200, "0.86", "-0.035em", "lowercase", "large page headline (wide)", "listening"),
        ("display-2", 96, 200, "0.88", "-0.030em", "lowercase", "genre title, wide", "jazz"),
        ("display-3", 72, 300, "0.90", "-0.025em", "lowercase", "not found, genre compact", "low tide atlas"),
        ("display-4", 48, 300, "0.95", "-0.020em", "lowercase", "empty headline · sheet title", "playlists"),
        ("display-5", 32, 300, "1.00", "-0.015em", "as-is", "artist row · genre · now playing title", "Marisol Vega"),
        ("title-1", 24, 400, "1.10", "-0.005em", "as-is", "album / playlist track row", "Harbour Lights at Dusk"),
        ("title-2", 20, 400, "1.15", "0", "as-is", "card · search row · mini player", "Signal &amp; Static"),
        ("title-3", 17, 500, "1.20", "+0.005em", "as-is", "up next · compact list", "Kelp Forest Choir"),
    ]
    spec = "".join(
        f'<div style="display:grid;grid-template-columns:180px 1fr 520px;align-items:baseline;gap:32px;padding:22px 0;border-bottom:var(--rz-stroke-hairline)">'
        f'<div><div class="lm acc">{n}</div><div class="num i2" style="margin-top:6px">{s}pt · w{wt}</div></div>'
        f'<div style="font:{wt} {s}px/{lh} var(--rz-font-display);letter-spacing:{tr.replace("+","")};text-transform:{"lowercase" if c=="lowercase" else "none"};white-space:nowrap;overflow:hidden;padding-bottom:.14em">{ex}</div>'
        f'<div class="num i2" style="display:grid;grid-template-columns:70px 90px 1fr;gap:12px"><span>lh {lh}</span><span>tr {tr}</span><span class="bd">{u}</span></div></div>'
        for n, s, wt, lh, tr, c, u, ex in scale)
    labels = [
        ("label-l", "12 · 500", "1.33", "0.14em", "button M/L · sheet actions", "▶ PLAY ALBUM"),
        ("label-m", "11 · 500", "1.45", "0.16em", "chips · meta · button S", "COLLECTION · 248 ALBUMS"),
        ("label-s", "10 · 500", "1.60", "0.18em", "eyebrow · micro tags · kbd", "MARISOL VEGA · 2021 · 10 TRACKS"),
        ("numeric", "12 · 400", "1.33", "0.02em", "durations · timecodes (tabular)", "03:48 · 1:36 / 4:12"),
    ]
    lab = "".join(
        f'<div style="display:grid;grid-template-columns:180px 1fr 520px;align-items:baseline;gap:32px;padding:18px 0;border-bottom:var(--rz-stroke-hairline)">'
        f'<div><div class="lm acc">{n}</div><div class="num i2" style="margin-top:6px">{s}</div></div>'
        f'<div class="{ {"label-l":"ll","label-m":"lm","label-s":"ls","numeric":"num"}[n] }">{ex}</div>'
        f'<div class="num i2" style="display:grid;grid-template-columns:70px 90px 1fr;gap:12px"><span>lh {lh}</span><span>tr {tr}</span><span class="bd">{u}</span></div></div>'
        for n, s, lh, tr, u, ex in labels)
    body_rows = (
        '<div style="display:grid;grid-template-columns:180px 1fr 520px;align-items:baseline;gap:32px;padding:18px 0;border-bottom:var(--rz-stroke-hairline)">'
        '<div><div class="lm acc">body</div><div class="num i2" style="margin-top:6px">13 / 1.54 · SF</div></div>'
        '<div class="bd">Reborn Zune reads your Music folder. Add a source to start — 中文与日本語は SF / PingFang 系统回退。</div>'
        '<div class="num i2" style="display:grid;grid-template-columns:70px 90px 1fr;gap:12px"><span>SF</span><span>tr 0</span><span class="bd">explanatory copy · settings · toast</span></div></div>')
    cjk = (f'<div style="display:grid;grid-template-columns:1fr 1fr;gap:28px;margin-top:36px">'
           f'<div class="panel"><div class="ls i2" style="margin-bottom:16px">LATIN · lowercase + negative tracking</div><div class="d3">northern glass</div></div>'
           f'<div class="panel"><div class="ls i2" style="margin-bottom:16px">CJK · .cjk → no case transform · tracking 0 · lh ≥ 1.1</div><div class="d3 cjk">夜行列车 · 海の記憶</div></div></div>')
    type_ = (f'<div style="display:grid;grid-template-columns:1fr;gap:0">{spec}</div>'
             f'<div class="ls i2" style="margin:36px 0 8px">LABELS — JetBrains Mono · uppercase · never &lt; 10pt</div>{lab}{body_rows}{cjk}'
             '<div class="note" style="margin-top:24px">28 legacy sizes (17…180) → <b>8 display + 3 label + numeric + 2 body</b>. Below the <b>regular</b> breakpoint or when the window is &lt; 720pt tall, display tokens step down one level (display-2 → display-3 …).</div>')

    # spacing + grid
    sp = [(1, 4), (2, 8), (3, 12), (4, 16), (5, 24), (6, 32), (7, 48), (8, 64), (9, 96)]
    space = "".join(
        f'<div style="display:flex;flex-direction:column;gap:10px;align-items:flex-start"><div style="width:{v}px;height:{v}px;background:var(--rz-accent)"></div>'
        f'<span class="lm">space-{k}</span><span class="num i2">{v}pt</span></div>' for k, v in sp)
    def bp(w, h, name, g, cols, note):
        sc = 0.22
        return (f'<div><div style="width:{w*sc}px;height:{h*sc}px;border:1px solid var(--rz-ink-3);position:relative;background:var(--rz-paper)">'
                f'<div style="position:absolute;left:{g*sc}px;right:{g*sc}px;top:{40*sc}px;bottom:{72*sc}px;display:grid;grid-template-columns:repeat({cols},1fr);gap:{24*sc}px">'
                + "".join('<div style="background:rgba(255,0,128,0.12);border-left:1px solid rgba(255,0,128,.4)"></div>' for _ in range(cols))
                + f'</div><div style="position:absolute;left:0;right:0;bottom:0;height:{72*sc}px;background:var(--rz-surface-elevated)"></div>'
                f'<div class="tl" style="left:6px;top:5px;gap:3px"><i style="width:5px;height:5px"></i><i style="width:5px;height:5px"></i><i style="width:5px;height:5px"></i></div></div>'
                f'<div style="margin-top:14px"><div class="lm">{name}</div><div class="num i2" style="margin-top:6px">{note}</div></div></div>')
    grid = (f'<div style="display:flex;gap:56px;align-items:flex-end">'
            + bp(900, 600, "compact · 900–999", 32, 4, "gutter 32 · 4 col · display −1 · Up Next = drawer")
            + bp(1180, 760, "regular · 1000–1279", 40, 5, "gutter 40 · 5 col · shared byline")
            + bp(1440, 900, "wide · ≥ 1280", 56, 6, "gutter 56 · 6 col · Up Next rail ≥ 1200")
            + '</div>')
    chrome = (f'<div class="panel" style="margin-top:36px;height:220px;padding:0;overflow:hidden">'
              f'<div style="position:absolute;left:0;right:0;top:0;height:28px;background:repeating-linear-gradient(45deg,rgba(255,0,128,.10) 0 6px,transparent 6px 12px);border-bottom:1px dashed rgba(255,0,128,.5)"></div>'
              f'<div class="tl"><i></i><i></i><i></i></div>'
              f'<div style="position:absolute;left:0;top:0;width:96px;height:28px;border-right:1px dashed var(--rz-ink-3)"></div>'
              f'<div style="position:absolute;left:53px;top:48px;right:0;display:flex;gap:40px"><span class="pivot on">home</span><span class="pivot">albums</span><span class="pivot">playlists</span><span class="pivot">artists</span><span class="pivot">search</span></div>'
              f'<div style="position:absolute;left:0;right:0;top:104px;border-top:1px dashed var(--rz-ink-3)"></div>'
              f'<div style="position:absolute;left:24px;top:124px;right:24px;display:grid;grid-template-columns:repeat(4,1fr);gap:24px">'
              f'<div><div class="lm acc">titlebar · 28 · transparent</div><div class="bd i2" style="margin-top:6px">hatched = invisible drag strip, never painted. Empty pivot-bar area also drags (WindowDragGesture).</div></div>'
              f'<div><div class="lm acc">traffic clear · 96</div><div class="bd i2" style="margin-top:6px">Nothing clickable in x &lt; 96, y &lt; 28. Pivots start at y 48, so they need no side clearance.</div></div>'
              f'<div><div class="lm acc">pivot bar · 104 / 80</div><div class="bd i2" style="margin-top:6px">wide / compact. First letter on the gutter, below the traffic lights.</div></div>'
              f'<div><div class="lm acc">window bg = paper</div><div class="bd i2" style="margin-top:6px">NSWindow.backgroundColor #0E0D0A (was white 0.10 #1A1A1A) — no flash on resize.</div></div></div></div>')
    spacing = (f'<div style="display:flex;gap:40px;align-items:flex-end">{space}</div>'
               f'<div class="ls i2" style="margin:44px 0 20px">WINDOW BREAKPOINTS · min 900×600 · default 1440×900</div>{grid}{chrome}')

    # stroke / elevation / motion
    strokes = "".join(
        f'<div><div style="height:72px;display:flex;align-items:center"><div style="width:100%;border-top:{s}"></div></div>'
        f'<div class="lm">{n}</div><div class="num i2" style="margin-top:6px">{d}</div></div>'
        for n, s, d in [("hairline", "1px solid var(--rz-ink-4)", "1pt ink4 · row / section"),
                        ("rule", "1px solid var(--rz-ink-3)", "1pt ink3 · table head"),
                        ("strong", "2px solid var(--rz-ink)", "2pt ink · active tab"),
                        ("underline", "2px solid var(--rz-accent)", "2pt accent · focused input")])
    elev = (f'<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:28px;margin-top:28px">'
            f'<div class="panel" style="height:150px"><div class="lm">elev 0</div><div class="bd i2" style="margin-top:8px">paper · flat. Default for every page.</div></div>'
            f'<div class="panel elev" style="height:150px"><div class="lm">elev 1</div><div class="bd i2" style="margin-top:8px">surfaceElevated + hairline. Tiles, drawer.</div></div>'
            f'<div class="panel elev" style="height:150px;box-shadow:var(--rz-shadow-overlay)"><div class="lm">elev 2</div><div class="bd i2" style="margin-top:8px">+ 0 24 64 / .55. Sheets, menus, toast. Only overlays cast shadow.</div></div>'
            f'<div style="display:flex;gap:20px;align-items:center">{cover(4, 120)}<div><div class="lm">art</div><div class="bd i2" style="margin-top:8px;max-width:170px">0 12 32 / .45. Replaces the 2pt #C5C0B8 artBorder and the 5 legacy shadow sets.</div></div></div></div>')
    def curve(name, pts, dur, use):
        x1, y1, x2, y2 = pts
        return (f'<div class="panel" style="padding:20px"><svg width="200" height="140" viewBox="-10 -10 220 160">'
                f'<rect x="0" y="0" width="200" height="140" fill="none" stroke="#2A2722"/>'
                f'<path d="M0 140 C {x1*200} {140-y1*140} {x2*200} {140-y2*140} 200 0" fill="none" stroke="#FF0080" stroke-width="2"/>'
                f'<line x1="0" y1="140" x2="{x1*200}" y2="{140-y1*140}" stroke="#736D64" stroke-dasharray="3 3"/>'
                f'<line x1="200" y1="0" x2="{x2*200}" y2="{140-y2*140}" stroke="#736D64" stroke-dasharray="3 3"/></svg>'
                f'<div class="lm" style="margin-top:14px">{name}</div><div class="num i2" style="margin-top:6px">cubic-bezier({x1}, {y1}, {x2}, {y2})</div>'
                f'<div class="bd i2" style="margin-top:6px">{dur} · {use}</div></div>')
    motion = (f'<div style="display:grid;grid-template-columns:repeat(3,260px) 1fr;gap:28px">'
              + curve("standard", (0.22, 0.61, 0.36, 1), "140–360ms", "hover, sheet, row")
              + curve("emphasized", (0.16, 1, 0.3, 1), "220ms", "emphasis")
              + curve("exit", (0.4, 0, 1, 1), "140ms", "dismiss, toast out")
              + '<div style="display:flex;flex-direction:column;gap:0">'
              + "".join(f'<div style="display:grid;grid-template-columns:120px 80px 1fr;padding:12px 0;border-bottom:var(--rz-stroke-hairline)"><span class="lm">{n}</span><span class="num acc">{v}</span><span class="bd i2">{u}</span></div>'
                        for n, v, u in [("instant", "80ms", "pressed feedback"), ("fast", "140ms", "hover color / lift, focus ring"),
                                        ("base", "220ms", "sheet, drawer, chip, toast in"), ("slow", "360ms", "header collapse"),
                                        ("home", "900ms", "critical damping · 41% at 150ms, 77% at 300ms, 98% at 600ms"), ("reduce motion", "0ms", "instant byline and depth, static skeleton and EQ")])
              + '</div></div>')
    focus = (f'<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:28px">'
             f'<div class="panel"><div class="ls i2" style="margin-bottom:18px">BUTTON · KEYBOARD FOCUS</div>{btn("Play album","primary","","is-focus","▶")}</div>'
             f'<div class="panel"><div class="ls i2" style="margin-bottom:18px">ICON · KEYBOARD FOCUS</div><span class="ibtn is-focus">{ic("shuffle")}</span></div>'
             f'<div class="panel"><div class="ls i2" style="margin-bottom:18px">CARD · KEYBOARD FOCUS</div><div style="width:120px">{media_card(3,"Paper Moons","IDA KESSLER","is-focus")}</div></div>'
             f'<div class="panel"><div class="lm">focusRing</div><div class="bd i2" style="margin-top:10px">2pt <b>ink</b> outline, 2pt offset, square. Painted only for <b>:focus-visible</b> (keyboard). Never magenta — magenta already means hover / selected / playing. Not shown in any default screen artboard.</div></div></div>')

    body = (board_head("foundations", "RESONANT · macOS · DARK<br>TOKENS v1.0 · design/system/tokens.json")
            + sec("01", "color", "Semantic dark palette. One accent. ink4 is decorative only.", color)
            + sec("02", "contrast", "WCAG 2.2 on paper / surfaceElevated. ink3 raised to 3.79:1.", contrast)
            + sec("03", "type", "Barlow Condensed display · JetBrains Mono labels · SF body. Tracking in em.", type_)
            + sec("04", "space · grid · window", "4pt base. Three width classes plus a short-height modifier.", spacing)
            + sec("05", "stroke · elevation", "Zero radius. Hairlines over fills. Shadow only on overlays and art.",
                  f'<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:28px">{strokes}</div>{elev}')
            + sec("06", "motion", "Depth · exponential 720 / 600 ms. Byline · 420 ms. See Motion &amp; Interaction and §3.16.", motion)
            + sec("07", "focus", "Keyboard focus is a separate layer from selection.", focus))
    return page("Resonant — Foundations", W, H, body)

# ==========================================================================
# 02 · Components
# ==========================================================================

def components() -> str:
    W, H = 2200, 6780
    states = ["", "is-hover", "is-pressed", "is-focus", "is-disabled"]
    snames = ["default", "hover", "pressed", "focus-visible", "disabled"]
    head = '<span class="h"></span>' + "".join(f'<span class="h">{s}</span>' for s in snames)

    def bgrid(kind, text, glyph=""):
        out = ""
        for size, sz in [("s", "S · 28"), ("", "M · 36"), ("l", "L · 44")] + ([("hero", "hero · 44")] if kind != "ghost" else []):
            out += f'<span class="lm i2">{kind} {sz}</span>' + "".join(
                f'<span>{btn(text.lower() if size == "hero" else text, kind, size, st, "" if size == "hero" else glyph)}</span>' for st in states)
        return out
    buttons = (f'<div class="stategrid" style="grid-template-columns:200px repeat(5,1fr)">{head}'
               + bgrid("primary", "Play album", "▶") + bgrid("secondary", "Add to playlist", "+")
               + bgrid("ghost", "Show all", "") + '</div>'
               + '<div style="display:grid;grid-template-columns:1fr 1fr;gap:28px;margin-top:32px">'
               + f'<div class="panel"><div class="ls i2" style="margin-bottom:16px">DECISION · “+ NEW PLAYLIST”</div><div style="display:flex;gap:16px;align-items:center">{btn("New playlist","secondary","","","+")}<span class="kbd">⌘N</span></div>'
               + '<div class="bd i2" style="margin-top:14px">Uses <b>secondary</b>, not magenta and not the ink fill. Magenta is reserved for the one primary verb per view (play). Creating a list is a management action; the old ink-filled variant out-shouted Play.</div></div>'
               + f'<div class="panel"><div class="ls i2" style="margin-bottom:16px">ANATOMY</div><div style="display:flex;gap:24px;align-items:center">{btn("Play album","primary","l","","▶")}<span class="num i2">h 28/36/44 · pad 12/20/28 · label-m / label-l · radius 0 · gap 8–10 · press = 1pt sink + pressed tone · ≥ 28pt hit</span></div></div></div>')

    icons = ['shuffle', 'prev', 'next', 'repeat', 'queue', 'vol', 'search', 'plus']
    iconrow = "".join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:8px"><span class="ibtn">{ic(n)}</span><span class="ls i2">{n}</span></div>' for n in icons)
    ibtns = (f'<div style="display:flex;gap:24px;align-items:flex-end">{iconrow}</div>'
             f'<div class="stategrid" style="grid-template-columns:200px repeat(6,1fr);margin-top:28px"><span class="h"></span>'
             + "".join(f'<span class="h">{s}</span>' for s in snames + ["active (on)"])
             + '<span class="lm i2">icon 36 / 28</span>'
             + "".join(f'<span><span class="ibtn {st}">{ic("shuffle")}</span></span>' for st in states)
             + f'<span><span class="ibtn on">{ic("shuffle")}</span></span>'
             + '<span class="lm i2">play disc 36 / 56</span>'
             + f'<span><span class="disc" style="width:36px;height:36px">{ic("play")}</span></span>'
             + f'<span><span class="disc" style="width:36px;height:36px;background:var(--rz-accent-hover)">{ic("play")}</span></span>'
             + f'<span><span class="disc" style="width:36px;height:36px;background:var(--rz-accent-pressed);transform:scale(.96)">{ic("play")}</span></span>'
             + f'<span><span class="disc" style="width:36px;height:36px;outline:2px solid var(--rz-focus-ring);outline-offset:2px">{ic("play")}</span></span>'
             + f'<span><span class="disc" style="width:36px;height:36px;background:var(--rz-ink-4);color:var(--rz-ink-3)">{ic("play")}</span></span>'
             + f'<span><span class="disc" style="width:56px;height:56px">{ic("pause",22)}</span></span></div>'
             + '<div class="note" style="margin-top:20px">Play is <b>always the magenta disc</b> — Mini Player (36) and Now Playing (56). The old ink-white mini-player disc is retired. Every icon button gets a hover wash, a tooltip with its shortcut, and a ≥ 28pt hit area.</div>')

    pivots = (f'<div class="stategrid" style="grid-template-columns:200px repeat(5,1fr)">'
              + '<span class="h"></span>' + "".join(f'<span class="h">{s}</span>' for s in ["inactive", "hover", "pressed", "active", "focus-visible"])
              + '<span class="lm i2">pivot · 40 / 300</span>'
              + '<span class="pivot">albums</span><span class="pivot is-hover">albums</span><span class="pivot" style="color:var(--rz-ink)">albums</span>'
              + '<span class="pivot on">albums</span><span><span class="pivot is-focus">albums</span></span>'
              + '<span class="lm i2">chips · label-m</span>'
              + '<span><span class="chip">A → Z</span></span><span><span class="chip is-hover">A → Z</span></span><span><span class="chip" style="background:var(--rz-ink-4);color:var(--rz-ink)">A → Z</span></span>'
              + '<span><span class="chip sel">A → Z</span></span><span><span class="chip is-focus">A → Z</span></span>'
              + '</div><div style="display:flex;gap:48px;margin-top:28px;align-items:center">'
              + '<div class="chips"><span class="lab">SORT</span><span class="chip sel">A → Z</span><span class="chip">Artist</span><span class="chip">Year</span><span class="chip">Recently added</span></div>'
              + f'{BACK}<span class="backlink is-hover">{ic("back", 20)}back</span><span class="cap">FIRST ROW OF EVERY DETAIL PAGE · ESC · ⌘[ · HOVER = INK</span></div>')

    # track rows
    rows_variants = (
        '<div style="display:grid;grid-template-columns:1fr 1fr;gap:40px">'
        + '<div><div class="ls acc" style="margin-bottom:12px">ALBUM · title-1</div><div class="rows">'
        + album_row(1, "Undertow", "4:12") + album_row(2, "Salt Lines", "3:48", playing=True) + album_row(3, "Atlas, Unfolded", "5:31")
        + '</div></div>'
        + '<div><div class="ls acc" style="margin-bottom:12px">PLAYLIST · title-2 + cover + album col</div><div class="rows">'
        + playlist_row(1, "Northern Glass", "Aurelia Moss", "Northern Glass", 8, "4:20") + playlist_row(2, "夜行列车", "林夕岚", "夜行列车", 7, "3:55")
        + playlist_row(3, "Velvet Interstate", "Nightcoach", "Velvet Interstate", 4, "5:02") + '</div></div>'
        + '<div><div class="ls acc" style="margin-bottom:12px">ARTIST · title-2 · ranked</div><div class="rows">'
        + artist_row(1, "Undertow", "Low Tide Atlas", 1, "4:12") + artist_row(2, "Glass Harbour", "Northern Glass", 8, "3:30")
        + artist_row(3, "Pale Signal", "Signal &amp; Static", 2, "4:58") + '</div></div>'
        + '<div><div class="ls acc" style="margin-bottom:12px">SEARCH · title-2 · 2-line</div><div class="rows">'
        + search_row("Undertow", "SONG · MARISOL VEGA · LOW TIDE ATLAS", 1, "4:12")
        + search_row("Salt Lines", "SONG · MARISOL VEGA · LOW TIDE ATLAS", 1, "3:48")
        + search_row("Under the Pier", "SONG · THE HARBOR LINES · SIGNAL &amp; STATIC", 2, "3:01") + '</div></div>'
        + '<div style="grid-column:1 / span 2"><div class="ls acc" style="margin-bottom:12px">UP NEXT · title-3 · drag handle · surfaceElevated</div><div class="rows" style="background:var(--rz-surface-elevated);max-width:520px">'
        + upnext_row("Signal &amp; Static", "The Harbor Lines", 2, "3:12") + upnext_row("Paper Moons", "Ida Kessler", 3, "4:40")
        + upnext_row("Fernweh", "Otto Brandt Quartet", 5, "6:02") + '</div></div></div>')
    rstates = [("default", ""), ("hover", "is-hover"), ("selected", "selected"), ("playing", "playing"),
               ("pressed", "is-pressed"), ("disabled / unavailable", "is-disabled")]
    row_state = "".join(
        f'<div style="display:grid;grid-template-columns:200px 1fr;align-items:center"><span class="lm i2">{n}</span><div class="rows">'
        + (album_row(4, "Kelp Forest Choir", "4:05", "", True) if st == "playing" else album_row(4, "Kelp Forest Choir", "4:05", st))
        + '</div></div>' for n, st in rstates)
    row_state += ('<div style="display:grid;grid-template-columns:200px 1fr;align-items:center;margin-top:28px"><span class="lm i2">focus-visible<br><span class="ls i3">separate row · keyboard only</span></span><div class="rows">'
                  + album_row(5, "Neap", "2:57", "is-focus") + '</div></div>')
    rows_spec = (rows_variants + '<div class="ls i2" style="margin:44px 0 16px">ROW STATE MATRIX (ALBUM VARIANT; SAME RULES FOR ALL FIVE)</div>'
                 + f'<div style="display:flex;flex-direction:column;gap:0;max-width:1300px">{row_state}</div>'
                 + '<div class="note" style="margin-top:20px;max-width:1300px">Click row = <b>select</b> · click title = play · double-click / Return = <b>play</b> · hover reveals ▶ in the index cell and options (also on focus or selection, right-click or Shift + F10). '
                   '<b>No hover indent</b> — the old 12pt shift made text jitter. Playing = magenta title + equaliser glyph, never a fill. Selected = ink4 fill. Keyboard focus = ink outline, never combined with the selected fill in the same frame.</div>')

    cards = (f'<div style="display:grid;grid-template-columns:repeat(6,200px);gap:28px">'
             + media_card(1, "Low Tide Atlas", "MARISOL VEGA · 2021")
             + media_card(2, "Signal &amp; Static", "THE HARBOR LINES · 2019", "is-hover")
             + media_card(3, "Paper Moons", "IDA KESSLER · 2023", "is-pressed")
             + media_card(7, "夜行列车", "林夕岚 · 2022", "", cjk=True)
             + media_card(4, LONG[0], "MARISOL VEGA &amp; THE NIGHT SHIFT…")
             + '<div class="card"><div class="sk shine" style="aspect-ratio:1/1"></div><div class="sk line" style="width:80%;margin-top:4px"></div><div class="sk line" style="width:50%;height:8px"></div></div>'
             + '</div><div style="display:grid;grid-template-columns:repeat(6,200px);gap:28px;margin-top:14px">'
             + "".join(f'<span class="ls i2">{s}</span>' for s in ["default", "hover · lift 3 · disc", "pressed", "cjk title", "long title → ellipsis", "loading skeleton"])
             + '</div><div class="note" style="margin-top:20px">The hover disc is a <b>real button</b> (plays without navigating); the rest of the card opens the detail. Playlist card uses a 2×2 mosaic of <b>its own</b> tracks only; an empty list shows the dashed placeholder — never unrelated albums.</div>'
             + f'<div style="display:flex;gap:28px;margin-top:28px"><div style="width:200px"><div class="mosaic">{cover(1)}{cover(2)}{cover(8)}{cover(4)}</div><div class="t2" style="margin-top:12px">road at night</div><div class="ls i2" style="margin-top:4px">24 TRACKS · 1 H 32 M</div></div>'
             + '<div style="width:200px"><div class="mosaic-empty">+</div><div class="t2" style="margin-top:12px">new list</div><div class="ls i2" style="margin-top:4px">EMPTY · ADD TRACKS</div></div></div>')

    gcol = ["#C4502F", "#E9C46A", "#2A9D8F", "#8C3F6B", "#27496D", "#B9A27A"]
    gnames = [("ambient", 128, 1), ("jazz", 64, 5), ("synthwave", 212, 4), ("mandopop", 38, 7), ("techno", 91, 11), ("folk", 57, 3)]
    genres = (f'<div style="display:grid;grid-template-columns:repeat(6,1fr);gap:16px">'
              + "".join(f'<div class="genre {"is-hover" if k==1 else ""}" style="--sw:{gcol[k]}"><div class="art">{cover(cv)}</div><span class="gn">{n}</span><span class="gc">{c} TRACKS · {max(2,c//12)} ALBUMS</span></div>'
                        for k, (n, c, cv) in enumerate(gnames))
              + '</div><div class="note" style="margin-top:16px">Genre tile: surfaceElevated + 3pt stripe drawn from the genre’s <b>most-played cover</b> (art colour stays in art — the UI accent does not). Click opens a <b>genre result page</b>, not just a query string.</div>')

    inputs = (f'<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:40px">'
              f'<div><div class="ls i2" style="margin-bottom:12px">EMPTY</div><div class="uinput"><span class="v ph">playlist name</span></div></div>'
              f'<div><div class="ls i2" style="margin-bottom:12px">FOCUSED · TYPING</div><div class="uinput on"><span class="v">road at night<span class="caret"></span></span></div></div>'
              f'<div><div class="ls i2" style="margin-bottom:12px">ERROR</div><div class="uinput err"><span class="v">road at night</span></div><div class="ls acc" style="margin-top:10px">A PLAYLIST WITH THIS NAME EXISTS</div></div>'
              f'<div><div class="ls i2" style="margin-bottom:12px">SEARCH FIELD · d3 · with clear</div><div class="uinput on" style="align-items:center"><span style="color:var(--rz-ink-2)">{ic("search",28)}</span><span class="v">tide<span class="caret"></span></span><span class="kbd">ESC</span></div></div></div>')

    def sheet_box(w, h, inner):
        return f'<div style="position:relative;width:{w}px;height:{h}px;background:var(--rz-paper);overflow:hidden;border:var(--rz-stroke-hairline)"><div class="scrim"></div>{inner}</div>'
    name_sheet = sheet_box(640, 400, '<div class="sheet" style="left:40px;right:40px;top:60px">'
                           '<div class="ls i2">NEW PLAYLIST</div><div class="uinput on"><span class="v">road at night<span class="caret"></span></span></div>'
                           f'<div class="acts"><span class="ls i3 hint">↵ CREATE · ESC CANCEL</span>{btn("Cancel","ghost","s")}{btn("Create","primary","s")}</div></div>')
    del_sheet = sheet_box(640, 400, '<div class="sheet" style="left:40px;right:40px;top:70px">'
                          '<div class="ls acc">DELETE PLAYLIST</div><div class="d4">delete “road at night”?</div>'
                          '<div class="bd i2">24 tracks will be removed from this list. The songs stay in your library. You can undo for 8 seconds.</div>'
                          f'<div class="acts">{btn("Cancel","ghost","s")}{btn("Delete playlist","primary","s")}</div></div>')
    picker_rows = "".join(
        f'<div style="display:grid;grid-template-columns:22px 48px 1fr auto;gap:14px;align-items:center;padding:10px 0;border-bottom:var(--rz-stroke-hairline)">'
        f'<span style="width:16px;height:16px;border:1px solid {"var(--rz-accent)" if on else "var(--rz-ink-3)"};background:{"var(--rz-accent)" if on else "transparent"};display:grid;place-items:center;color:var(--rz-paper)">{ic("check",12) if on else ""}</span>'
        f'{cover(cv,48)}<span><span class="t2" style="display:block">{n}</span><span class="ls i2">{c} TRACKS</span></span><span class="ls i3">{"ALREADY IN" if dup else ""}</span></div>'
        for n, c, cv, on, dup in [("road at night", 24, 4, True, False), ("sunday slow", 11, 5, False, True), ("focus · no vocals", 52, 6, False, False), ("海边", 9, 12, False, False)])
    track_rows = "".join(
        f'<div style="display:grid;grid-template-columns:16px 1fr 140px;gap:12px;align-items:center;padding:10px 0;border-bottom:var(--rz-stroke-hairline)">'
        f'<span style="width:16px;height:16px;border:1px solid {"var(--rz-accent)" if on else "var(--rz-ink-3)"};background:{"var(--rz-accent)" if on else "transparent"};display:grid;place-items:center;color:var(--rz-paper)">{ic("check",11) if on else ""}</span>'
        f'<span class="t3 ell">{t}</span><span class="ls i2 ell">{a}</span></div>'
        for t, a, on in [("Low Tide", "MARISOL VEGA", True), ("Tidewater Hymn", "IDA KESSLER", True), ("Riptide Signal", "THE HARBOR LINES", False),
                         ("潮汐 (Tide)", "林夕岚", True), ("Against the Tide, Slowly", "AURELIA MOSS", False), ("Neap", "OTTO BRANDT QUARTET", False)])
    track_picker = sheet_box(640, 560, '<div class="sheet" style="left:40px;right:40px;top:28px;bottom:28px;gap:16px">'
                             '<div style="display:flex;justify-content:space-between;align-items:baseline"><span class="ls acc">ADD TRACKS</span><span class="ls i2">3 SELECTED</span></div>'
                             '<div class="uinput on" style="padding-bottom:6px"><span class="t2">tide<span class="caret"></span></span></div>'
                             f'<div style="flex:1;overflow:hidden">{track_rows}</div>'
                             f'<div class="acts">{btn("Cancel","ghost","s")}<span style="flex:1"></span>{btn("Add selected tracks","primary","s")}</div></div>')
    picker = sheet_box(640, 560, '<div class="sheet" style="left:40px;right:40px;top:28px;bottom:28px;gap:18px">'
                       '<div style="display:flex;justify-content:space-between;align-items:baseline"><span class="ls i2">ADD 3 TRACKS TO…</span><span class="ls i3">⌘F FILTER</span></div>'
                       f'<div class="uinput" style="padding-bottom:6px"><span style="color:var(--rz-ink-3)">{ic("search",18)}</span><span class="t1 i3">filter playlists</span></div>'
                       f'<div style="flex:1;overflow:hidden">{picker_rows}</div>'
                       f'<div class="acts">{btn("New playlist","ghost","s","","+")}<span style="flex:1"></span>{btn("Cancel","ghost","s")}{btn("Add to 1","primary","s")}</div></div>')
    sheets = (f'<div style="display:grid;grid-template-columns:repeat(2,640px);gap:56px 40px;align-items:start">'
              f'<div>{name_sheet}<div class="ls i2" style="margin-top:12px">NAME · RENAME — 560 wide · underline input · ↵ default</div></div>'
              f'<div>{del_sheet}<div class="ls i2" style="margin-top:12px">DELETE — 560 wide · explicit verb · Return = Delete · undo toast</div></div>'
              f'<div>{track_picker}<div class="ls i2" style="margin-top:12px">TRACK PICKER — 640 × 560 · add tracks to this playlist · filter + zero radius checks</div></div>'
              f'<div>{picker}<div class="ls acc" style="margin-top:12px">PLAYLIST PICKER — TARGET · NOT BUILT YET · ALREADY IN + NEW PLAYLIST</div></div></div>'
              '<div class="note" style="margin-top:20px">Sheets are presented as <b>real modal sheets</b> (SwiftUI .sheet on the window) so ⌘1–5 / Space are blocked behind them and VoiceOver traps focus. Padding 32, surfaceElevated, elevation 2, buttons S (Cancel = Ghost, confirm = Primary). <b>Platform exception:</b> macOS draws the sheet container with its own corner radius; we accept it and keep everything inside the sheet at radius 0. No private API to square it off.</div>')

    def toast_box(inner):
        return f'<div style="position:relative;height:72px">{inner}</div>'
    toasts = (f'<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:40px">'
              + toast_box(f'<div class="toast" style="left:0;top:12px"><span class="msg">Added 3 tracks to <b>road at night</b></span></div>')
              + toast_box(f'<div class="toast" style="left:0;top:12px"><span class="msg">Removed “Neap” from road at night</span>{btn("Undo","ghost","s")}<span class="kbd">⌘Z</span></div>')
              + toast_box(f'<div class="toast err" style="left:0;top:12px"><span style="color:var(--rz-accent)">{ic("warn",16)}</span><span class="msg">Couldn’t save playlist — disk is read-only</span>{btn("Dismiss","ghost","s")}</div>')
              + '</div><div class="note" style="margin-top:8px">Bottom-centre, 20pt above the mini player (92pt from the window bottom). Info 4s · with Undo 8s · paused on hover. Errors stay until dismissed. Every toast is announced to VoiceOver.</div>')

    def state_panel(tag, title, body, actions, icon=None):
        ico = f'<div style="color:var(--rz-ink-3);margin-bottom:20px">{ic(icon,32)}</div>' if icon else ""
        return (f'<div class="panel" style="height:340px;display:flex;flex-direction:column;justify-content:flex-end">{ico}'
                f'<div class="ls {"acc" if tag.startswith("ERROR") else "i2"}">{tag}</div><div class="d4" style="margin-top:12px">{title}</div>'
                f'<div class="bdl i2" style="margin-top:12px;max-width:400px">{body}</div><div style="display:flex;gap:12px;margin-top:24px">{actions}</div></div>')
    sk_rows = "".join(f'<div style="display:grid;grid-template-columns:28px 1fr 56px;gap:20px;align-items:center;height:56px;border-bottom:var(--rz-stroke-hairline)"><div class="sk line" style="width:20px"></div><div class="sk line shine" style="width:{w}%"></div><div class="sk line" style="width:40px"></div></div>' for w in (62, 48, 70, 40))
    empties = (f'<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:28px">'
               + state_panel("PLAYLISTS · EMPTY", "no playlists yet", "Make a list, then add songs from any album with options → add to playlist.", btn("New playlist", "secondary", "", "", "+") + '<span class="kbd" style="align-self:center">⌘N</span>', "plus")
               + state_panel("NOT FOUND · 404", "album not found", "It may have been removed from your Music folder or the source was disconnected.", btn("Back", "secondary", "", "", "←") + btn("Go to albums", "ghost"), "search")
               + state_panel("ERROR · LOCAL", "search is unavailable", "The library index couldn’t be read. Your music is untouched.", btn("Try again", "primary") + btn("Library sources…", "ghost"), "warn")
               + f'<div class="panel" style="height:340px"><div class="ls i2" style="margin-bottom:18px">LOADING · SKELETON</div><div class="sk shine" style="height:44px;width:60%"></div><div style="height:20px"></div>{sk_rows}<div class="ls i3" style="margin-top:14px">NO SPINNER · SHIMMER 1.2s · REDUCE MOTION = STATIC</div></div>'
               + '</div>')

    body = (board_head("components", "RESONANT · macOS<br>STATES · DEFAULT / HOVER / PRESSED / FOCUS-VISIBLE / DISABLED")
            + sec("01", "buttons", "Primary (magenta) · Secondary (ink4 outline) · Ghost. S / M / L.", buttons)
            + sec("02", "icon buttons · play disc", "Hover wash, tooltip, shortcut. Play is always magenta.", ibtns)
            + sec("03", "pivot · chips · back", "PivotNav and FilterChipRow share one state model.", pivots)
            + sec("04", "track rows", "Six legacy rows → five variants on one grid, one state model.", rows_spec)
            + sec("05", "media card", "Album · playlist · artist share one card.", cards)
            + sec("06", "genre tile", "", genres)
            + sec("07", "underline input", "", inputs)
            + sec("08", "modal sheets", "Name · Delete · Picker.", sheets)
            + sec("09", "toast", "Confirmation, undo, error.", toasts)
            + sec("10", "empty · not found · error · loading", "Every route has all four.", empties))
    return page("Resonant — Components", W, H, body)

# ==========================================================================
# 03 · Home & Browse
# ==========================================================================

# Home geometry. The same numbers drive tools/home_prototype.tpl.html.
HOME = {
    1440: dict(h=900, L=56, cover=288, gap=32, top=156, peek=173, below=56, artist=36, agap=12, row=28, btn=44, light=104),
    900: dict(h=600, L=32, cover=184, gap=24, top=104, peek=104, below=44, artist=28, agap=8, row=26, btn=36, light=64),
}
# background tint per stand-in cover: oklch chroma, hue
TINT = {1: (.10, 38), 2: (.06, 235), 3: (.035, 80), 4: (.10, 345), 5: (.05, 145), 6: (.035, 80), 7: (.06, 62), 8: (.07, 188),
        9: (.10, 15), 10: (.08, 262), 11: (.06, 75), 12: (.09, 250)}
# left side bearing (em) of Barlow Condensed lowercase + digits, so the first letter's ink sits on the gutter
LSB = dict(a=.046, b=.069, c=.056, d=.056, e=.056, f=.031, g=.056, h=.069, i=.054, j=-.02, k=.069, l=.063, m=.069, n=.069, o=.056,
           p=.075, q=.056, r=.069, s=.048, t=.03, u=.063, v=.027, w=.027, x=.022, y=.02, z=.038)
ASC = 0.74  # ascender ink height of Barlow Condensed lowercase, em


def is_cjk(t: str) -> bool:
    return any("\u3040" <= c <= "\u9fff" for c in t)


def hero_title(lines: list[str], size: int, light: int, note: str = "", small: bool = False) -> tuple[str, float]:
    """Title block and the distance from its box top to the top of the first line's ink."""
    zh = is_cjk("".join(lines))
    lh = round(size * (1.08 if zh else .905))
    weight = 300 if zh or size <= light else 200
    rows = "".join(f'<div style="margin-left:{-(.06 if zh else LSB.get(x[0], .05)) * size:.1f}px{"" if i == 0 else ";color:var(--rz-on-art-55)"}">{x}</div>'
                   for i, x in enumerate(lines))
    ink = (lh - size * 1.4) / 2 + size * 1.06 - size * .86 if zh else (lh - size * 1.2) / 2 + size - size * ASC
    n = f'<div class="hero-note{" s" if small else ""}">{note}</div>' if note else ""
    return f'<div class="hero-title{" cjk" if zh else ""}" style="font-size:{size}px;line-height:{lh}px;font-weight:{weight}">{rows}</div>{n}', ink


def home_bg(cv: int, w: int, dx: float = 0, opacity: float = 1) -> str:
    c, h = TINT[cv]
    side = w + 448
    top = ((700 if w == 1100 else HOME[w]["h"]) - side) * .31
    return (f'<div class="hero-bg" style="opacity:{opacity}"><div class="cover cv{cv}" style="position:absolute;left:{-224 + dx:.0f}px;top:{top:.0f}px;width:{side}px;height:{side}px"></div>'
            f'<i style="background:oklch(.56 {c} {h})"></i></div>')


def home_panel(item: dict, w: int, r: float = 0) -> str:
    """One album at offset r (0 = resting, 1 = the next one, peeking). Layers travel at different speeds."""
    g = HOME[w]
    step = w - g["peek"]
    a = abs(r)
    lag = r if a >= 1 else (1 if r > 0 else -1) * (.45 * a + .55 * a ** 3)
    dim = 1 - .45 * min(1, a)
    top = g["h"] - 72 - g["below"] - g["cover"]
    title, ink = hero_title(item["lines"], item["size"][0 if w == 1440 else 1], g["light"], item.get("note", ""), w == 900)
    x = g["L"] + g["cover"] + g["gap"]
    tracks = item["tracks"]
    cap = 6 if w == 1440 else 3
    total = item.get("total", len(tracks))
    rows = [(t, "") for t in tracks] if total <= cap else [(t, "") for t in tracks[:cap - 1]] + [(f"{total - cap + 1} more", " more")]
    out = [f'<div class="lay" style="left:{g["L"] + lag * step:.0f}px;top:{g["top"] - ink:.1f}px;opacity:{dim:.2f}">{title}</div>',
           f'<div class="lay" style="left:{g["L"] + r * step:.0f}px;top:{top}px;opacity:{dim:.2f}">{cover(item["cv"], g["cover"])}</div>']
    fade = max(0, 1 - 1.4 * a)
    def text(j: int, cls: str, html: str, y: int) -> None:
        if fade:
            out.append(f'<div class="lay {cls}" style="left:{x + r * step + min(1, a) * (70 + j * 38):.0f}px;top:{y}px;opacity:{fade:.2f}">{html}</div>')
    text(0, "hero-artist ell" + (" cjk" if is_cjk(item["artist"]) else ""), item["artist"], top - (5 if w == 1440 else 4))
    for j, (t, c) in enumerate(rows):
        text(j + 1, "hero-track ell" + c + (" cjk" if is_cjk(t) else ""), t, top + g["artist"] + g["agap"] + j * g["row"])
    text(len(rows) + 1, "hero-acts", btn("play album", "primary", "hero") + btn("view tracks", "secondary", "hero"), top + g["cover"] - g["btn"])
    return "".join(out)


HOME_ITEMS = {
    "tide": dict(cv=1, lines=["low tide", "atlas"], size=(168, 84), artist="Marisol Vega", total=10,
                 tracks=["Undertow", "Salt Lines", "Atlas, Unfolded", "Kelp Forest Choir", "Neap"]),
    "glass": dict(cv=8, lines=["northern", "glass"], size=(168, 84), artist="Aurelia Moss",
                  tracks=["Northern Glass", "Cold Harbour", "Against the Tide, Slowly"]),
    "fernweh": dict(cv=5, lines=["fernweh"], size=(168, 104), artist="Otto Brandt Quartet", tracks=["Fernweh", "Zugvögel"]),
    "train": dict(cv=7, lines=["夜行列车"], size=(144, 88), artist="林夕岚", tracks=["夜行列车", "潮汐 (Tide)", "末班站台", "灯塔"]),
    "sea": dict(cv=12, lines=["潮汐与灯塔之间的", "漫长夏天和海边来信"], size=(112, 72), artist="青木 澄", tracks=["海の記憶", "灯塔", "漫长夏天"]),
    "long": dict(cv=4, lines=["the unbearable lightness", "of being awake at 4 a.m."], size=(132, 64), note="deluxe edition · 2024 remaster",
                 artist="Marisol Vega &amp; The Night Shift Orchestra", total=14,
                 tracks=["The Unbearable Lightness of Being Awake at 4 A.M.", "Streetlight Sonata", "Second Coffee", "Kitchen Radio", "Half Past"]),
}


def home_window(key: str, nxt: str, w: int = 1440, at: float = 0, index: int = 0) -> str:
    g = HOME[w]
    a, b = HOME_ITEMS[key], HOME_ITEMS[nxt]
    compact = w == 900
    bg = home_bg(a["cv"], w, -200 * at) + (home_bg(b["cv"], w, 200 * (1 - at), at) if at else "")
    dots = "".join(f'<i class="{"on" if i == index else ""}"></i>' for i in range(12))
    body = (f'{bg}<div class="hero-shade"></div>{home_panel(a, w, -at)}{home_panel(b, w, 1 - at)}'
            f'<div class="hero-dots" style="left:{g["L"]}px;bottom:{72 + (28 if not compact else 18)}px">{dots}</div>'
            + pivotbar("home", compact=compact) + '<div style="flex:1"></div>' + mini(compact=compact))
    return win(w, g["h"], body, "home" + (" compact" if compact else ""))


def home_spec() -> str:
    rows = [("Pivot", "Barlow Condensed 300", "40 / 48", "32 / 40", "Ink on gutter x 56, top 48. Others 55% ink. Gap 40."),
            ("Title", "Barlow Condensed 200, ≤ 104 uses 300", "168 · 132 · 104 · 80", "104 · 84 · 64 · 48", "Largest step that fits. First line’s ink starts at y 156. Lines 1 / 2 at 100% / 55%."),
            ("Title · CJK", "PingFang SC 300, no tracking", "144 · 112 · 88 · 68", "88 · 72 · 56 · 40", "0.86 × the Latin step: a CJK glyph fills its box."),
            ("Edition", "Barlow Condensed 400", "24 / 32", "20 / 24", "Anything in brackets leaves the title and drops here."),
            ("Artist", "Barlow Condensed 300 (CJK 30)", "36 / 36", "28 / 28", "Ink top aligns with the cover’s top edge."),
            ("Tracks", "Barlow Condensed 400 (CJK 18)", "20 / 28", "18 / 26", "80% ink. Max 6 lines (compact 3), then “N more” at 55%. Playing track is accent."),
            ("Buttons", "Barlow Condensed 500", "18 · 44 high", "17 · 36 high", "Bottom edge aligns with the cover’s bottom edge."),
            ("Player", "Barlow Condensed 400", "20 / 24 + 16 / 20", "same", "Art on the gutter, under the cover’s left edge.")]
    cols = "grid-template-columns:150px 340px 220px 200px 1fr"
    table = (f'<div class="rowhead" style="{cols};padding-left:0"><span>Text</span><span>Face</span><span>1440</span><span>900</span><span>Position</span></div>'
             + "".join(f'<div style="display:grid;{cols};column-gap:20px;padding:13px 0;border-bottom:var(--rz-stroke-hairline);align-items:baseline">'
                       f'<span class="t2">{a}</span><span class="bd i2">{b}</span><span class="num">{c}</span><span class="num i2">{d}</span><span class="bd i2">{e}</span></div>' for a, b, c, d, e in rows))
    def rule(t, d):
        return f'<div><div class="t1">{t}</div><div class="bdl i2" style="margin-top:8px">{d}</div></div>'
    rules = "".join(rule(*x) for x in [
        ("Background", "The album’s own cover, greyscale, window width + 448, multiplied by one tint taken from the cover (oklch L .56, C ≤ .12). It colours the background only; controls stay magenta."),
        ("Switching", "Keys retarget the moving spring (ω 9.4/s, ≤900 ms). Drag or swipe directly. Release past 18% or flick past 4% at &gt;1 page/s. Art drifts 200, title trails, cover 1:1, rows offset 38."),
        ("Long names", "Try 168 → 132 → 104 → 80, at most 2 / 2 / 2 / 3 lines. Break at spaces, then at word boundaries, never leaving one CJK character alone. Ellipsis only after the last step; hover shows the full name."),
        ("Limits", "Title stops 119 short of the window edge, so it never touches the next album. Artist and track names are one line, 600 wide (compact 440). Reduce Motion: cross-fade, nothing travels.")])
    return (f'<div style="margin-bottom:96px">{label("3.1h", "Home · type, position, behaviour", "interactive: Home-Prototype.html")}'
            f'<div class="panel" style="padding:40px;display:grid;grid-template-columns:1.5fr 1fr;gap:80px"><div>{table}</div>'
            f'<div style="display:grid;grid-template-columns:1fr 1fr;gap:40px 48px;align-content:start">{rules}</div></div></div>')


# The same stand-in covers as components.css .cv1-.cv12, as SVG, for the interactive prototype.
FONT_FILES = {200: "BarlowCondensed-ExtraLight.ttf", 300: "BarlowCondensed-Light.ttf", 400: "BarlowCondensed-Regular.ttf", 500: "BarlowCondensed-Medium.ttf"}
COVER_SVG = {
    1: '<rect width="100" height="100" fill="#C4502F"/><circle cx="59" cy="41" r="23" fill="#EFD9B4"/>',
    2: '<rect width="100" height="100" fill="#1E3A4C"/><path fill="#E9C46A" d="M0 55h100v12H0z"/><path fill="#E9C46A" opacity=".6" d="M0 70h100v4H0z"/>',
    3: '<rect width="100" height="100" fill="#E8E2D6"/><path fill="#121212" d="M12 12h50v76H12z"/>',
    4: '<linearGradient id="g" x1=".25" y1="0" x2=".6" y2="1"><stop stop-color="#3D2C5E"/><stop offset=".6" stop-color="#8C3F6B"/><stop offset="1" stop-color="#E07A5F"/></linearGradient><rect width="100" height="100" fill="url(#g)"/>',
    5: '<rect width="100" height="100" fill="#3E5641"/><circle cx="25" cy="75" r="43" fill="none" stroke="#D7C9A7" stroke-width="4"/>',
    7: '<rect width="100" height="100" fill="#B9A27A"/><path fill="#2F2B25" d="M50 0h50v100H50z"/><path fill="#C4502F" d="M30 30h40v40H30z"/>',
    8: '<radialGradient id="g" cx=".3" cy=".3" r=".99"><stop stop-color="#5FA8A0"/><stop offset=".55" stop-color="#20403F"/><stop offset="1" stop-color="#0F1B1B"/></radialGradient><rect width="100" height="100" fill="url(#g)"/>',
    9: '<rect width="100" height="100" fill="#5B1F2A"/><path fill="none" stroke="#F1C6A8" d="M10 10h80v80H10z"/>',
    10: '<rect width="100" height="100" fill="#D9D4C7"/><path fill="#233D7A" d="M0 0h100v33H0z"/><path fill="#C9392F" d="M0 67h100v33H0z"/>',
    12: '<linearGradient id="g" x1="0" y1="1" x2="0" y2="0"><stop stop-color="#0E1A2B"/><stop offset=".55" stop-color="#27496D"/><stop offset="1" stop-color="#8FB8DE"/></linearGradient><rect width="100" height="100" fill="url(#g)"/><path fill="#0B1420" d="M0 70h100v30H0z"/><circle cx="69" cy="37" r="11" fill="#F1C6A8"/>',
}
PROTO_LIBRARY = [
    [1, "Low Tide Atlas", "Marisol Vega", ["Undertow", "Salt Lines", "Atlas, Unfolded", "Kelp Forest Choir", "Neap", "Harbour Lights at Dusk", "Low Tide", "Drift Map", "Estuary", "Slack Water"]],
    [8, "Northern Glass", "Aurelia Moss", ["Northern Glass", "Cold Harbour", "Against the Tide, Slowly"]],
    [7, "夜行列车", "林夕岚", ["夜行列车", "潮汐 (Tide)", "末班站台", "灯塔"]],
    [5, "Fernweh", "Otto Brandt Quartet", ["Fernweh", "Zugvögel"]],
    [4, "Velvet Interstate", "Nightcoach", ["Velvet Interstate", "Exit 41", "Motel Pool", "High Beams"]],
    [12, "海の記憶", "青木 澄", ["海の記憶"]],
    [2, "Signal & Static", "The Harbor Lines", ["Signal & Static", "Under the Pier", "Riptide Signal"]],
    [9, "Saint Ember", "Red Meridian", ["Saint Ember", "Ash Wednesday Radio"]],
]
PROTO_LONG = [
    [4, "The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]", "Marisol Vega & The Night Shift Orchestra", ["The Unbearable Lightness of Being Awake at 4 A.M.", "Streetlight Sonata", "Second Coffee", "Kitchen Radio", "Half Past", "Blue Hour", "First Tram"]],
    [12, "潮汐与灯塔之间的漫长夏天和海边来信", "青木 澄", ["海の記憶", "灯塔", "漫长夏天"]],
    [10, "Counterclockwisenesses", "Les Formes", ["Counterclockwisenesses"]],
    [1, "What the Lighthouse Keeper Wrote Down on the Backs of Forty Unsent Postcards While He Waited for the Last Boat to Come Around the Point and Carry Every One of Them Home", "The Harbor Lines", ["Postcard One", "Postcard Two"]],
    [3, "4", "Ida Kessler", ["Paper Moons", "Tidewater Hymn"]],
]


def home_prototype() -> str:
    """Interactive Home: swipe, wheel, drag or arrow keys; keys 1 / 2 / 3 switch library, long names, window size."""
    uri = {c: "data:image/svg+xml," + quote(f'<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="1200" viewBox="0 0 100 100">{b}</svg>')
           for c, b in COVER_SVG.items()}
    faces = "".join(f'@font-face{{font-family:BC;font-weight:{w};src:url("ds/resonant/fonts/%FONT_{w}%")}}' for w in (200, 300, 400, 500))
    for w, n in FONT_FILES.items():
        faces = faces.replace(f"%FONT_{w}%", n)
    t = (Path(__file__).parent / "home_prototype.tpl.html").read_text()
    for k, v in {"%FONTS%": faces, "%MINI%": mini(interactive=True), "%COVERS%": json.dumps(uri), "%ALBUMS%": json.dumps(PROTO_LIBRARY, ensure_ascii=False),
                 "%LONG%": json.dumps(PROTO_LONG, ensure_ascii=False)}.items():
        t = t.replace(k, v)
    return t


def albums_window(bare: bool = False) -> str:
    cards = "".join(media_card(x[3], x[0], f"{x[1].upper()} · {x[2]}", "is-hover" if i == 2 else "", cjk=not x[0].isascii())
                    for i, x in enumerate(ALBUMS[:11])) + media_card(4, LONG[0], "MARISOL VEGA &amp; THE NIGHT SHIFT ORCHESTRA") + "".join(media_card(c, t, a, cjk=not t.isascii()) for c, t, a in MORE_ALBUMS)
    right = '<div class="chips"><span class="lab">SORT</span><span class="chip sel">A → Z</span><span class="chip">Artist</span><span class="chip">Year</span><span class="chip">Added</span></div>'
    body = (pivotbar("albums") + page_head("COLLECTION · 248 ALBUMS · A → Z", right)
            + f'<div style="flex:1;overflow:hidden;padding:24px 56px 0"><div style="display:grid;grid-template-columns:repeat(6,1fr);gap:40px 24px">{cards}</div></div>'
            + mini(show_next=True, elapsed=6))
    return (window if bare else win)(1440, 900, body)


def album_detail_window(compact: bool = False, long: bool = False) -> str:
    g = 32 if compact else 56
    w = 900 if compact else 1440
    cov = 144 if compact else 288
    cv = 4 if long else 1
    rows = "".join(album_row(i + 1, t, d, playing=(i == 1 and not long)) for i, (t, d) in enumerate(TRACKS[: (5 if compact else 7)]))
    lines, size = (["the unbearable lightness", "of being awake at 4 a.m."], 80) if long else (["low tide atlas"], 64 if compact else 132)
    title, _ = hero_title(lines, size, 104)
    if long:
        title += '<div class="hero-note">deluxe edition · 2024 remaster</div>'
    artist = "Marisol Vega &amp; The Night Shift Orchestra" if long else "Marisol Vega"
    small = " s" if compact else ""
    words = ["shuffle", "add to queue", "add to playlist"]
    tools = "".join(f'<span class="action-word">{name}</span>' for name in words)
    header = (f'<div style="display:flex;gap:{24 if compact else 32}px;padding:{12 if compact else 20}px {g}px 0">'
              f'{cover(cv, cov)}<div style="min-width:0;flex:1;height:{cov}px;display:flex;flex-direction:column;justify-content:space-between">'
              f'<div>{title}</div><div><div class="t1 ell" style="margin-bottom:{10 if compact else 16}px">{artist}<span style="color:var(--rz-on-art-55)">&ensp;2021, 10 tracks, 46 min</span></div>'
              f'<div class="hero-acts" style="display:flex">{btn("play album", "primary", "hero" + small)}{tools}</div></div></div></div>')
    body = (home_bg(cv, w) + '<div class="hero-shade list"></div>' + pivotbar("albums", compact=compact)
            + f'<div style="flex:1;overflow:hidden;position:relative">{back_row(g)}{header}<div class="rows on-art" style="padding:0 {g}px;margin-top:{8 if compact else 28}px">{rows}</div></div>'
            + mini(compact=compact))
    return win(w, 600 if compact else 900, body, "home" + (" compact" if compact else ""))


def album_detail_wide_short_window(w: int, h: int, annotate_hit: bool = False) -> str:
    """Wide, short Album detail (width >= 1280, height < 800): secondary 21, target 36, playlist box 100.

    Secondary font size follows width only; action height and playlist width need
    width >= 1280 AND height >= 800 for 44 / 110. Navigation stays 48 / 104 and back
    stays at y 120..148 (T = 148); compact header budget B = h - 352 - T.
    """
    assert w >= 1280 and h < 800
    g, t_back = 56, 148
    budget = h - 352 - t_back
    first_top = t_back + budget
    cover_h = min(144, budget)
    cover_y = first_top - cover_h
    col_x = g + cover_h + 24
    ay = first_top - 36
    title_html, _ = hero_title(["low tide atlas"], 64, 104)
    title_y = ay - 8 - 28 - 12 - 58
    tools = (
        '<span class="btn btn-primary hero s" style="flex:none">play album</span>'
        '<span style="font:400 21px/1 var(--rz-font-display);color:#bdb8b1;white-space:nowrap">shuffle</span>'
        '<span style="font:400 21px/1 var(--rz-font-display);color:#bdb8b1;white-space:nowrap">add to queue</span>'
        '<span style="width:100px;height:36px;flex:none;display:inline-flex;align-items:center;'
        'font:400 21px/1 var(--rz-font-display);color:#bdb8b1;white-space:nowrap">add to playlist</span>'
    )
    stats = ('<div class="t1 ell" style="font-size:22px;line-height:28px">Marisol Vega'
             '<span style="color:var(--rz-on-art-55)">&ensp;2021, 10 tracks, 46 min</span></div>')
    parts = []
    for i, (t, d) in enumerate(TRACKS[:5]):
        ry = first_top + i * 56 - 104
        more_opacity = "0.85" if i == 1 else "0"
        row_bg = "background:rgba(255,255,255,.045);" if i == 1 else ""
        if annotate_hit and i == 0:
            row = (
                f'<div style="position:absolute;left:{g}px;width:{w - 2 * g}px;top:{ry}px;height:56px;'
                f'display:flex;align-items:center;border-bottom:0.5px solid var(--rz-on-art-12)">'
                f'<span style="width:28px;flex:none;outline:1px dashed rgba(255,255,255,.45);outline-offset:-1px;'
                f'font:var(--rz-numeric);color:var(--rz-on-art-55)">{i + 1:02d}</span>'
                f'<span style="width:12px;flex:none"></span>'
                f'<span style="display:inline-block;height:26px;line-height:26px;flex:none;'
                f'font:var(--rz-title-1);color:var(--rz-ink);outline:1.5px dashed var(--rz-accent);'
                f'outline-offset:2px;background:rgba(255,79,163,.09)">{t}</span>'
                f'<span style="flex:1;align-self:stretch;display:flex;align-items:center;justify-content:center;'
                f'margin:6px 12px;background:rgba(255,255,255,.035);border:1px dashed rgba(255,255,255,.14)">'
                f'<span style="font:500 11px/16px JetBrains Mono,monospace;letter-spacing:.06em;color:var(--rz-on-art-55)">'
                f'SELECT ONLY · 0 PLAY</span></span>'
                f'<span style="width:84px;height:56px;flex:none;display:inline-flex;align-items:center;justify-content:flex-end;font:400 21px/1 var(--rz-font-display);color:#bdb8b1">options</span>'
                f'<span style="width:56px;flex:none;text-align:right;font:var(--rz-numeric);color:var(--rz-on-art-72)">{d}</span></div>'
            )
        else:
            row = (
                f'<div style="position:absolute;left:{g}px;width:{w - 2 * g}px;top:{ry}px;height:56px;'
                f'display:flex;align-items:center;border-bottom:0.5px solid var(--rz-on-art-12);{row_bg}">'
                f'<span style="width:28px;flex:none;font:var(--rz-numeric);color:var(--rz-on-art-55)">{i + 1:02d}</span>'
                f'<span style="margin-left:12px;font:var(--rz-title-1);color:var(--rz-ink);line-height:26px">{t}</span>'
                f'<span style="flex:1"></span>'
                f'<span style="width:84px;height:56px;flex:none;display:inline-flex;align-items:center;justify-content:flex-end;font:400 21px/1 var(--rz-font-display);color:#bdb8b1;opacity:{more_opacity}">options</span>'
                f'<span style="width:56px;flex:none;text-align:right;font:var(--rz-numeric);color:var(--rz-on-art-72)">{d}</span></div>'
            )
        parts.append(row)
    content_h = h - 104 - 72
    body = (home_bg(4, 1440) + '<div class="hero-shade list"></div>' + pivotbar("albums")
            + f'<div style="position:relative;flex:none;height:{content_h}px;overflow:hidden">'
            + f'<div style="position:absolute;left:{g}px;top:{120 - 104}px;width:{w - 2 * g}px;height:28px;display:flex;align-items:center">{BACK}</div>'
            + f'<div style="position:absolute;left:{g}px;top:{cover_y - 104}px">{cover(4, cover_h)}</div>'
            + f'<div style="position:absolute;left:{col_x}px;top:{title_y - 104}px;width:{w - col_x - g}px">{title_html}</div>'
            + f'<div style="position:absolute;left:{col_x}px;top:{ay - 8 - 28 - 104}px;width:{w - col_x - g}px">{stats}</div>'
            + f'<div style="position:absolute;left:{col_x}px;top:{ay - 104}px;height:36px;display:flex;align-items:center;gap:18px">{tools}</div>'
            + "".join(parts) + '</div>'
            + mini(compact=False))
    desk = desktop(w, h, window(w, h, body, "home"))
    if not annotate_hit:
        return desk
    legend = (
        '<div style="width:1232px;margin:12px 0 0 224px;padding:14px 22px;background:#161512;border:1px solid rgba(255,255,255,.12);'
        'font:400 17px/25px var(--rz-font-display);color:var(--rz-ink-2);box-sizing:border-box">'
        '<div><b style="color:var(--rz-accent);font-weight:600">Pink dashed</b> = title play hit box: visible single-line text bounds '
        '(incl. spaces and …), height = line box (26).</div>'
        '<div><b style="color:var(--rz-ink);font-weight:600">Select only</b> = short-title right blank (shaded), number (01) and non-control whitespace: '
        'click selects, 0 playback requests. Drag never plays.</div>'
        '<div><b style="color:var(--rz-ink);font-weight:600">Play once</b> = title click, title double-click, row-body double-click, Return. '
        '⌘/⇧ click multi-selects. Options Return opens menu only.</div></div>'
    )
    return desk + legend


def playlists_window() -> str:
    pls = [("road at night", "24 TRACKS · 1 H 32 M", [1, 2, 8, 4]), ("sunday slow", "11 TRACKS · 48 M", [5, 3, 12, 9]),
           ("focus · no vocals", "52 TRACKS · 3 H 10 M", [6, 11, 8, 2]), ("海边", "9 TRACKS · 37 M", [12, 7, 1, 3]),
           ("kitchen radio", "31 TRACKS · 1 H 55 M", [10, 9, 4, 5]), ("new list", "EMPTY · ADD TRACKS", [])]
    def tile(n, s, cvs, hov=False):
        art = (f'<div class="mosaic">{"".join(cover(c) for c in cvs)}</div>' if cvs else '<div class="mosaic-empty">+</div>')
        cj = " cjk" if not n.isascii() else ""
        play_disc = '<span class="disc play">' + ic("play", 16) + '</span>'
        return f'<div class="card {"is-hover" if hov else ""}"><div class="cv-wrap">{art}{play_disc if cvs else ""}</div><div class="meta"><span class="ttl ell{cj}">{n}</span><span class="sub">{s}</span></div></div>'
    tiles = "".join(tile(n, s, c, i == 0) for i, (n, s, c) in enumerate(pls))
    right = btn("New playlist", "secondary", "", "", "+")
    body = (pivotbar("playlists") + page_head("YOUR LISTS · 6 TOTAL", right)
            + f'<div style="flex:1;overflow:hidden;padding:24px 56px 0"><div style="display:grid;grid-template-columns:repeat(6,1fr);gap:40px 24px">{tiles}</div></div>'
            + mini())
    return win(1440, 900, body)


def artists_window() -> str:
    arts = [("Aurelia Moss", "ELECTRONIC · 3 ALBUMS · 34 TRACKS", [8, 6, 11]), ("Corvid Ensemble", "CLASSICAL · 2 ALBUMS · 19 TRACKS", [6, 5]),
            ("Ida Kessler", "FOLK · 4 ALBUMS · 41 TRACKS", [3, 5, 9, 1]), ("Kinetic Unit", "TECHNO · 1 ALBUM · 9 TRACKS", [11]),
            ("Les Formes", "POP · 2 ALBUMS · 22 TRACKS", [10, 4]), ("林夕岚", "MANDOPOP · 2 ALBUMS · 20 TRACKS", [7, 12]),
            ("Marisol Vega", "AMBIENT · 5 ALBUMS · 52 TRACKS", [1, 2, 8, 4, 12])]
    def arow(i, n, s, cvs):
        hov = i == 2
        initials = "".join(w[0] for w in n.split()[:2]).lower() if n.isascii() else n[0]
        strip = "".join(cover(c, 56) for c in cvs[:4]) + (f'<span class="ls i2" style="align-self:center;margin-left:4px">+{len(cvs)-4}</span>' if len(cvs) > 4 else "")
        return (f'<div class="row {"is-hover" if hov else ""}" style="grid-template-columns:72px minmax(0,1fr) auto;min-height:96px;column-gap:24px">'
                f'<div style="width:72px;height:72px;background:var(--rz-surface-elevated);display:grid;place-items:center;font:200 40px/1 var(--rz-font-display);color:{"var(--rz-accent)" if hov else "var(--rz-ink-2)"}">{initials}</div>'
                f'<div style="min-width:0"><div class="d5 ell {"cjk" if not n.isascii() else ""}" style="color:{"var(--rz-accent)" if hov else "var(--rz-ink)"}">{n}</div><div class="ls i2" style="margin-top:8px">{s}</div></div>'
                f'<div style="display:flex;gap:8px">{strip}</div></div>')
    rows = "".join(arow(i, *a) for i, a in enumerate(arts))
    right = '<div class="chips"><span class="lab">SORT</span><span class="chip sel">A → Z</span><span class="chip">Most albums</span></div>'
    letters = "".join(f'<span class="ls {"i1" if c in "ACIKLM" else "i3"}" style="letter-spacing:0">{c}</span>' for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ#")
    body = (pivotbar("artists") + page_head("COLLECTION · 142 ARTISTS", right)
            + f'<div style="flex:1;overflow:hidden;padding:12px 56px 0;display:grid;grid-template-columns:1fr 20px;gap:24px"><div class="rows">{rows}</div>'
              f'<div style="display:flex;flex-direction:column;gap:5px;align-items:center;padding-top:8px">{letters}</div></div>'
            + mini())
    return win(1440, 900, body)


def search_window() -> str:
    top = (f'<div style="display:grid;grid-template-columns:repeat(5,1fr);gap:24px">'
           + media_card(1, "Low Tide Atlas", "ALBUM · MARISOL VEGA") + media_card(12, "海の記憶", "ALBUM · 青木 澄", cjk=True)
           + media_card(2, "Signal &amp; Static", "ALBUM · THE HARBOR LINES") + media_card(8, "Northern Glass", "ALBUM · AURELIA MOSS")
           + media_card(5, "Fernweh", "ALBUM · OTTO BRANDT QUARTET") + '</div>')
    songs = (search_row("Low Tide", "MARISOL VEGA · LOW TIDE ATLAS", 1, "3:39")
             + search_row("Tidewater Hymn", "IDA KESSLER · PAPER MOONS", 3, "4:21", "selected")
             + search_row("Riptide Signal", "THE HARBOR LINES · SIGNAL &amp; STATIC", 2, "3:58")
             + search_row("潮汐 (Tide)", "林夕岚 · 夜行列车", 7, "4:07")
             + search_row("Against the Tide, Slowly", "AURELIA MOSS · NORTHERN GLASS", 8, "6:30"))
    body = (pivotbar("search")
            + f'<div style="padding:24px 56px 0;flex:none"><div class="uinput on" style="align-items:center"><span style="color:var(--rz-ink-2)">{ic("search",34)}</span>'
              f'<span class="v">tide<span class="caret"></span></span><span class="ls i2">23 RESULTS</span><span class="kbd">ESC CLEAR</span></div>'
              f'<div class="chips" style="margin-top:18px"><span class="chip sel">All</span><span class="chip">Songs · 14</span><span class="chip">Albums · 5</span><span class="chip">Artists · 4</span></div></div>'
            + f'<div style="flex:1;overflow:hidden;padding:28px 56px 0;display:grid;grid-template-columns:1fr 1.15fr;gap:48px">'
              f'<div><div style="display:flex;justify-content:space-between;align-items:baseline;margin-bottom:16px"><span class="lm">Albums</span>{btn("Show all","ghost","s")}</div>'
              f'<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:28px 24px">{media_card(1, "Low Tide Atlas", "ALBUM · MARISOL VEGA")}{media_card(12, "海の記憶", "ALBUM · 青木 澄", cjk=True)}{media_card(9, "Saint Ember", "ALBUM · RED MERIDIAN")}</div>'
              f'<div style="display:flex;justify-content:space-between;align-items:baseline;margin:36px 0 16px"><span class="lm">Artists</span>{btn("Show all","ghost","s")}</div>'
              f'<div style="display:flex;gap:24px">' + "".join(f'<div style="display:flex;align-items:center;gap:12px"><span style="width:44px;height:44px;background:var(--rz-surface-elevated);display:grid;place-items:center;font:200 22px/1 var(--rz-font-display);color:var(--rz-ink-2)">{m}</span><span class="t2">{n}</span></div>' for m, n in [("tc", "Tidecaller"), ("mv", "Marisol Vega")]) + '</div></div>'
              f'<div><div style="display:flex;justify-content:space-between;align-items:baseline;margin-bottom:8px"><span class="lm">Songs</span>{btn("Show all","ghost","s")}</div><div class="rows">{songs}</div>'
              f'<div class="ls i3" style="margin-top:14px">↑ ↓ MOVE · ↵ PLAY · ⌘↵ OPEN ALBUM</div></div></div>'
            + mini())
    return win(1440, 900, body)


def search_empty_compact() -> str:
    gcol = ["#C4502F", "#E9C46A", "#2A9D8F", "#8C3F6B", "#27496D", "#B9A27A"]
    gn = [("ambient", 128, 1), ("jazz", 64, 5), ("synthwave", 212, 4), ("mandopop", 38, 7), ("techno", 91, 11), ("city pop", 57, 12)]
    tiles = "".join(f'<div class="genre" style="--sw:{gcol[k]};min-height:104px"><div class="art" style="width:64px;height:64px">{cover(cv)}</div><span class="gn {"cjk" if False else ""}" style="font-size:26px">{n}</span><span class="gc">{c} TRACKS</span></div>' for k, (n, c, cv) in enumerate(gn))
    body = (pivotbar("search", compact=True)
            + f'<div style="padding:16px 32px 0"><div class="uinput" style="align-items:center"><span style="color:var(--rz-ink-3)">{ic("search",28)}</span><span class="v ph" style="font:var(--rz-display-4)">songs, albums, artists</span><span class="kbd">⌘F</span></div></div>'
            + f'<div style="padding:22px 32px 0;flex:1;overflow:hidden"><div class="ls i2" style="margin-bottom:14px">BROWSE BY GENRE</div><div style="display:grid;grid-template-columns:repeat(3,1fr);gap:12px">{tiles}</div></div>'
            + mini(compact=True))
    return win(900, 600, body, "compact")


def genre_window(compact: bool = False) -> str:
    g = 32 if compact else 56
    cols = 4 if compact else 6
    albums = [(1, "Low Tide Atlas", "MARISOL VEGA"), (5, "Fernweh", "OTTO BRANDT QUARTET"), (8, "Northern Glass", "AURELIA MOSS"),
              (3, "Paper Moons", "IDA KESSLER"), (9, "Saint Ember", "RED MERIDIAN"), (11, "Quiet Engines", "NIGHTCOACH")][:cols]
    cards = "".join(media_card(cv, t, a) for cv, t, a in albums)
    songs = [("Low Tide", "MARISOL VEGA · LOW TIDE ATLAS", 1, "3:39"), ("Undertow", "MARISOL VEGA · LOW TIDE ATLAS", 1, "4:12"),
             ("Fernweh", "OTTO BRANDT QUARTET · FERNWEH", 5, "5:48"), ("Northern Glass", "AURELIA MOSS · NORTHERN GLASS", 8, "4:20"),
             ("Paper Moons", "IDA KESSLER · PAPER MOONS", 3, "3:51")][: 2 if compact else 5]
    rows = "".join(search_row(t, s, cv, d) for t, s, cv, d in songs)
    head = (back_row(g, '<span class="ls i2">GENRE · 64 TRACKS · 6 ALBUMS</span>')
            + f'<div style="padding:0 {g}px;flex:none">'
            f'<div style="display:flex;justify-content:space-between;align-items:flex-end;gap:20px;margin-top:12px">'
            f'<div class="{"d3" if compact else "d1"} ell">jazz</div><div style="padding-bottom:6px;flex:none">{btn("play genre","primary","hero")}</div></div></div>')
    content = (f'<div style="flex:1;overflow:hidden;padding:28px {g}px 0">'
               f'<div class="lm i2" style="margin-bottom:16px">Albums</div>'
               f'<div style="display:grid;grid-template-columns:repeat({cols},1fr);gap:40px 24px">{cards}</div>'
               f'<div class="lm i2" style="margin:24px 0 8px">Tracks</div><div class="rows">{rows}</div></div>')
    body = pivotbar("search", compact=compact) + head + content + mini(compact=compact)
    return win(900, 600, body, "compact") if compact else win(1440, 900, body)


def state_window(kind: str) -> str:
    if kind == "empty":
        content = (f'<div style="padding:40px 32px;display:flex;flex-direction:column;justify-content:center;flex:1">'
                   f'<div style="display:flex;gap:40px;align-items:center"><div style="width:200px;flex:none"><div class="mosaic-empty">+</div></div>'
                   f'<div><div class="ls i2">PLAYLISTS · EMPTY</div><div class="d4" style="margin-top:14px">no playlists yet</div>'
                   f'<div class="bdl i2" style="margin-top:14px;max-width:420px">Make a list, then add songs from any album, search result or the queue with options → add to playlist.</div>'
                   f'<div style="display:flex;gap:12px;margin-top:24px;align-items:center">{btn("New playlist","secondary","","","+")}<span class="kbd">⌘N</span></div></div></div></div>')
        return win(900, 600, pivotbar("playlists", compact=True) + content + mini(compact=True), "compact")
    if kind == "notfound":
        content = (f'<div style="padding:40px 32px;display:flex;flex-direction:column;justify-content:center;flex:1">'
                   f'<div style="color:var(--rz-ink-3)">{ic("search",36)}</div><div class="ls i2" style="margin-top:20px">ARTIST · NOT FOUND</div>'
                   f'<div class="d3" style="margin-top:14px">this artist is gone</div>'
                   f'<div class="bdl i2" style="margin-top:14px;max-width:460px">“Corvid Ensemble” is no longer in your library — its files may have moved or a source was disconnected.</div>'
                   f'<div style="display:flex;gap:12px;margin-top:24px">{btn("Back","secondary","","","←")}{btn("All artists","ghost")}{btn("Library sources…","ghost")}</div></div>')
        return win(900, 600, pivotbar("artists", compact=True) + content + mini(compact=True), "compact")
    if kind == "loading":
        cards = "".join('<div class="card"><div class="sk shine" style="aspect-ratio:1/1"></div><div class="sk line" style="width:80%;margin-top:4px"></div><div class="sk line" style="width:50%;height:8px"></div></div>' for _ in range(8))
        content = (f'<div style="padding:16px 32px 0"><div class="sk line" style="width:180px;height:14px"></div></div>'
                   f'<div style="padding:24px 32px 0;flex:1;overflow:hidden"><div style="display:grid;grid-template-columns:repeat(4,1fr);gap:28px 20px">{cards}</div></div>')
        return win(900, 600, pivotbar("albums", compact=True) + content + mini(compact=True, empty=True), "compact")
    return desktop(900, 600, collection_detail("error", 900))


def titlebar_spec() -> str:
    """3.0: the same window top over two different page surfaces, plus the rules."""
    def crop(inner: str) -> str:
        return (f'<div class="desk" style="width:1728px;height:420px">{menubar()}'
                f'<div class="desk-win" style="left:144px;top:68px">{inner}</div></div>')
    rules = [
        ("no bar of its own", "No fill, blur, separator or window title. Page content is the top edge of the window."),
        ("traffic lights only", "The system draws the three lights at the top left. Nothing clickable inside x &lt; 96, y &lt; 28."),
        ("28pt drag strip", "Invisible and full width. Text and art may pass under it; controls may not depend on it."),
        ("opaque window", "Transparent title bar, not a see-through window. The desktop never shows through the page."),
    ]
    cells = "".join(f'<div><div class="lm acc">{t}</div><div class="bd i2" style="margin-top:6px">{d}</div></div>' for t, d in rules)
    return (f'<div style="display:grid;grid-template-columns:1728px 1728px;gap:80px;margin-bottom:32px">'
            f'<div>{label("3.0a", "Transparent title bar · on paper", "page colour runs to the window edge")}{crop(albums_window(True))}</div>'
            f'<div>{label("3.0b", "Transparent title bar · on art", "the art wall runs under the traffic lights")}{crop(np_window(1440, 900, "clean", True))}</div></div>'
            f'<div class="panel" style="padding:32px;margin-bottom:96px"><div style="display:grid;grid-template-columns:repeat(4,1fr);gap:28px">{cells}</div></div>')


def home_browse() -> str:
    W = 80 * 2 + 1728 * 2 + 80
    H = 13360
    def pair(l1, w1, l2, w2):
        return (f'<div style="display:grid;grid-template-columns:1728px 1728px;gap:80px;margin-bottom:96px">'
                f'<div>{l1}{w1}</div><div>{l2}{w2}</div></div>')
    trio = lambda items: (f'<div style="display:grid;grid-template-columns:repeat(3,1124px);gap:82px;margin-bottom:96px">'
                          + "".join(f'<div>{l}{w}</div>' for l, w in items) + '</div>')
    body = (board_head("home &amp; browse", "RESONANT · macOS · 1440×900 DEFAULT · 900×600 FLOOR<br>NO FOCUS RINGS IN DEFAULT FRAMES")
            + titlebar_spec()
            + pair(label("3.1a", "Home", "1440 × 900 · wheel / swipe / ← →"), home_window("tide", "glass"),
                   label("3.1b", "Home · halfway to the next album", "four layers at four speeds"), home_window("tide", "glass", at=.5))
            + pair(label("3.1c", "Home · shortest content", "one word, two tracks"), home_window("fernweh", "train", index=4),
                   label("3.1d", "Home · long name with an edition", "step 132, two lines"), home_window("long", "tide", index=3))
            + trio([(label("3.1e", "Home · compact", "900 × 600"), home_window("tide", "glass", 900)),
                    (label("3.1f", "Home · compact · Chinese", "900 × 600"), home_window("train", "glass", 900, index=6)),
                    (label("3.1g", "Home · compact · long Chinese", "900 × 600"), home_window("sea", "fernweh", 900, index=11))])
            + home_spec()
            + pair(label("3.2", "Albums", "1440 × 900 · 6 col · hover on card 3"), albums_window(),
                   label("3.4", "Playlists", "1440 × 900 · own-track mosaics only"), playlists_window())
            + pair(label("3.3", "Album detail", "1440 × 900 · ← back is the first row of every detail page"), album_detail_window(),
                   label("3.3b", "Album detail · long name", "step 80, two lines"), album_detail_window(long=True))
            + pair(label("3.3c", "Album detail · wide short", "1440 × 700 · 21 / 36 / 100 (font / target h / playlist w) · 5 rows 348–628"), album_detail_wide_short_window(1440, 700),
                   label("3.3d", "Album detail · wide short · title hit box", "1280 × 799 · 21 / 36 / 100 · title hit = visible text bounds · right blank selects only"), album_detail_wide_short_window(1280, 799, annotate_hit=True))
            + pair(label("3.5", "Artists", "1440 × 900 · index rail"), artists_window(),
                   label("3.6", "Search · results", "1440 × 900 · keyboard selection"), search_window())
            + trio([(label("3.7", "Album detail · compact", "900 × 600 · display −1"), album_detail_window(True)),
                    (label("3.8", "Search · empty query", "900 × 600 · genre tiles"), search_empty_compact()),
                    (label("3.9", "Playlists · empty", "900 × 600"), state_window("empty"))])
            + trio([(label("3.10", "Not found", "900 × 600 · no silent fallback"), state_window("notfound")),
                    (label("3.11", "Loading", "900 × 600 · skeleton"), state_window("loading")),
                    (label("3.12", "Local error", "900 × 600 · persistent toast"), state_window("error"))])
            + f'<div style="display:grid;grid-template-columns:1728px 1124px;gap:80px;margin-bottom:96px">'
              f'<div>{label("3.13", "Genre results", "1440 × 900 · from a genre tile · ← back to search")}{genre_window()}</div>'
              f'<div>{label("3.14", "Genre results · compact", "900 × 600 · 4 col · gutter 32")}{genre_window(True)}</div></div>')
    return page("Resonant — Home & Browse", W, H, body).replace(
        '</head>', '<link rel="stylesheet" href="ds/resonant/collection.css">\n</head>')

# ==========================================================================
# 04 · Player & Now Playing
# ==========================================================================

def np_window(w: int, h: int, mode: str, bare: bool = False) -> str:
    """mode: 'rail' (wide, Up Next rail open) | 'drawer' (compact, drawer open) | 'clean'"""
    compact = w < 1000
    # Lit dark wall, as the app draws it: mixed 1x1 / 2x2 tiles, unrotated, darkened, with two
    # zuneLighting pools (warm upper-left, cool right). Corner scrims only, no full-wall dim.
    big = {0, 9, 14, 27, 33, 46}
    tiles = "".join(
        f'<div style="{"grid-column:span 2;grid-row:span 2;" if i in big else ""}filter:brightness(.22) saturate(.5)">'
        + cover(((i * 7) % 12) + 1, None, None, "box-shadow:none;aspect-ratio:auto;width:100%;height:100%") + '</div>'
        for i in range(84))
    art_bg = (f'<div style="position:absolute;inset:-2px;display:grid;grid-template-columns:repeat({8 if compact else 12},1fr);grid-auto-rows:{w // (8 if compact else 12)}px;grid-auto-flow:dense;gap:2px;background:#000">{tiles}</div>'
              '<div style="position:absolute;inset:0;mix-blend-mode:screen;background:'
              'radial-gradient(38% 46% at 30% 30%, rgba(214,196,120,.5), rgba(214,196,120,0) 70%),'
              'radial-gradient(30% 40% at 82% 34%, rgba(150,96,220,.5), rgba(150,96,220,0) 70%)"></div>'
              '<div style="position:absolute;inset:0;background:var(--rz-scrim-art-top)"></div>'
              '<div style="position:absolute;inset:0;background:var(--rz-scrim-art-bottom)"></div>')
    g = 32 if compact else 56
    back = (f'<div style="position:absolute;left:96px;top:10px;display:flex;align-items:center;gap:14px;z-index:5">'
            f'<span class="back" style="width:36px;height:36px;display:grid;place-items:center;border:1px solid var(--rz-on-art-24);color:var(--rz-on-art-100)">{ic("back")}</span>'
            f'<span class="ls" style="color:var(--rz-on-art-72)">NOW PLAYING</span><span class="kbd" style="color:var(--rz-on-art-55);border-color:var(--rz-on-art-24)">ESC</span></div>')
    meta_w = 520 if not compact else 460
    meta = (f'<div style="position:absolute;left:{g}px;bottom:{128 if not compact else 120}px;display:flex;gap:24px;align-items:flex-end;width:{meta_w}px;z-index:4">'
            f'{cover(1, 160 if not compact else 112, "lo")}<div style="min-width:0;flex:1"><div class="ls" style="color:var(--rz-on-art-72)">FROM LOW TIDE ATLAS · 2021</div>'
            f'<div class="{"d3" if not compact else "d4"}" style="margin-top:10px;color:var(--rz-on-art-100);text-transform:lowercase">undertow</div>'
            f'<div class="t1" style="margin-top:8px;color:var(--rz-on-art-72)">Marisol Vega</div></div></div>'
            f'<span class="action-word" style="position:absolute;right:{408 if mode == "rail" else g}px;bottom:130px;z-index:4">song options</span>')
    scrub = (f'<div style="position:absolute;left:{g}px;right:{(320 + 56 + 32) if mode == "rail" else g}px;bottom:84px;z-index:4">'
             f'<div class="scrub is-hover"><div class="track"></div><div class="fill" style="width:38%"></div><div class="knob" style="left:38%"></div>'
             + ('<span class="tip" style="left:52%">2:11</span>' if mode == "rail" else "")
             + f'</div><div style="display:flex;justify-content:space-between;margin-top:6px"><span class="num" style="color:var(--rz-on-art-55)">1:36</span><span class="num" style="color:var(--rz-on-art-55)">−2:36</span></div></div>')
    oa = 'style="color:var(--rz-on-art-72)"'
    transport = (f'<div style="position:absolute;left:{g}px;right:{(320 + 56 + 32) if mode == "rail" else g}px;bottom:22px;display:grid;grid-template-columns:1fr auto 1fr;align-items:center;z-index:4">'
                 f'<div style="display:flex;gap:8px"><span class="ibtn on">{ic("shuffle")}</span><span class="ibtn" {oa}>{ic("repeat")}</span></div>'
                 f'<div style="display:flex;align-items:center;gap:8px"><span class="ibtn" {oa}>{ic("prev",22)}</span>'
                 f'<span class="disc" style="width:56px;height:56px;margin:0 6px">{ic("pause",22)}</span><span class="ibtn" {oa}>{ic("next",22)}</span></div>'
                 f'<div style="display:flex;gap:8px;align-items:center;justify-content:flex-end"><span class="ibtn {"on" if mode != "clean" else ""}" {"" if mode != "clean" else oa}>{ic("queue")}</span>'
                 f'<span class="vol"><span class="ibtn s" {oa}>{ic("vol",16)}</span><span class="bar" style="background:var(--rz-on-art-24)"><b style="width:64%;background:var(--rz-on-art-72)"></b></span></span></div></div>')
    rows = (upnext_row("Signal &amp; Static", "The Harbor Lines", 2, "3:12", "is-hover") + upnext_row("Paper Moons", "Ida Kessler", 3, "4:40")
            + upnext_row("夜行列车", "林夕岚", 7, "3:55") + upnext_row("Fernweh", "Otto Brandt Quartet", 5, "6:02")
            + upnext_row("Northern Glass", "Aurelia Moss", 8, "4:20") + upnext_row(LONG[0], LONG[1], 4, "5:48")
            + upnext_row("Rotor", "Kinetic Unit", 11, "3:33"))
    panel_head = (f'<div style="display:flex;justify-content:space-between;align-items:baseline;padding:20px 12px 12px">'
                  f'<span class="d5" style="text-transform:lowercase">up next</span><span class="ls i2">7 · 31 MIN</span></div>'
                  f'<div style="display:flex;gap:8px;padding:0 12px 12px;border-bottom:var(--rz-stroke-hairline)">{btn("Clear","ghost","s")}{btn("Save as playlist","ghost","s")}<span style="flex:1"></span>'
                  + (f'<span class="ibtn s">{ic("close",14)}</span>' if mode == "drawer" else "") + '</div>')
    side = ""
    if mode == "rail":
        side = (f'<div style="position:absolute;right:56px;top:72px;bottom:22px;width:320px;background:var(--rz-scrim-panel);border:1px solid var(--rz-on-art-12);z-index:4;display:flex;flex-direction:column">'
                f'{panel_head}<div class="rows" style="flex:1;overflow:hidden">{rows}</div>'
                f'<div class="ls i3" style="padding:12px">DRAG TO REORDER · ⌫ REMOVE · ⌘Z UNDO</div></div>')
    elif mode == "drawer":
        side = ('<div class="scrim" style="z-index:6"></div>'
                f'<div style="position:absolute;right:0;top:0;bottom:0;width:360px;background:var(--rz-surface-elevated);border-left:var(--rz-stroke-hairline);z-index:7;display:flex;flex-direction:column;box-shadow:var(--rz-shadow-overlay);padding-top:28px">'
                f'{panel_head}<div class="rows" style="flex:1;overflow:hidden">{rows}</div><div class="ls i3" style="padding:12px">ESC CLOSE · DRAG TO REORDER</div></div>')
    body = f'<div style="position:absolute;inset:0;overflow:hidden">{art_bg}</div>{back}{meta}{scrub}{transport}{side}'
    return (window if bare else win)(w, h, body, "compact" if compact else "")


def mini_spec() -> str:
    def frame(inner, w=1440):
        return f'<div style="width:{w}px;--g:{32 if w < 1000 else 40 if w < 1280 else 56}px;background:var(--rz-paper);outline:var(--rz-stroke-hairline);display:flex;flex-direction:column;padding-top:28px">{inner}</div>'
    items = [
        ("4.1", "Mini player · playing", "Artist first · NEXT at 5 s on every width", frame(mini())),
        ("4.2", "Mini player · scrubber hover", "At 0:06 · NEXT and seek hover are independent", frame(mini(scrub_hover=True, show_next=True, elapsed=6))),
        ("4.3", "Mini player · paused · regular", "1000–1099 · artist stays visible", frame(mini(playing=False, regular=True), 1040)),
        ("4.4", "Mini player · compact", "900 · long title · zero progress", frame(mini(compact=True, elapsed=0, long_name=True), 900)),
        ("4.5", "Mini player · nothing playing", "idle, disabled transport", frame(mini(empty=True))),
    ]
    out = ""
    for n, t, s, f in items:
        out += f'<div style="margin-bottom:44px">{label(n, t, s)}{f}</div>'
    anatomy = (f'<div class="panel" style="width:1440px;margin-bottom:56px"><div style="display:grid;grid-template-columns:repeat(4,1fr);gap:28px">'
               f'<div><div class="lm acc">height 72</div><div class="bd i2" style="margin-top:6px">Art 48 on gutter 56 / 40 / 32. Title and artist stay on one line each. Centre time at y 14 and transport at y 46.</div></div>'
               f'<div><div class="lm acc">seek 324 / 196</div><div class="bd i2" style="margin-top:6px">Always visible above play. 28pt target, 12pt gap to each time. Click or drag. Focused ←/→ ±5s, ⇧⌘←/→ ±15s.</div></div>'
               f'<div><div class="lm acc">one byline</div><div class="bd i2" style="margin-top:6px">Artist → NEXT + title at 5 s. Restore at 9.45 s. Show once more in the last 10 s. Keep the current title and art fixed.</div></div>'
               f'<div><div class="lm acc">click targets</div><div class="bd i2" style="margin-top:6px">Art + title open Now Playing (⌘L). Queue button toggles the Up Next rail/drawer. Play = magenta disc 36.</div></div></div></div>')
    return out + anatomy


def player() -> str:
    W = 80 * 2 + 1728 * 2 + 80
    H = 3632
    body = (board_head("player &amp; now playing", "RESONANT · macOS<br>MINI PLAYER · NOW PLAYING · UP NEXT RAIL / DRAWER")
            + f'<div style="display:grid;grid-template-columns:1728px 1728px;gap:80px"><div>{mini_spec()}</div>'
              f'<div>{label("4.6", "Up Next · rules", "one component, two containers")}'
              f'<div class="panel" style="padding:32px"><div style="display:grid;grid-template-columns:1fr 1fr;gap:28px">'
              f'<div><div class="lm acc">rail ≥ 1200 wide</div><div class="bd i2" style="margin-top:6px">320pt, docked right inside the gutter. Scrubber + transport end before it, so nothing overlaps the meta block (old rail collided at 1000–1110).</div></div>'
              f'<div><div class="lm acc">drawer &lt; 1200</div><div class="bd i2" style="margin-top:6px">360pt sheet from the right edge, modal scrim, Esc closes. Same header, rows and actions as the rail — only the container changes.</div></div>'
              f'<div><div class="lm acc">rows</div><div class="bd i2" style="margin-top:6px">title-3, drag handle always visible, × on hover. Long + CJK titles ellipsize. Target, not built yet: ⌫ when selected and an Undo toast.</div></div>'
              f'<div><div class="lm acc">header actions</div><div class="bd i2" style="margin-top:6px">Clear (shipped). Save as playlist and undoable Clear are targets, not built yet. Count + remaining time in label-s.</div></div>'
              f'<div><div class="lm acc">back</div><div class="bd i2" style="margin-top:6px">36pt outline button at x 96 (after traffic lights), plus Esc and ⌘[ — replaces the 168pt ring hanging off-canvas under the lights.</div></div>'
              f'<div><div class="lm acc">no love button</div><div class="bd i2" style="margin-top:6px">There is no persisted rating, so NowPlaying has no heart. Add one only together with a library-backed rating — no local-only fake state.</div></div>'
              f'<div><div class="lm acc">colour</div><div class="bd i2" style="margin-top:6px">All text/icons on art use onArt tiers over corner scrim.artTop / artBottom. Panel uses scrim.panel.</div></div>'
              f'<div><div class="lm acc">motion</div><div class="bd i2" style="margin-top:6px">Enter: art wall fades 360ms, meta rises 12pt with emphasized ease. Reduce Motion: cross-fade only, shader frozen.</div></div>'
              f'</div></div></div></div>'
            + f'<div style="display:grid;grid-template-columns:1728px 1728px;gap:80px;margin-top:40px">'
              f'<div>{label("4.7", "Now playing · wide · Up Next rail", "1440 × 900 · scrubber hover")}{np_window(1440, 900, "rail")}</div>'
              f'<div>{label("4.8", "Now playing · rail closed", "1440 × 900")}{np_window(1440, 900, "clean")}</div></div>'
            + f'<div style="display:grid;grid-template-columns:1124px 1124px;gap:80px;margin-top:96px">'
              f'<div>{label("4.9", "Now playing · compact", "900 × 600")}{np_window(900, 600, "clean")}</div>'
              f'<div>{label("4.10", "Now playing · compact · Up Next drawer", "900 × 600 · Esc closes")}{np_window(900, 600, "drawer")}</div></div>')
    return page("Resonant — Player & Now Playing", W, H, body)

# ==========================================================================

def collection_rows(playlist: bool) -> str:
    rows = []
    for k in range(18):
        album, artist, _, cv, _ = ALBUMS[[0, 1, 7, 3][k % 4] if playlist else 0]
        title, duration = TRACKS[k % len(TRACKS)]
        if k >= 10:
            title = ["Open Water", "Last Ferry", "Inland", "Sun Lines", "After Dark", "The Coast", "Deep Blue", "Nightfall"][k - 10]
        if not playlist and k >= 6:
            album, cv = ("The Coast", 12) if k < 12 else ("After Dark", 4)
        number = f"{k + 1:02d}"
        if k == 0:
            number = '<span class="eq"><i></i><i></i><i></i></span>'
        sub = f'<div class="subline ell">{artist}</div>' if playlist else ""
        rows.append(f'<div class="song{" active" if k == 0 else ""}"><span class="snum">{number}</span>'
                    f'{cover(cv, 40)}<div class="bodycopy"><div class="title ell">{title}</div>{sub}</div>'
                    f'<span class="ell">{album}</span><span class="more">options</span><span class="clock">{duration}</span></div>')
    return '<div class="flow">' + "".join(rows) + '</div>'


def collection_detail(kind: str, width: int, live: bool = False) -> str:
    compact = width == 900
    short = width < 1280
    height = {900: 600, 1100: 700, 1440: 900}[width]
    gutter = {900: 32, 1100: 40, 1440: 56}[width]
    size = {900: 140, 1100: 176, 1440: 244}[width]
    cls = "collection" + {900: " compact", 1100: " regular", 1440: ""}[width]
    if kind == "settings":
        body = ('<div class="rest"><div class="subtle">music folders</div>'
                '<div class="emptyline">Choose a folder to start your collection.<br>Music in its subfolders will be included.</div>'
                + btn("add a folder…", "primary", "hero")
                + '<div class="sources">Your music stays in its original location.</div></div>')
        return window(640, 492, body, cls)
    playlist = kind in ("list", "empty", "cjk", "error")
    no_art = kind in ("empty", "zero")
    active = "search" if kind == "zero" else "playlists" if playlist else "artists"
    bg = "" if no_art else home_bg(2 if playlist else 1, width) + '<div class="hero-shade list"></div>'
    chrome = bg + pivotbar(active, compact)
    if kind == "zero":
        content = (f'<div class="query">{ic("search", 26)}<span>starlight</span>{ic("close", 24)}</div>'
                   '<div class="subtle">no matches</div><div class="emptyline">Try another title, artist or album.</div>')
    else:
        chrome += '<div style="position:relative">' + back_row(gutter) + '</div>'
        name = {"list": "road at night", "error": "road at night", "empty": "sunday morning", "cjk": "当城市慢慢安静下来"}.get(kind, "marisol vega")
        text = "18 songs · 1 hr 21 min" if playlist else "3 albums · 18 songs"
        meta = ('<div class="emptyline">Choose the first song for this playlist.</div>' if no_art
                else f'<div class="credit">{text}</div>')
        button_size = "hero s" if short else "hero"
        edit = '<span class="action-word">edit playlist</span>'
        art = ""
        albums = kind == "albums"
        if playlist:
            actions = "" if no_art else btn("play playlist", "primary", button_size)
            actions += (btn("add songs", "primary", button_size) if no_art else
                        '<span class="action-word">add songs</span><span class="action-word">add to queue</span>') + edit
            if not no_art:
                art = '<div class="sleeve">' + "".join(cover(n, size // 2) for n in [1, 2, 8, 4]) + '</div>'
        else:
            art = cover(1, size)
            actions = ('<div class="mode">' + "".join(
                f'<span class="{"chosen" if albums == (t == "albums") else ""}">{t}</span>'
                for t in ["songs", "albums"]) + '</div>' + btn("shuffle", "primary", button_size))
        content = (f'<div class="bill"><div class="caption"><div class="name{" cjk" if kind == "cjk" else ""}">{name}</div>'
                   f'{meta}<div class="ops">{actions}</div></div>{art}</div>')
        if not no_art:
            releases = '<div class="releases">' + "".join(
                f'<div class="release">{cover(cv)}<div>{title}</div><div class="year">{year}</div></div>'
                for title, year, cv in [("Low Tide Atlas", 2021, 1), ("The Coast", 2019, 12), ("After Dark", 2016, 4)]) + '</div>'
            rows = collection_rows(playlist)
            content += (rows + releases if live and not playlist else releases if albums else rows)
    if kind == "error":
        content += (f'<div class="toast err" style="left:50%;transform:translateX(-50%);bottom:20px">'
                    f'<span style="color:var(--rz-accent)">{ic("warn",16)}</span>'
                    f'<span class="msg">Couldn’t save the new order — the library is read-only</span>'
                    f'{btn("Dismiss","ghost","s")}</div>')
    return window(width, height, chrome + '<div class="vista">' + content + '</div>' + mini(compact=short, show_next=kind == "list" and compact,
                                      elapsed=6 if kind == "list" and compact else 96), cls)


def collection_board() -> str:
    body = board_head("collection", "RESONANT · ARTIST AND PLAYLIST DETAILS · SEARCH · SETTINGS")
    for i, (kind, title) in enumerate([("artist", "Artist · songs"), ("albums", "Artist · albums"),
                                       ("list", "Playlist"), ("empty", "Playlist · first song"),
                                       ("zero", "Search · no matches"), ("cjk", "Playlist · CJK")]):
        widths = [1440, 900] if i < 4 else [900]
        if i == 4:
            widths.append(640)
        body += '<div style="display:flex;gap:80px;margin-bottom:80px">'
        for j, w in enumerate(widths):
            settings = w == 640
            name = "Library settings · first folder" if settings else title
            h = {1440: 900, 900: 600, 640: 492}[w]
            board = collection_detail("settings" if settings else kind, 900 if settings else w)
            body += (f'<div>{label(f"5.{i+1}{chr(97+j)}", name, f"{w} × {h}")}'
                     + desktop(w, h, board) + '</div>')
        body += '</div>'
    return page("Resonant — Collection", 3696, 7300, body).replace(
        '</head>', '<link rel="stylesheet" href="ds/resonant/collection.css">\n</head>')


def collection_prototype() -> str:
    frames = []
    for width in (900, 1100, 1440):
        for kind in ("artist", "list", "empty", "zero", "settings"):
            if kind == "settings" and width != 900:
                continue
            frames.append(f'<template id="{kind}-{width}">{collection_detail(kind, width, True)}</template>')
    return (ROOT / "tools" / "collection_prototype.tpl.html").read_text().replace("<!--frames-->", "\n".join(frames))



BOARDS = [
    ("01-Foundations.dc.html", foundations, "01 · Foundations — color, contrast, type, space, motion", 2200, 5240),
    ("02-Components.dc.html", components, "02 · Components — buttons, rows, cards, sheets, states", 2200, 6780),
    ("03-Home-Browse.dc.html", home_browse, "03 · Home & Browse — panorama, albums, detail, playlists, artists, search, genre", 3696, 13360),
    ("04-Player-NowPlaying.dc.html", player, "04 · Player — mini player, now playing, up next", 3696, 3632),
    ("05-Collection.dc.html", collection_board, "05 · Collection — artist, playlist, search and settings", 3696, 7300),
]


def main() -> None:
    tokens = (ROOT / "system" / "tokens.css").read_text(encoding="utf-8")
    remote = next(line for line in tokens.splitlines() if line.startswith("@import url(\"https://fonts.googleapis.com"))
    (CANVAS / "ds" / "resonant" / "tokens.css").write_text(tokens.replace(remote, '@import url("fonts.css");'), encoding="utf-8")
    (CANVAS / "Home-Prototype.html").write_text(home_prototype(), encoding="utf-8")
    (CANVAS / "Collection-Prototype.html").write_text(collection_prototype(), encoding="utf-8")
    x = 0
    artboards = []
    for fname, fn, title, w, h in BOARDS:
        (CANVAS / fname).write_text(fn(), encoding="utf-8")
        artboards.append({"file": fname, "x": x, "y": 0, "w": w, "h": h, "title": title, "page": "system"})
        x += w + 200
    canvas = {
        "artboards": artboards,
        "annotations": [{"id": "head", "kind": "title1", "maxW": 8000, "page": "system",
                         "text": "Resonant — Reborn Zune design system (macOS, dark)", "w": 640, "x": 0, "y": -300}],
        "launch": {"view": "canvas"},
        "pages": [{"id": "system", "name": "Resonant"}],
    }
    (CANVAS / "canvas.json").write_text(json.dumps(canvas, indent=2) + "\n", encoding="utf-8")
    print("wrote", ", ".join(b[0] for b in BOARDS))


if __name__ == "__main__":
    main()

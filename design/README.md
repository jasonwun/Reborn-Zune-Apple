# design/

Resonant design system for Reborn Zune (macOS only, dark theme).

| Path | Contents |
|---|---|
| `DESIGN_SYSTEM.md` | Principles, tokens, component specs, state matrix, a11y, implementation status and backlog (Chinese) |
| `UX_CRITIQUE.md` | macOS UX critique graded P0/P1/P2 with source references and resolution status (Chinese) |
| `system/tokens.json` | Source-of-truth design tokens |
| `system/tokens.css` | CSS custom properties (`--rz-*`) generated from the same values |
| `canvas/` | OpenDesign DC canvas: `canvas.json` + five `.dc.html` artboards, [full interactive flow](canvas/Flow-Prototype.html), focused studies `Home-Prototype.html` and `Collection-Prototype.html`, shared `ds/` styles, bundled fonts (`ds/resonant/fonts/`), `_runtime/` |
| `tools/build_canvas.py` | Regenerates the artboards: `python3 design/tools/build_canvas.py` |

All sample albums, artists and tracks in the canvas are fictional.

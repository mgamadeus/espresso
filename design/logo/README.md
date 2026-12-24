# The app icon and the menu bar mark

An espresso from above with a marbled crema, white cup on orange (the owner chose it on 2026-12-25 from the second
round of drafts).

| File | |
|---|---|
| `Espresso.icon/` | **the source of the app icon** (Icon Composer): plate colours in `icon.json`, light and dark; `Assets/cup.png` and `Assets/shadow.png`, 1024×1024 with transparency |
| `menu-active.svg`, `menu-inactive.svg` | the menu bar mark, 18×18 pt, black on transparent (template image): full cup with steam, empty cup |
| `espresso-1024.png`, `espresso-dark-1024.png` | the overall picture, drawn by Apple's `ictool`; for pictures, not for the app |
| `src/` | the scripts that compute it all: `python3 src/make_logo.py` (numpy, scipy, Pillow) |

- The shadow is a layer of its own, the system shadow of the cup is switched off in `icon.json`. No plate, margin or
  `.icns` of our own: macOS draws the shape, `actool` writes the `.icns` for older systems.
- Another crema: change `seed` or `kind` of draft `d` in `src/cup.py`. Another plate: `PLATE` in `src/make_logo.py`.

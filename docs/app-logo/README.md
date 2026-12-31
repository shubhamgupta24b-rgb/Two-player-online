# RivalRooms — app logo

Two rivals, blue the right way up and red upside down, so the icon reads the same from both ends of the phone. In the name, the two Os of ROOMS are the same two rivals.

- `icon.svg` — the icon, drawn by hand on a 100 × 100 tile
- `name.svg` — the name (made by the script from the bundled Barlow Condensed)
- `make_logo.py` — turns both into `mobile/lib/core/ui/logo_art.dart` and the Android splash drawable, so every copy is the same drawing

## Regenerating

```
python3 docs/app-logo/make_logo.py
cd mobile && flutter test tool/render_logo_test.dart
```

The second command writes the Android and web icons, `logo.png` in the repo root and the files in `store/`:

- `store/icon_1024.png` — master icon (rounded tile)
- `store/playstore_512.png` — Play Store icon (square, Google rounds it)
- `store/adaptive_foreground_1024.png` — Android adaptive foreground (art at 70%, full bleed)

`#10394B` is the colour behind the icon on the Android loading screen.

`render_logo.py` and `android/` are the old Party Games controller logo, kept for reference.

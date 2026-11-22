# SketchyBar

The workspace icons use a copy of `sketchybar-app-font` with the official
[T3 Code wordmark](https://github.com/pingdotgg/t3code/blob/main/assets/prod/logo.svg).
The original font is left unchanged.

After installing the base font in `~/Library/Fonts/sketchybar-app-font.ttf`,
build the custom font with Python and fontTools. With uv installed:

```sh
uv run --with fonttools python ~/.config/sketchybar/helpers/t3_code_font.py
sketchybar --reload
```

Run this again after updating the base font. The SVG is stored locally, so
building the custom font does not download the logo.

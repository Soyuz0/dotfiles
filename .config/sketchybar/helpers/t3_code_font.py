"""Add the official T3 wordmark without changing the original app font.

Run with python3 after updating sketchybar-app-font. Requires fontTools.
"""

from pathlib import Path
import xml.etree.ElementTree as ET

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path
from fontTools.ttLib import TTFont
from fontTools.ttLib.tables.otTables import Ligature


fonts = Path.home() / "Library/Fonts"
font = TTFont(fonts / "sketchybar-app-font.ttf")
svg = ET.parse(Path(__file__).with_name("t3_code.svg"))
path = next(p.attrib["d"] for p in svg.getroot() if p.get("fill") == "white")

# Keep only the lettering, sized like the other app glyphs.
bounds = BoundsPen(None)
parse_path(path, bounds)
x_min, y_min, x_max, y_max = bounds.bounds
em = font["head"].unitsPerEm
scale = em / (x_max - x_min)
bottom = (em - (y_max - y_min) * scale) / 2
pen = TTGlyphPen(None)
transform = (scale, 0, 0, -scale, -x_min * scale, bottom + y_max * scale)
parse_path(path, TransformPen(Cu2QuPen(pen, max_err=0.5, reverse_direction=True), transform))

name = ":t3_code:"
font.setGlyphOrder(font.getGlyphOrder() + [name])
font["glyf"][name] = pen.glyph()
font["hmtx"][name] = font["hmtx"][":terminal:"]
for table in font["cmap"].tables:
    if table.isUnicode():
        table.cmap[0xF0000 if table.format == 12 else 0xEFFF] = name

cmap = font.getBestCmap()
ligature = Ligature()
ligature.LigGlyph = name
ligature.Component = [cmap[ord(char)] for char in name[1:]]
ligature.CompCount = len(name)
subtable = font["GSUB"].table.LookupList.Lookup[0].SubTable[0]
subtable.ligatures[cmap[ord(":")]].append(ligature)

family = "sketchybar-app-font-t3"
names = {1: family, 2: "Regular", 3: family, 4: family, 6: family}
for record in font["name"].names:
    if record.nameID in names:
        record.string = names[record.nameID].encode(record.getEncoding())

output = fonts / f"{family}.ttf"
font.save(output)
print(output)

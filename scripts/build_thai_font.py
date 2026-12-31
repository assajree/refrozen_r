#!/usr/bin/env python3
"""Build a Latin + Thai PUA TrueType font (FRIZQT__.ttf) for Warcraft III 1.26a (reFrozen).

Merges:
  - Latin / ASCII / punctuation / digits from NotoSans-Regular.ttf
  - Thai standard Unicode (U+0E01-U+0E5B) from NotoLoopedThai-Regular.ttf
  - Pre-shifted Thai PUA combining marks (U+F701-U+F71A) for WC3's non-shaping FreeType engine

All PUA combining marks have advanceWidth=0 and negative xMin so WC3 renders them
directly over the preceding consonant without floating or colliding with tall stems
(ป, ฝ, ฟ, ฬ) or deep descenders (ฎ, ฏ).
"""
import argparse
import copy
import os
import sys

from fontTools.ttLib import TTFont
from fontTools.ttLib.tables import ttProgram
from fontTools.ttLib.tables._g_l_y_f import GlyphCoordinates


def add_zero_x_anchor(glyf_table, g):
    """Pin glyph bbox.xMin to 0 using a microscopic 1x1-unit contour (area 0.5 / 3900 px = 0 alpha).

    VERIFIED ON R36H: WC3 1.26a ignores FreeType bitmap_left/xMin and draws every glyph
    bitmap flush-left at pen_x + 0. Adding an invisible 1x1 anchor at (0, yMin) forces
    FreeType to include the transparent left margin inside the bitmap itself, so narrow
    marks like Mai Ek (่) and Sara U (ุ) land cleanly over the right/center of the consonant!
    """
    if g.isComposite() or g.numberOfContours <= 0:
        return
    g.recalcBounds(glyf_table)
    if g.xMin <= 10:
        return
    ay = int(g.yMin)
    coords, end_pts, flags = g.getCoordinates(glyf_table)
    n_prev = len(coords)
    new_coords = list(coords) + [(0, ay), (1, ay), (0, ay + 1)]
    new_flags = list(flags) + [1, 1, 1]
    new_end_pts = list(end_pts) + [n_prev + 2]
    g.coordinates = GlyphCoordinates(new_coords)
    g.flags = type(flags)(new_flags)
    g.endPtsOfContours = new_end_pts
    g.numberOfContours = len(new_end_pts)
    g.recalcBounds(glyf_table)


def shift_glyph(glyf_table, src_name: str, dx: int, dy: int):
    """Return a deep copy of a simple/composite glyph translated by (dx, dy)."""
    g = copy.deepcopy(glyf_table[src_name])
    if g.isComposite():
        for comp in g.components:
            comp.x = int(comp.x + dx)
            comp.y = int(comp.y + dy)
    elif g.numberOfContours > 0:
        coords, end_pts, flags = g.getCoordinates(glyf_table)
        new_coords = GlyphCoordinates([(x + dx, y + dy) for (x, y) in coords])
        g.coordinates = new_coords
        g.recalcBounds(glyf_table)
    return g


def build_font(latin_path: str, thai_path: str, out_path: str, scale: float = 1.10, line_gap: int = 220) -> None:
    latin = TTFont(latin_path)
    thai = TTFont(thai_path)

    assert latin["head"].unitsPerEm == thai["head"].unitsPerEm, (
        f"UPM mismatch: {latin['head'].unitsPerEm} vs {thai['head'].unitsPerEm}"
    )

    # Start from Thai font as base (small, clean, 1000 UPM) and import Latin ASCII/punctuation
    # plus build PUA combining-mark variants.
    out = TTFont(thai_path)

    thai_cmap = out.getBestCmap()
    latin_cmap = latin.getBestCmap()

    out_glyf = out["glyf"]
    out_hmtx = out["hmtx"]
    lat_glyf = latin["glyf"]
    lat_hmtx = latin["hmtx"]

    # Collect glyph order
    glyph_order = list(out.getGlyphOrder())

    def ensure_glyph(gname: str, glyph_obj, adv: int, lsb: int):
        out_glyf[gname] = glyph_obj
        out_hmtx[gname] = (adv, lsb)
        if gname not in glyph_order:
            glyph_order.append(gname)

    def copy_from_latin(src_gname: str, dst_gname: str, scale: float = 1.0):
        g = copy.deepcopy(lat_glyf[src_gname])
        if g.isComposite():
            # Flatten composite components by recursively copying dependencies
            for comp in g.components:
                dep_name = f"lat_{comp.glyphName}"
                if dep_name not in out_glyf:
                    copy_from_latin(comp.glyphName, dep_name, scale)
                comp.glyphName = dep_name
                if scale != 1.0:
                    comp.x = int(round(comp.x * scale))
                    comp.y = int(round(comp.y * scale))
        elif g.numberOfContours > 0 and scale != 1.0:
            coords, _, _ = g.getCoordinates(lat_glyf)
            g.coordinates = GlyphCoordinates(
                [(int(round(x * scale)), int(round(y * scale))) for (x, y) in coords]
            )
            g.recalcBounds(lat_glyf)
        adv, lsb = lat_hmtx[src_gname]
        ensure_glyph(dst_gname, g, int(round(adv * scale)), int(round(lsb * scale)))

    # 1. Import full printable ASCII (0x20..0x7E) + common Latin punctuation/symbols
    #    from NotoSans-Regular so English proper nouns (Thrall, Horde, Kalimdor) look crisp.
    latin_cps = list(range(0x20, 0x7F)) + [
        0x00A0, 0x00A9, 0x00AE, 0x00B7, 0x2013, 0x2014,
        0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026,
    ]
    new_cmap = dict(thai_cmap)
    for cp in latin_cps:
        if cp in latin_cmap:
            src_g = latin_cmap[cp]
            dst_g = f"lat_{src_g}"
            if dst_g not in out_glyf:
                copy_from_latin(src_g, dst_g, scale=1.0)
            new_cmap[cp] = dst_g

    # Inspect Thai combining mark metrics to calibrate exact PUA shifts
    def mark_bbox(cp: int):
        gname = thai_cmap[cp]
        g = out_glyf[gname]
        g.recalcBounds(out_glyf)
        adv, lsb = out_hmtx[gname]
        return gname, adv, lsb, g.xMin, g.yMin, g.xMax, g.yMax

    for sample_cp in (0x0E01, 0x0E1B, 0x0E0E, 0x0E31, 0x0E34, 0x0E38, 0x0E48, 0x0E49):
        if sample_cp in thai_cmap:
            print(f"  metric U+{sample_cp:04X}: {mark_bbox(sample_cp)}")

    # Calibrate X and Y shifts for WC3's non-GPOS FreeType renderer:
    # VERIFIED ON R36H: WC3 clamps negative bitmap_left/xMin to 0, so a zero-advance
    # mark renders at pen_x + max(0, xMin) (i.e. over the NEXT character).
    # Therefore:
    #   1. All combining marks keep positive xMin (>= 20) and advanceWidth = 0,
    #      positioned over a ~600-unit consonant body (x ~ 60..520; left-shifted
    #      variants for tall ascenders ป/ฝ/ฟ/ฬ sit at x ~ 20..380).
    #   2. scripts/thai_pack.py emits <marks><base_consonant> so WC3 draws the
    #      marks at pen_x and then draws the base consonant at the exact same pen_x!
    _, _, _, _, uv_ymin, _, uv_ymax = mark_bbox(0x0E35)  # ี
    _, _, _, _, tm_ymin, _, tm_ymax = mark_bbox(0x0E48)  # ่

    low_tone_dy = (uv_ymin - 15) - tm_ymin
    high_tone_dy = (uv_ymax + 25) - tm_ymin
    low_vowel_dy = -165

    # Ensure standard combining marks are positioned cleanly by Unicode role:
    # - Wide upper vowels (ั, ิ, ี, ึ, ื, ็): xMin = 80 (sits at 80..545)
    # - Lower vowels (ุ, ู, ฺ): right-aligned to xMax = 525 (directly under right leg)
    # - Tone marks & Thanthakhat (่, ้, ๊, ๋, ์) and Nikhahit (ํ): right-aligned to xMax = 560
    #   (directly above the vertical stroke of ี and right/center-right of wide consonants like ณ!)
    lower_set = {0x0E38, 0x0E39, 0x0E3A}
    tone_and_sign_set = {0x0E48, 0x0E49, 0x0E4A, 0x0E4B, 0x0E4C, 0x0E4D}
    std_combining = [
        0x0E31, 0x0E34, 0x0E35, 0x0E36, 0x0E37,
        0x0E38, 0x0E39, 0x0E3A,
        0x0E47, 0x0E48, 0x0E49, 0x0E4A, 0x0E4B, 0x0E4C, 0x0E4D, 0x0E4E,
    ]
    for cp in std_combining:
        if cp in thai_cmap:
            _, _, _, x0, _, x1, _ = mark_bbox(cp)
            w = x1 - x0
            if cp in lower_set:
                target_xmin = max(80, 525 - w)
            elif cp in tone_and_sign_set:
                target_xmin = max(80, 560 - w)
            else:
                target_xmin = 80
            dx = target_xmin - x0
            gname = thai_cmap[cp]
            g = shift_glyph(out_glyf, gname, dx, 0)
            g.recalcBounds(out_glyf)
            lsb = int(g.xMin) if g.numberOfContours > 0 else 0
            out_glyf[gname] = g
            out_hmtx[gname] = (0, lsb)

    # Tall-ascender left shift (clears ป/ฝ/ฟ right stem cleanly while keeping xMin >= 15)
    left_dx = -135
    print(f"  calibrated shifts: low_tone_dy={low_tone_dy}, high_tone_dy={high_tone_dy}, "
          f"left_dx={left_dx}, low_vowel_dy={low_vowel_dy}")

    pua_specs = [
        # Left-shifted upper vowels (for ป, ฝ, ฟ, ฬ)
        (0xF701, 0x0E34, left_dx, 0),   # ิ left
        (0xF702, 0x0E35, left_dx, 0),   # ี left
        (0xF703, 0x0E36, left_dx, 0),   # ึ left
        (0xF704, 0x0E37, left_dx, 0),   # ื left
        (0xF710, 0x0E31, left_dx, 0),   # ั left
        (0xF711, 0x0E4D, left_dx, 0),   # ํ left
        (0xF712, 0x0E47, left_dx, 0),   # ็ left
        # Low-left tone marks (tall ascender, no upper vowel)
        (0xF705, 0x0E48, left_dx, low_tone_dy),
        (0xF706, 0x0E49, left_dx, low_tone_dy),
        (0xF707, 0x0E4A, left_dx, low_tone_dy),
        (0xF708, 0x0E4B, left_dx, low_tone_dy),
        (0xF709, 0x0E4C, left_dx, low_tone_dy),
        # Low tone marks (normal consonant, no upper vowel)
        (0xF70A, 0x0E48, 0, low_tone_dy),
        (0xF70B, 0x0E49, 0, low_tone_dy),
        (0xF70C, 0x0E4A, 0, low_tone_dy),
        (0xF70D, 0x0E4B, 0, low_tone_dy),
        (0xF70E, 0x0E4C, 0, low_tone_dy),
        # High-left tone marks (tall ascender + upper vowel)
        (0xF713, 0x0E48, left_dx, high_tone_dy),
        (0xF714, 0x0E49, left_dx, high_tone_dy),
        (0xF715, 0x0E4A, left_dx, high_tone_dy),
        (0xF716, 0x0E4B, left_dx, high_tone_dy),
        (0xF717, 0x0E4C, left_dx, high_tone_dy),
        # Lowered lower vowels (under ฎ, ฏ)
        (0xF718, 0x0E38, 0, low_vowel_dy),
        (0xF719, 0x0E39, 0, low_vowel_dy),
        (0xF71A, 0x0E3A, 0, low_vowel_dy),
        # High tone marks (normal consonant + upper vowel)
        (0xF71B, 0x0E48, 0, high_tone_dy),
        (0xF71C, 0x0E49, 0, high_tone_dy),
        (0xF71D, 0x0E4A, 0, high_tone_dy),
        (0xF71E, 0x0E4B, 0, high_tone_dy),
        (0xF71F, 0x0E4C, 0, high_tone_dy),
        # Wide-consonant (ณ, ญ, ฒ, ฌ; adv ~920) low tone/sign marks shifted to right stem (xMax ~850)
        (0xF720, 0x0E48, 290, low_tone_dy),
        (0xF721, 0x0E49, 290, low_tone_dy),
        (0xF722, 0x0E4A, 290, low_tone_dy),
        (0xF723, 0x0E4B, 290, low_tone_dy),
        (0xF724, 0x0E4C, 290, low_tone_dy),
        # Wide-consonant high tone/sign marks shifted to right stem (xMax ~850)
        (0xF725, 0x0E48, 290, high_tone_dy),
        (0xF726, 0x0E49, 290, high_tone_dy),
        (0xF727, 0x0E4A, 290, high_tone_dy),
        (0xF728, 0x0E4B, 290, high_tone_dy),
        (0xF729, 0x0E4C, 290, high_tone_dy),
    ]

    for pua_cp, src_cp, dx, dy in pua_specs:
        src_g = thai_cmap[src_cp]
        dst_g = f"pua_{pua_cp:04X}"
        g = shift_glyph(out_glyf, src_g, dx, dy)
        add_zero_x_anchor(out_glyf, g)
        # Combining mark MUST have advanceWidth = 0 and lsb = 0
        ensure_glyph(dst_g, g, 0, 0)
        new_cmap[pua_cp] = dst_g

    # Also pin xMin=0 on standard combining marks (after PUA copies are derived from unanchored coords)
    for cp in std_combining:
        if cp in thai_cmap:
            gname = thai_cmap[cp]
            add_zero_x_anchor(out_glyf, out_glyf[gname])
            out_hmtx[gname] = (0, 0)

    out.setGlyphOrder(glyph_order)

    # Rebuild cmap (Windows Unicode BMP format 4 + Unicode format 4)
    for tbl in out["cmap"].tables:
        if tbl.format == 4:
            tbl.cmap = {cp: g for cp, g in new_cmap.items() if cp <= 0xFFFF}
        elif tbl.format == 12:
            tbl.cmap = dict(new_cmap)

    # Optional uniform outline/advance scaling (default 1.10 = +10% for small 640x480 screens).
    # Applied after all PUA shifts & x=0 anchors are calibrated in 1000 UPM space so every
    # mark alignment (xMax=560 tones, xMax=525 lower vowels, left_dx=-135, wide +290) stays exact.
    if scale != 1.0:
        for gname in out_glyf.keys():
            g = out_glyf[gname]
            if g.isComposite():
                for comp in g.components:
                    comp.x = int(round(comp.x * scale))
                    comp.y = int(round(comp.y * scale))
            elif g.numberOfContours > 0:
                coords, _, _ = g.getCoordinates(out_glyf)
                g.coordinates = GlyphCoordinates(
                    [(int(round(x * scale)), int(round(y * scale))) for (x, y) in coords]
                )
            adv, lsb = out_hmtx[gname]
            out_hmtx[gname] = (int(round(adv * scale)), int(round(lsb * scale)))

    # Drop OpenType layout tables and TrueType hinting tables/bytecode!
    # CRITICAL: Merging glyphs from NotoSans into NotoLoopedThai while keeping
    # NotoLoopedThai's fpgm/prep/cvt tables causes mismatched hinting bytecode
    # to collapse narrow stems (i, l) and distort/shift Thai combining marks.
    for tag in ("GSUB", "GPOS", "GDEF", "kern", "fpgm", "prep", "cvt ", "hdmx", "LTSH", "VDMX"):
        if tag in out:
            del out[tag]
    for gname in out_glyf.keys():
        g = out_glyf[gname]
        if hasattr(g, "program"):
            g.program = ttProgram.Program()
        if g.numberOfContours > 0:
            g.recalcBounds(out_glyf)
            adv, _ = out_hmtx[gname]
            out_hmtx[gname] = (adv, int(g.xMin))
    # Clear maxp hinting stack/storage counts
    if "maxp" in out and out["maxp"].tableVersion >= 0x00010000:
        out["maxp"].maxZones = 1
        out["maxp"].maxTwilightPoints = 0
        out["maxp"].maxStorage = 0
        out["maxp"].maxFunctionDefs = 0
        out["maxp"].maxInstructionDefs = 0
        out["maxp"].maxStackElements = 0
        out["maxp"].maxSizeOfInstructions = 0

    # Calibrate vertical metrics so Thai high tones & low vowels never clip at the active scale.
    # Base 1000-UPM calibrated values are ascent=1220, descent=-340; add a small extra margin
    # when scaling up so stacked tones (e.g. ผู้, ที่, นี้) have clean headroom.
    ascent = int(round(1220 * scale)) + (18 if scale > 1.0 else 0)
    descent = -(int(round(340 * scale)) + (6 if scale > 1.0 else 0))
    out["hhea"].ascent = ascent
    out["hhea"].descent = descent
    out["hhea"].lineGap = line_gap
    if "OS/2" in out:
        out["OS/2"].sTypoAscender = ascent
        out["OS/2"].sTypoDescender = descent
        out["OS/2"].sTypoLineGap = line_gap
        out["OS/2"].usWinAscent = ascent
        out["OS/2"].usWinDescent = -descent

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    out.save(out_path)
    print(f"Saved {out_path} ({os.path.getsize(out_path)} bytes, {len(new_cmap)} codepoints, "
          f"scale={scale:.2f}, ascent={ascent}, descent={descent}, lineGap={line_gap})")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--latin", default="/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf")
    ap.add_argument("--thai", default="/usr/share/fonts/truetype/noto/NotoLoopedThai-Bold.ttf")
    ap.add_argument("--out", default="ports/lang/th/Fonts/FRIZQT__.ttf")
    ap.add_argument("--scale", type=float, default=1.10, help="Uniform glyph/advance scale factor (default: 1.10)")
    ap.add_argument("--line-gap", type=int, default=220, help="Extra hhea/OS2 lineGap in UPM (default: 220)")
    args = ap.parse_args()
    build_font(args.latin, args.thai, args.out, scale=args.scale, line_gap=args.line_gap)


if __name__ == "__main__":
    main()

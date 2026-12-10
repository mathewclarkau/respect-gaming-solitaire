#!/usr/bin/env python3
"""Generate every non-card PNG: backgrounds, chrome, icon, bats, FX, title, font.

    python tools/gen_ui.py --out assets --seed 20261210
"""

import argparse
import json
import os

from pixel import (
    CELL_H,
    CELL_W,
    DEFAULT_SEED,
    FONT,
    FONT_CHARS,
    GLYPH_H,
    GLYPH_W,
    blit,
    checker,
    circle,
    empty_slot_card,
    fill_rect,
    fill_rect_alpha,
    line,
    new,
    polygon,
    put,
    rect,
    rect_alpha,
    save,
    seeded,
    text,
    text_width,
)

SCREEN_W = 640
SCREEN_H = 360
HUD_RECT = (152, 8, 440, 64)


def vignette(img, edge=8, alpha=60):
    w, h = img.size
    for i in range(edge):
        step = max(1, int(alpha * (1.0 - i / float(edge))))
        rect_alpha(img, (i, i, w - 1 - i, h - 1 - i), "NIGHT", step)


def trees(img, rng):
    x = -12
    while x < SCREEN_W + 12:
        width = rng.randint(16, 30)
        height = rng.randint(18, 70)
        polygon(img, [(x, SCREEN_H - 2), (x + width // 2, SCREEN_H - 2 - height),
                      (x + width, SCREEN_H - 2)], "FELT_DARK")
        x += rng.randint(14, 26)


def stars(img, rng, count=40):
    placed = 0
    while placed < count:
        x = rng.randint(2, SCREEN_W - 3)
        y = rng.randint(2, SCREEN_H - 3)
        inside_hud = HUD_RECT[0] <= x <= HUD_RECT[2] and HUD_RECT[1] <= y <= HUD_RECT[3]
        if inside_hud:
            continue
        put(img, x, y, "MOON")
        placed += 1


def bg_classic(rng):
    img = checker(SCREEN_W, SCREEN_H, 4, "FELT", "#153630")
    for band in ((0, 250, SCREEN_W - 1, 279), (0, 286, SCREEN_W - 1, 313),
                 (0, 320, SCREEN_W - 1, SCREEN_H - 1)):
        fill_rect_alpha(img, band, "MIST", 50)
    trees(img, rng)
    circle(img, 600, 40, 14, "MOON")
    circle(img, 595, 35, 3, "CREAM_DARK")
    circle(img, 605, 45, 2, "CREAM_DARK")
    circle(img, 600, 47, 1, "CREAM_DARK")
    vignette(img)
    return img


def bg_midnight(rng):
    img = checker(SCREEN_W, SCREEN_H, 4, "NIGHT", "#160C26")
    stars(img, rng)
    circle(img, 40, 320, 22, "CRIMSON")
    circle(img, 33, 313, 4, "CRIMSON_DARK")
    circle(img, 47, 326, 5, "CRIMSON_DARK")
    circle(img, 38, 331, 2, "CRIMSON_DARK")
    for band in ((0, 268, SCREEN_W - 1, 295), (0, 300, SCREEN_W - 1, 329),
                 (0, 334, SCREEN_W - 1, SCREEN_H - 1)):
        fill_rect_alpha(img, band, "#3A1430", 90)
    vignette(img)
    return img


def moon_badge():
    img = new(48, 48)
    circle(img, 24, 24, 20, "CRIMSON")
    circle(img, 17, 17, 4, "CRIMSON_DARK")
    circle(img, 30, 28, 5, "CRIMSON_DARK")
    circle(img, 21, 34, 2, "CRIMSON_DARK")
    return img


def title():
    img = new(232, 72)
    top = "RESPECT"
    bottom = "SOLITAIRE"
    top_x = (232 - text_width(top, 4)) // 2
    bottom_x = (232 - text_width(bottom, 4)) // 2
    text(img, top, top_x + 2, 6, "CRIMSON_DARK", 4)
    text(img, bottom, bottom_x + 2, 42, "CRIMSON_DARK", 4)
    text(img, top, top_x, 4, "GOLD", 4)
    text(img, bottom, bottom_x, 40, "GOLD", 4)
    return img


def button(fill, border, inset=None):
    img = new(64, 16)
    fill_rect(img, (0, 0, 63, 15), fill)
    rect(img, (0, 0, 63, 15), border)
    if inset is not None:
        rect(img, (1, 1, 62, 14), inset)
    return img


def panel():
    img = new(48, 48)
    fill_rect_alpha(img, (0, 0, 47, 47), "NIGHT", 235)
    rect(img, (0, 0, 47, 47), "GOLD")
    rect(img, (1, 1, 46, 46), "PURPLE")
    return img


def chip():
    img = new(8, 8)
    fill_rect(img, (0, 0, 7, 7), "#3A1430")
    rect(img, (0, 0, 7, 7), "CRIMSON")
    rect(img, (1, 1, 6, 6), "CRIMSON")
    return img


def app_icon():
    img = new(128, 128)
    fill_rect(img, (0, 0, 127, 127), "NIGHT")
    circle(img, 64, 62, 48, "GOLD")
    fill_rect(img, (44, 28, 84, 100), "CREAM")
    rect(img, (44, 28, 84, 100), "INK")
    rect(img, (46, 30, 82, 98), "CREAM_DARK")
    for py, row in enumerate(
        ["....#....", "...###...", "..#####..", ".#######.", "#########",
         ".#######.", "...###...", "..#####..", "..##.##.."]
    ):
        for px, ch in enumerate(row):
            if ch == "#":
                fill_rect(img, (46 + px * 4, 50 + py * 4, 49 + px * 4, 53 + py * 4), "INK")
    bat = new(24, 10)
    fill_rect(bat, (10, 3, 13, 6), "CRIMSON")
    polygon(bat, [(10, 4), (6, 1), (1, 2), (5, 7), (10, 7)], "CRIMSON")
    polygon(bat, [(13, 4), (17, 1), (22, 2), (18, 7), (13, 7)], "CRIMSON")
    img.alpha_composite(bat, (52, 82))
    return img


def bat_frame(tip):
    img = new(32, 16)
    fill_rect(img, (14, 6, 18, 10), "INK")
    left = [(14, 7), (9, 4), (2, tip), (6, min(15, tip + 3)), (11, 9), (14, 10)]
    polygon(img, left, "INK")
    polygon(img, [(31 - x, y) for (x, y) in left], "INK")
    fill_rect(img, (15, 7, 15, 7), "CRIMSON")
    fill_rect(img, (17, 7, 17, 7), "CRIMSON")
    return img


def spark():
    return new(3, 3, "GOLD_LIGHT")


def star():
    img = new(5, 5)
    blit(img, ["..#..", "..#..", "#####", "..#..", "..#.."], 0, 0, "GOLD")
    return img


def font_sheet():
    img = new(CELL_W * 16, CELL_H * 4)
    for index, ch in enumerate(FONT_CHARS):
        cx = (index % 16) * CELL_W
        cy = (index // 16) * CELL_H
        glyph = FONT.get(ch, FONT[" "])
        for row, bits in enumerate(glyph):
            for col in range(GLYPH_W):
                if bits & (1 << (GLYPH_W - 1 - col)):
                    put(img, cx + col, cy + row, "#FFFFFF")
    return img


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", default="assets", help="output root (default: assets)")
    parser.add_argument("--seed", type=int, default=DEFAULT_SEED)
    args = parser.parse_args()
    rng = seeded(args.seed)
    ui = os.path.join(args.out, "ui")

    save(bg_classic(rng), os.path.join(ui, "bg_classic.png"))
    save(bg_midnight(rng), os.path.join(ui, "bg_midnight.png"))
    save(moon_badge(), os.path.join(ui, "moon.png"))
    save(title(), os.path.join(ui, "title.png"))
    save(button("PURPLE_DEEP", "GOLD", "PURPLE"), os.path.join(ui, "button_normal.png"))
    save(button("PURPLE", "GOLD_LIGHT", "PURPLE"), os.path.join(ui, "button_hover.png"))
    save(button("#1F1230", "CRIMSON"), os.path.join(ui, "button_pressed.png"))
    save(panel(), os.path.join(ui, "panel.png"))
    save(chip(), os.path.join(ui, "chip.png"))
    save(app_icon(), os.path.join(ui, "icon.png"))
    for frame, tip in enumerate((1, 5, 13, 5)):
        save(bat_frame(tip), os.path.join(ui, "bat_%d.png" % frame))
    save(spark(), os.path.join(ui, "spark.png"))
    save(star(), os.path.join(ui, "star.png"))
    save(empty_slot_card(), os.path.join(ui, "slot.png"))
    save(font_sheet(), os.path.join(ui, "font.png"))
    meta = {
        "cell_w": CELL_W,
        "cell_h": CELL_H,
        "glyph_w": GLYPH_W,
        "glyph_h": GLYPH_H,
        "chars": FONT_CHARS,
    }
    with open(os.path.join(ui, "font.json"), "w", encoding="utf-8") as handle:
        json.dump(meta, handle, ensure_ascii=False, indent="\t")
        handle.write("\n")
    print("gen_ui: backgrounds, chrome, icon, bats, FX, title, font -> %s" % args.out)


if __name__ == "__main__":
    main()

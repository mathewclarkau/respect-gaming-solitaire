#!/usr/bin/env python3
"""Generate the 52 card faces, both backs, the empty slot and the ten relic icons.

    python tools/gen_cards.py --out assets --seed 20261210

Deterministic: identical output for identical Pillow/Python versions (recorded in
assets/MANIFEST.txt by tools/check_reproducible.sh).
"""

import argparse
import os

from pixel import (
    DEFAULT_SEED,
    PALETTE,
    RANK_LABELS,
    RED_SUITS,
    SUITS,
    blit,
    circle,
    draw_pip,
    ellipse,
    empty_slot_card,
    fill_rect,
    fill_rect_alpha,
    line,
    new,
    outline,
    paste,
    polygon,
    rect,
    save,
    seeded,
    text,
    text_width,
)

CARD_W = 40
CARD_H = 56
RELIC_IDS = [
    "fanged_ace",
    "third_eye",
    "bat_wings",
    "garlic_ward",
    "coffin_double",
    "blood_moon",
    "seance",
    "mirror_deck",
    "grave_deal",
    "rat_king",
]


def suit_color(suit):
    return "CRIMSON" if suit in RED_SUITS else "INK"


def card_face(suit, rank):
    color = suit_color(suit)
    img = new(CARD_W, CARD_H)
    fill_rect(img, (0, 0, CARD_W - 1, CARD_H - 1), "INK")
    fill_rect(img, (1, 1, CARD_W - 2, CARD_H - 2), "CREAM")
    rect(img, (2, 2, CARD_W - 3, CARD_H - 3), "CREAM_DARK")
    label = RANK_LABELS[rank]
    text(img, label, 3, 3, color, 2)
    if rank == 1:
        draw_pip(img, suit, 11, 19, color, 2)
        return img
    if rank >= 11:
        fill_rect(img, (10, 14, 29, 41), "CREAM_DARK")
        rect(img, (10, 14, 29, 41), color)
        glyph_x = 10 + (20 - text_width(label, 2)) // 2
        text(img, label, glyph_x, 17, color, 2)
        draw_pip(img, suit, 15, 30, color, 1)
        return img
    draw_pip(img, suit, 4, 20, color, 1)
    draw_pip(img, suit, 27, 44, color, 1, rotated=True)
    return img


def bat_shape(width=20, height=10):
    """A tiny INK bat silhouette used on the icon and the midnight back."""
    img = new(width, height)
    fill_rect(img, (width // 2 - 2, height // 2 - 1, width // 2 + 2, height // 2 + 2), "INK")
    left = [(width // 2 - 2, height // 2), (width // 2 - 5, height // 2 - 3), (0, 0),
            (2, height // 2), (width // 2 - 5, height - 1)]
    polygon(img, left, "INK")
    right = [(width - 1 - x, y) for (x, y) in left]
    polygon(img, right, "INK")
    return img


def back_classic():
    img = new(CARD_W, CARD_H)
    fill_rect(img, (0, 0, CARD_W - 1, CARD_H - 1), "PURPLE_DEEP")
    rect(img, (0, 0, CARD_W - 1, CARD_H - 1), "CRIMSON")
    rect(img, (1, 1, CARD_W - 2, CARD_H - 2), "CRIMSON")
    rect(img, (3, 3, CARD_W - 4, CARD_H - 4), "GOLD")
    circle(img, 20, 27, 8, "GOLD")
    circle(img, 23, 24, 7, "PURPLE_DEEP")
    bat = bat_shape(10, 6)
    for x, y in ((8, 18), (22, 34)):
        tint = bat.copy()
        for py in range(tint.height):
            for px in range(tint.width):
                if tint.getpixel((px, py))[3] != 0:
                    tint.putpixel((px, py), (200, 16, 46, 255))
        paste(img, tint, x, y)
    return img


def back_midnight():
    img = new(CARD_W, CARD_H)
    fill_rect(img, (0, 0, CARD_W - 1, CARD_H - 1), "NIGHT")
    rect(img, (0, 0, CARD_W - 1, CARD_H - 1), "GOLD")
    rect(img, (1, 1, CARD_W - 2, CARD_H - 2), "GOLD")
    rect(img, (3, 3, CARD_W - 4, CARD_H - 4), "CRIMSON")
    circle(img, 20, 28, 8, "CRIMSON")
    bat = bat_shape(12, 7)
    paste(img, bat, 14, 24)
    return img


# --- relic icons --------------------------------------------------------------

def relic_tile():
    img = new(24, 24)
    fill_rect(img, (0, 0, 23, 23), "PURPLE_DEEP")
    rect(img, (0, 0, 23, 23), "GOLD")
    return img


def relic_fanged_ace():
    img = relic_tile()
    draw_pip(img, "spade", 3, 1, "INK", 2)
    fill_rect(img, (9, 19, 9, 21), "MOON")
    fill_rect(img, (14, 19, 14, 21), "MOON")
    return img


def relic_third_eye():
    img = relic_tile()
    ellipse(img, (4, 6, 19, 15), "GOLD")
    fill_rect(img, (9, 9, 14, 14), "PURPLE")
    fill_rect(img, (11, 10, 12, 12), "CRIMSON")
    fill_rect(img, (11, 10, 11, 10), "MOON")
    return img


def relic_bat_wings():
    img = relic_tile()
    bat = bat_shape(20, 10)
    outline(bat, (0, 0, 19, 9), "GOLD")
    paste(img, bat, 2, 7)
    return img


def relic_garlic_ward():
    img = relic_tile()
    circle(img, 12, 13, 9, "CRIMSON")
    circle(img, 12, 14, 7, "CREAM")
    polygon(img, [(12, 3), (16, 9), (8, 9)], "CREAM")
    line(img, 12, 6, 12, 19, "PURPLE")
    line(img, 9, 11, 15, 17, "PURPLE")
    line(img, 15, 11, 9, 17, "PURPLE")
    return img


def relic_coffin_double():
    img = relic_tile()
    coffin = [(12, 2), (19, 6), (17, 20), (7, 20), (5, 6)]
    polygon(img, coffin, "PURPLE")
    for i in range(len(coffin)):
        x0, y0 = coffin[i]
        x1, y1 = coffin[(i + 1) % len(coffin)]
        line(img, x0, y0, x1, y1, "GOLD")
    text(img, "X2", 6, 9, "GOLD", 1)
    return img


def relic_blood_moon():
    img = relic_tile()
    fill_rect(img, (1, 1, 22, 22), "NIGHT")
    circle(img, 12, 12, 8, "CRIMSON")
    circle(img, 9, 9, 2, "CRIMSON_DARK")
    circle(img, 15, 14, 3, "CRIMSON_DARK")
    circle(img, 11, 16, 1, "CRIMSON_DARK")
    return img


def relic_seance():
    img = relic_tile()
    circle(img, 12, 10, 7, "PURPLE")
    circle(img, 9, 8, 2, "MOON")
    fill_rect(img, (9, 18, 14, 18), "GOLD")
    fill_rect(img, (7, 19, 16, 20), "GOLD")
    fill_rect(img, (5, 21, 18, 21), "GOLD")
    return img


def relic_mirror_deck():
    img = relic_tile()
    fill_rect(img, (6, 4, 17, 19), "CREAM")
    rect(img, (6, 4, 17, 19), "INK")
    polygon(img, [(7, 18), (16, 5), (16, 18), (7, 18)], "PURPLE_DEEP")
    for y in range(7, 18, 3):
        line(img, 9, y, 15, y, "PURPLE")
    draw_pip(img, "spade", 7, 6, "INK", 1)
    return img


def relic_grave_deal():
    img = relic_tile()
    fill_rect(img, (6, 5, 16, 17), "PURPLE")
    fill_rect(img, (8, 3, 14, 5), "PURPLE")
    rect(img, (6, 5, 16, 17), "GOLD")
    circle(img, 11, 9, 2, "GOLD")
    fill_rect(img, (15, 14, 20, 20), "CRIMSON")
    rect(img, (15, 14, 20, 20), "CREAM")
    return img


def relic_rat_king():
    img = relic_tile()
    ellipse(img, (5, 8, 19, 20), "INK")
    circle(img, 7, 8, 3, "INK")
    circle(img, 17, 8, 3, "INK")
    fill_rect(img, (8, 12, 9, 13), "CRIMSON")
    fill_rect(img, (15, 12, 16, 13), "CRIMSON")
    fill_rect(img, (11, 15, 13, 16), "CREAM")
    polygon(img, [(8, 6), (9, 2), (12, 5)], "GOLD")
    polygon(img, [(11, 5), (12, 1), (13, 5)], "GOLD")
    polygon(img, [(12, 5), (15, 2), (16, 6)], "GOLD")
    return img


RELIC_DRAWERS = {
    "fanged_ace": relic_fanged_ace,
    "third_eye": relic_third_eye,
    "bat_wings": relic_bat_wings,
    "garlic_ward": relic_garlic_ward,
    "coffin_double": relic_coffin_double,
    "blood_moon": relic_blood_moon,
    "seance": relic_seance,
    "mirror_deck": relic_mirror_deck,
    "grave_deal": relic_grave_deal,
    "rat_king": relic_rat_king,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", default="assets", help="output root (default: assets)")
    parser.add_argument("--seed", type=int, default=DEFAULT_SEED)
    args = parser.parse_args()
    rng = seeded(args.seed)

    cards_dir = os.path.join(args.out, "cards")
    relics_dir = os.path.join(args.out, "relics")
    for rank in range(1, 14):
        for suit in SUITS:
            save(card_face(suit, rank), os.path.join(cards_dir, "%s_%02d.png" % (suit, rank)))
    save(back_classic(), os.path.join(cards_dir, "back_classic.png"))
    save(back_midnight(), os.path.join(cards_dir, "back_midnight.png"))
    save(empty_slot_card(), os.path.join(cards_dir, "card_empty.png"))
    for relic_id in RELIC_IDS:
        save(RELIC_DRAWERS[relic_id](), os.path.join(relics_dir, "relic_%s.png" % relic_id))
    # consume the seeded RNG deterministically so future additions stay stable
    rng.random()
    print("gen_cards: %d card faces, 2 backs, 1 slot, %d relics -> %s"
          % (len(SUITS) * 13, len(RELIC_IDS), args.out))


if __name__ == "__main__":
    main()

"""Shared helpers for the Respect Solitaire pixel-art pipeline.

Deterministic by construction: no anti-aliasing, no system fonts, every random choice
comes from a seeded ``random.Random``. Palette hex values are the single source of truth
for both the generators and the in-game ``Color("#hex")`` literals.
"""

import os
import random

from PIL import Image, ImageDraw

PALETTE = {
    "NIGHT": "#120A1F",
    "PURPLE_DEEP": "#2A1B3D",
    "PURPLE": "#4A2C6A",
    "CRIMSON": "#C8102E",
    "CRIMSON_DARK": "#7A0E22",
    "GOLD": "#F2B134",
    "GOLD_LIGHT": "#FFD166",
    "CREAM": "#F4E4C1",
    "CREAM_DARK": "#E0CFA6",
    "INK": "#1B1026",
    "MOON": "#FFF4D6",
    "FELT": "#163A33",
    "FELT_DARK": "#0B1F1B",
    "MIST": "#3E6B63",
    "DIM": "#7A6A8A",
}

SUITS = ["spade", "heart", "diamond", "club"]
RED_SUITS = ("heart", "diamond")
SUIT_SYMBOLS = {"spade": "\u2660", "heart": "\u2665", "diamond": "\u2666", "club": "\u2663"}
RANK_LABELS = ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

PIPS = {
    "spade": [
        "....#....",
        "...###...",
        "..#####..",
        ".#######.",
        "#########",
        ".#######.",
        "...###...",
        "..#####..",
        "..##.##..",
    ],
    "heart": [
        ".##...##.",
        "####.####",
        "#########",
        "#########",
        "#########",
        ".#######.",
        "..#####..",
        "...###...",
        "....#....",
    ],
    "diamond": [
        "....#....",
        "...###...",
        "..#####..",
        ".#######.",
        "#########",
        ".#######.",
        "..#####..",
        "...###...",
        "....#....",
    ],
    "club": [
        "...###...",
        "..#####..",
        "...###...",
        ".##.#.##.",
        "#########",
        "#########",
        ".#######.",
        "...###...",
        "....#....",
    ],
}

# 5x7 glyphs: one byte per row, MSB = leftmost column.
FONT = {
    "A": (14, 17, 17, 31, 17, 17, 17),
    "B": (30, 17, 17, 30, 17, 17, 30),
    "C": (14, 17, 16, 16, 16, 17, 14),
    "D": (30, 17, 17, 17, 17, 17, 30),
    "E": (31, 16, 16, 30, 16, 16, 31),
    "F": (31, 16, 16, 30, 16, 16, 16),
    "G": (14, 17, 16, 23, 17, 17, 15),
    "H": (17, 17, 17, 31, 17, 17, 17),
    "I": (14, 4, 4, 4, 4, 4, 14),
    "J": (7, 2, 2, 2, 2, 18, 12),
    "K": (17, 18, 20, 24, 20, 18, 17),
    "L": (16, 16, 16, 16, 16, 16, 31),
    "M": (17, 27, 21, 21, 17, 17, 17),
    "N": (17, 25, 21, 19, 17, 17, 17),
    "O": (14, 17, 17, 17, 17, 17, 14),
    "P": (30, 17, 17, 30, 16, 16, 16),
    "Q": (14, 17, 17, 17, 21, 18, 13),
    "R": (30, 17, 17, 30, 20, 18, 17),
    "S": (15, 16, 16, 14, 1, 1, 30),
    "T": (31, 4, 4, 4, 4, 4, 4),
    "U": (17, 17, 17, 17, 17, 17, 14),
    "V": (17, 17, 17, 17, 17, 10, 4),
    "W": (17, 17, 17, 21, 21, 21, 10),
    "X": (17, 17, 10, 4, 10, 17, 17),
    "Y": (17, 17, 10, 4, 4, 4, 4),
    "Z": (31, 1, 2, 4, 8, 16, 31),
    "0": (14, 17, 19, 21, 25, 17, 14),
    "1": (4, 12, 4, 4, 4, 4, 14),
    "2": (14, 17, 1, 6, 8, 16, 31),
    "3": (14, 17, 1, 6, 1, 17, 14),
    "4": (2, 6, 10, 18, 31, 2, 2),
    "5": (31, 16, 30, 1, 1, 17, 14),
    "6": (6, 8, 16, 30, 17, 17, 14),
    "7": (31, 1, 2, 4, 8, 8, 8),
    "8": (14, 17, 17, 14, 17, 17, 14),
    "9": (14, 17, 17, 15, 1, 2, 12),
    " ": (0, 0, 0, 0, 0, 0, 0),
    ".": (0, 0, 0, 0, 0, 12, 12),
    ",": (0, 0, 0, 0, 12, 4, 8),
    ":": (0, 12, 12, 0, 12, 12, 0),
    ";": (0, 12, 12, 0, 12, 4, 8),
    "!": (4, 4, 4, 4, 4, 0, 4),
    "?": (14, 17, 1, 2, 4, 0, 4),
    "'": (6, 2, 4, 0, 0, 0, 0),
    '"': (10, 10, 0, 0, 0, 0, 0),
    "-": (0, 0, 0, 31, 0, 0, 0),
    "+": (0, 4, 4, 31, 4, 4, 0),
    "/": (1, 1, 2, 4, 8, 16, 16),
    "%": (25, 25, 2, 4, 8, 19, 19),
    "(": (2, 4, 8, 8, 8, 4, 2),
    ")": (8, 4, 2, 2, 2, 4, 8),
    "[": (14, 8, 8, 8, 8, 8, 14),
    "]": (14, 2, 2, 2, 2, 2, 14),
    "<": (2, 4, 8, 16, 8, 4, 2),
    ">": (8, 4, 2, 1, 2, 4, 8),
    "=": (0, 0, 31, 0, 31, 0, 0),
    "*": (0, 10, 4, 31, 4, 10, 0),
    "#": (10, 10, 31, 10, 31, 10, 10),
    "_": (0, 0, 0, 0, 0, 0, 31),
    "\u2660": (4, 14, 31, 31, 14, 4, 14),
    "\u2665": (10, 31, 31, 31, 14, 4, 0),
    "\u2666": (4, 14, 31, 31, 31, 14, 4),
    "\u2663": (4, 14, 14, 31, 14, 10, 0),
    "\u00d7": (0, 17, 10, 4, 10, 17, 0),
}

FONT_CHARS = (
    "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .,:;!?'\"-+/%()[]<>=*#_"
    "\u2660\u2665\u2666\u2663\u00d7"
)

CELL_W = 6
CELL_H = 8
GLYPH_W = 5
GLYPH_H = 7
DEFAULT_SEED = 20261210


def rgba(color, alpha=None):
    """Palette name or #hex -> RGBA tuple."""
    if isinstance(color, tuple):
        return color
    hex_text = PALETTE.get(color, color).lstrip("#")
    out = (int(hex_text[0:2], 16), int(hex_text[2:4], 16), int(hex_text[4:6], 16), 255)
    if alpha is None:
        return out
    return (out[0], out[1], out[2], alpha)


def seeded(seed=DEFAULT_SEED):
    return random.Random(seed)


def new(w, h, color=None):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    if color is not None:
        fill_rect(img, (0, 0, w - 1, h - 1), color)
    return img


def fill_rect(img, box, color):
    ImageDraw.Draw(img).rectangle(box, fill=rgba(color))


def fill_rect_alpha(img, box, color, alpha):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).rectangle(box, fill=rgba(color)[:3] + (alpha,))
    img.alpha_composite(layer)


def rect(img, box, color):
    ImageDraw.Draw(img).rectangle(box, outline=rgba(color), width=1)


def rect_alpha(img, box, color, alpha):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).rectangle(box, outline=rgba(color)[:3] + (alpha,), width=1)
    img.alpha_composite(layer)


def circle(img, cx, cy, r, color):
    ImageDraw.Draw(img).ellipse((cx - r, cy - r, cx + r, cy + r), fill=rgba(color))


def ellipse(img, box, color):
    ImageDraw.Draw(img).ellipse(box, fill=rgba(color))


def polygon(img, points, color):
    ImageDraw.Draw(img).polygon(points, fill=rgba(color))


def line(img, x0, y0, x1, y1, color):
    ImageDraw.Draw(img).line((x0, y0, x1, y1), fill=rgba(color), width=1)


def paste(img, src, x, y):
    img.alpha_composite(src, (x, y))


def put(img, x, y, color):
    w, h = img.size
    if x < 0 or y < 0 or x >= w or y >= h:
        return
    src = rgba(color)
    if src[3] == 255:
        img.putpixel((x, y), src)
        return
    dst = img.getpixel((x, y))
    src_a = src[3] / 255.0
    dst_a = dst[3] / 255.0
    out_a = src_a + dst_a * (1.0 - src_a)
    if out_a == 0.0:
        return
    channels = []
    for i in range(3):
        value = (src[i] * src_a + dst[i] * dst_a * (1.0 - src_a)) / out_a
        channels.append(int(round(value)))
    img.putpixel((x, y), (channels[0], channels[1], channels[2], int(round(out_a * 255))))


def blit(img, rows, x, y, color):
    """rows: list of strings (or one string with '/' separators); '#' = pixel."""
    if isinstance(rows, str):
        rows = rows.split("/")
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch == "#":
                put(img, x + dx, y + dy, color)


def text(img, s, x, y, color, scale=1):
    """Draw 5x7 text. Returns the advance width."""
    cursor = x
    for ch in str(s).upper():
        glyph = FONT.get(ch, FONT[" "])
        for row, bits in enumerate(glyph):
            for col in range(GLYPH_W):
                if bits & (1 << (GLYPH_W - 1 - col)):
                    for sy in range(scale):
                        for sx in range(scale):
                            put(img, cursor + col * scale + sx, y + row * scale + sy, color)
        cursor += CELL_W * scale
    return cursor - x


def text_width(s, scale=1):
    return len(str(s)) * CELL_W * scale


def pip(suit):
    if isinstance(suit, int):
        suit = SUITS[suit]
    return PIPS[suit]


def rot180(rows):
    return [row[::-1] for row in rows[::-1]]


def draw_pip(img, suit, x, y, color, scale=1, rotated=False):
    rows = pip(suit)
    if rotated:
        rows = rot180(rows)
    for ry, row in enumerate(rows):
        for rx, ch in enumerate(row):
            if ch == "#":
                fill_rect(
                    img,
                    (x + rx * scale, y + ry * scale, x + rx * scale + scale - 1,
                     y + ry * scale + scale - 1),
                    color,
                )


def outline(img, box, color):
    """1px outline around every opaque pixel inside box (draws on transparent pixels)."""
    x0, y0, x1, y1 = box
    targets = []
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if img.getpixel((x, y))[3] != 0:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if x0 <= nx <= x1 and y0 <= ny <= y1 and img.getpixel((nx, ny))[3] != 0:
                    targets.append((x, y))
                    break
    for x, y in targets:
        img.putpixel((x, y), rgba(color))


def checker(w, h, size, color_a, color_b):
    img = new(w, h)
    draw = ImageDraw.Draw(img)
    a = rgba(color_a)
    b = rgba(color_b)
    for cy in range(0, h, size):
        for cx in range(0, w, size):
            if ((cx // size) + (cy // size)) % 2 == 0:
                color = a
            else:
                color = b
            draw.rectangle((cx, cy, min(cx + size, w) - 1, min(cy + size, h) - 1), fill=color)
    return img


def save(img, path):
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    img.save(path, format="PNG", optimize=False, compress_level=9)


def empty_slot_card():
    """The 40x56 empty-card slot, shared by cards/card_empty.png and ui/slot.png."""
    img = new(40, 56)
    fill_rect_alpha(img, (1, 1, 38, 54), "CREAM", 25)
    rect_alpha(img, (0, 0, 39, 55), "MOON", 60)
    return img

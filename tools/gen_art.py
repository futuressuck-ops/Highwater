#!/usr/bin/env python3
"""Procedural art for Highwater. Original work, written into res://assets/.

Run from anywhere:
    python3 tools/gen_art.py
"""

import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets"))
SQRT3 = math.sqrt(3.0)
HEX_W = 128
HEX_H = 148  # round(128 * 2 / sqrt(3))

TEAM_BLUE = (47, 111, 224, 255)
WHITE = (255, 255, 255, 255)
INK = (28, 24, 22, 255)
SKIN = (232, 186, 148, 255)
SKIN_DK = (196, 142, 106, 255)
WOOD = (128, 82, 46, 255)
WOOD_DK = (84, 52, 30, 255)
SAIL = (246, 236, 214, 255)
SAIL_DK = (214, 196, 160, 255)
STONE = (196, 188, 174, 255)
STONE_DK = (132, 124, 112, 255)
STONE_LT = (226, 220, 208, 255)
ROOF = (168, 78, 62, 255)
ROOF_DK = (118, 52, 44, 255)
ROOF_LT = (196, 112, 84, 255)
STEEL = (168, 178, 188, 255)
STEEL_DK = (88, 98, 110, 255)
STEEL_LT = (214, 220, 226, 255)
CLOTH = (58, 112, 74, 255)
CLOTH_DK = (36, 74, 48, 255)
GOLD = (236, 188, 72, 255)
GOLD_DK = (176, 124, 36, 255)


def save(img, *parts):
    path = os.path.join(ROOT, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, "PNG")
    return path


def hex_points(cx, cy, size):
    pts = []
    for i in range(6):
        ang = math.radians(60.0 * i - 30.0)
        pts.append((cx + math.cos(ang) * size, cy + math.sin(ang) * size))
    return pts


def hex_mask(w, h):
    img = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(img)
    cx = (w - 1) / 2.0
    cy = (h - 1) / 2.0
    size = w / SQRT3
    draw.polygon(hex_points(cx, cy, size * 1.002), fill=255)
    return np.array(img) > 0


def blur_noise(h, w, seed, amp, radius):
    rng = np.random.default_rng(seed)
    raw = rng.integers(0, 256, size=(h, w), dtype=np.uint8)
    img = Image.fromarray(raw, "L").filter(ImageFilter.GaussianBlur(radius=radius))
    return (np.array(img).astype(np.int16) - 128) * amp // 80


def shade_tile(img, mask, seed, noise_amp, rim_light, rim_dark):
    arr = np.array(img).astype(np.int16)
    h, w = mask.shape
    noise = blur_noise(h, w, seed, noise_amp, 1.6)
    yy = np.linspace(-1.0, 1.0, h)[:, None]
    xx = np.linspace(-1.0, 1.0, w)[None, :]
    light = np.clip(0.55 - 0.28 * yy - 0.12 * xx, 0.0, 1.0)
    gain = 0.86 + 0.28 * light
    for c in range(3):
        channel = arr[:, :, c] + np.where(mask, noise, 0)
        channel = channel * np.where(mask, gain, 1.0)
        arr[:, :, c] = np.clip(channel, 0, 255)
    mask_u8 = Image.fromarray(np.where(mask, np.uint8(255), np.uint8(0)))
    inner = np.array(mask_u8.filter(ImageFilter.MinFilter(9))) > 128
    rim = mask & ~inner
    top = yy < 0.15
    for c in range(3):
        src = arr[:, :, c]
        lit = src * 0.55 + rim_light[c] * 0.45
        dim = src * 0.62 + rim_dark[c] * 0.38
        mixed = np.where(top, lit, dim)
        arr[:, :, c] = np.where(rim, mixed, src)
    alpha = np.where(mask, 255, 0).astype(np.int16)
    arr[:, :, 3] = alpha
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def down_hex(img):
    return img.resize((HEX_W, HEX_H), Image.Resampling.LANCZOS)


def new_hex():
    scale = 4
    w, h = HEX_W * scale, HEX_H * scale
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    return img, hex_mask(w, h), scale


def gradient(mask, top, bot):
    h, w = mask.shape
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    arr = np.array(img)
    y = np.linspace(0.0, 1.0, h)[:, None]
    for c in range(3):
        col = top[c] * (1.0 - y) + bot[c] * y
        arr[:, :, c] = np.where(mask, col, 0)
    arr[:, :, 3] = np.where(mask, 255, 0)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def clip_hex(img, mask):
    arr = np.array(img)
    arr[:, :, 3] = np.where(mask, arr[:, :, 3], 0)
    return Image.fromarray(arr, "RGBA")


def stroke_waves(draw, w, h, color, phase, y_fracs, width, amp):
    for i, frac in enumerate(y_fracs):
        pts = []
        y0 = h * frac
        for x in range(0, w, 3):
            y = y0 + math.sin(x * 0.035 + phase + i * 1.3) * amp
            y += math.sin(x * 0.011 + phase * 0.4) * amp * 0.35
            pts.append((x, y))
        draw.line(pts, fill=color, width=width, joint="curve")


def paint_trees(draw, rng, scale, count, box):
    x0, y0, x1, y1 = box
    for _ in range(count):
        x = int(rng.integers(x0, x1))
        y = int(rng.integers(y0, y1))
        trunk_w = 3 * scale
        trunk_h = 8 * scale
        draw.rectangle(
            [x - trunk_w // 2, y - trunk_h, x + trunk_w // 2, y],
            fill=(96, 62, 36, 255),
        )
        r = int(rng.integers(7, 11) * scale)
        draw.ellipse([x - r - scale, y - trunk_h - r, x + r + scale, y - trunk_h + r // 2], fill=(22, 70, 36, 255))
        draw.ellipse([x - r, y - trunk_h - r + scale, x + r, y - trunk_h + r // 3], fill=(34, 104, 48, 255))
        draw.ellipse(
            [x - r // 2, y - trunk_h - r, x + r // 3, y - trunk_h - r // 4],
            fill=(78, 150, 72, 255),
        )


def paint_tufts(draw, rng, scale, count, box, colors):
    x0, y0, x1, y1 = box
    for _ in range(count):
        x = int(rng.integers(x0, x1))
        y = int(rng.integers(y0, y1))
        col = colors[int(rng.integers(0, len(colors)))]
        blade = 5 * scale + int(rng.integers(0, 3 * scale))
        draw.line([(x, y), (x - 2 * scale, y - blade)], fill=col, width=max(2, scale))
        draw.line([(x, y), (x + scale, y - blade - scale)], fill=col, width=max(2, scale))
        draw.line([(x, y), (x + 3 * scale, y - blade + scale)], fill=col, width=max(2, scale))


def paint_land_base(img, mask, rng, scale):
    draw = ImageDraw.Draw(img)
    h, w = mask.shape
    # Tan paths and clearings so islands are not a flat green.
    for _ in range(5):
        x = int(rng.integers(w * 0.25, w * 0.75))
        y = int(rng.integers(h * 0.30, h * 0.72))
        rw = int(rng.integers(18, 40) * scale / 2)
        rh = int(rng.integers(8, 16) * scale / 2)
        draw.ellipse([x - rw, y - rh, x + rw, y + rh], fill=(154, 132, 78, 255))
    return draw


def render_ocean(variant):
    img, mask, scale = new_hex()
    h, w = mask.shape
    base = gradient(mask, (22, 104, 128), (8, 46, 78))
    img = Image.alpha_composite(img, base)
    draw = ImageDraw.Draw(img)
    phase = variant * 1.7
    stroke_waves(draw, w, h, (70, 168, 188, 150), phase, (0.32, 0.48, 0.64, 0.78), max(2, scale), 7 * scale)
    stroke_waves(draw, w, h, (186, 230, 236, 110), phase + 0.6, (0.30, 0.46, 0.62), max(1, scale // 2), 7 * scale)
    img = clip_hex(img, mask)
    img = shade_tile(img, mask, 100 + variant, 12, (90, 180, 196), (4, 28, 52))
    return down_hex(img)


def render_shallows(variant):
    img, mask, scale = new_hex()
    h, w = mask.shape
    base = gradient(mask, (64, 186, 176), (28, 130, 138))
    arr = np.array(base).astype(np.int16)
    y = np.linspace(0.0, 1.0, h)[:, None]
    sand = np.clip((y - 0.58) / 0.32, 0.0, 1.0)
    sand_col = np.array([214, 184, 122])
    for c in range(3):
        arr[:, :, c] = arr[:, :, c] * (1.0 - sand * 0.72) + sand_col[c] * sand * 0.72
    arr[:, :, 3] = np.where(mask, 255, 0)
    img = Image.fromarray(arr.astype(np.uint8), "RGBA")
    draw = ImageDraw.Draw(img)
    rng = np.random.default_rng(30 + variant)
    for _ in range(18):
        x = int(rng.integers(int(w * 0.2), int(w * 0.8)))
        yv = int(rng.integers(int(h * 0.62), int(h * 0.88)))
        r = int(rng.integers(1, 3) * scale)
        col = (196, 160, 96, 220) if rng.random() > 0.4 else (232, 208, 150, 220)
        draw.ellipse([x - r, yv - r // 2, x + r, yv + r // 2], fill=col)
    phase = variant * 1.4 + 0.4
    stroke_waves(draw, w, h, (220, 248, 242, 140), phase, (0.28, 0.42, 0.56), max(2, scale), 5 * scale)
    img = clip_hex(img, mask)
    img = shade_tile(img, mask, 140 + variant, 10, (170, 230, 214), (16, 80, 84))
    return down_hex(img)


def render_land(variant):
    img, mask, scale = new_hex()
    h, w = mask.shape
    base = gradient(mask, (92, 168, 74), (46, 112, 48))
    img = Image.alpha_composite(img, base)
    rng = np.random.default_rng(200 + variant * 17)
    paint_land_base(img, mask, rng, scale)
    draw = ImageDraw.Draw(img)
    box = (int(w * 0.22), int(h * 0.28), int(w * 0.78), int(h * 0.74))
    trees = (0, 2, 1)[variant]
    tufts = (16, 8, 10)[variant]
    paint_tufts(
        draw,
        rng,
        scale,
        tufts,
        box,
        [(36, 96, 40, 255), (120, 176, 70, 255), (54, 120, 48, 255)],
    )
    if trees:
        paint_trees(draw, rng, scale, trees, box)
    if variant == 2:
        x = int(w * 0.62)
        y = int(h * 0.58)
        r = 8 * scale
        draw.ellipse([x - r, y - r // 2, x + r, y + r // 2], fill=(30, 88, 40, 255))
        draw.ellipse([x - r + scale, y - r // 2, x + r - scale, y + r // 3], fill=(48, 118, 52, 255))
    img = clip_hex(img, mask)
    img = shade_tile(img, mask, 220 + variant, 14, (150, 200, 110), (24, 64, 30))
    return down_hex(img)


def paint_peak(draw, cx, cy, scale, light, dark):
    span = 16 * scale
    rise = 22 * scale
    pts = [(cx, cy - rise), (cx + span, cy + 4 * scale), (cx - span, cy + 4 * scale)]
    draw.polygon(pts, fill=dark)
    draw.polygon(
        [(cx, cy - rise + 2 * scale), (cx + span * 0.55, cy + 2 * scale), (cx - 2 * scale, cy + 2 * scale)],
        fill=light,
    )
    draw.line([(cx - 2 * scale, cy - rise * 0.2), (cx + 4 * scale, cy + 3 * scale)], fill=(70, 58, 50, 180), width=max(1, scale))


def render_ridge(variant):
    img, mask, scale = new_hex()
    h, w = mask.shape
    base = gradient(mask, (156, 138, 118), (92, 76, 64))
    img = Image.alpha_composite(img, base)
    draw = ImageDraw.Draw(img)
    rng = np.random.default_rng(300 + variant)
    # Rocky speckles, never snow.
    for _ in range(26):
        x = int(rng.integers(int(w * 0.22), int(w * 0.78)))
        y = int(rng.integers(int(h * 0.28), int(h * 0.78)))
        r = int(rng.integers(2, 5) * scale / 2)
        col = (120, 104, 90, 255) if rng.random() > 0.5 else (176, 160, 140, 255)
        draw.ellipse([x - r, y - r // 2, x + r, y + r // 2], fill=col)
    peaks = (
        [(0.42, 0.58), (0.62, 0.66)],
        [(0.50, 0.60), (0.34, 0.70)],
        [(0.55, 0.56), (0.38, 0.68), (0.68, 0.72)],
    )[variant]
    for i, (fx, fy) in enumerate(peaks):
        light = (188, 172, 152, 255) if i == 0 else (164, 148, 130, 255)
        paint_peak(draw, int(w * fx), int(h * fy), scale, light, (104, 88, 76, 255))
    img = clip_hex(img, mask)
    img = shade_tile(img, mask, 330 + variant, 12, (196, 180, 160), (58, 46, 40))
    return down_hex(img)


def paint_ruin_tower(draw, x, y, scale, broken):
    bw = 10 * scale
    bh = 22 * scale
    top = y - bh
    draw.rectangle([x - bw, top, x + bw, y], fill=(92, 84, 104, 255))
    draw.rectangle([x - bw + scale, top + scale, x - 1, y], fill=(124, 116, 136, 255))
    merlon = 4 * scale
    if broken:
        draw.polygon(
            [(x - bw, top + 6 * scale), (x - bw // 3, top - 2 * scale), (x + bw // 4, top + 5 * scale), (x + bw, top + scale)],
            fill=(78, 70, 90, 255),
        )
        draw.rectangle([x + bw // 2, y - 6 * scale, x + bw + 5 * scale, y - 2 * scale], fill=(70, 64, 80, 255))
    else:
        for k in range(-1, 2):
            mx = x + k * merlon * 2
            draw.rectangle([mx - merlon // 2, top - merlon, mx + merlon // 2, top], fill=(110, 102, 122, 255))
    draw.rectangle([x - 2 * scale, y - 8 * scale, x + 2 * scale, y], fill=(48, 42, 56, 255))


def render_ruins(variant):
    img, mask, scale = new_hex()
    h, w = mask.shape
    base = gradient(mask, (86, 140, 72), (52, 96, 54))
    img = Image.alpha_composite(img, base)
    draw = ImageDraw.Draw(img)
    rng = np.random.default_rng(400 + variant)
    paint_tufts(
        draw,
        rng,
        scale,
        6,
        (int(w * 0.25), int(h * 0.45), int(w * 0.75), int(h * 0.75)),
        [(40, 90, 44, 255), (90, 140, 60, 255)],
    )
    towers = (
        [(0.40, 0.70, True), (0.62, 0.74, True)],
        [(0.46, 0.72, False), (0.66, 0.76, True)],
        [(0.36, 0.74, True), (0.54, 0.68, True)],
    )[variant]
    for fx, fy, broken in towers:
        paint_ruin_tower(draw, int(w * fx), int(h * fy), scale, broken)
    for _ in range(4):
        x = int(rng.integers(int(w * 0.3), int(w * 0.7)))
        y = int(rng.integers(int(h * 0.55), int(h * 0.78)))
        draw.rectangle([x, y, x + 6 * scale, y + 3 * scale], fill=(100, 94, 112, 255))
    img = clip_hex(img, mask)
    img = shade_tile(img, mask, 440 + variant, 12, (150, 190, 120), (36, 32, 48))
    return down_hex(img)


def render_wave():
    img, mask, scale = new_hex()
    h, w = mask.shape
    draw = ImageDraw.Draw(img)
    stroke_waves(draw, w, h, (255, 255, 255, 90), 0.2, (0.34, 0.50, 0.66), max(2, scale), 6 * scale)
    stroke_waves(draw, w, h, (255, 255, 255, 50), 1.1, (0.40, 0.58), max(3, scale + 1), 8 * scale)
    img = clip_hex(img, mask)
    return down_hex(img)


def render_shadow():
    img = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.ellipse([8, 10, 120, 54], fill=(0, 0, 0, 170))
    img = img.filter(ImageFilter.GaussianBlur(radius=6))
    return img


class Canvas:
    def __init__(self, w, h, scale):
        self.w = w
        self.h = h
        self.scale = scale
        self.img = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
        self.mask = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.img)
        self.mdraw = ImageDraw.Draw(self.mask)

    def pt(self, x, y):
        return (x * self.scale, y * self.scale)

    def box(self, x0, y0, x1, y1):
        a = self.pt(x0, y0)
        b = self.pt(x1, y1)
        return [a[0], a[1], b[0], b[1]]

    def poly(self, pts, fill, outline=None, ow=0):
        sp = [self.pt(x, y) for x, y in pts]
        if outline and ow:
            self.draw.polygon(sp, fill=outline)
            cx = sum(p[0] for p in pts) / len(pts)
            cy = sum(p[1] for p in pts) / len(pts)
            inner = []
            for x, y in pts:
                inner.append(self.pt(cx + (x - cx) * 0.86, cy + (y - cy) * 0.86))
            # ow is in logical pixels; shrink by a fraction instead.
            shrink = max(0.72, 1.0 - ow * 0.08)
            inner = [self.pt(cx + (x - cx) * shrink, cy + (y - cy) * shrink) for x, y in pts]
            self.draw.polygon(inner, fill=fill)
        else:
            self.draw.polygon(sp, fill=fill)

    def rect(self, x0, y0, x1, y1, fill, outline=None, ow=0):
        self.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], fill, outline, ow)

    def ellipse(self, x0, y0, x1, y1, fill, outline=None, ow=0):
        if outline and ow:
            self.draw.ellipse(self.box(x0 - ow, y0 - ow, x1 + ow, y1 + ow), fill=outline)
        self.draw.ellipse(self.box(x0, y0, x1, y1), fill=fill)

    def line(self, pts, fill, width):
        self.draw.line([self.pt(x, y) for x, y in pts], fill=fill, width=max(1, int(width * self.scale)), joint="curve")

    def banner(self, pts, color):
        sp = [self.pt(x, y) for x, y in pts]
        self.draw.polygon(sp, fill=INK)
        cx = sum(p[0] for p in pts) / len(pts)
        cy = sum(p[1] for p in pts) / len(pts)
        inner = [(cx + (x - cx) * 0.86, cy + (y - cy) * 0.80) for x, y in pts]
        self.draw.polygon([self.pt(x, y) for x, y in inner], fill=color)
        self.mdraw.polygon([self.pt(x, y) for x, y in inner], fill=WHITE)

    def banner_ellipse(self, x0, y0, x1, y1, color):
        self.draw.ellipse(self.box(x0 - 1.4, y0 - 1.4, x1 + 1.4, y1 + 1.4), fill=INK)
        self.draw.ellipse(self.box(x0, y0, x1, y1), fill=color)
        cx = (x0 + x1) / 2.0
        cy = (y0 + y1) / 2.0
        rx = (x1 - x0) / 2.0 * 0.72
        ry = (y1 - y0) / 2.0 * 0.72
        self.mdraw.ellipse(self.box(cx - rx, cy - ry, cx + rx, cy + ry), fill=WHITE)

    def finish(self, size):
        sprite = self.img.resize(size, Image.Resampling.LANCZOS)
        mask = self.mask.resize(size, Image.Resampling.LANCZOS)
        return sprite, mask


def house(cv, x, y, w, h, roof_h, banner=None):
    cv.rect(x, y - h, x + w, y, STONE, INK, 1.2)
    cv.rect(x + 1.2, y - h + 1.0, x + w * 0.45, y - 1.0, STONE_LT)
    cv.poly(
        [(x - 1.5, y - h), (x + w / 2.0, y - h - roof_h), (x + w + 1.5, y - h)],
        ROOF,
        INK,
        1.0,
    )
    cv.poly(
        [(x + w * 0.15, y - h - 0.4), (x + w / 2.0, y - h - roof_h + 1.2), (x + w * 0.55, y - h - 0.4)],
        ROOF_LT,
    )
    cv.rect(x + w * 0.38, y - h * 0.55, x + w * 0.62, y, WOOD_DK)
    cv.rect(x + w * 0.18, y - h * 0.72, x + w * 0.34, y - h * 0.48, GOLD)
    if banner:
        pole_x = x + w * 0.72
        cv.line([(pole_x, y - h - roof_h + 1), (pole_x, y - h - roof_h - 11)], WOOD_DK, 1.4)
        cv.banner(
            [
                (pole_x, y - h - roof_h - 11),
                (pole_x + 14, y - h - roof_h - 8),
                (pole_x + 13, y - h - roof_h - 2),
                (pole_x, y - h - roof_h - 4),
            ],
            banner,
        )


def paint_village(cv, banner):
    cv.ellipse(14, 48, 52, 58, (70, 120, 58, 255))
    house(cv, 8, 52, 18, 14, 8)
    house(cv, 30, 54, 22, 18, 10, banner)


def paint_town(cv, banner):
    cv.ellipse(10, 50, 56, 60, (64, 114, 54, 255))
    house(cv, 4, 52, 16, 13, 7)
    house(cv, 20, 54, 22, 20, 11, banner)
    house(cv, 42, 52, 16, 14, 8)
    cv.rect(24, 28, 28, 34, STONE_DK)


def paint_walled(cv, banner):
    paint_town(cv, banner)
    # Crenellated wall in front, gate in the middle.
    cv.rect(6, 44, 58, 56, STONE_DK, INK, 1.0)
    cv.rect(7, 45, 57, 50, STONE)
    for x in range(8, 56, 6):
        cv.rect(x, 40, x + 3.2, 46, STONE, INK, 0.6)
    cv.rect(27, 46, 37, 56, (48, 40, 34, 255))
    cv.poly([(27, 46), (32, 42), (37, 46)], WOOD_DK)


def paint_capital(cv, banner, walled):
    cv.ellipse(8, 52, 58, 62, (60, 108, 52, 255))
    cv.rect(10, 40, 54, 56, STONE_DK, INK, 1.2)
    cv.rect(12, 40, 30, 54, STONE)
    cv.rect(22, 18, 42, 56, STONE_DK, INK, 1.2)
    cv.rect(24, 20, 34, 54, STONE_LT)
    cv.rect(29, 44, 35, 56, WOOD_DK)
    cv.rect(26, 28, 30, 33, GOLD)
    cv.rect(34, 28, 38, 33, GOLD)
    for x in (22, 28, 34):
        cv.rect(x, 14, x + 4, 20, STONE, INK, 0.5)
    cv.line([(32, 14), (32, 2)], WOOD_DK, 1.5)
    cv.banner([(32, 2), (50, 6), (48, 14), (32, 11)], banner)
    if walled:
        cv.rect(6, 46, 58, 57, STONE_DK, INK, 0.8)
        cv.rect(7, 47, 20, 52, STONE)
        cv.rect(44, 47, 57, 52, STONE)
        for x in (8, 14, 46, 52):
            cv.rect(x, 42, x + 3, 48, STONE, INK, 0.4)


def paint_hold(cv, banner):
    # Pilings and a plank dock, shack, hanging lantern.
    for x in (14, 26, 40, 52):
        cv.rect(x, 36, x + 3, 58, WOOD_DK)
    cv.rect(8, 34, 58, 44, WOOD, INK, 1.0)
    cv.rect(10, 35, 56, 38, (156, 108, 64, 255))
    for x in range(12, 54, 6):
        cv.line([(x, 35), (x, 43)], WOOD_DK, 0.7)
    cv.rect(34, 22, 54, 36, STONE, INK, 1.0)
    cv.poly([(32, 22), (44, 12), (56, 22)], ROOF, INK, 0.8)
    cv.line([(18, 34), (18, 12)], WOOD_DK, 1.4)
    cv.line([(18, 12), (18, 18)], WOOD_DK, 1.0)
    # Lantern glass is the modulated mark.
    cv.banner_ellipse(11, 16, 25, 30, banner)
    cv.rect(16.5, 18.5, 19.5, 21, WOOD_DK)
    cv.ellipse(15.5, 22.5, 20.5, 27.5, (255, 244, 210, 180))


def paint_skiff(cv, banner):
    cv.ellipse(6, 40, 58, 52, (20, 70, 90, 40))
    cv.poly([(6, 40), (58, 40), (50, 50), (14, 50)], WOOD, INK, 1.4)
    cv.poly([(10, 40), (54, 40), (48, 46), (16, 46)], (156, 104, 60, 255))
    cv.line([(12, 42), (52, 42)], WOOD_DK, 1.2)
    cv.line([(30, 42), (30, 10)], WOOD_DK, 1.6)
    cv.poly([(31, 12), (50, 32), (31, 36)], SAIL, INK, 1.2)
    cv.poly([(33, 16), (44, 30), (33, 32)], SAIL_DK)
    cv.line([(31, 14), (31, 34)], (120, 90, 60, 255), 0.8)
    cv.banner([(28, 5), (44, 8), (42, 16), (28, 14)], banner)
    cv.ellipse(18, 44, 22, 47, (60, 40, 28, 255))


def paint_levy(cv, banner):
    # Boots, tunic, spear, pennant. Tall silhouette.
    cv.ellipse(22, 52, 30, 58, INK)
    cv.ellipse(32, 52, 40, 58, INK)
    cv.rect(24, 36, 38, 52, CLOTH, INK, 1.3)
    cv.rect(26, 38, 32, 50, (86, 150, 90, 255))
    cv.ellipse(24, 16, 40, 32, SKIN, INK, 1.2)
    cv.ellipse(26, 18, 38, 26, (90, 62, 44, 255))
    cv.rect(25, 24, 39, 30, SKIN)
    cv.ellipse(29, 22, 31, 24, INK)
    cv.ellipse(35, 22, 37, 24, INK)
    cv.line([(20, 40), (14, 48)], SKIN, 3.0)
    cv.line([(40, 34), (48, 28)], SKIN, 3.0)
    cv.line([(46, 54), (52, 8)], WOOD_DK, 2.0)
    cv.line([(50, 12), (54, 6)], STEEL_LT, 2.2)
    cv.banner([(48, 6), (62, 12), (50, 20)], banner)


def paint_marine(cv, banner):
    cv.ellipse(24, 52, 34, 58, INK)
    cv.ellipse(36, 52, 46, 58, INK)
    cv.rect(26, 34, 44, 52, STEEL_DK, INK, 1.4)
    cv.rect(28, 36, 42, 48, STEEL)
    cv.rect(32, 36, 36, 50, STEEL_LT)
    cv.ellipse(26, 14, 44, 32, STEEL, INK, 1.3)
    cv.rect(28, 22, 42, 30, STEEL_DK)
    cv.rect(30, 20, 40, 24, (40, 46, 54, 255))
    cv.line([(44, 38), (54, 46)], SKIN, 2.6)
    cv.line([(50, 44), (58, 36)], STEEL_LT, 2.4)
    cv.banner_ellipse(6, 24, 28, 50, banner)
    cv.line([(12, 30), (22, 44)], (255, 255, 255, 90), 1.4)


def paint_portrait_back(cv, top, bot):
    arr = np.array(cv.img)
    h, w = arr.shape[:2]
    y = np.linspace(0.0, 1.0, h)[:, None]
    col = np.zeros((h, w, 3), dtype=np.float64)
    for c in range(3):
        col[:, :, c] = top[c] * (1.0 - y) + bot[c] * y
    yy, xx = np.mgrid[0:h, 0:w]
    cx, cy = (w - 1) / 2.0, (h - 1) / 2.0
    r = min(w, h) * 0.46
    disk = (xx - cx) ** 2 + (yy - cy) ** 2 <= r * r
    arr[disk, 0] = col[disk, 0]
    arr[disk, 1] = col[disk, 1]
    arr[disk, 2] = col[disk, 2]
    arr[disk, 3] = 255
    cv.img = Image.fromarray(arr.astype(np.uint8), "RGBA")
    cv.draw = ImageDraw.Draw(cv.img)


def paint_portrait_skiff(cv, banner):
    paint_portrait_back(cv, (28, 110, 140), (10, 48, 78))
    cv.ellipse(18, 58, 78, 78, (16, 70, 96, 180))
    cv.poly([(16, 58), (80, 58), (70, 72), (26, 72)], WOOD, INK, 1.2)
    cv.line([(48, 60), (48, 18)], WOOD_DK, 2.0)
    cv.poly([(49, 20), (78, 52), (49, 58)], SAIL, INK, 1.0)
    cv.banner([(46, 14), (64, 18), (60, 26), (46, 24)], banner)


def paint_portrait_levy(cv, banner):
    paint_portrait_back(cv, (88, 150, 86), (36, 78, 48))
    cv.ellipse(30, 70, 66, 92, CLOTH_DK)
    cv.rect(32, 52, 64, 84, CLOTH, INK, 1.4)
    cv.ellipse(28, 22, 68, 62, SKIN, INK, 1.6)
    cv.ellipse(30, 24, 66, 42, (96, 64, 44, 255))
    cv.ellipse(40, 44, 44, 48, INK)
    cv.ellipse(54, 44, 58, 48, INK)
    cv.line([(58, 64), (78, 24)], WOOD_DK, 3.0)
    cv.banner([(70, 20), (88, 28), (74, 36)], banner)


def paint_portrait_marine(cv, banner):
    paint_portrait_back(cv, (120, 136, 150), (48, 58, 70))
    cv.rect(30, 58, 70, 92, STEEL_DK, INK, 1.4)
    cv.rect(34, 60, 66, 84, STEEL)
    cv.ellipse(26, 18, 70, 64, STEEL, INK, 1.6)
    cv.rect(32, 40, 64, 52, STEEL_DK)
    cv.rect(36, 34, 60, 42, (32, 38, 46, 255))
    cv.banner_ellipse(4, 36, 36, 78, banner)


def paint_portrait_city(cv, banner):
    paint_portrait_back(cv, (120, 176, 196), (70, 130, 78))
    cv.ellipse(10, 70, 86, 90, (60, 120, 58, 255))
    house(cv, 8, 78, 24, 22, 12)
    cv.rect(36, 28, 60, 78, STONE_DK, INK, 1.2)
    cv.rect(38, 30, 50, 76, STONE_LT)
    for x in (36, 44, 52):
        cv.rect(x, 22, x + 6, 30, STONE, INK, 0.4)
    cv.line([(48, 22), (48, 8)], WOOD_DK, 1.6)
    cv.banner([(48, 8), (70, 12), (66, 22), (48, 18)], banner)
    house(cv, 62, 78, 22, 18, 10)


def icon_heart(cv):
    cv.ellipse(4, 6, 16, 18, (196, 48, 58, 255), INK, 1.2)
    cv.ellipse(16, 6, 28, 18, (196, 48, 58, 255), INK, 1.2)
    cv.poly([(5, 14), (16, 28), (27, 14)], (196, 48, 58, 255), INK, 0.8)
    cv.ellipse(7, 8, 13, 13, (240, 150, 150, 255))


def icon_move(cv):
    # Chunky boot, toe to the right, plus a small step-arrow.
    cv.poly([(7, 6), (15, 6), (16, 14), (8, 16)], (92, 64, 40, 255), INK, 1.0)
    cv.poly(
        [(8, 14), (18, 14), (27, 18), (27, 25), (6, 25), (6, 18)],
        (214, 164, 92, 255),
        INK,
        1.2,
    )
    cv.rect(6, 23, 28, 27, INK)
    cv.ellipse(20, 16, 26, 21, (240, 208, 140, 255))


def icon_swords(cv):
    cv.line([(6, 26), (24, 6)], STEEL_LT, 3.2)
    cv.line([(8, 6), (26, 26)], STEEL, 3.2)
    cv.line([(6, 26), (24, 6)], STEEL_LT, 1.4)
    cv.rect(4, 22, 10, 28, WOOD, INK, 0.6)
    cv.rect(22, 22, 28, 28, WOOD, INK, 0.6)
    cv.line([(10, 12), (16, 8)], GOLD, 1.6)
    cv.line([(16, 24), (22, 18)], GOLD, 1.6)


def icon_shield(cv):
    cv.poly([(16, 3), (28, 8), (26, 18), (16, 29), (6, 18), (4, 8)], STEEL, INK, 1.4)
    cv.poly([(16, 7), (24, 10), (22, 17), (16, 24), (10, 17), (8, 10)], (70, 120, 170, 255))
    cv.line([(16, 8), (16, 22)], GOLD, 1.6)


def icon_anchor(cv):
    cv.ellipse(10, 3, 22, 13, (0, 0, 0, 0), STEEL_LT, 2.0)
    cv.line([(16, 8), (16, 24)], STEEL_LT, 2.4)
    cv.line([(8, 16), (24, 16)], STEEL_LT, 2.2)
    cv.poly([(8, 24), (16, 18), (16, 28)], STEEL, INK, 0.6)
    cv.poly([(24, 24), (16, 18), (16, 28)], STEEL_LT, INK, 0.6)


def icon_coin(cv):
    cv.ellipse(4, 4, 28, 28, GOLD, INK, 1.4)
    cv.ellipse(8, 8, 24, 24, GOLD_DK)
    cv.ellipse(11, 11, 21, 21, GOLD)


def icon_wheat(cv):
    cv.line([(16, 28), (16, 8)], (90, 140, 48, 255), 2.0)
    for y, dx in ((10, 5), (14, 6), (18, 5), (22, 4)):
        cv.ellipse(16 - dx - 3, y - 2, 16 - dx + 3, y + 2, (212, 176, 64, 255), INK, 0.4)
        cv.ellipse(16 + dx - 3, y - 2, 16 + dx + 3, y + 2, (196, 154, 48, 255), INK, 0.4)
    cv.ellipse(12, 4, 20, 10, (224, 190, 80, 255), INK, 0.5)


def icon_hammer(cv):
    cv.line([(20, 14), (8, 28)], WOOD, 3.0)
    cv.rect(12, 4, 28, 14, STEEL, INK, 1.2)
    cv.rect(14, 6, 26, 11, STEEL_LT)


def icon_flask(cv):
    cv.rect(12, 3, 20, 8, STEEL_LT, INK, 0.6)
    cv.poly([(12, 8), (8, 26), (24, 26), (20, 8)], (120, 190, 170, 255), INK, 1.2)
    cv.poly([(11, 16), (9, 25), (23, 25), (21, 16)], (70, 150, 190, 255))
    cv.ellipse(12, 18, 16, 22, (210, 250, 240, 200))


def icon_eye(cv):
    cv.poly([(2, 16), (16, 6), (30, 16), (16, 26)], STEEL_LT, INK, 1.2)
    cv.ellipse(10, 10, 22, 22, (240, 244, 246, 255), INK, 0.8)
    cv.ellipse(13, 13, 19, 19, (36, 64, 96, 255))
    cv.ellipse(14, 14, 16, 16, WHITE)


ICONS = {
    "heart": icon_heart,
    "move": icon_move,
    "swords": icon_swords,
    "shield": icon_shield,
    "anchor": icon_anchor,
    "coin": icon_coin,
    "wheat": icon_wheat,
    "hammer": icon_hammer,
    "flask": icon_flask,
    "eye": icon_eye,
}

SPRITES = {
    "city_village": paint_village,
    "city_town": paint_town,
    "city_walled": paint_walled,
    "city_capital": lambda cv, banner: paint_capital(cv, banner, False),
    "city_capital_walled": lambda cv, banner: paint_capital(cv, banner, True),
    "hold": paint_hold,
    "skiff": paint_skiff,
    "levy": paint_levy,
    "marine": paint_marine,
}

PORTRAITS = {
    "skiff": paint_portrait_skiff,
    "levy": paint_portrait_levy,
    "marine": paint_portrait_marine,
    "city": paint_portrait_city,
}


def render_sprite(painter, banner, size):
    cv = Canvas(size, size, 3)
    painter(cv, banner)
    return cv.finish((size, size))


def render_icon(painter):
    cv = Canvas(32, 32, 4)
    painter(cv)
    icon, _mask = cv.finish((32, 32))
    return icon


def build():
    paths = []
    for variant in range(3):
        paths.append(save(render_ocean(variant), "terrain", "ocean_%d.png" % variant))
        paths.append(save(render_shallows(variant), "terrain", "shallows_%d.png" % variant))
        paths.append(save(render_land(variant), "terrain", "land_%d.png" % variant))
        paths.append(save(render_ridge(variant), "terrain", "ridge_%d.png" % variant))
        paths.append(save(render_ruins(variant), "terrain", "ruins_%d.png" % variant))
    paths.append(save(render_wave(), "terrain", "wave.png"))
    paths.append(save(render_shadow(), "shadow.png"))
    for name, painter in SPRITES.items():
        neutral, mask = render_sprite(painter, WHITE, 64)
        team, _same = render_sprite(painter, TEAM_BLUE, 64)
        paths.append(save(neutral, "sprites", "%s.png" % name))
        paths.append(save(team, "sprites", "team", "%s.png" % name))
        paths.append(save(mask, "sprites", "banners", "%s.png" % name))
    for name, painter in PORTRAITS.items():
        neutral, mask = render_sprite(painter, WHITE, 96)
        team, _same = render_sprite(painter, TEAM_BLUE, 96)
        paths.append(save(neutral, "portraits", "%s.png" % name))
        paths.append(save(team, "portraits", "team", "%s.png" % name))
        paths.append(save(mask, "portraits", "banners", "%s.png" % name))
    for name, painter in ICONS.items():
        paths.append(save(render_icon(painter), "icons", "%s.png" % name))
    return paths


def contact_sheet():
    files = []
    for kind in ("ocean", "shallows", "land", "ridge", "ruins"):
        for i in range(3):
            files.append(os.path.join(ROOT, "terrain", "%s_%d.png" % (kind, i)))
    sheet_w = 5 * (HEX_W + 8) + 8
    sheet_h = 3 * (HEX_H + 8) + 8
    terrain = Image.new("RGBA", (sheet_w, sheet_h), (8, 28, 40, 255))
    for idx, path in enumerate(files):
        col = idx // 3
        row = idx % 3
        tile = Image.open(path)
        terrain.alpha_composite(tile, (8 + col * (HEX_W + 8), 8 + row * (HEX_H + 8)))
    names = list(SPRITES)
    cell = 72
    sprites = Image.new("RGBA", (len(names) * cell, cell * 3), (8, 28, 40, 255))
    for i, name in enumerate(names):
        for row, folder in enumerate(("sprites", "sprites/team", "sprites/banners")):
            img = Image.open(os.path.join(ROOT, folder, "%s.png" % name))
            sprites.alpha_composite(img, (i * cell + 4, row * cell + 4))
    icons = Image.new("RGBA", (10 * 40, 40), (8, 28, 40, 255))
    for i, name in enumerate(ICONS):
        img = Image.open(os.path.join(ROOT, "icons", "%s.png" % name))
        icons.alpha_composite(img, (i * 40 + 4, 4))
    ports = Image.new("RGBA", (4 * 104, 104 * 2), (8, 28, 40, 255))
    for i, name in enumerate(PORTRAITS):
        img = Image.open(os.path.join(ROOT, "portraits", "%s.png" % name))
        ports.alpha_composite(img, (i * 104 + 4, 4))
        team = Image.open(os.path.join(ROOT, "portraits", "team", "%s.png" % name))
        ports.alpha_composite(team, (i * 104 + 4, 104 + 4))
    width = max(terrain.width, sprites.width, icons.width, ports.width)
    height = terrain.height + sprites.height + icons.height + ports.height + 24
    sheet = Image.new("RGBA", (width, height), (6, 22, 32, 255))
    y = 0
    for part in (terrain, sprites, icons, ports):
        sheet.alpha_composite(part, (0, y))
        y += part.height + 8
    out = "/tmp/art_sheet.png"
    sheet.convert("RGB").save(out, "PNG")
    return out


if __name__ == "__main__":
    made = build()
    sheet = contact_sheet()
    print("wrote %d files" % len(made))
    print(sheet)

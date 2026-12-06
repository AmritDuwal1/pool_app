#!/usr/bin/env python3
"""Builds every App Store / Google Play asset from the raw captures.

    python3 tool/store/build.py            # from app/

Reads store/raw/phone and store/raw/tablet (made by capture.py), captions
and frame choices from tool/store/shots.json, and writes store/out/:

  app-store/iphone-6.3/       2622x1206 screenshots
  app-store/ipad-12.9/        2732x2048 screenshots
  app-store/header-5244x2950.png, search-results-5244x2950.png
  app-store/preview-iphone-1920x886.mp4, preview-ipad-1600x1200.mp4
  google-play/icon-512.png, feature-graphic-1024x500.png
  google-play/phone/          1920x1080 screenshots (16:9)
  google-play/tablet-7in/     1920x1200 screenshots
  google-play/tablet-10in/    2560x1600 screenshots
"""
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

APP = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
RAW = APP / "store" / "raw"
OUT = APP / "store" / "out"
ICON = APP / "assets" / "branding" / "icon.png"

INK = (7, 11, 22)
NIGHT = (13, 20, 38)
STROKE = (42, 56, 88)
GOLD = (242, 195, 102)
TEXT = (243, 245, 250)
DIM = (154, 164, 184)
VIOLET = (108, 43, 217)

CFG = json.loads((HERE / "shots.json").read_text())


def font(weight: str, size: float) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(HERE / "fonts" / f"InterDisplay-{weight}.ttf"), max(8, round(size)))


# ---------------------------------------------------------------- raw frames

def island_box(im: Image.Image):
    """The simulator's Dynamic Island, if it was captured: a pure-black pill
    in the empty landscape margin (the app keeps clear of it)."""
    a = np.asarray(im.convert("RGB"))
    h, w, _ = a.shape
    black = a.max(axis=2) <= 3
    for x0, x1 in ((0, 200), (w - 200, w)):
        ys, xs = np.nonzero(black[:, x0:x1])
        if len(ys) > 2000 and ys.max() - ys.min() > h * 0.15:
            return x0 + xs.min() - 3, ys.min() - 3, x0 + xs.max() + 4, ys.max() + 4
    return None


def remove_island(im: Image.Image) -> Image.Image:
    box = island_box(im)
    if not box:
        return im
    x0, y0, x1, y1 = box
    a = np.asarray(im.convert("RGB")).astype(np.float32).copy()
    left, right = a[y0:y1, x0 - 1], a[y0:y1, x1]
    t = np.linspace(0, 1, x1 - x0)[None, :, None]
    a[y0:y1, x0:x1] = left[:, None] * (1 - t) + right[:, None] * t
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def raw(device: str, name: str) -> Image.Image:
    path = RAW / device / name
    if not path.exists():
        sys.exit(f"Missing {path}: run tool/store/capture.py, or fix tool/store/shots.json")
    im = Image.open(path).convert("RGB")
    if im.height > im.width:  # the app is landscape-only
        im = im.rotate(90, expand=True)
    return remove_island(im)


# ---------------------------------------------------------------- drawing

def radial(w, h, cx, cy, r, color, alpha):
    """An RGBA glow: color fading from alpha at (cx, cy) to 0 at radius r."""
    y, x = np.ogrid[:h, :w]
    d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / r
    a = np.clip(1 - d, 0, 1) ** 2 * alpha * 255
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = color
    out[..., 3] = a.astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def background(w, h) -> Image.Image:
    bg = Image.new("RGBA", (w, h), INK + (255,))
    s = max(w, h)
    bg.alpha_composite(radial(w, h, w * 0.5, h * 0.05, s * 0.75, (38, 48, 74), 1.0))
    bg.alpha_composite(radial(w, h, w * 0.05, h * 1.0, s * 0.55, VIOLET, 0.35))
    bg.alpha_composite(radial(w, h, w * 0.95, h * 0.95, s * 0.45, (232, 176, 75), 0.10))
    return bg


def rounded_mask(size, radius, scale=3) -> Image.Image:
    w, h = size
    m = Image.new("L", (w * scale, h * scale), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w * scale - 1, h * scale - 1), radius * scale, fill=255)
    return m.resize((w, h), Image.LANCZOS)


def device(shot: Image.Image, width: int) -> Image.Image:
    """The screenshot in a slim dark bezel with rounded corners (RGBA)."""
    sw = width
    sh = round(shot.height * sw / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    bez = max(4, round(sh * 0.028))
    r = round(sh * 0.075)
    W, H = sw + 2 * bez, sh + 2 * bez
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    body = Image.new("RGBA", (W, H), (58, 71, 102, 255))
    out.paste(body, (0, 0), rounded_mask((W, H), r + bez))
    inner = Image.new("RGBA", (W - 4, H - 4), (5, 7, 13, 255))
    out.paste(inner, (2, 2), rounded_mask((W - 4, H - 4), r + bez - 2))
    out.paste(shot, (bez, bez), rounded_mask((sw, sh), r))
    return out


def drop_shadow(canvas: Image.Image, item: Image.Image, xy, blur, offset=(0, 0), opacity=0.7, glow=None):
    x, y = xy
    pad = blur * 3
    sh = Image.new("RGBA", (item.width + 2 * pad, item.height + 2 * pad), (0, 0, 0, 0))
    a = item.getchannel("A").point(lambda v: int(v * opacity))
    color = Image.new("RGBA", item.size, (glow or (0, 0, 0)) + (255,))
    color.putalpha(a)
    sh.alpha_composite(color, (pad, pad))
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    canvas.alpha_composite(sh, (x - pad + offset[0], y - pad + offset[1]))


def rich(draw, text, f, xy, anchor_center=True, base=TEXT, accent=GOLD):
    """Draws text where *words* are in the accent colour; returns width."""
    parts = [(p.strip("*"), accent if p.startswith("*") else base) for p in re.split(r"(\*[^*]+\*)", text) if p]
    total = sum(f.getlength(t) for t, _ in parts)
    x, y = xy
    if anchor_center:
        x -= total / 2
    for t, c in parts:
        draw.text((x, y), t, font=f, fill=c)
        x += f.getlength(t)
    return total


def fit(text, weight, size, max_w):
    f = font(weight, size)
    while f.getlength(text.replace("*", "")) > max_w and size > 10:
        size *= 0.95
        f = font(weight, size)
    return f


def brand_mark(size: int) -> Image.Image:
    """The emblem from the app icon, cut out of its background."""
    icon = Image.open(ICON).convert("RGBA")
    r = icon.width * 0.78 / 2 + 2
    c = icon.width / 2
    box = (round(c - r), round(c - r), round(c + r), round(c + r))
    mark = icon.crop(box)
    m = Image.new("L", (mark.width * 3, mark.height * 3), 0)
    ImageDraw.Draw(m).ellipse((6, 6, mark.width * 3 - 6, mark.height * 3 - 6), fill=255)
    mark.putalpha(m.resize(mark.size, Image.LANCZOS))
    return mark.resize((size, size), Image.LANCZOS)


# ---------------------------------------------------------------- assets

def screenshot(src: Image.Image, w: int, h: int, title: str, subtitle: str) -> Image.Image:
    c = background(w, h)
    d = ImageDraw.Draw(c)
    unit = min(h, w / 1.6)
    top = unit * 0.065
    tf = fit(title, "Black", unit * 0.085, w * 0.9)
    sf = fit(subtitle, "Medium", unit * 0.038, w * 0.9)
    rich(d, title, tf, (w / 2, top))
    sub_y = top + tf.size * 1.18
    rich(d, subtitle, sf, (w / 2, sub_y), base=DIM)
    area_top = sub_y + sf.size * 1.25 + unit * 0.045
    area_h = h - area_top - unit * 0.06
    dw = min(w * 0.9, area_h * src.width / src.height)
    dev = device(src, round(dw))
    if dev.height > area_h:
        dev = device(src, round(dw * area_h / dev.height))
    x = (w - dev.width) // 2
    y = round(area_top + (area_h - dev.height) / 2)
    drop_shadow(c, dev, (x, y), blur=round(unit * 0.03), glow=(232, 176, 75), opacity=0.25)
    drop_shadow(c, dev, (x, y), blur=round(unit * 0.02), offset=(0, round(unit * 0.015)), opacity=0.8)
    c.alpha_composite(dev, (x, y))
    return c.convert("RGB")


def hero(src: Image.Image, w: int, h: int) -> Image.Image:
    """Brand on the left, a tilted device on the right (header / feature graphic)."""
    c = background(w, h)
    d = ImageDraw.Draw(c)
    dev = device(src, round(w * 0.52))
    dev = dev.rotate(6, resample=Image.BICUBIC, expand=True)
    x, y = round(w * 0.45), round((h - dev.height) / 2)
    drop_shadow(c, dev, (x, y), blur=round(h * 0.04), glow=(232, 176, 75), opacity=0.3)
    drop_shadow(c, dev, (x, y), blur=round(h * 0.025), offset=(0, round(h * 0.02)), opacity=0.85)
    c.alpha_composite(dev, (x, y))
    # Darken under the text so the device never fights it.
    fade = np.zeros((h, w, 4), np.uint8)
    fade[..., :3] = INK
    fade[..., 3] = (np.clip(1 - (np.arange(w) / w - 0.42) / 0.1, 0, 1) * 230).astype(np.uint8)[None, :]
    c.alpha_composite(Image.fromarray(fade, "RGBA"))
    left = round(w * 0.065)
    ms = round(h * 0.2)
    c.alpha_composite(brand_mark(ms), (left, round(h * 0.17)))
    wf = font("Black", h * 0.17)
    ty = h * 0.17 + ms + h * 0.03
    d.text((left - wf.size * 0.05, ty), "CueRift", font=wf, fill=TEXT)
    gf = font("ExtraBold", h * 0.075)
    rich(d, CFG["tagline"], gf, (left, ty + wf.size * 1.12), anchor_center=False)
    ff = fit(CFG["features"], "SemiBold", h * 0.036, w * 0.38)
    d.text((left, ty + wf.size * 1.12 + gf.size * 1.45), CFG["features"], font=ff, fill=DIM)
    return c.convert("RGB")


def search_banner(src: Image.Image, w: int, h: int) -> Image.Image:
    """Gameplay filling the right side, brand over a dark fade on the left."""
    scale = h * 1.08 / src.height
    bg = src.resize((round(src.width * scale), round(src.height * scale)), Image.LANCZOS)
    c = Image.new("RGBA", (w, h), INK + (255,))
    c.paste(bg, (round(w * 0.7 - bg.width / 2), round((h - bg.height) / 2)))
    fade = np.zeros((h, w, 4), np.uint8)
    fade[..., :3] = INK
    fade[..., 3] = (np.clip(1 - (np.arange(w) / w - 0.3) / 0.42, 0.12, 0.97) * 255).astype(np.uint8)[None, :]
    c.alpha_composite(Image.fromarray(fade, "RGBA"))
    c.alpha_composite(radial(w, h, 0, h, w * 0.5, VIOLET, 0.35))
    d = ImageDraw.Draw(c)
    left = round(w * 0.07)
    ms = round(h * 0.2)
    my = round(h * 0.2)
    c.alpha_composite(brand_mark(ms), (left, my))
    wf = font("Black", h * 0.17)
    ty = my + ms + h * 0.03
    d.text((left - wf.size * 0.05, ty), "CueRift", font=wf, fill=TEXT)
    rich(d, CFG["tagline"], font("ExtraBold", h * 0.075), (left, ty + wf.size * 1.12), anchor_center=False)
    return c.convert("RGB")


def save(im: Image.Image, path: Path):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)
    print(f"  {path.relative_to(APP)}  {im.width}x{im.height}  {path.stat().st_size / 1e6:.1f} MB")


def preview(device: str, w: int, h: int, path: Path, seconds=29.0):
    """An App Store app preview: 30 fps H.264 with a silent stereo track."""
    src = RAW / device / "preview.mov"
    timings = RAW / device / "timings.json"
    if not src.exists():
        print(f"  (no {src.relative_to(APP)}; skipping {path.name})")
        return
    start = max(0.0, json.loads(timings.read_text()).get("start", 0) - 0.3) if timings.exists() else 0.0
    with tempfile.TemporaryDirectory() as tmp:
        frame = Path(tmp) / "f.png"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(start + 2), "-i", str(src), "-frames:v", "1", str(frame)], check=True)
        first = Image.open(frame)
        portrait = first.height > first.width
        box = None if portrait else island_box(first)
    # Some simulators record a landscape app as a sideways portrait video.
    vf = ["transpose=2"] if portrait else []
    if box:
        x0, y0, x1, y1 = box
        vf.append(f"delogo=x={x0}:y={y0}:w={x1 - x0}:h={y1 - y0}")
    vf += [f"scale={w}:{h}:force_original_aspect_ratio=increase:flags=lanczos", f"crop={w}:{h}", "fps=30",
           "fade=t=in:st=0:d=0.4", f"fade=t=out:st={seconds - 0.6}:d=0.6", "format=yuv420p"]
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(start), "-t", str(seconds), "-i", str(src),
                    "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
                    "-vf", ",".join(vf), "-map", "0:v", "-map", "1:a", "-shortest",
                    "-c:v", "libx264", "-profile:v", "high", "-level", "4.0", "-preset", "slow", "-crf", "16",
                    "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", str(path)], check=True)
    print(f"  {path.relative_to(APP)}  {w}x{h}  {seconds:.0f}s  {path.stat().st_size / 1e6:.1f} MB")


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    have = {dev: (RAW / dev).is_dir() for dev in ("phone", "tablet")}
    asx, gp = OUT / "app-store", OUT / "google-play"
    targets = [
        ("phone", asx / "iphone-6.3", 2622, 1206),
        ("tablet", asx / "ipad-12.9", 2732, 2048),
        ("phone", gp / "phone", 1920, 1080),
        ("tablet", gp / "tablet-7in", 1920, 1200),
        ("tablet", gp / "tablet-10in", 2560, 1600),
    ]
    for dev, folder, w, h in targets:
        if not have[dev]:
            print(f"(no store/raw/{dev}; skipping {folder.relative_to(OUT)})")
            continue
        print(folder.relative_to(OUT))
        for s in CFG["shots"]:
            save(screenshot(raw(dev, s[dev]), w, h, s["title"], s["subtitle"]), folder / f"{s['id']}.png")

    src_dev = "phone" if have["phone"] else "tablet"
    print("banners")
    save(hero(raw(src_dev, CFG["hero"][src_dev]), 5244, 2950), asx / "header-5244x2950.png")
    save(search_banner(raw(src_dev, CFG["action"][src_dev]), 5244, 2950), asx / "search-results-5244x2950.png")
    save(hero(raw(src_dev, CFG["hero"][src_dev]), 1024, 500), gp / "feature-graphic-1024x500.png")
    save(Image.open(ICON).convert("RGB").resize((512, 512), Image.LANCZOS), gp / "icon-512.png")

    print("previews")
    if have["phone"]:
        preview("phone", 1920, 886, asx / "preview-iphone-1920x886.mp4")
    if have["tablet"]:
        preview("tablet", 1600, 1200, asx / "preview-ipad-1600x1200.mp4")


if __name__ == "__main__":
    main()

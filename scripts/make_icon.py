#!/usr/bin/env python3
"""Generates the Minty View tvOS app icon (layered), Top Shelf images, and the asset catalog.
Run from the repo root:  python3 scripts/make_icon.py
Needs: pip install cairocffi
Artwork is original: a house outline with a glowing TV screen on a mint gradient.
"""
import json, math, os, shutil
import cairocffi as cairo

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CAT = os.path.join(ROOT, "MintyView", "Assets.xcassets")
BRAND = os.path.join(CAT, "App Icon & Top Shelf Image.brandassets")
INFO = {"author": "xcode", "version": 1}

TEAL_DARK = (0.02, 0.08, 0.09)
DEEP = (0.09, 0.30, 0.28)   # muted end of the background; mint stays an accent only
MINT = (0.30, 0.88, 0.63)
MINT_LIGHT = (0.70, 1.00, 0.85)

def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    return s, cairo.Context(s)

def save(s, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    s.write_to_png(path)

# ---- artwork, drawn in a 1280x768 design space ----
def back(ctx):
    g = cairo.LinearGradient(0, 768, 1280, 0)
    g.add_color_stop_rgb(0, *TEAL_DARK)
    g.add_color_stop_rgb(1, *DEEP)
    ctx.set_source(g); ctx.paint()

def middle(ctx):
    g = cairo.RadialGradient(640, 400, 20, 640, 400, 520)
    g.add_color_stop_rgba(0, 1, 1, 1, 0.20)
    g.add_color_stop_rgba(0.6, 1, 1, 1, 0.08)
    g.add_color_stop_rgba(1, 1, 1, 1, 0.0)
    ctx.set_source(g); ctx.paint()
    # soft rings
    for r, a in ((300, 0.10), (400, 0.07)):
        ctx.arc(640, 400, r, 0, 2 * math.pi)
        ctx.set_source_rgba(1, 1, 1, a); ctx.set_line_width(6); ctx.stroke()

def rounded(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()

def front(ctx, ox=0, oy=0, k=1.0):
    ctx.save(); ctx.translate(ox, oy); ctx.scale(k, k)
    # house outline
    ctx.set_line_width(30); ctx.set_line_join(cairo.LINE_JOIN_ROUND); ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.move_to(430, 370); ctx.line_to(640, 185); ctx.line_to(850, 370)
    ctx.set_source_rgb(1, 1, 1); ctx.stroke()
    ctx.move_to(485, 330); ctx.line_to(485, 580); ctx.line_to(795, 580); ctx.line_to(795, 330)
    ctx.stroke()
    # glow behind the TV screen
    g = cairo.RadialGradient(640, 465, 10, 640, 465, 200)
    g.add_color_stop_rgba(0, *MINT_LIGHT, 0.65); g.add_color_stop_rgba(1, *MINT_LIGHT, 0.0)
    ctx.set_source(g); ctx.arc(640, 465, 200, 0, 2 * math.pi); ctx.fill()
    # TV screen
    rounded(ctx, 550, 410, 180, 112, 18)
    ctx.set_source_rgb(1, 1, 1); ctx.fill()
    rounded(ctx, 566, 426, 148, 80, 10)
    g2 = cairo.LinearGradient(566, 426, 714, 506)
    g2.add_color_stop_rgb(0, *MINT_LIGHT); g2.add_color_stop_rgb(1, *MINT)
    ctx.set_source(g2); ctx.fill()
    # stand
    ctx.set_line_width(14); ctx.move_to(640, 522); ctx.line_to(640, 548)
    ctx.set_source_rgb(1, 1, 1); ctx.stroke()
    ctx.move_to(608, 551); ctx.line_to(672, 551); ctx.stroke()
    ctx.restore()

def icon_front(ctx):
    """House + TV, scaled up slightly and lifted, with the app name underneath."""
    k = 0.9
    front(ctx, ox=640 - 640 * k, oy=118 - 185 * k, k=k)
    ctx.select_font_face("Helvetica Neue", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    ctx.set_font_size(142)
    text = "Minty View"
    ext = ctx.text_extents(text)
    x = 640 - ext[4] / 2
    y = 668
    ctx.move_to(x + 3, y + 5); ctx.set_source_rgba(0.02, 0.18, 0.18, 0.45); ctx.show_text(text)
    ctx.move_to(x, y); ctx.set_source_rgb(1, 1, 1); ctx.show_text(text)

def layer_png(fn, w, h, path):
    s, ctx = surface(w, h)
    ctx.scale(w / 1280.0, h / 768.0)
    fn(ctx); save(s, path)

def flat_png(w, h, path):
    s, ctx = surface(w, h)
    ctx.scale(w / 1280.0, h / 768.0)
    back(ctx); middle(ctx); icon_front(ctx); save(s, path)

def top_shelf(w, h, path):
    s, ctx = surface(w, h)
    g = cairo.LinearGradient(0, h, w, 0)
    g.add_color_stop_rgb(0, *TEAL_DARK); g.add_color_stop_rgb(1, *DEEP)
    ctx.set_source(g); ctx.paint()
    k = h / 768.0 * 0.82
    cx = w * 0.30
    gl = cairo.RadialGradient(cx, h / 2, 10, cx, h / 2, h * 0.9)
    gl.add_color_stop_rgba(0, 1, 1, 1, 0.14); gl.add_color_stop_rgba(1, 1, 1, 1, 0)
    ctx.set_source(gl); ctx.paint()
    front(ctx, ox=cx - 640 * k, oy=h / 2 - 384 * k, k=k)
    ctx.set_source_rgb(1, 1, 1)
    ctx.select_font_face("Helvetica Neue", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(h * 0.17)
    ctx.move_to(w * 0.46, h * 0.52); ctx.show_text("Minty View")
    ctx.set_font_size(h * 0.054); ctx.set_source_rgba(1, 1, 1, 0.82)
    ctx.move_to(w * 0.465, h * 0.64); ctx.show_text("Your Home Assistant, on the big screen")
    save(s, path)

def write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f: json.dump(obj, f, indent=2)

def imagestack(name, w, h, scales):
    stack = os.path.join(BRAND, name)
    layers = [("Front", icon_front), ("Middle", middle), ("Back", back)]
    write_json(os.path.join(stack, "Contents.json"),
               {"layers": [{"filename": f"{n}.imagestacklayer"} for n, _ in layers], "info": INFO})
    for n, fn in layers:
        d = os.path.join(stack, f"{n}.imagestacklayer")
        write_json(os.path.join(d, "Contents.json"), {"info": INFO})
        iset = os.path.join(d, "Content.imageset")
        images = []
        for sc in scales:
            fname = f"{n.lower()}@{sc}x.png"
            layer_png(fn, w * sc, h * sc, os.path.join(iset, fname))
            images.append({"filename": fname, "idiom": "tv", "scale": f"{sc}x"})
        write_json(os.path.join(iset, "Contents.json"), {"images": images, "info": INFO})

def topshelf(name, w, h):
    iset = os.path.join(BRAND, name)
    images = []
    for sc in (1, 2):
        fname = f"topshelf@{sc}x.png"
        top_shelf(w * sc, h * sc, os.path.join(iset, fname))
        images.append({"filename": fname, "idiom": "tv", "scale": f"{sc}x"})
    write_json(os.path.join(iset, "Contents.json"), {"images": images, "info": INFO})

if __name__ == "__main__":
    shutil.rmtree(CAT, ignore_errors=True)
    write_json(os.path.join(CAT, "Contents.json"), {"info": INFO})
    imagestack("App Icon - App Store.imagestack", 1280, 768, (1,))
    imagestack("App Icon.imagestack", 400, 240, (1, 2))
    topshelf("Top Shelf Image.imageset", 1920, 720)
    topshelf("Top Shelf Image Wide.imageset", 2320, 720)
    write_json(os.path.join(BRAND, "Contents.json"), {
        "assets": [
            {"filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
            {"filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
            {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
            {"filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"},
        ],
        "info": INFO})
    os.makedirs("/tmp/minty-preview", exist_ok=True)
    flat_png(1280, 768, "/tmp/minty-preview/icon.png")
    top_shelf(1920, 720, "/tmp/minty-preview/topshelf.png")
    print("done")

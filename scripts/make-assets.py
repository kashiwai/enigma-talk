#!/usr/bin/env python3
"""Draws the iOS icons and logos from the enigma talk SVG files. Usage: make-assets.py <logo dir> <simplex-chat checkout>"""
import json, pathlib, re, subprocess, sys
logo, src = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]) / "apps/ios/Shared/Assets.xcassets"
out = pathlib.Path(__file__).resolve().parent.parent / "overlay/Assets.xcassets"
def png(svg, dst, w, h=None, opaque=False):
    dst.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["rsvg-convert", "-w", str(w), *(["-h", str(h)] if h else []), str(svg), "-o", str(dst)], check=True)
    if opaque:
        from PIL import Image
        Image.open(dst).convert("RGB").save(dst)
for name, svg in (("AppIcon", "icon/icon-square-dark.svg"), ("DarkAppIcon", "icon/icon-square-light.svg")):
    for f in (src / f"{name}.appiconset").glob("*.png"):
        png(logo / svg, out / f"{name}.appiconset" / f.name, int(f.stem), opaque=True)
def imageset(name, svg, w):
    images = []
    for k in (1, 2, 3):
        fn = f"{name}@{k}x.png"
        png(logo / svg, out / f"{name}.imageset" / fn, w * k)
        images.append({"filename": fn, "idiom": "universal", "scale": f"{k}x"})
    (out / f"{name}.imageset/Contents.json").write_text(json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2))
imageset("enigma-mark", "icon/symbol-on-dark.svg", 160)
imageset("enigma-wordmark", "app-logo/wordmark-white.svg", 342)
imageset("logo", "app-logo/app-logo-color.svg", 256)
imageset("logo-light", "app-logo/app-logo-on-dark.svg", 256)
imageset("icon-light", "icon/icon-rounded-dark.svg", 100)
imageset("icon-dark", "icon/icon-rounded-light.svg", 60)
imageset("icon-transparent", "icon/symbol-white.svg", 60)
imageset("vertical_logo", "icon/symbol-color.svg", 8)

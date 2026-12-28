#!/usr/bin/env python3
"""Convert the generated web splash images to WebP and point index.html at them.

Run on the web build output, after `flutter build web` (which copies the
flutter_native_splash output from `web/splash/`):

    python3 ci/optimize_web_splash.py build/web

Why: the generated splash is a PNG and the browser picks it by device pixel
ratio. On a phone that is `splash/img/light-3x.png`, 435 KB, downloaded before
the app's first frame — and, before the `_headers` change, on every visit
because the images were served `max-age=0, must-revalidate`. The same image as
WebP is 56 KB.

What it does:
  * writes a `.webp` next to every splash PNG;
  * rewrites the `<picture>` `<source>` tags in index.html to the WebP files
    (adding `type="image/webp"`, so a browser that cannot decode WebP falls
    through to the `<img>` element);
  * leaves the 1x PNG in place as that `<img>` fallback and removes the 2x/3x/4x
    PNGs from the deployment.

No app code is touched: this is the static loading screen only.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys

QUALITY = "80"
ENCODERS = (
    lambda src, dst: ["cwebp", "-quiet", "-q", QUALITY, "-m", "6", src, "-o", dst],
    lambda src, dst: ["magick", src, "-quality", QUALITY, "-define", "webp:method=6", dst],
    lambda src, dst: ["convert", src, "-quality", QUALITY, "-define", "webp:method=6", dst],
)


def to_webp(src: str, dst: str) -> None:
    if os.path.exists(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
        return
    for build in ENCODERS:
        try:
            subprocess.run(build(src, dst), check=True, capture_output=True)
            return
        except (OSError, subprocess.CalledProcessError):
            continue
    raise SystemExit("no WebP encoder available (install webp or imagemagick)")


def main() -> int:
    out = sys.argv[1] if len(sys.argv) > 1 else "build/web"
    splash_dir = os.path.join(out, "splash", "img")
    if not os.path.isdir(splash_dir):
        raise SystemExit(f"no splash images in {splash_dir}")

    pngs = sorted(f for f in os.listdir(splash_dir) if f.endswith(".png"))
    if not pngs:
        raise SystemExit(f"no splash PNGs in {splash_dir}")

    for name in pngs:
        src = os.path.join(splash_dir, name)
        dst = os.path.join(splash_dir, name[:-4] + ".webp")
        to_webp(src, dst)
        print(f"{name}: {os.path.getsize(src):>7} -> {os.path.getsize(dst):>7} bytes")

    index = os.path.join(out, "index.html")
    with open(index, encoding="utf8") as handle:
        html = handle.read()

    def rewrite(match: re.Match[str]) -> str:
        tag = re.sub(r"splash/img/(light|dark)-(\d)x\.png", r"splash/img/\1-\2x.webp", match.group(0))
        if 'type="image/webp"' not in tag:
            tag = tag.replace("<source ", '<source type="image/webp" ', 1)
        return tag

    html, count = re.subn(r"<source\b[^>]*splash/img/[^>]*>", rewrite, html)
    if count == 0:
        raise SystemExit(f"index.html in {out} has no splash <source> tags")

    with open(index, "w", encoding="utf8") as handle:
        handle.write(html)
    print(f"rewrote {count} splash <source> tags")

    for name in pngs:
        if re.search(r"-[234]x\.png$", name):
            os.remove(os.path.join(splash_dir, name))
    print("removed 2x/3x/4x PNGs (the 1x PNG stays as the <img> fallback)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

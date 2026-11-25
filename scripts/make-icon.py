#!/usr/bin/env python3
"""Generate the GLMUsageBar app icon: Resources/AppIcon.icns (+ Resources/AppIcon.svg).

Renders the vector artwork with headless Chrome at every size the .icns needs,
then packs them with iconutil. No third-party Python packages required.

    python3 scripts/make-icon.py

Restyle by editing THEME / the artwork() template below, then re-run.
"""
import math
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES_DIR = os.path.join(ROOT, "Resources")
ICONSET = os.path.join(RES_DIR, "AppIcon.iconset")
ICNS = os.path.join(RES_DIR, "AppIcon.icns")
SVG = os.path.join(RES_DIR, "AppIcon.svg")

# Colors (light squircle + system green used by the popover's progress bar).
THEME = {
    "bg_top": "#fbfbfd",
    "bg_bottom": "#e5e5ea",
    "track": "rgba(0,0,0,0.10)",  # un-filled part of the ring
    "accent": "#28cd41",  # filled arc, = Color.green in light appearance
    "glyph": "#1c1c1e",
    "edge": "rgba(255,255,255,0.6)",  # inner highlight along the squircle edge
    "shadow": 0.25,  # drop shadow opacity under the arc
    "progress": 0.70,
}

# (file name, pixel size) — the ten members iconutil expects in an .iconset.
ICONSET_MEMBERS = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
CANVAS = 1024  # design units; macOS grid: 824x824 squircle centered in 1024


def squircle_path(size=824, inset=100, n=5.0, samples=48):
    """Closed superellipse (|x|^n + |y|^n = 1) as cubic Béziers — approximates
    Apple's continuous-curvature icon shape with a ~185pt corner radius."""
    a = size / 2
    pts = []
    for i in range(samples):
        t = 2 * math.pi * i / samples
        c, s = math.cos(t), math.sin(t)
        x = math.copysign(abs(c) ** (2 / n), c) * a
        y = math.copysign(abs(s) ** (2 / n), s) * a
        pts.append((inset + a + x, inset + a + y))
    # Catmull-Rom -> Bézier for a smooth closed curve.
    d = [f"M{pts[0][0]:.2f} {pts[0][1]:.2f}"]
    for i in range(samples):
        p0, p1, p2, p3 = (pts[(i + k) % samples] for k in (-1, 0, 1, 2))
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d.append(f"C{c1[0]:.2f} {c1[1]:.2f} {c2[0]:.2f} {c2[1]:.2f} {p2[0]:.2f} {p2[1]:.2f}")
    return "".join(d) + "Z"


SQUIRCLE = squircle_path()


def artwork(px, simple=False):
    """SVG document rendered at px×px. `simple` drops the letter and thickens
    the ring so 16/32 px copies stay readable."""
    t = THEME
    r = 290  # ring radius (design units)
    stroke = 112 if simple else 86
    circ = 2 * math.pi * r
    glyph = ""
    if not simple:
        size = 400
        baseline = 512 + 0.7046 * size / 2  # cap height of SF Pro ≈ 0.705 em -> optically centered
        glyph = (f'<text x="512" y="{baseline:.0f}" text-anchor="middle" '
                 f'font-family="-apple-system, \'Helvetica Neue\', Helvetica, Arial, sans-serif" '
                 f'font-weight="800" font-size="{size}" fill="{t["glyph"]}">G</text>')
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{px}" height="{px}" viewBox="0 0 1024 1024">
<defs>
  <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="{t["bg_top"]}"/><stop offset="1" stop-color="{t["bg_bottom"]}"/>
  </linearGradient>
  <clipPath id="clip"><path d="{SQUIRCLE}"/></clipPath>
  <filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">
    <feDropShadow dx="0" dy="10" stdDeviation="14" flood-color="#000" flood-opacity="{t['shadow']}"/>
  </filter>
</defs>
<path d="{SQUIRCLE}" fill="url(#bg)"/>
<path d="{SQUIRCLE}" fill="none" stroke="{t['edge']}" stroke-width="4" clip-path="url(#clip)"/>
<circle cx="512" cy="512" r="{r}" fill="none" stroke="{t["track"]}" stroke-width="{stroke}"/>
<circle cx="512" cy="512" r="{r}" fill="none" stroke="{t["accent"]}" stroke-width="{stroke}"
        stroke-linecap="round" stroke-dasharray="{circ * t['progress']:.1f} {circ:.1f}"
        transform="rotate(-90 512 512)" filter="url(#shadow)"/>
{glyph}
</svg>
'''


def find_chrome():
    candidates = [os.environ.get("CHROME"), "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"]
    for c in candidates:
        if c and os.path.exists(c):
            return c
    p = shutil.which("google-chrome") or shutil.which("chromium")
    if p:
        return p
    sys.exit("Chrome not found — set CHROME=/path/to/google-chrome")


def render(chrome, svg_text, px, out_png, profile_dir):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as f:
        f.write(svg_text)
        svg_path = f.name
    try:
        subprocess.run(
            [chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
             "--no-default-browser-check", f"--user-data-dir={profile_dir}",
             "--force-device-scale-factor=1", f"--window-size={px},{px}",
             "--default-background-color=00000000", f"--screenshot={out_png}",
             "file://" + svg_path],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    finally:
        os.unlink(svg_path)


def main():
    chrome = find_chrome()
    os.makedirs(ICONSET, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="glm-icon-chrome-") as profile_dir:
        rendered = {}
        for name, px in ICONSET_MEMBERS:
            out = os.path.join(ICONSET, name)
            if px not in rendered:
                render(chrome, artwork(px, simple=px <= 32), px, out, profile_dir)
                rendered[px] = out
                print(f"rendered {px}x{px}")
            else:
                shutil.copy(rendered[px], out)
    subprocess.run(["iconutil", "-c", "icns", ICONSET, "-o", ICNS], check=True)
    shutil.rmtree(ICONSET)
    with open(SVG, "w") as f:
        f.write(artwork(CANVAS))
    print(f"wrote {os.path.relpath(ICNS, ROOT)} ({os.path.getsize(ICNS) // 1024} KB) and {os.path.relpath(SVG, ROOT)}")


if __name__ == "__main__":
    main()

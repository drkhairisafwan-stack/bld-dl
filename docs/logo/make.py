#!/usr/bin/env python3
"""Writes the bld-dl logo SVGs (font-free: wordmark drawn from strokes) into docs/ of the repo."""
import sys
from pathlib import Path

out = Path(sys.argv[1])
RED, DEEP = "#D7263D", "#8E1020"

DROP = "M50 4 C50 4 16 44 16 66 A34 34 0 0 0 84 66 C84 44 50 4 50 4 Z"


def mark(tx=0, ty=0, s=1.0):
    # blood drop; inside, an arrow whose stem is split into 3 chunks (parallel range downloads)
    return f"""<g transform="translate({tx} {ty}) scale({s})">
    <defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{RED}"/><stop offset="1" stop-color="{DEEP}"/></linearGradient></defs>
    <path d="{DROP}" fill="url(#g)"/>
    <path d="M30 60 A22 22 0 0 0 36 44" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="5" stroke-linecap="round"/>
    <g stroke="#fff" stroke-width="7.5" stroke-linecap="round" stroke-linejoin="round" fill="none">
      <path d="M50 36 V42 M50 50 V56 M50 64 V76"/>
      <path d="M38 66 L50 78 L62 66"/>
      <path d="M36 89 H64"/>
    </g>
  </g>"""


def wordmark(ink, x0=128):
    # monoline b l d - d l, stroke 11, baseline 100, ascender 24, bowl r 17
    w, r, cy = 11, 17, 83

    def b(x):
        return f'<path d="M{x} 24 V100"/><circle cx="{x + r}" cy="{cy}" r="{r}"/>'

    def d(x):
        return f'<circle cx="{x}" cy="{cy}" r="{r}"/><path d="M{x + r} 24 V100"/>'

    def l(x):
        return f'<path d="M{x} 24 V100"/>'

    body = b(x0) + l(x0 + 58) + d(x0 + 100) + d(x0 + 200) + l(x0 + 242)
    hyphen = f'<path d="M{x0 + 142} {cy} H{x0 + 158}" stroke="{RED}"/>'
    return (f'<g fill="none" stroke="{ink}" stroke-width="{w}" stroke-linecap="round">{body}{hyphen}</g>')


def logo(ink):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 380 124" width="380" height="124" role="img" '
            f'aria-label="bld-dl">{mark(4, 6, 1.12)}{wordmark(ink)}</svg>\n')


out.mkdir(parents=True, exist_ok=True)
(out / "logo-light.svg").write_text(logo("#1F2328"))   # for light backgrounds
(out / "logo-dark.svg").write_text(logo("#E6EDF3"))    # for dark backgrounds
(out / "icon.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 104" width="256" '
                              f'height="266" role="img" aria-label="bld-dl">{mark()}</svg>\n')
print("wrote", sorted(p.name for p in out.glob("*.svg")))

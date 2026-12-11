#!/usr/bin/env python3
"""Generate the probe addon's test textures as uncompressed 32-bit TGA files.

WoW loads .tga directly as long as width/height are powers of two.
Usage: python3 probe/make_textures.py <output_dir>
"""
import math
import struct
import sys
from pathlib import Path


def write_tga(path, width, height, pixel_fn):
    """pixel_fn(x, y) -> (r, g, b, a) with y=0 at the top."""
    # Image type 2 = uncompressed true color; descriptor 0x28 = top-left origin + 8 alpha bits.
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 0x28)
    body = bytearray()
    for y in range(height):
        for x in range(width):
            r, g, b, a = (max(0, min(255, int(c))) for c in pixel_fn(x, y))
            body += bytes((b, g, r, a))
    path.write_bytes(header + body)


def glow(x, y, size=128):
    """Soft white radial falloff; tinted and additive-blended in game."""
    c = (size - 1) / 2
    d = math.hypot(x - c, y - c) / c
    a = max(0.0, 1.0 - d) ** 2 * 255
    return 255, 255, 255, a


def tile(x, y):
    """64x64 seamless stone-ish tile used to test texture wrapping and scrolling."""
    bx, by = x // 16, y // 16
    base = 70 + ((bx * 7 + by * 13) % 5) * 8
    edge = x % 16 in (0, 15) or y % 16 in (0, 15)
    v = base - 30 if edge else base
    return v * 0.8, v * 0.75, v, 255


def sprite_sheet(x, y, frame_w=64, frames=4):
    """4 animation frames side by side: a pulsing ember orb."""
    frame = x // frame_w
    lx, ly = x % frame_w, y
    c = (frame_w - 1) / 2
    radius = 18 + 5 * math.sin(frame / frames * 2 * math.pi)
    d = math.hypot(lx - c, ly - c)
    if d > radius + 1:
        return 0, 0, 0, 0
    t = d / radius
    a = 255 if d <= radius else (radius + 1 - d) * 255
    # Hot white-yellow core fading to deep orange at the rim.
    return 255, 230 - 150 * t, 120 - 120 * t, a


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "media")
    out.mkdir(parents=True, exist_ok=True)
    write_tga(out / "glow.tga", 128, 128, glow)
    write_tga(out / "tile.tga", 64, 64, tile)
    write_tga(out / "ember_sheet.tga", 256, 64, sprite_sheet)
    print(f"wrote textures to {out}")


if __name__ == "__main__":
    main()

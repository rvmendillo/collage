#!/usr/bin/env python3
"""Draws a few PNG pictures for the simulator's photo library: python3 scripts/test-photos.py <folder> [count]"""
import os
import struct
import sys
import zlib


def png(path, w, h, pixel):
    rows = b"".join(b"\0" + b"".join(bytes(pixel(x, y)) for x in range(w)) for y in range(h))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))


def scene(i, w, h):
    sky = [(110, 170, 230), (240, 180, 110), (190, 205, 215), (90, 90, 150)][i % 4]
    ground = [(20, 150, 140), (130, 90, 60), (105, 110, 115), (40, 90, 80)][i % 4]
    cx, cy, r = w * (0.35 + 0.1 * (i % 4)), h * 0.45, h * 0.08

    def pixel(x, y):
        if (x - cx) ** 2 + (y - cy) ** 2 < r * r:
            return (205, 155, 125)
        if abs(x - cx) < r * 1.2 and cy + r < y < h * 0.85:
            return (240, 130, 30)
        base = sky if y < h * 0.55 else ground
        light = 18 if (x // 40 + y // 24 + i) % 5 == 0 else 0
        return tuple(min(255, c + light) for c in base)

    return pixel


if __name__ == "__main__":
    out, n = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 4
    os.makedirs(out, exist_ok=True)
    for i in range(n):
        w, h = (600, 800) if i % 3 else (800, 600)
        png(os.path.join(out, f"test-{i + 1}.png"), w, h, scene(i, w, h))

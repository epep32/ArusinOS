#!/usr/bin/env python3
"""Ikon SihOS 512x512 prosedural: kotak gelap membulat + titik teal + aliran."""
import math, struct, sys, zlib
S = 512
BG = (22, 26, 30); TEAL = (53, 196, 181); FG = (232, 236, 239)
def main(out):
    rows = []
    for y in range(S):
        row = bytearray()
        for x in range(S):
            px = BG + (255,)
            # titik aksen logo
            if (x - 350) ** 2 + (y - 215) ** 2 < 34 ** 2:
                px = TEAL + (255,)
            # garis aliran
            wy = 350 + 22 * math.sin(x / 55.0)
            if 70 < x < 442 and abs(y - wy) < 9:
                px = TEAL + (255,)
            # batang huruf S kasar: dua blok fg
            if 120 < x < 300 and (150 < y < 185 or 215 < y < 250):
                px = FG + (255,)
            row += bytes(px)
        rows.append(b"\x00" + bytes(row))
    raw = b"".join(rows)
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    import os; os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    open(out, "wb").write(png)
    print(f"icon: {out} ({len(png)} byte)")
if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "icon.png")

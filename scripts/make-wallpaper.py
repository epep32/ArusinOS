#!/usr/bin/env python3
"""Wallpaper SihOS prosedural: flat gelap + garis aliran teal.
PNG ditulis pakai stdlib saja (zlib+struct), tanpa PIL."""
import math, struct, sys, zlib

W, H = 1920, 1080
BG = (22, 26, 30)        # #161a1e
TEAL = (53, 196, 181)    # #35c4b5 aksen arus tema gelap
TEAL_D = (15, 118, 110)  # #0f766e

def main(out):
    rows = []
    for y in range(H):
        row = bytearray()
        # garis aliran: tiga gelombang sinus tipis di sepertiga bawah
        waves = [H * 0.62 + 26 * math.sin(x / 190.0) for x in range(W)]
        waves2 = [H * 0.68 + 26 * math.sin(x / 190.0 + 0.9) for x in range(W)]
        for x in range(W):
            px = BG
            if abs(y - waves[x]) < 3:
                px = TEAL
            elif abs(y - waves2[x]) < 2:
                px = TEAL_D
            row += bytes(px)
        rows.append(b"\x00" + bytes(row))
    raw = b"".join(rows)
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    import os; os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    open(out, "wb").write(png)
    print(f"wallpaper: {out} ({len(png)} byte)")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "wallpaper.png")

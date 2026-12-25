#!/usr/bin/env python3
"""Wallpaper ArusinOS prosedural: flat gelap + garis aliran teal.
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
        # garis aliran: 4 garis, makin ke bawah makin tipis dan makin tua
        lines = [
            (H * 0.58, 0.0, 7, (53, 196, 181)),   # #35c4b5 paling terang, paling tebal
            (H * 0.65, 0.7, 6, (44, 176, 164)),
            (H * 0.72, 1.4, 5, (35, 152, 143)),
            (H * 0.79, 2.1, 4, (26, 126, 120)),   # paling tua, tetap kelihatan jelas
        ]
        waves = [[base + 26 * math.sin(x / 190.0 + phase) for x in range(W)]
                 for base, phase, _, _ in lines]
        for x in range(W):
            px = BG
            for (_, _, thick, color), wave in zip(lines, waves):
                if abs(y - wave[x]) < thick:
                    px = color
                    break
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

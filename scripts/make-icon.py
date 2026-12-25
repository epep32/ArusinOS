#!/usr/bin/env python3
"""Logo SihOS 512x512 prosedural: huruf S dari garis aliran teal tebal
di kotak gelap membulat, titik teal di ujung bawah S seperti Arus.
Flat, tanpa gradasi. PNG stdlib saja (zlib+struct), tanpa PIL."""
import math, os, struct, sys, zlib

S = 512
BG = (22, 26, 30)       # #161a1e
TEAL = (53, 196, 181)   # #35c4b5 aksen arus

def spine():
    """Tulang huruf S: lengkung atas (kanan-atas ke tengah) +
    lengkung bawah (tengah ke kiri-bawah)."""
    pts = []
    # lengkung atas: pusat (256,178), r=82, sudut -55deg turun ke 90deg lewat kiri
    for i in range(121):
        a = math.radians(-55 - i / 120.0 * 235)
        pts.append((256 + 82 * math.cos(a), 178 + 82 * math.sin(a)))
    # lengkung bawah: pusat (256,334), r=82, sudut -90deg naik ke 145deg lewat kanan
    for i in range(121):
        a = math.radians(-90 + i / 120.0 * 235)
        pts.append((256 + 82 * math.cos(a), 334 + 82 * math.sin(a)))
    return pts

def main(out):
    pts = spine()
    mask = [[False] * S for _ in range(S)]
    R = 35  # ketebalan garis S
    for cx, cy in pts:
        for dy in range(-R, R + 1):
            y = int(cy) + dy
            if not 0 <= y < S:
                continue
            dx = int(math.sqrt(R * R - dy * dy))
            for x in range(max(0, int(cx) - dx), min(S, int(cx) + dx + 1)):
                mask[y][x] = True
    # titik teal di ujung bawah S, seperti titik Arus.
    ex, ey = pts[-1]
    dot_x, dot_y, dot_r = 398, 408, 28
    rows = []
    rad = 96  # radius sudut kotak
    for y in range(S):
        row = bytearray()
        for x in range(S):
            # di luar kotak membulat = transparan
            qx = max(rad - x, x - (S - 1 - rad), 0)
            qy = max(rad - y, y - (S - 1 - rad), 0)
            if qx * qx + qy * qy > rad * rad:
                row += b"\x00\x00\x00\x00"
                continue
            px = BG
            if mask[y][x]:
                px = TEAL
            if (x - dot_x) ** 2 + (y - dot_y) ** 2 < dot_r ** 2:
                px = TEAL
            row += bytes(px) + b"\xff"
        rows.append(b"\x00" + bytes(row))
    raw = b"".join(rows)
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    open(out, "wb").write(png)
    print(f"icon: {out} ({len(png)} byte)")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "icon.png")

"""Generate WhoWho/Media/LedgerRing.tga: antialiased dashed ring, white on transparent (tinted in game)."""
import math, struct
from pathlib import Path

N, SS, DASHES = 128, 4, 24
R, W = 58.0, 3.0          # ring radius and thickness in texels (64 px circle at 2x)
ARC = 0.55                # share of each dash period that is drawn

def covered(x, y):
    dx, dy = x - N / 2, y - N / 2
    if abs(math.hypot(dx, dy) - R) > W / 2:
        return False
    return (math.atan2(dy, dx) / (2 * math.pi) * DASHES) % 1 < ARC

rows = []
for y in range(N):
    row = bytearray()
    for x in range(N):
        hit = sum(covered(x + (i + .5) / SS, y + (j + .5) / SS) for i in range(SS) for j in range(SS))
        row += bytes((255, 255, 255, round(255 * hit / SS ** 2)))
    rows.append(bytes(row))
header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 0x28)  # top-left origin
Path(__file__).resolve().parents[1].joinpath('WhoWho/Media/LedgerRing.tga').write_bytes(header + b''.join(rows))

"""retro_handheld_prop のテクスチャ(128x128)を作る。
上の 2 行(16x16 のマス × 8 列 × 2 行)= 単色のパレット。下の 120x68 の領域 = 画面(LCD)の絵(240x136 の画面と同じ比率)。
出力: <out>/retro_handheld_prop_diff.png(Blender 用の確認)と .dds(DXT1 + ミップマップ。ytd 用)。
使い方: python -I -X utf8 tools/prop/make_texture.py <出力フォルダ>
"""
import io
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw

SIZE, CELL = 128, 16
LCD_RECT = (4, 40, 124, 108)      # 画面の絵を置く領域(x0, y0, x1, y1。120x68)

# パレット(番号 = マスの順。tools/prop/blender_handheld.py の C_* と同じ)
PALETTE = [
    (143, 214, 196),   # 0 ミント(本体)
    (109, 184, 166),   # 1 濃いミント(底・背中)
    (31, 37, 71),      # 2 ネイビー(画面の枠)
    (52, 59, 102),     # 3 十字キー
    (255, 111, 97),    # 4 コーラル(ボタン)
    (255, 212, 92),    # 5 バターイエロー(ボタン)
    (92, 200, 255),    # 6 スカイブルー(ボタン)
    (243, 239, 226),   # 7 クリーム(ボタン)
    (26, 29, 51),      # 8 スピーカーの溝
    (232, 226, 207),   # 9 スタート/セレクトのつまみ
]


def lcd_picture():
    """画面に映す、色のついた小さなドット絵(夕焼けの丘とお星さま)。60x34 を 2 倍に拡大。"""
    w, h = 60, 34
    im = Image.new("RGB", (w, h))
    px = im.load()

    for y in range(h):                                  # 空: 上=ふじ色 → 下=あんず色
        t = y / (h - 1)
        c = (int(120 + 135 * t), int(110 + 70 * t), int(200 - 60 * t))
        for x in range(w):
            px[x, y] = c

    d = ImageDraw.Draw(im)

    for sx, sy in ((6, 4), (17, 8), (44, 5), (52, 12), (30, 3)):    # 星
        d.point((sx, sy), fill=(255, 250, 220))

    d.ellipse((40, 14, 49, 23), fill=(255, 235, 160))             # 夕日

    for x in range(w):                                          # 丘(2 枚)
        y1 = 25 + int(3 * ((x / 9.0) % 2 - 1) ** 2)
        y2 = 28 + int(2 * (((x + 7) / 11.0) % 2 - 1) ** 2)
        d.line((x, y1, x, h), fill=(78, 120, 120))
        d.line((x, y2, x, h), fill=(48, 78, 92))

    d.rectangle((14, 18, 17, 21), fill=(255, 111, 97))             # 小さなキャラクター(四角い体に、目)
    d.point((15, 19), fill=(31, 37, 71))
    d.point((17, 19), fill=(31, 37, 71))
    return im.resize((w * 2, h * 2), Image.NEAREST)


def atlas():
    im = Image.new("RGB", (SIZE, SIZE), PALETTE[2])
    px = im.load()

    for i, col in enumerate(PALETTE):
        cx, cy = (i % 8) * CELL, (i // 8) * CELL
        for y in range(CELL):
            for x in range(CELL):
                px[cx + x, cy + y] = col

    # 画面の絵のまわりに 4px 余白(ネイビー)を取り、ミップマップで色が混ざっても目立たないようにする
    pad = Image.new("RGB", (SIZE, 76), PALETTE[2])
    im.paste(pad, (0, 36))
    im.paste(lcd_picture(), (LCD_RECT[0], LCD_RECT[1]))
    return im


def mip_chain(im):
    out = [im]
    while out[-1].width > 4:
        w = out[-1].width // 2
        out.append(out[-1].resize((w, w), Image.BOX))
    return out


def dxt1_blocks(im):
    buf = io.BytesIO()
    im.save(buf, "DDS", pixel_format="DXT1")
    return buf.getvalue()[128:]


def write_dds(path, levels):
    w = levels[0].width
    payload = b"".join(dxt1_blocks(lv) for lv in levels)
    linear = max(1, w // 4) * max(1, w // 4) * 8
    DDSD = 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000
    pixelformat = struct.pack("<II4sIIIII", 32, 0x4, b"DXT1", 0, 0, 0, 0, 0)
    header = b"DDS " + struct.pack("<7I", 124, DDSD, w, w, linear, 0, len(levels)) + b"\0" * 44 + pixelformat
    header += struct.pack("<5I", 0x1000 | 0x8 | 0x400000, 0, 0, 0, 0)
    assert len(header) == 128
    Path(path).write_bytes(header + payload)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    im = atlas()
    im.save(out / "retro_handheld_prop_diff.png")
    write_dds(out / "retro_handheld_prop_diff.dds", mip_chain(im))
    print("書き出し:", out / "retro_handheld_prop_diff.png", "と .dds(", len(mip_chain(im)), "段のミップマップ)")

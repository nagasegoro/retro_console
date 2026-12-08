# retro_console 用の、ox_inventory アイコン(100x100 PNG)を作る。25x25 のドット絵を 4 倍に拡大して保存。
# 使い方: python tools/make_icons.py [ox_inventory/web/images のパス]
#   出力: assets/icons/retro_handheld.png, retro_cartridge.png(+ 引数があればそこへもコピー)
import os
import shutil
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'assets', 'icons')

# 色: 携帯機の小道具(tools/prop/)と同じ「ミント色の本体 + ネイビーの画面枠 + 4色のボタン」の仲間にそろえる(初代ゲームボーイの色・形とは別物にする)
T = (0, 0, 0, 0)
K = (26, 29, 51, 255)          # 輪郭
MINT = (143, 214, 196, 255)
MINT_D = (109, 184, 166, 255)
MINT_L = (190, 236, 224, 255)
NAVY = (31, 37, 71, 255)
DPAD = (52, 59, 102, 255)
CORAL = (255, 111, 97, 255)
YELLOW = (255, 212, 92, 255)
SKY = (92, 200, 255, 255)
CREAM = (243, 239, 226, 255)
GOLD = (222, 180, 60, 255)
SKY_TOP = (120, 110, 200, 255)     # 画面の絵(夕焼け)
SKY_BOT = (255, 180, 140, 255)
HILL = (48, 78, 92, 255)


def canvas():
    return Image.new('RGBA', (25, 25), T)


def rect(img, x0, y0, x1, y1, col):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            img.putpixel((x, y), col)


def box(img, x0, y0, x1, y1, fill, line=K):
    rect(img, x0, y0, x1, y1, line)
    rect(img, x0 + 1, y0 + 1, x1 - 1, y1 - 1, fill)


def round_box(img, x0, y0, x1, y1, fill, line=K):
    """角を 1 ピクセル欠いた箱(角丸)"""
    box(img, x0, y0, x1, y1, fill, line)

    for x, y in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        img.putpixel((x, y), T)


def picture(img, x0, y0, x1, y1):
    """画面の絵: 上=ふじ色 → 下=あんず色の空と、丘"""
    h = y1 - y0 + 1

    for i in range(h):
        t = i / max(1, h - 1)
        col = tuple(int(SKY_TOP[k] + (SKY_BOT[k] - SKY_TOP[k]) * t) for k in range(3)) + (255,)
        rect(img, x0, y0 + i, x1, y0 + i, col)

    rect(img, x0, y1 - 1, x1, y1, HILL)


def handheld():
    """横長のミント色の携帯機(画面は中央。左に十字、右に4色のボタン)"""
    im = canvas()
    round_box(im, 1, 6, 23, 18, MINT)
    rect(im, 2, 7, 22, 7, MINT_L)                  # 上のふちのハイライト
    rect(im, 2, 18, 22, 18, K)
    rect(im, 3, 17, 21, 17, MINT_D)                # 下の影
    box(im, 7, 8, 17, 15, NAVY, K)                 # 画面の枠
    picture(im, 8, 9, 16, 14)                      # 画面の絵
    rect(im, 3, 11, 5, 11, DPAD)                   # 十字キー(左)
    rect(im, 4, 10, 4, 12, DPAD)
    for x, y, c in ((20, 9, YELLOW), (21, 11, CORAL), (19, 11, SKY), (20, 13, CREAM)):   # 4 色のボタン(右。菱形)
        im.putpixel((x, y), c)
    rect(im, 9, 16, 10, 16, CREAM)                 # 画面の下の 2 つのつまみ
    rect(im, 14, 16, 15, 16, CREAM)
    return im


def cartridge():
    """小さなゲームカード(ミント色。角を1つ欠いた形。ラベルに画面と同じ絵)"""
    im = canvas()
    box(im, 6, 3, 18, 21, MINT_D)
    rect(im, 7, 4, 7, 20, MINT)                    # 左のハイライト
    im.putpixel((18, 3), T)                        # 右上の角を欠く(カードの向きの目印)
    im.putpixel((17, 3), K)
    im.putpixel((18, 4), K)
    box(im, 8, 6, 16, 14, NAVY, K)                 # ラベルの枠
    picture(im, 9, 7, 15, 13)                      # ラベルの絵
    rect(im, 8, 16, 16, 16, MINT)                  # ラベル下の帯
    rect(im, 9, 17, 11, 17, CORAL)
    rect(im, 8, 19, 16, 21, K)                     # 端子(下)
    for x in range(9, 16, 2):
        rect(im, x, 19, x, 21, GOLD)
    return im


def blank_cartridge():
    """空のカートリッジ(材料。灰色の外装で、ラベルは無地。完成品のカートリッジと同じ形)"""
    im = canvas()
    GREY = (176, 182, 200, 255)
    GREY_D = (132, 139, 163, 255)
    box(im, 6, 3, 18, 21, GREY_D)
    rect(im, 7, 4, 7, 20, GREY)                    # 左のハイライト
    im.putpixel((18, 3), T)
    im.putpixel((17, 3), K)
    im.putpixel((18, 4), K)
    box(im, 8, 6, 16, 14, CREAM, K)                # 無地のラベル
    rect(im, 9, 9, 15, 9, GREY)                    # 書き込み前の線
    rect(im, 9, 11, 13, 11, GREY)
    rect(im, 8, 16, 16, 16, GREY)
    rect(im, 8, 19, 16, 21, K)                     # 端子(下)
    for x in range(9, 16, 2):
        rect(im, x, 19, x, 21, GOLD)
    return im


def blank_floppy():
    """空のフロッピー(材料。灰色の本体に、無地のラベル)。担当ごとのフロッピーと同じ形"""
    return floppy((176, 182, 200, 255), (132, 139, 163, 255))


def floppy(body, label_stripe):
    """フロッピーディスク(担当の作業ファイル)。本体の色で、担当が分かる(コード=青、絵とマップ=コーラル、音=黄色)。上に金属のシャッター、下にラベル"""
    im = canvas()
    SHUTTER = (178, 184, 196, 255)
    SHUTTER_D = (128, 134, 150, 255)
    round_box(im, 3, 2, 21, 22, body)
    im.putpixel((21, 2), T)
    im.putpixel((20, 2), K)
    im.putpixel((21, 3), K)                          # 右上の角を欠く(フロッピーの形)
    box(im, 7, 3, 17, 9, SHUTTER, K)                 # 金属のシャッター
    rect(im, 8, 4, 16, 4, (225, 229, 238, 255))      # シャッターのハイライト
    rect(im, 14, 5, 15, 8, SHUTTER_D)                # シャッターの窓
    box(im, 6, 13, 18, 21, CREAM, K)                 # ラベル
    rect(im, 7, 14, 17, 15, label_stripe)            # ラベルの帯(担当の色)
    rect(im, 8, 17, 15, 17, MINT_D)                  # ラベルの文字(線)
    rect(im, 8, 19, 12, 19, MINT_D)
    return im


FLOPPY_COLORS = {
    'retro_floppy_code': ((92, 160, 235, 255), (47, 100, 190, 255)),
    'retro_floppy_gfx': ((255, 111, 97, 255), (200, 60, 55, 255)),
    'retro_floppy_sound': ((255, 212, 92, 255), (214, 160, 40, 255)),
}


def save(im, name):
    big = im.resize((100, 100), Image.NEAREST)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    big.save(path)
    print('wrote', os.path.normpath(path))
    return path


if __name__ == '__main__':
    made = [save(handheld(), 'retro_handheld.png'), save(cartridge(), 'retro_cartridge.png'), save(blank_cartridge(), 'retro_blank_cartridge.png'), save(blank_floppy(), 'retro_blank_floppy.png')]
    made += [save(floppy(*cols), name + '.png') for name, cols in FLOPPY_COLORS.items()]

    if len(sys.argv) > 1:
        for p in made:
            shutil.copy(p, sys.argv[1])
            print('copied to', sys.argv[1])

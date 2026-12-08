"""probe_jump.js が撮った絵から、白い棒(Z を検知した回数)とシアンの棒(ジャンプした回数)を数える。
使い方: python -X utf8 measure_bars.py <画像> <play|dev>
  play = 携帯機の画面  /  dev = 開発端末の画面(上下に白いバーがあるので、棒の高さだけ見る)。倍率は、画面の基準の棒(100 ドット)で決める"""
import sys
from PIL import Image

img = Image.open(sys.argv[1]).convert('RGB')
MODE = sys.argv[2] if len(sys.argv) > 2 else 'play'
Y0, Y1 = (0.80, 0.915) if MODE == 'dev' else (0.80, 0.96)
W, H = img.size
WHITE, CYAN, REF = (0xf4, 0xf4, 0xf4), (0x73, 0xef, 0xf7), (0x33, 0x3c, 0x57)   # REF = 長さ 100 ドットの基準の棒


def close(a, b, tol=12):
    return all(abs(x - y) <= tol for x, y in zip(a, b))


def longest(color):
    best = 0
    # 棒がある高さだけ見る。開発端末の、上のメニューバーや下のステータスバーは、白いので、見ない
    for y in range(int(H * Y0), int(H * Y1)):
        run = 0
        for x in range(W):
            if close(img.getpixel((x, y)), color):
                run += 1
                best = max(best, run)
            else:
                run = 0
    return best


zw, jw, rw = longest(WHITE), longest(CYAN), longest(REF)
if zw == 0 and jw == 0:
    print('棒が 1 本も無い: ゲームが動いていない(Ctrl+R が効かなかった / 読み込みが間に合わなかった)可能性。やり直す')
    sys.exit(2)
if rw < 50:
    print('基準の棒が見つからない(カートが、make_jumptest.py の新しい版ではない?)')
    sys.exit(2)
z, j = round(zw / rw * 10), round(jw / rw * 10)    # 基準の棒 = 100 ドット → 10 ドット = 1 回
print('Z を検知: %d 回 / ジャンプ: %d 回   (棒 %d / %d px, 基準 %d px = 100 ドット)' % (z, j, zw, jw, rw))

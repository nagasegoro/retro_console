"""2 枚の画像の、違う画素の数を表示する(プローブが、画面が動いているか調べるのに使う)。Pillow が要る。
使い方: python -X utf8 diff_png.py a.png b.png"""
import sys

from PIL import Image, ImageChops

a = Image.open(sys.argv[1]).convert('RGB')
b = Image.open(sys.argv[2]).convert('RGB')

if a.size != b.size:
    print(-1)
    sys.exit(0)

d = ImageChops.difference(a, b).convert('L').point(lambda v: 255 if v > 24 else 0)
import warnings
warnings.filterwarnings('ignore')
print(sum(1 for v in d.getdata() if v))

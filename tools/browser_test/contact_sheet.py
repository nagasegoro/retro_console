"""連続して撮った画像(<接頭辞>_00.png ...)を、1 枚の一覧にする(probe_boot_series.js が使う)。Pillow が要る。
使い方: python -X utf8 contact_sheet.py <接頭辞のパス> <枚数> <間隔ms>"""
import sys

from PIL import Image, ImageDraw

prefix, count, step = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
thumbs = []

for i in range(count):
    im = Image.open('%s_%02d.png' % (prefix, i)).convert('RGB')
    w = 320
    im = im.resize((w, int(im.height * w / im.width)), Image.NEAREST)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 70, 12], fill=(0, 0, 0))
    d.text((2, 0), '%.2fs #%d' % (i * step / 1000, i), fill=(255, 255, 0))
    thumbs.append(im)

cols = 4
rows = (len(thumbs) + cols - 1) // cols
tw, th = thumbs[0].size
sheet = Image.new('RGB', (tw * cols, th * rows), (30, 30, 30))

for i, im in enumerate(thumbs):
    sheet.paste(im, ((i % cols) * tw, (i // cols) * th))

sheet.save(prefix + '_sheet.png')

"""ブロックくずしの音。絵は、コードで四角と丸を描くので、ありません(パレットだけ)。"""
from pathlib import Path

import tplib

ID = 'breakout'
LUA = Path(__file__).with_suffix('.lua')
TILES = {}

SAMPLES = {
    0: tplib.sfx([9, 7, 5, 3, 1], wave=0, pitches=[0, 0, -1, -2, -3]),                                    # かべ
    1: tplib.sfx([10, 8, 6, 4, 2], wave=1, pitches=[0, 1, 2, 3, 4]),                                      # パドル
    2: tplib.sfx([12, 11, 9, 7, 5, 3, 1], wave=2, pitches=[0, 2, 4, 6, 7, 7, 7]),                         # ブロック
    3: tplib.sfx([12, 12, 13, 13, 14, 14, 13, 12, 10, 8, 6, 4, 2], wave=2, pitches=[0, 0, 3, 3, 5, 5, 7, 7, 7, 7, 7, 7, 7], speed=-1),     # クリア
    4: tplib.sfx([14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1], wave=1, pitches=[0, -1, -2, -3, -4, -5, -6, -7, -8, -8, -8, -8, -8, -8]),     # おちた
}
SAMPLES.update(tplib.INSTRUMENTS)                  # 曲に使う楽器(8 = メロディ、9 = ベース、10 = 伴奏)
MUSIC = tplib.tune(44, 'G', 'major', (0, 3, 0, 4), speed=5, busy=0.6)

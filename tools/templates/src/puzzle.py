"""パズル(おちもの)の音。絵は、コードで四角を描くので、ありません(パレットだけ)。"""
from pathlib import Path

import tplib

ID = 'puzzle'
LUA = Path(__file__).with_suffix('.lua')
TILES = {}

SAMPLES = {
    0: tplib.sfx([9, 7, 5, 3, 1], wave=0, pitches=[0, -1, -2, -3, -4]),                                               # おく
    1: tplib.sfx([12, 12, 13, 13, 12, 10, 8, 6, 4, 2], wave=2, pitches=[0, 0, 4, 4, 7, 7, 7, 7, 7, 7], speed=-1),     # けす
    2: tplib.sfx([8, 6, 3, 1], wave=1, pitches=[0, 2, 4, 6]),                                                         # まわす
    3: tplib.sfx([14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1], wave=1, pitches=[0, -1, -2, -3, -4, -5, -6, -7, -8, -8, -8, -8, -8, -8], speed=1),     # おわり
}
SAMPLES.update(tplib.INSTRUMENTS)                  # 曲に使う楽器(8 = メロディ、9 = ベース、10 = 伴奏)
MUSIC = tplib.tune(33, 'F', 'major', (0, 3, 4, 0), speed=6, busy=0.5)

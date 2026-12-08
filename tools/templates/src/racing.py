"""レースの音。絵は、コードで四角と丸を描くので、ありません(パレットだけ)。"""
from pathlib import Path

import tplib

ID = 'racing'
LUA = Path(__file__).with_suffix('.lua')
TILES = {}

SAMPLES = {
    1: tplib.sfx([15, 15, 14, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1], wave=4, pitches=[0, 0, -1, -1, -2, -2, -3, -3, -4, -4, -5, -5, -6, -6, -7, -7, -8]),     # クラッシュ
}
SAMPLES.update(tplib.INSTRUMENTS)                  # 曲に使う楽器(8 = メロディ、9 = ベース、10 = 伴奏)
MUSIC = tplib.tune(66, 'E', 'minor', (0, 6, 5, 6), speed=4, busy=0.75, lead_octave=6)

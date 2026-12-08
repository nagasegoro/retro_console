"""チュートリアルの絵と音。絵は、このリソースのために描いたオリジナル。"""
from pathlib import Path

import tplib

ID = 'tutorial'
LUA = Path(__file__).with_suffix('.lua')

TILES = {
    1: ['...44...', '..4444..', '44444444', '.444444.', '..4444..', '.44..44.', '.4....4.', '........'],           # ほし
    16: ['..3333..', '.333333.', '.3cfcf3.', '..cccc..', '.999999.', '.9.99.9.', '..9..9..', '..f..f..'],         # じぶん
}

SAMPLES = {
    0: tplib.sfx([12, 13, 13, 12, 10, 8, 5, 3, 1], wave=2, pitches=[0, 0, 0, 7, 7, 7, 7, 7, 7], speed=-1),          # コイン
}
SAMPLES.update(tplib.INSTRUMENTS)                  # 曲に使う楽器(8 = メロディ、9 = ベース、10 = 伴奏)
MUSIC = tplib.tune(77, 'C', 'major', (0, 3, 4, 0), speed=8, busy=0.35)

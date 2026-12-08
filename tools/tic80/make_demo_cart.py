"""Makes the demo cartridge for the kana tests: work/carts/kana8_demo.tic (every kana of the code page, voiced kana, mixed text).

Usage: python -I -X utf8 tools/tic80/make_demo_cart.py
The Lua source holds code-page bytes (see kana8/kana8.py); tools/make_tic.py puts it into TIC-80's default cartridge.
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE / 'kana8'))
from kana8 import encode  # noqa: E402

LINES = [
    ('-- ', 'ひらがな・カタカナ のテスト'),
    ('function TIC()', ''),
    (' cls(1)', ''),
    (' print("', 'あいうえお かきくけこ さしすせそ', '",4,2,12)'),
    (' print("', 'たちつてと なにぬねの はひふへほ', '",4,13,12)'),
    (' print("', 'まみむめも やゆよ らりるれろ わをん', '",4,24,12)'),
    (' print("', 'アイウエオ カキクケコ サシスセソ', '",4,35,14)'),
    (' print("', 'タチツテト ナニヌネノ ハヒフヘホ マミムメモ', '",4,46,14)'),
    (' print("', 'ヤユヨ ラリルレロ ワヲン ヴ', '",4,57,14)'),
    (' print("', 'がぎぐげご ざじずぜぞ だぢづでど ばびぶべぼ ぱぴぷぺぽ', '",4,68,11)'),
    (' print("', 'ガギグゲゴ ザジズゼゾ ダヂヅデド バビブベボ パピプペポ', '",4,79,11)'),
    (' print("', 'ぁぃぅぇぉっゃゅょ ァィゥェォッャュョ ー、。「」', '",4,90,12)'),
    (' print("', 'こんにちは、せかい。ABC 123 ゲーム', '",4,101,12)'),
    (' print("', 'HP: 100 / たいりょく', '",4,112,13)'),
    ('end', ''),
]

src = bytearray()
for parts in LINES:
    for i, p in enumerate(parts):
        src += encode(p) if i % 2 == 1 else p.encode('ascii')
    src += b'\n'

work = ROOT / 'work'
(work / 'carts').mkdir(parents=True, exist_ok=True)
(work / 'kana8_demo.lua').write_bytes(bytes(src))
subprocess.run([sys.executable, '-I', '-X', 'utf8', str(ROOT / 'tools' / 'make_tic.py'), str(work / 'kana8_demo.lua'), str(work / 'carts' / 'kana8_demo.tic')], check=True)

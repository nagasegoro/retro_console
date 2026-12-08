"""テンプレート(ベースゲーム)のカートリッジを作る。

使い方: python -I -X utf8 tools/templates/build_templates.py [id ...]
  tools/templates/src/<id>.py(絵・マップ・音)と <id>.lua(コード。行頭の --ja / --en で、言語ごとの行)から、
  templates/<id>.ja.tic と templates/<id>.en.tic を作る。引数なしなら、全部。
  日本語の行に、TIC-80 に出せない字(漢字など)があると、止まる。
"""
import importlib
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OUT = ROOT / 'templates'
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / 'src'))

import tplib  # noqa: E402

OUT.mkdir(exist_ok=True)
ids = sys.argv[1:] or sorted(p.stem for p in (HERE / 'src').glob('*.py'))

for tid in ids:
    m = importlib.import_module(tid)
    carts = tplib.build(m.ID, m.LUA, tiles=m.TILES, map_rows=getattr(m, 'MAP_ROWS', None), legend=getattr(m, 'LEGEND', None),
                        flags=getattr(m, 'FLAGS', None), samples=getattr(m, 'SAMPLES', None), music=getattr(m, 'MUSIC', None))

    for lang, data in carts.items():
        (OUT / f'{m.ID}.{lang}.tic').write_bytes(data)

    print(f'{m.ID}: ' + ', '.join(f'{lang} {len(data)} bytes' for lang, data in carts.items()))

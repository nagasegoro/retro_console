"""action.lua(旧: git の古い版 / 新: 作業中)に、Z を数える棒グラフを足した試験カートを work/carts/ に作る。
使い方: python -I -X utf8 tools/browser_test/make_jumptest.py [旧版の git の版(既定 0f191ee = ジャンプの修正の前)]   (probe_jump.js が使う)
白い棒 = btnp(4) を検知した回数 x10 ドット、シアンの棒 = 実際にジャンプした回数 x10 ドット、濃い青の棒 = 長さ 100 ドットの基準(画像の倍率を決める)。"""
import subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/templates')); sys.path.insert(0, str(ROOT / 'tools/templates/src'))
import tplib, action  # noqa

OLD_REF = sys.argv[1] if len(sys.argv) > 1 else '0f191ee'
old = subprocess.run(['git', '-C', str(ROOT), 'show', OLD_REF + ':tools/templates/src/action.lua'], capture_output=True, check=True).stdout.decode('utf-8')
new = (ROOT / 'tools/templates/src/action.lua').read_text(encoding='utf-8')
TMP = Path(tempfile.mkdtemp())

for tag, src in (('old', old), ('new', new)):
    assert '\tif btnp(4) and p.ground then\n\t\tp.vy = JUMP\n' in src
    src = src.replace('\tif btnp(4) and p.ground then\n\t\tp.vy = JUMP\n', '\tif btnp(4) then ZC = (ZC or 0) + 1 end\n\tif btnp(4) and p.ground then\n\t\tJC = (JC or 0) + 1\n\t\tp.vy = JUMP\n', 1)
    assert 'function TIC()' in src
    src = src.replace('function TIC()', 'function TIC_orig()', 1)
    src += '\nfunction TIC()\n\tTIC_orig()\n\trect(0, 114, (ZC or 0) * 10, 3, 12)\n\trect(0, 118, (JC or 0) * 10, 3, 11)\n\trect(0, 122, 100, 3, 15)\nend\n'
    lua = TMP / f'jt_{tag}.lua'
    lua.write_text(src, encoding='utf-8')
    carts = tplib.build(action.ID, lua, tiles=action.TILES, map_rows=getattr(action, 'MAP_ROWS', None), legend=getattr(action, 'LEGEND', None), flags=getattr(action, 'FLAGS', None), samples=getattr(action, 'SAMPLES', None), music=getattr(action, 'MUSIC', None))
    (ROOT / 'work/carts').mkdir(parents=True, exist_ok=True)
    (ROOT / f'work/carts/jumptest_{tag}.tic').write_bytes(carts['en'])
    print(tag, len(carts['en']))

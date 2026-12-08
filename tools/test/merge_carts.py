"""work/carts/*.tic を、server/cart.lua で「分割 → 合成」して、work/carts_merged/ に書く(ブラウザで元と見比べるため)。
使い方: python -X utf8 tools/test/merge_carts.py <リソースのフォルダ>
"""
import base64
import locale
import os
import sys

from lupa import LuaRuntime

locale.setlocale(locale.LC_CTYPE, 'C')
root = sys.argv[1]
lua = LuaRuntime(encoding=None)
lua.execute(open(os.path.join(root, 'server', 'cart.lua'), 'rb').read())
Cart = lua.globals().Cart
src, dst = os.path.join(root, 'work', 'carts'), os.path.join(root, 'work', 'carts_merged')
os.makedirs(dst, exist_ok=True)

for n in sorted(os.listdir(src)):
    if n.endswith('.tic'):
        raw = open(os.path.join(src, n), 'rb').read()
        merged = Cart.merge(Cart.split(base64.b64encode(raw)))
        open(os.path.join(dst, n), 'wb').write(base64.b64decode(bytes(merged)))
        print(n, len(raw), '->', len(base64.b64decode(bytes(merged))), 'バイト')

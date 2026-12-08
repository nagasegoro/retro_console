"""server/cart.lua(base64・チャンクの分割・合成)の試験。実際の .tic で、往復しても中身が変わらないこと、DEFAULT が展開されること、壊れた入力を断ること。
使い方: python -X utf8 tools/test/test_cart.py <リソースのフォルダ> <.tic のフォルダまたはファイル...>
"""
import base64
import locale
import os
import struct
import sys
from collections import Counter

from lupa import LuaRuntime

locale.setlocale(locale.LC_CTYPE, 'C')
ROOT = sys.argv[1]
lua = LuaRuntime(encoding=None)       # バイト列のまま受け渡す
lua.execute("RetroConfig = { Locale = 'ja' }")
lua.execute(open(os.path.join(ROOT, 'locales', 'init.lua'), 'rb').read())      # cart.lua は _U() を使う
lua.execute(open(os.path.join(ROOT, 'server', 'cart.lua'), 'rb').read())
Cart = lua.globals().Cart

SWEETIE16 = bytes([0x1a, 0x1c, 0x2c, 0x5d, 0x27, 0x5d, 0xb1, 0x3e, 0x53, 0xef, 0x7d, 0x57, 0xff, 0xcd, 0x75, 0xa7, 0xf0, 0x70, 0x38, 0xb7, 0x64, 0x25, 0x71, 0x79, 0x29, 0x36, 0x6f, 0x3b, 0x5d, 0xc9, 0x41, 0xa6, 0xf6, 0x73, 0xef, 0xf7, 0xf4, 0xf4, 0xf4, 0x94, 0xb0, 0xc2, 0x56, 0x6c, 0x86, 0x33, 0x3c, 0x57])
WAVEFORMS = bytes([0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe, 0xef, 0xcd, 0xab, 0x89, 0x67, 0x45, 0x23, 0x01, 0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe, 0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe])

fails = 0


def check(label, cond, extra=''):
    global fails
    print(('OK   ' if cond else 'FAIL ') + label + (('  ' + str(extra)) if extra else ''))
    if not cond:
        fails += 1


def chunks(b):
    """バイト列 → [(種類, バンク, 中身)]。TIC-80 の cart.c と同じ読み方"""
    out, pos = [], 0
    while pos < len(b):
        b0 = b[pos]
        t, bank = b0 & 31, b0 >> 5
        size = struct.unpack_from('<H', b, pos + 1)[0]
        if size == 0 and t in (5, 19):
            size = 65536
        out.append((t, bank, bytes(b[pos + 4:pos + 4 + size])))
        pos += 4 + size
    return out


def failed(r):
    return r is None or isinstance(r, tuple)


paths = []
for arg in sys.argv[2:]:                       # フォルダ(中の .tic 全部)か、ファイル。パスに [local] があるので、glob は使わない
    if os.path.isdir(arg):
        paths += [os.path.join(arg, n) for n in os.listdir(arg) if n.lower().endswith('.tic')]
    elif os.path.isfile(arg):
        paths.append(arg)
paths = sorted(set(paths))
check('試験に使うカートが見つかる', len(paths) > 0, len(paths))

for path in paths:
    raw = open(path, 'rb').read()
    name = os.path.basename(path)
    b64 = base64.b64encode(raw)

    check(name + ': base64 の復号が標準と一致', bytes(Cart.decode(b64)) == raw)
    check(name + ': base64 の符号化が標準と一致', bytes(Cart.encode(raw)) == b64)

    parts = Cart.split(b64)

    if failed(parts):
        check(name + ': 分割できる', False, parts)
        continue

    merged = Cart.merge(parts)
    new = chunks(base64.b64decode(bytes(merged)))
    orig = chunks(raw)
    default_banks = [bank for (t, bank, _) in orig if t == 17]

    # DEFAULT 以外のチャンクは、全部、そのまま残る(順序は担当順に変わる)
    rest = Counter((t, bank, p) for (t, bank, p) in orig if t != 17)
    got = Counter(new)
    check(name + ': 合成しても、元のチャンクが全部残る(DEFAULT を除く)', all(got[k] >= v for k, v in rest.items()), '元 %d 個 → %d 個、DEFAULT のバンク=%s' % (len(orig), len(new), default_banks))
    check(name + ': 合成後に DEFAULT は残らない', all(t != 17 for t, _, _ in new))

    for bank in default_banks:
        check(name + ': DEFAULT(バンク%d)が、初期値の PALETTE と WAVEFORM に展開される' % bank, (12, bank, SWEETIE16) in new and (10, bank, WAVEFORMS) in new)

    def types(p):
        data = parts[p]
        return sorted({t for t, _, _ in chunks(bytes(Cart.decode(data)))}) if data else []

    check(name + ': コードの部品は 5/16/19/20 だけ', all(t in (5, 16, 19, 20) for t in types(b'code')), types(b'code'))
    check(name + ': 絵の部品は 1/2/3/4/6/12/18 だけ', all(t in (1, 2, 3, 4, 6, 12, 18) for t in types(b'gfx')), types(b'gfx'))
    check(name + ': 音の部品は 9/10/13/14/15 だけ', all(t in (9, 10, 13, 14, 15) for t in types(b'sound')), types(b'sound'))

    parts2 = Cart.split(merged)
    check(name + ': 合成 → 再分割で、同じ部品になる', all(bytes(parts[p]) == bytes(parts2[p]) for p in (b'code', b'gfx', b'sound')))

check('壊れた base64(文字)は断る', failed(Cart.split(b'not base64!!')))
check('中身が途中で切れたチャンクは断る', failed(Cart.split(base64.b64encode(bytes([5, 200, 0, 0, 1, 2, 3])))))
check('見出しが途中で切れたものは断る', failed(Cart.split(base64.b64encode(bytes([5, 1])))))

only_code = Cart.merge(lua.table_from({b'code': Cart.encode(bytes([5, 3, 0, 0]) + b'abc'), b'gfx': b'', b'sound': b''}))
check('コードだけの部品も合成できる', base64.b64decode(bytes(only_code)) == bytes([5, 3, 0, 0]) + b'abc')

# ---- base64: Python の標準と一致するか(パディング 0/1/2 の全部・大きいデータ)・速さ(サーバーの負荷) ----
import time


def b64_ok(n):
    d = os.urandom(n)
    return bytes(Cart.encode(d)) == base64.b64encode(d) and bytes(Cart.decode(base64.b64encode(d))) == d


bad = [n for n in list(range(1, 70)) + [1000, 4095, 4096, 4097, 100000, 100001, 100002, 300001] if not b64_ok(n)]
check('base64: encode/decode が Python の標準と一致する(長さ 1〜69 と、大きいデータ)', not bad, bad)
check('base64: 不正な入力は nil(長さ・文字)', Cart.decode(b'abc') is None and Cart.decode(b'ab!d') is None and Cart.decode(b'') is None)
big = os.urandom(300 * 1024)
b64big = base64.b64encode(big)
t0 = time.perf_counter()
for _ in range(3):
    Cart.decode(b64big)
    Cart.encode(big)
ms = (time.perf_counter() - t0) / 3 * 1000
check('base64: 上限(300KB)の decode + encode が、1 回 100ms 未満(サーバーを占有しすぎない。実測は 35ms 前後)', ms < 100, '%.1f ms' % ms)

print('\n失敗:', fails)
sys.exit(1 if fails else 0)

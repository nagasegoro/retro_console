"""翻訳の抜け・書式のずれを調べる。

使い方(lupa が入った Python で):  python -X utf8 tools/test/check_locale.py <リソースのフォルダ>
- ソースの中の _U('日本語の原文') を全部拾い、locales/en.lua(RetroLocale.en)に訳があるかを調べる。
- 訳の %s %d などの書式が、原文と同じ数・同じ順かを調べる(Lua の string.format は順番の入れ替えができない)。
- 日本語を含むのに _U で包んでいない文字列(dbg / diag の行・デバッグ用コマンドを除く)があれば、知らせる。
- en.lua にあるのに、ソースで使われていない訳も知らせる。
"""
import re
import sys
from pathlib import Path

from lupa import LuaRuntime

BS = chr(92)
NL = chr(10)
JA = re.compile('[぀-ヿ一-鿿ｦ-ﾟ]')
FMT = re.compile(r'%[-+ #0]*\d*(?:\.\d+)?[sdfxXc%]')
SKIP = {"'・'", "' ・ '"}
ROOT = Path(sys.argv[1])


def tokens(src):
    i, n, out = 0, len(src), []
    while i < n:
        c = src[i]
        if src.startswith('--', i):
            m = re.match(r'--\[(=*)\[', src[i:])
            if m:
                end = src.find(']' + m.group(1) + ']', i)
                i = n if end < 0 else end + len(m.group(1)) + 2
            else:
                j = src.find(NL, i)
                i = n if j < 0 else j
            continue
        if c == '[':
            m = re.match(r'\[(=*)\[', src[i:])
            if m:
                end = src.find(']' + m.group(1) + ']', i)
                i = n if end < 0 else end + len(m.group(1)) + 2
                continue
        if c in ('"', "'"):
            j = i + 1
            while j < n and src[j] != c:
                if src[j] == BS:
                    j += 1
                j += 1
            out.append((i, j + 1, src[i:j + 1]))
            i = j + 1
            continue
        i += 1
    return out


def unquote(tok):
    body, out, i = tok[1:-1], [], 0
    while i < len(body):
        c = body[i]
        if c == BS and i + 1 < len(body):
            out.append({'n': NL, 't': chr(9)}.get(body[i + 1], body[i + 1]))
            i += 2
        else:
            out.append(c)
            i += 1
    return ''.join(out)


lua = LuaRuntime()
lua.execute('RetroLocale = {}')
lua.execute((ROOT / 'locales' / 'en.lua').read_text(encoding='utf-8'))
en = {k: v for k, v in lua.globals().RetroLocale.en.items()}

used, unwrapped = set(), []

for d in ('client', 'server', 'bridge'):
    for f in sorted((ROOT / d).glob('*.lua')):
        src = f.read_bytes().decode('utf-8').replace(chr(13) + NL, NL)
        lines = src.split(NL)
        lo = hi = None
        if f.name == 'main.lua' and d == 'client':
            for i, line in enumerate(lines):
                if line.startswith('if RetroConfig.Debug then') and i > 400:
                    lo = i
                if lo is not None and i > lo and line == 'end':
                    hi = i
                    break
        for a, b, tok in tokens(src):
            if not JA.search(tok) or tok in SKIP:
                continue
            ln = src.count(NL, 0, a)
            if 'dbg(' in lines[ln] or 'diag(' in lines[ln] or (lo is not None and lo <= ln <= hi):
                continue
            if src[max(0, a - 3):a] == '_U(':
                used.add(unquote(tok))
            else:
                unwrapped.append(f'{f.relative_to(ROOT).as_posix()}:{ln + 1}: {tok[:60]}')

config = (ROOT / 'config.lua').read_text(encoding='utf-8')
cfg_keys = set(unquote(t) for _, _, t in tokens(config) if JA.search(t) and re.search(r'(label|floppy)\s*=\s*' + re.escape(t), config))
used |= cfg_keys

fails = 0
missing = sorted(k for k in used if k not in en)
badfmt = sorted(k for k in used if k in en and FMT.findall(k) != FMT.findall(en[k]))
extra = sorted(k for k in en if k not in used)

for k in missing:
    print('FAIL 訳が無い:', repr(k)); fails += 1
for k in badfmt:
    print('FAIL 書式が違う:', repr(k), FMT.findall(k), FMT.findall(en[k])); fails += 1
for u in unwrapped:
    print('FAIL _U で包んでいない:', u); fails += 1
for k in extra:
    print('注意: 使われていない訳:', repr(k))

print(f'原文 {len(used)} 種 / 訳 {len(en)} / 訳なし {len(missing)} / 書式の違い {len(badfmt)} / 包み忘れ {len(unwrapped)} / 失敗 {fails}')
sys.exit(1 if fails else 0)

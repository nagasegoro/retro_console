"""kana8 code page helper: encode Unicode text to the kana8 1-byte code page (0x80-0xFF) used by the patched TIC-80.
Same rules as the C table in kana8_map.inl (voiced kana = base + dakuten byte; full-width ASCII -> ASCII; half-width kana -> full).
Usage as a module:  from kana8 import encode;  encode('こんにちは') -> bytes
Usage as a tool:    python -X utf8 kana8.py <in.txt UTF-8> <out file>   (converts every non-ASCII character it can; others -> '?')
"""
import json
import sys
import unicodedata
from pathlib import Path

_info = json.loads((Path(__file__).with_name('kana8_codepage.json')).read_text(encoding='utf-8'))
ORDER, BASE = _info['order'], _info['base']
CODE = {c: BASE + i for i, c in enumerate(ORDER)}
DAKU, HANDAKU = _info['dakuten'], _info['handakuten']


def encode_char(ch):
    """-> list of byte values (empty = not representable)"""
    cp = ord(ch)
    if cp < 0x80:
        return [cp]
    if ch in CODE:
        return [CODE[ch]]
    if cp == 0x3000:
        return [0x20]
    if cp in (0x3099, 0x309B, 0xFF9E):
        return [DAKU]
    if cp in (0x309A, 0x309C, 0xFF9F):
        return [HANDAKU]
    if 0xFF01 <= cp <= 0xFF5E:
        return [cp - 0xFEE0]
    n = unicodedata.normalize('NFKC', ch) if 0xFF61 <= cp <= 0xFF9F else ch
    d = unicodedata.normalize('NFD', n)
    if len(d) == 2 and d[0] in CODE and d[1] in ('゙', '゚'):
        return [CODE[d[0]], DAKU if d[1] == '゙' else HANDAKU]
    if len(n) == 1 and n in CODE:
        return [CODE[n]]
    return []


def encode(text, unknown=b'?'):
    out = bytearray()
    for ch in text:
        b = encode_char(ch)
        out += bytes(b) if b else unknown
    return bytes(out)


if __name__ == '__main__':
    Path(sys.argv[2]).write_bytes(encode(Path(sys.argv[1]).read_text(encoding='utf-8')))

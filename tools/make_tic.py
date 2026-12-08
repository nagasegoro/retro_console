"""Lua のソースから TIC-80 のカートリッジ(.tic)を作る(ブラウザ不要)。

カートの構造(ブラウザで保存したカートを解析して確認): 「チャンク」の並び。1つ = ヘッダ4バイト + 中身。
  ヘッダ: byte0 = (バンク番号 << 5) | チャンクの種類(下位5bit)、byte1-2 = 中身のバイト数(リトルエンディアン)、byte3 = 予約(0)。
  種類: 1=タイル 5=コード(平文) 9=サウンド素材(sfx) 14=音楽 17=DEFAULT(印) ほか。
初期カート(TIC-80 自身が作った default_lua.tic)をひな形にし、コード(種類5)の中身だけを差し替える。
(コンソールの `load xxx.lua` は PRO 版の機能のため、無料版では使えない。それでコードだけ差し替えるこの方法を取る)

使い方: python -I -X utf8 tools/make_tic.py <ソース.lua> <出力.tic> [ひな形.tic]
"""
import sys
from pathlib import Path

CHUNK_CODE = 5
src, out = Path(sys.argv[1]), Path(sys.argv[2])
template = Path(sys.argv[3]) if len(sys.argv) > 3 else Path(__file__).resolve().parent / "templates" / "default_lua.tic"
code = src.read_bytes()

if len(code) > 65535:
    sys.exit("コードが大きすぎます(1つのコードチャンクは 65535 バイトまで)")

b = template.read_bytes()
res, i, replaced = bytearray(), 0, False

while i + 4 <= len(b):
    typ = b[i] & 0x1F
    size = b[i + 1] | (b[i + 2] << 8)
    chunk = b[i + 4:i + 4 + size]

    if typ == CHUNK_CODE and (b[i] >> 5) == 0 and not replaced:
        chunk, replaced = code, True

    res += bytes([b[i], len(chunk) & 0xFF, len(chunk) >> 8, b[i + 3]]) + chunk
    i += 4 + size

if not replaced:
    sys.exit("ひな形にコードのチャンクがありません")

out.write_bytes(bytes(res))
print(f"作成: {out} ({len(res)} バイト。コード {len(code)} バイト)")
